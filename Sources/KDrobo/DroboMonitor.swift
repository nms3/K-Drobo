import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class DroboMonitor {
    static let shared = DroboMonitor()

    enum Connection: Equatable {
        case idle
        case searching
        case connecting
        case live
        case offline(String)
    }

    // MARK: Settings

    var host: String {
        didSet {
            guard host != oldValue else { return }
            UserDefaults.standard.set(host, forKey: Keys.host)
            restart()
        }
    }
    var notificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(notificationsEnabled, forKey: Keys.notifications)
            if notificationsEnabled { Notifier.requestAuthorization() }
        }
    }
    var colorMenuIcon: Bool {
        didSet { UserDefaults.standard.set(colorMenuIcon, forKey: Keys.colorIcon) }
    }

    // MARK: Live state

    private(set) var connection: Connection = .idle
    private(set) var status: DroboStatus?
    private(set) var report: HealthReport?
    private(set) var lastUpdate: Date?
    private(set) var shares: [ShareBrowser.Share] = []
    private(set) var discoveryMessage: String?
    /// Alternates while any bay light is flashing, so flashing lights blink like the hardware.
    private(set) var flashPhase = false

    private var client: NASDClient?
    private var flashTimer: Timer?
    private var discovery: DroboDiscovery?
    private var offlineSince: Date?
    private var offlineNotified = false
    private var knownIssueIDs: Set<String>?
    private var ticker: Timer?
    private var wakeObservers: [NSObjectProtocol] = []

    /// How long the Drobo must be unreachable (while this Mac is awake) before we say so.
    private let offlineAlertDelay: TimeInterval = 5 * 60

    private enum Keys {
        static let host = "host"
        static let notifications = "notificationsEnabled"
        static let colorIcon = "colorMenuIcon"
    }

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [Keys.notifications: true, Keys.colorIcon: true])
        host = defaults.string(forKey: Keys.host) ?? ""
        notificationsEnabled = defaults.bool(forKey: Keys.notifications)
        colorMenuIcon = defaults.bool(forKey: Keys.colorIcon)
    }

    /// A monitor frozen on a given report, for rendering tests. Never connects.
    static func preview(status: DroboStatus, live: Bool) -> DroboMonitor {
        let monitor = DroboMonitor()
        monitor.status = status
        monitor.report = HealthReport(status: status)
        monitor.lastUpdate = live ? Date() : Date().addingTimeInterval(-900)
        monitor.connection = live ? .live : .offline("Can't reach Drobo5N2.local")
        monitor.shares = [.init(name: "Archive"), .init(name: "DroboApps")]
        return monitor
    }

    func start() {
        if notificationsEnabled { Notifier.requestAuthorization() }
        observeSleepWake()
        ticker = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkOffline() }
        }
        restart()
    }

    /// Drops the current connection and starts over (also used by the Refresh button).
    func restart() {
        client?.stop()
        client = nil
        discovery?.cancel()
        discovery = nil
        offlineSince = nil
        offlineNotified = false

        let target = host.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty else {
            findDrobo()
            return
        }

        let client = NASDClient(host: target) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        self.client = client
        client.start()
        refreshShares()
    }

    func findDrobo() {
        client?.stop()
        client = nil
        connection = .searching
        discoveryMessage = "Looking for a Drobo on your network…"
        let discovery = DroboDiscovery { [weak self] result in
            MainActor.assumeIsolated { self?.handleDiscovery(result) }
        }
        self.discovery = discovery
        discovery.start()
    }

    func refreshShares() {
        let target = host
        guard !target.isEmpty else { return }
        shares = ShareBrowser.knownShares(host: target)
        // Asking the server stalls while one of its shares is mounted, and in that
        // case the mounted and remembered shares are already known.
        guard !shares.contains(where: { ShareBrowser.mountPoint(for: $0, host: target) != nil }) else { return }
        Task {
            guard let found = await ShareBrowser.listShares(host: target), target == host else { return }
            ShareBrowser.remember(found, host: target)
            shares = found
        }
    }

    func open(_ share: ShareBrowser.Share) {
        ShareBrowser.open(share, host: host)
    }

    // MARK: - Events

    private func handle(_ event: NASDClient.Event) {
        switch event {
        case .connecting:
            if connection != .live { connection = .connecting }
        case .connected:
            connection = .live
            if offlineNotified {
                notify(title: "\(status?.name ?? "Drobo") is back online", body: "Status updates have resumed.")
            }
            offlineSince = nil
            offlineNotified = false
            if shares.isEmpty { refreshShares() }
        case .message(let data):
            do {
                let decoded = try DroboStatus(xml: data)
                apply(decoded)
            } catch {
                connection = .offline(error.localizedDescription)
            }
        case .disconnected(let reason):
            connection = .offline(reason)
            if offlineSince == nil { offlineSince = Date() }
        }
    }

    private func apply(_ decoded: DroboStatus) {
        let newReport = HealthReport(status: decoded)
        status = decoded
        report = newReport
        lastUpdate = Date()
        connection = .live
        updateFlashTimer()

        // On the first report after launch, existing problems are announced too.
        let previous = knownIssueIDs ?? []
        let appeared = newReport.issues.filter { !previous.contains($0.id) }
        for issue in appeared where issue.level >= .warning {
            notify(title: "\(decoded.name): \(issue.title)", body: issue.detail)
        }
        if !previous.isEmpty, newReport.issues.allSatisfy({ $0.level < .warning }) {
            notify(title: "\(decoded.name) is healthy again", body: newReport.headline)
        }
        knownIssueIDs = Set(newReport.issues.filter { $0.level >= .warning }.map(\.id))
    }

    private func updateFlashTimer() {
        let needsFlash = status?.slots.contains { $0.light.isFlashing } ?? false
        if needsFlash, flashTimer == nil {
            flashTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.flashPhase.toggle() }
            }
        } else if !needsFlash {
            flashTimer?.invalidate()
            flashTimer = nil
            flashPhase = false
        }
    }

    private func handleDiscovery(_ result: DroboDiscovery.Result) {
        discovery = nil
        switch result {
        case .found(let foundHost):
            discoveryMessage = nil
            host = foundHost   // didSet persists and connects
        case .notFound(let reason):
            discoveryMessage = reason
            connection = .offline(reason)
        }
    }

    private func checkOffline() {
        guard case .offline = connection, let since = offlineSince, !offlineNotified else { return }
        if Date().timeIntervalSince(since) >= offlineAlertDelay {
            offlineNotified = true
            let name = status?.name ?? "Your Drobo"
            notify(title: "\(name) is unreachable",
                   body: "No status for \(Int(offlineAlertDelay / 60)) minutes. Check that it's powered on and connected.")
        }
    }

    private func observeSleepWake() {
        let center = NSWorkspace.shared.notificationCenter
        wakeObservers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // Time asleep shouldn't count toward the offline alert.
                self?.offlineSince = nil
                self?.restart()
            }
        })
    }

    private func notify(title: String, body: String) {
        guard notificationsEnabled else { return }
        Notifier.post(title: title, body: body)
    }
}
