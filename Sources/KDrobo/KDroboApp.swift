import AppKit
import ServiceManagement
import SwiftUI

@main
@MainActor
enum Entry {
    static func main() {
        if SelfTest.runIfRequested() { return }
        KDroboApp.main()
    }
}

struct KDroboApp: App {
    private let monitor = DroboMonitor.shared

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let monitor = self.monitor
        DispatchQueue.main.async {
            monitor.start()
            UpdateChecker.shared.start()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(monitor: monitor)
        } label: {
            Image(nsImage: MenuBarIcon.image(
                status: monitor.status,
                report: monitor.report,
                live: monitor.connection == .live,
                alwaysColor: monitor.colorMenuIcon,
                flashPhase: monitor.flashPhase))
        }
        .menuBarExtraStyle(.window)
    }
}

enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("K-Drobo: login item change failed: \(error.localizedDescription)")
        }
    }
}
