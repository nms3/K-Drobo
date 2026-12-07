import AppKit
import SwiftUI

struct PanelView: View {
    let monitor: DroboMonitor
    var updates: UpdateChecker = .shared
    @State private var showSettings = false
    @State private var expandedSlot: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let status = monitor.status {
                if case .offline(let reason) = monitor.connection {
                    OfflineBanner(reason: reason, lastUpdate: monitor.lastUpdate)
                }
                if let report = monitor.report {
                    HealthBanner(report: report)
                }
                FrontPanel(status: status, flashPhase: monitor.flashPhase, expandedSlot: $expandedSlot)
                    .opacity(monitor.connection == .live ? 1 : 0.55)
                if let ssd = status.accelerator, !ssd.isEmpty {
                    AcceleratorRow(slot: ssd)
                }
                SharesRow(monitor: monitor)
            } else {
                WaitingView(monitor: monitor)
            }
            if showSettings {
                SettingsSection(monitor: monitor)
            }
            if let release = updates.available {
                UpdateBanner(release: release)
            }
            footer
        }
        .padding(14)
        .frame(width: 360)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(nsImage: MenuBarIcon.image(status: monitor.status, report: monitor.report,
                                             live: monitor.connection == .live, alwaysColor: true,
                                             flashPhase: monitor.flashPhase))
                .resizable()
                .interpolation(.high)
                .frame(width: 30, height: 25)
            VStack(alignment: .leading, spacing: 1) {
                Text(monitor.status?.name ?? "K-Drobo")
                    .font(.system(size: 15, weight: .semibold))
                if let s = monitor.status {
                    Text("\(s.model) · Firmware \(s.firmware.split(separator: "-").first.map(String.init) ?? s.firmware)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(monitor.host.isEmpty ? "Not set up" : monitor.host)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            ConnectionBadge(connection: monitor.connection)
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            TimelineView(.periodic(from: .now, by: 5)) { context in
                Text(updatedText(now: context.date))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            if Docs.manual != nil || Docs.aiGuide != nil {
                Menu {
                    if Docs.manual != nil { Button("Manual") { Docs.openManual() } }
                    if Docs.aiGuide != nil { Button("Guide for Your AI") { Docs.revealAIGuide() } }
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 12, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .frame(width: 24, height: 22)
                .help("Help")
            }
            FooterButton(symbol: "arrow.clockwise", help: "Reconnect") { monitor.restart() }
            FooterButton(symbol: showSettings ? "gearshape.fill" : "gearshape", help: "Settings") {
                withAnimation(.easeOut(duration: 0.15)) { showSettings.toggle() }
            }
            FooterButton(symbol: "power", help: "Quit K-Drobo") { NSApp.terminate(nil) }
        }
    }

    private func updatedText(now: Date) -> String {
        guard let last = monitor.lastUpdate else { return "No updates yet" }
        let seconds = Int(now.timeIntervalSince(last))
        if seconds < 10 { return "Updated just now" }
        if seconds < 60 { return "Updated \(seconds)s ago" }
        if seconds < 3600 { return "Updated \(seconds / 60)m ago" }
        return "Updated \(last.formatted(date: .abbreviated, time: .shortened))"
    }
}

// MARK: - Pieces

private struct ConnectionBadge: View {
    let connection: DroboMonitor.Connection

    var body: some View {
        let (label, color): (String, Color) = {
            switch connection {
            case .live: return ("Live", Color(nsColor: .kGreen))
            case .connecting: return ("Connecting", Color(nsColor: .kYellow))
            case .searching: return ("Searching", Color(nsColor: .kYellow))
            case .offline: return ("Offline", Color(nsColor: .kRed))
            case .idle: return ("Idle", .secondary)
            }
        }()
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(.white.opacity(0.06)))
    }
}

private struct HealthBanner: View {
    let report: HealthReport

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .wraps()
            }
            // Problems first, then informational notes (the report is already sorted).
            ForEach(report.issues) { issue in
                IssueRow(issue: issue)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }

    private var title: String {
        let count = report.issues.filter { $0.level >= .warning }.count
        switch report.level {
        case .ok, .info: return report.headline
        case .warning: return count == 1 ? "Needs attention" : "\(count) things need attention"
        case .critical: return count == 1 ? "Action needed" : "Action needed (\(count) issues)"
        }
    }

    private var symbol: String {
        switch report.level {
        case .ok, .info: return "checkmark.shield.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch report.level {
        case .ok, .info: return Color(nsColor: .kGreen)
        case .warning: return Color(nsColor: .kYellow)
        case .critical: return Color(nsColor: .kRed)
        }
    }
}

