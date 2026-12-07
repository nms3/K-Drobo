import AppKit
import SwiftUI

/// Headless checks, run by launching the binary directly:
///   KDrobo --selftest-parse <status.xml>
///   KDrobo --selftest-scenarios <status.xml>
///   KDrobo --selftest-live <host>
///   KDrobo --selftest-discover
///   KDrobo --selftest-shares <host>
///   KDrobo --selftest-render <status.xml> <out-dir>
///   KDrobo --selftest-update <feed-url-or-json-file> <current-version>
@MainActor
enum SelfTest {
    static func runIfRequested() -> Bool {
        let args = CommandLine.arguments
        guard let flag = args.first(where: { $0.hasPrefix("--selftest-") }) else { return false }
        let rest = Array(args.drop { $0 != flag }.dropFirst())
        switch flag {
        case "--selftest-parse": parse(rest[0])
        case "--selftest-scenarios": scenarios(rest[0])
        case "--selftest-live": live(rest.first ?? "Drobo5N2.local")
        case "--selftest-discover": discover()
        case "--selftest-shares": shares(rest.first ?? "Drobo5N2.local")
        case "--selftest-render": render(rest[0], outDir: rest[1])
        case "--selftest-update": update(feed: rest[0], current: rest[1])
        default: print("unknown selftest \(flag)"); exit(2)
        }
        return true
    }

    private static func load(_ path: String) -> DroboStatus {
        do {
            return try DroboStatus(xml: Data(contentsOf: URL(fileURLWithPath: path)))
        } catch {
            print("FAIL parse: \(error.localizedDescription)")
            exit(1)
        }
    }

    private static func describe(_ s: DroboStatus) {
        print("\(s.name) | \(s.model) | fw \(s.firmware) | flags 0x\(String(s.statusFlags, radix: 16)) | \(s.redundancyDescription ?? "?")")
        print("capacity: \(Format.bytes(s.usedBytes)) used / \(Format.bytes(s.totalBytes)) total / \(Format.bytes(s.freeBytes)) free (\(Int(s.usedFraction * 100))%)")
        for slot in s.slots {
            let kind = slot.isAccelerator ? "SSD " : "bay\(slot.number + 1)"
            print("  \(kind) code=\(slot.statusCode) light=\(slot.light.label) \(slot.displayName) \(Format.driveSize(slot.capacityBytes)) errors=\(slot.errorCount)\(slot.ssdLifeRemaining.map { " life=\($0)%" } ?? "")")
        }
    }

    private static func describe(_ r: HealthReport) {
        print("health: \(r.level) | \(r.headline)")
        for issue in r.issues { print("  [\(issue.level)] \(issue.title): \(issue.detail)") }
    }

    private static func parse(_ path: String) {
        let s = load(path)
        describe(s)
        describe(HealthReport(status: s))
        exit(0)
    }

