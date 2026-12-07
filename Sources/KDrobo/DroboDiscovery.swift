import Foundation
import Network

/// Finds a Drobo NAS via Bonjour and confirms it by checking for the NASd
/// status header on port 5000. Read-only: probes only read a few bytes.
final class DroboDiscovery {
    enum Result {
        case found(String)
        case notFound(String)
    }

    private let queue = DispatchQueue(label: "com.nms3.kdrobo.discovery")
    private let completion: (Result) -> Void
    private var browser: NWBrowser?
    private var probing: Set<String> = []
    private var finished = false

    init(completion: @escaping (Result) -> Void) {
        self.completion = completion
    }

    func start() {
        let browser = NWBrowser(for: .bonjour(type: "_smb._tcp", domain: "local."), using: .tcp)
        self.browser = browser
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            for result in results {
                guard case let .service(name, _, _, _) = result.endpoint,
                      name.localizedCaseInsensitiveContains("drobo") else { continue }
                self.probeCandidate(name: name, endpoint: result.endpoint)
            }
        }
        browser.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 15) { [weak self] in
            self?.finish(.notFound("No Drobo found on the network. Enter its name or IP address in Settings."))
        }
    }

    func cancel() {
        queue.async { [self] in
            finished = true
            browser?.cancel()
        }
    }

    private func probeCandidate(name: String, endpoint: NWEndpoint) {
        guard !finished, probing.insert(name).inserted else { return }
        // Prefer the stable Bonjour hostname so a DHCP address change doesn't break the app.
        let hostname = "\(name).local"
        Self.probe(host: hostname, queue: queue) { [weak self] ok in
            guard let self else { return }
            if ok { return self.finish(.found(hostname)) }
            self.resolveAddress(of: endpoint) { address in
                guard let address else { return }
                Self.probe(host: address, queue: self.queue) { ok in
                    if ok { self.finish(.found(address)) }
                }
            }
        }
    }

    /// Opens a connection to the advertised SMB service just long enough to learn its address.
    private func resolveAddress(of endpoint: NWEndpoint, completion: @escaping (String?) -> Void) {
        let conn = NWConnection(to: endpoint, using: .tcp)
        var done = false
        func complete(_ value: String?) {
            guard !done else { return }
            done = true
            conn.cancel()
            completion(value)
        }
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if case let .hostPort(host, _) = conn.currentPath?.remoteEndpoint {
                    var text = "\(host)"
                    if let percent = text.firstIndex(of: "%") { text = String(text[..<percent]) }
                    complete(text)
                } else {
                    complete(nil)
                }
            case .failed, .cancelled:
                complete(nil)
            default:
                break
            }
        }
        conn.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 5) { complete(nil) }
    }

    /// True if `host` answers on port 5000 with the NASd "DRINASD" header.
    static func probe(host: String, queue: DispatchQueue, completion: @escaping (Bool) -> Void) {
        let conn = NWConnection(host: NWEndpoint.Host(host), port: NASDClient.port, using: .tcp)
        var done = false
        func complete(_ ok: Bool) {
            guard !done else { return }
            done = true
            conn.cancel()
            completion(ok)
        }
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready:
                conn.receive(minimumIncompleteLength: NASDClient.magic.count, maximumLength: 16) { data, _, _, _ in
                    complete(data?.prefix(NASDClient.magic.count) == NASDClient.magic)
                }
            case .failed, .cancelled:
                complete(false)
            default:
                break
            }
        }
        conn.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 6) { complete(false) }
    }

    private func finish(_ result: Result) {
        guard !finished else { return }
        finished = true
        browser?.cancel()
        let completion = self.completion
        DispatchQueue.main.async { completion(result) }
    }
}
