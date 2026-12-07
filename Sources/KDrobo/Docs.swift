import AppKit

/// The manual and AI guide the K-Sweet disk-image kit puts in Contents/Resources/Docs.
/// A build from source without the kit has no Docs folder, and the help button stays hidden.
enum Docs {
    static var folder: URL? { Bundle.main.resourceURL?.appendingPathComponent("Docs", isDirectory: true) }
    static var manual: URL? { find(suffix: "Manual.html") }
    static var aiGuide: URL? { find(suffix: "AI Guide.md") }

    static func find(suffix: String) -> URL? {
        guard let folder, let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return nil }
        return names.sorted().first { $0.hasSuffix(suffix) }.map { folder.appendingPathComponent($0) }
    }

    static func openManual() { if let url = manual { NSWorkspace.shared.open(url) } }

    /// Shown in Finder rather than opened, so it can be dragged onto an AI assistant.
    static func revealAIGuide() { if let url = aiGuide { NSWorkspace.shared.activateFileViewerSelecting([url]) } }
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
