import Foundation
import Observation

/// Asks GitHub once a day whether a newer K-Drobo has been released.
/// It only reads the public "latest release" record (no account, nothing about the Drobo is sent),
/// and fails silently when GitHub can't be reached. Drafts and pre-releases are never offered.
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    struct Release: Equatable {
        let version: String
        let page: URL
    }

    nonisolated static let feedURL = URL(string: "https://api.github.com/repos/nms3/K-Drobo/releases/latest")!
    nonisolated static let releasesPage = URL(string: "https://github.com/nms3/K-Drobo/releases/latest")!

    private(set) var available: Release?
    private var timer: Timer?

    init(available: Release? = nil) {
        self.available = available
    }

    func start() {
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    func check() {
        let current = AppInfo.version
        Task {
            guard let release = await Self.fetch(feed: Self.feedURL),
                  Self.isVersion(release.version, newerThan: current) else { return }
            available = release
        }
    }

    /// The newest published release, or nil if the feed can't be read.
    nonisolated static func fetch(feed: URL) async -> Release? {
        var request = URLRequest(url: feed)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("K-Drobo/\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")",
                         forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        return parse(data)
    }

    nonisolated static func parse(_ data: Data) -> Release? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = object["tag_name"] as? String,
              object["draft"] as? Bool != true,
              object["prerelease"] as? Bool != true else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard version.first?.isNumber == true else { return nil }
        let page = (object["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesPage
        return Release(version: version, page: page)
    }

    nonisolated static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let av = a.split(separator: ".").map { Int($0) ?? 0 }
        let bv = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(av.count, bv.count) {
            let x = i < av.count ? av[i] : 0, y = i < bv.count ? bv[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