    /// Mutates a real status report into failure states and checks the verdicts.
    private static func scenarios(_ path: String) {
        let base = load(path)
        var failures = 0
        func check(_ name: String, expect level: HealthLevel, ids: [String], _ mutate: (inout DroboStatus) -> Void) {
            var s = base
            mutate(&s)
            let r = HealthReport(status: s)
            let got = Set(r.issues.map(\.id))
            let ok = r.level == level && ids.allSatisfy(got.contains)
            if !ok { failures += 1 }
            print("\(ok ? "PASS" : "FAIL") \(name): level=\(r.level) issues=\(r.issues.map(\.id))")
        }
        check("healthy baseline", expect: .ok, ids: []) { _ in }
        check("drive failed (0x86) + bad disk flag", expect: .critical, ids: ["slot2-failed", "no-redundancy"]) {
            $0.slots[2].statusCode = 0x86; $0.statusFlags = 0x8050
        }
        check("drive removed (0x81)", expect: .critical, ids: ["slot4-removed"]) {
            $0.slots[4].statusCode = 0x81; $0.statusFlags = 0x8046
        }
        check("rebuilding (0x8240, slot 4)", expect: .critical, ids: ["relayout", "no-redundancy"]) {
            $0.statusFlags = 0x8240; for i in 0..<5 { $0.slots[i].statusCode = 4 }
        }
        check("rebuild flag only", expect: .warning, ids: ["relayout"]) { $0.statusFlags = 0x18200 }
        check("yellow threshold (0x8004)", expect: .warning, ids: ["capacity"]) {
            $0.statusFlags = 0x8004; $0.slots[4].statusCode = 2
        }
        check("red threshold by numbers only", expect: .critical, ids: ["capacity"]) {
            $0.usedBytes = Int64(Double($0.totalBytes) * 0.96)
        }
        check("drive errors", expect: .warning, ids: ["slot1-errors"]) { $0.slots[1].errorCount = 3 }
        check("unknown slot code", expect: .warning, ids: ["slot0-unknown"]) { $0.slots[0].statusCode = 9 }
        check("undocumented flag bit", expect: .info, ids: ["unknown-flags"]) { $0.statusFlags = 0x28000 }
        check("SSD worn", expect: .warning, ids: ["ssd-life"]) { $0.slots[5].ssdLifeRemaining = 5 }
        print(failures == 0 ? "ALL SCENARIOS PASS" : "\(failures) SCENARIO(S) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    private static func live(_ host: String) {
        print("connecting to \(host):5000 (listen only)")
        let client = NASDClient(host: host) { event in
            switch event {
            case .connecting: print("  connecting")
            case .connected: print("  connected")
            case .disconnected(let reason): print("  disconnected: \(reason)")
            case .message(let data):
                do {
                    let s = try DroboStatus(xml: data)
                    print("  received \(data.count) bytes")
                    describe(s)
                    describe(HealthReport(status: s))
                    exit(0)
                } catch {
                    print("FAIL: \(error.localizedDescription)")
                    exit(1)
                }
            }
        }
        client.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { print("FAIL: no status within 20s"); exit(1) }
        RunLoop.main.run()
    }

    private static var discovery: DroboDiscovery?

    private static func discover() {
        discovery = DroboDiscovery { result in
            switch result {
            case .found(let host): print("found: \(host)"); exit(0)
            case .notFound(let reason): print("not found: \(reason)"); exit(1)
            }
        }
        discovery?.start()
        RunLoop.main.run()
    }

    private static func shares(_ host: String) {
        Task {
            let queried = await ShareBrowser.listShares(host: host)
            print(queried == nil ? "server query: failed or timed out" : "server query: \(queried!.map(\.name))")
            let found = queried ?? ShareBrowser.knownShares(host: host)
            for share in found {
                let mount = ShareBrowser.mountPoint(for: share, host: host)?.path ?? "not mounted"
                print("share: \(share.name)\(share.isSystem ? " (system)" : "") -> \(mount)")
            }
            exit(found.isEmpty ? 1 : 0)
        }
        RunLoop.main.run()
    }

    /// Renders the panel and menu bar icons to PNGs for visual review.
    /// Reads an update feed (GitHub's latest-release JSON, or a file:// stand-in) as a given version would.
    private static func update(feed: String, current: String) {
        let url = feed.contains("://") ? URL(string: feed)! : URL(fileURLWithPath: feed)
        let order: [(String, String, Bool)] = [("1.0.1", "1.0.0", true), ("1.1", "1.0.9", true), ("1.0.0", "1.0", false),
                                               ("1.0.0", "1.0.0", false), ("0.9.9", "1.0.0", false), ("2.0.0", "10.0.0", false)]
        for (a, b, expected) in order where UpdateChecker.isVersion(a, newerThan: b) != expected {
            print("FAIL version order: \(a) newer than \(b) should be \(expected)"); exit(1)
        }
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            if let release = await UpdateChecker.fetch(feed: url) {
                let newer = UpdateChecker.isVersion(release.version, newerThan: current)
                print("latest \(release.version) at \(release.page.absoluteString) -> \(newer ? "UPDATE OFFERED" : "up to date") for \(current)")
            } else {
                print("no release read (feed unreachable or not a published release) -> nothing offered")
            }
            done.signal()
        }
        done.wait()
        exit(0)
    }

    private static func render(_ path: String, outDir: String) {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        let base = load(path)
        let out = URL(fileURLWithPath: outDir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        var failed = base
        failed.slots[2].statusCode = 0x86
        failed.slots[1].errorCount = 2
        failed.statusFlags = 0x8050

        for (name, status, live) in [("healthy", base, true), ("failed", failed, true), ("offline", base, false)] {
            let monitor = DroboMonitor.preview(status: status, live: live)
            let view = PanelView(monitor: monitor).background(Color(white: 0.16))
            write(view, to: out.appendingPathComponent("panel-\(name).png"))

            let icon = MenuBarIcon.image(status: status, report: HealthReport(status: status), live: live, alwaysColor: true)
            writeIcon(icon, to: out.appendingPathComponent("icon-\(name).png"))
        }
        let update = UpdateChecker(available: .init(version: "1.1.0", page: UpdateChecker.releasesPage))
        write(PanelView(monitor: DroboMonitor.preview(status: base, live: true), updates: update).background(Color(white: 0.16)),
              to: out.appendingPathComponent("panel-update.png"))

        let mono = MenuBarIcon.image(status: base, report: HealthReport(status: base), live: true, alwaysColor: false)
        writeIcon(mono, to: out.appendingPathComponent("icon-mono.png"))
        print("rendered to \(out.path)")
        exit(0)
    }

    private static func write<V: View>(_ view: V, to url: URL) {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    private static func writeIcon(_ icon: NSImage, to url: URL) {
        let scale: CGFloat = 8
        let size = NSSize(width: icon.size.width * scale, height: icon.size.height * scale)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
            NSColor(white: 0.18, alpha: 1).setFill()
            NSRect(origin: .zero, size: size).fill()
            icon.draw(in: NSRect(origin: .zero, size: size))
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