private struct IssueRow: View {
    let issue: HealthIssue

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(issue.title).font(.caption.weight(.semibold))
            Text(issue.detail).font(.caption).foregroundStyle(.secondary).wraps()
        }
        .padding(.leading, 24)
    }
}

private struct OfflineBanner: View {
    let reason: String
    let lastUpdate: Date?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(Color(nsColor: .kRed))
            VStack(alignment: .leading, spacing: 2) {
                Text("Not receiving updates").font(.caption.weight(.semibold))
                Text(lastUpdate == nil ? reason : "\(reason). Showing the last known status.")
                    .font(.caption).foregroundStyle(.secondary).wraps()
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color(nsColor: .kRed).opacity(0.10)))
    }
}

private struct FrontPanel: View {
    let status: DroboStatus
    let flashPhase: Bool
    @Binding var expandedSlot: Int?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(status.bays) { slot in
                BayRow(slot: slot, flashPhase: flashPhase, expanded: expandedSlot == slot.number)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.15)) {
                            expandedSlot = expandedSlot == slot.number ? nil : slot.number
                        }
                    }
                if slot.id != status.bays.last?.id {
                    Divider().overlay(.white.opacity(0.04))
                }
            }
            CapacityGauge(status: status)
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 12)
        }
        .background(
            RoundedRectangle(cornerRadius: 11)
                .fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }
}

private struct BayRow: View {
    let slot: DroboStatus.Slot
    let flashPhase: Bool
    let expanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("\(slot.number + 1)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .frame(width: 12)
                VStack(alignment: .leading, spacing: 1) {
                    Text(slot.isEmpty ? "Empty bay" : slot.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(slot.isEmpty ? .secondary : .primary)
                        .lineLimit(1)
                    Text(slot.isEmpty ? slot.light.label : "\(Format.driveSize(slot.capacityBytes)) · \(slot.light.label)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if slot.errorCount > 0 {
                    Text("\(slot.errorCount) err")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(nsColor: .kYellow))
                }
                LEDView(light: slot.light, flashPhase: flashPhase)
            }
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    DetailLine(label: "Serial", value: slot.serial.nonEmpty ?? "n/a")
                    DetailLine(label: "Drive firmware", value: slot.firmware.nonEmpty ?? "n/a")
                    DetailLine(label: "Errors reported", value: "\(slot.errorCount)")
                    DetailLine(label: "Status code", value: "\(slot.statusCode) (0x\(String(slot.statusCode, radix: 16)))")
                }
                .padding(.leading, 22)
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

private struct LEDView: View {
    let light: BayLight
    let flashPhase: Bool

    var body: some View {
        let (primary, secondary) = light.colors
        let shown = (light.isFlashing && flashPhase) ? (secondary ?? primary) : primary
        let lit = light != .off && shown != .clear
        Circle()
            .fill(lit ? Color(nsColor: shown) : Color.white.opacity(0.08))
            .frame(width: 11, height: 11)
            .shadow(color: lit ? Color(nsColor: shown).opacity(0.8) : .clear, radius: 4)
            .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 0.5))
    }
}

private struct CapacityGauge: View {
    let status: DroboStatus

