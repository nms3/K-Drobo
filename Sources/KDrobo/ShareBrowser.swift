import AppKit
import Foundation

/// Lists and opens the Drobo's SMB shares. Mounting is left to Finder so the
/// login prompt and Keychain work exactly as they do for any other server.
enum ShareBrowser {
    struct Share: Identifiable, Hashable {
        let name: String
        var id: String { name }
        /// DroboApps is the Drobo's own app storage, not user data.
        var isSystem: Bool { name.caseInsensitiveCompare("DroboApps") == .orderedSame }
    }

    /// Asks the Drobo for its share list as guest. Returns nil if that fails, which
    /// happens reliably while a share from the same server is already mounted
    /// (smbutil stalls instead of answering), so callers fall back to `knownShares`.
    static func listShares(host: String) async -> [Share]? {
        await Task.detached(priority: .utility) {
            guard let output = run("/usr/bin/smbutil", ["view", "-G", "-N", "//\(host)"], timeout: 8) else { return nil }
            let shares = parse(output)
            return shares.isEmpty ? nil : shares
        }.value
    }

    /// Remembered shares for this host plus anything currently mounted from it.
    static func knownShares(host: String) -> [Share] {
        let remembered = (UserDefaults.standard.stringArray(forKey: cacheKey(host)) ?? []).map(Share.init(name:))
        let mounted = mountedShareNames(host: host).map(Share.init(name:))
        return sorted(Array(Set(remembered + mounted)))
    }

    static func remember(_ shares: [Share], host: String) {
        UserDefaults.standard.set(shares.map(\.name), forKey: cacheKey(host))
    }

    private static func cacheKey(_ host: String) -> String { "shares.\(host.lowercased())" }

    private static func sorted(_ shares: [Share]) -> [Share] {
        shares.sorted { ($0.isSystem ? 1 : 0, $0.name) < ($1.isSystem ? 1 : 0, $1.name) }
    }

    static func parse(_ output: String) -> [Share] {
        sorted(output
            .split(separator: "\n")
            .compactMap { line -> Share? in
                // "Archive                                       Disk    "
                let columns = line.split(separator: " ", omittingEmptySubsequences: true)
                guard let typeIndex = columns.lastIndex(where: { $0 == "Disk" }), typeIndex > 0 else { return nil }
                let name = columns[..<typeIndex].joined(separator: " ")
                guard !name.hasSuffix("$") else { return nil }
                return Share(name: name)
            })
    }

    /// The local mount point if this share is already mounted.
    static func mountPoint(for share: Share, host: String) -> URL? {
        smbMounts(host: host).first { $0.share.caseInsensitiveCompare(share.name) == .orderedSame }?.volume
    }

    private static func mountedShareNames(host: String) -> [String] {
        smbMounts(host: host).map(\.share)
    }

    /// SMB volumes mounted from `host`, matched loosely so "Drobo5N2.local",
    /// "Drobo5N2._smb._tcp.local" and "drobo5n2" all count as the same server.
    private static func smbMounts(host: String) -> [(share: String, volume: URL)] {
        let hostKey = host.lowercased()
            .replacingOccurrences(of: ".local", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !hostKey.isEmpty else { return [] }
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeURLForRemountingKey],
            options: [.skipHiddenVolumes]) ?? []
        return volumes.compactMap { volume in
            guard let remote = try? volume.resourceValues(forKeys: [.volumeURLForRemountingKey]).volumeURLForRemounting,
                  remote.scheme?.lowercased() == "smb",
                  let remoteHost = remote.host?.lowercased(),
                  remoteHost.contains(hostKey) || hostKey.contains(remoteHost) else { return nil }
            let share = remote.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return share.isEmpty ? nil : (share, volume)
        }
    }

    static func open(_ share: Share, host: String) {
        if let mounted = mountPoint(for: share, host: host) {
            NSWorkspace.shared.open(mounted)
            return
        }
        var components = URLComponents()
        components.scheme = "smb"
        components.host = host
        components.path = "/" + share.name
        if let url = components.url {
            NSWorkspace.shared.open(url)
        }
    }

    /// Runs a tool and returns its output, or nil if it fails or outlives `timeout`.
    private static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        deadline.cancel()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