    var body: some View {
        let segments = 10
        let lit = min(segments, Int((status.usedFraction * Double(segments)).rounded(.up)))
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                ForEach(0..<segments, id: \.self) { index in
                    Capsule()
                        .fill(index < lit ? Color(nsColor: .kBlue) : Color.white.opacity(0.07))
                        .frame(height: 5)
                        .shadow(color: index < lit ? Color(nsColor: .kBlue).opacity(0.7) : .clear, radius: 3)
                }
            }
            HStack {
                Text("\(Format.bytes(status.usedBytes)) of \(Format.bytes(status.totalBytes)) used")
                Spacer()
                Text("\(Format.bytes(status.freeBytes)) free · \(Int((status.usedFraction * 100).rounded()))%")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

private struct AcceleratorRow: View {
    let slot: DroboStatus.Slot

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.caption)
                .foregroundStyle(Color(nsColor: .kBlue))
            Text("SSD accelerator")
                .font(.caption.weight(.medium))
            Text("\(slot.displayName) · \(Format.driveSize(slot.capacityBytes))\(slot.ssdLifeRemaining.map { " · \($0)% life" } ?? "")")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

private struct SharesRow: View {
    let monitor: DroboMonitor

    var body: some View {
        if !monitor.shares.isEmpty {
            HStack(spacing: 6) {
                ForEach(monitor.shares) { share in
                    let mounted = ShareBrowser.mountPoint(for: share, host: monitor.host) != nil
                    Button {
                        monitor.open(share)
                    } label: {
                        Label(share.name, systemImage: mounted ? "externaldrive.fill.badge.checkmark" : "externaldrive.connected.to.line.below")
                            .font(.caption.weight(share.isSystem ? .regular : .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(mounted ? "Open \(share.name) in Finder" : "Connect to \(share.name) in Finder")
                }
                Spacer()
            }
        }
    }
}

private struct WaitingView: View {
    let monitor: DroboMonitor

    var body: some View {
        VStack(spacing: 8) {
            if monitor.connection == .searching || monitor.connection == .connecting {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "externaldrive.badge.questionmark")
                    .font(.system(size: 26))
                    .foregroundStyle(.secondary)
            }
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .wraps()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private var message: String {
        switch monitor.connection {
        case .searching: return monitor.discoveryMessage ?? "Looking for a Drobo…"
        case .connecting, .idle: return "Connecting to \(monitor.host)…"
        case .offline(let reason): return reason
        case .live: return "Waiting for the first status report…"
        }
    }
}

private struct SettingsSection: View {
    let monitor: DroboMonitor
    @State private var draftHost = ""
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Settings").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TextField("Drobo name or IP address", text: $draftHost)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .onSubmit(commitHost)
                Button("Connect", action: commitHost)
                    .controlSize(.small)
                    .disabled(draftHost.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Find") { monitor.findDrobo() }
                    .controlSize(.small)
            }
            Toggle("Notify me about problems", isOn: Binding(
                get: { monitor.notificationsEnabled },
                set: { monitor.notificationsEnabled = $0 }))
            Toggle("Color lights in the menu bar", isOn: Binding(
                get: { monitor.colorMenuIcon },
                set: { monitor.colorMenuIcon = $0 }))
                .help("When off, the icon stays monochrome until something needs attention.")
            Toggle("Launch at login", isOn: Binding(
                get: { launchAtLogin },
                set: { LoginItem.set($0); launchAtLogin = LoginItem.isEnabled }))
            if let s = monitor.status, !s.emailAlertsEnabled {
                Text("The Drobo's own email alerts are off, so these notifications are your early warning.")
                    .font(.caption2).foregroundStyle(.tertiary).wraps()
            }
            Text("K-Drobo only listens to the Drobo's status feed. It can't change anything on the Drobo.")
                .font(.caption2).foregroundStyle(.tertiary).wraps()
            Text("K-Drobo \(AppInfo.version) · free and open source · k-sweet.shop")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.caption)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.05)))
        .onAppear { draftHost = monitor.host }
    }

    private func commitHost() {
        let trimmed = draftHost.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        if trimmed == monitor.host {
            monitor.restart()
        } else {
            monitor.host = trimmed
        }
    }
}

private struct UpdateBanner: View {
    let release: UpdateChecker.Release

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(Color(nsColor: .kBlue))
            VStack(alignment: .leading, spacing: 1) {
                Text("K-Drobo \(release.version) is ready").font(.caption.weight(.semibold))
                if AppInfo.version != "dev" {
                    Text("You have \(AppInfo.version).").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Get It") { NSWorkspace.shared.open(release.page) }
                .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color(nsColor: .kBlue).opacity(0.12)))
    }
}

private struct DetailLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 6) {
            Text(label).foregroundStyle(.tertiary)
            Text(value).foregroundStyle(.secondary).textSelection(.enabled)
        }
        .font(.caption2)
    }
}

private struct FooterButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 24, height: 22)
        }
        .buttonStyle(.borderless)
        .help(help)
    }
}

enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    /// Drive sizes the way they're sold: 4 TB, 500 GB.
    static func driveSize(_ value: Int64) -> String {
        let gb = Double(value) / 1_000_000_000
        if gb >= 1000 {
            let tb = gb / 1000
            return tb.rounded() == (tb * 10).rounded() / 10 ? "\(Int(tb.rounded())) TB" : String(format: "%.1f TB", tb)
        }
        return "\(Int(gb.rounded())) GB"
    }
}

private extension View {
    /// Lets text wrap inside the fixed-width panel instead of truncating.
    func wraps() -> some View { fixedSize(horizontal: false, vertical: true) }
}
