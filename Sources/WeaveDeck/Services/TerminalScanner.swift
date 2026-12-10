import AppKit
import Foundation

enum TerminalScanner {
    private static let knownApps: [(name: String, bundleID: String, args: [String])] = [
        ("Terminal", "com.apple.Terminal", []),
        ("iTerm", "com.googlecode.iterm2", []),
        ("Warp", "dev.warp.Warp-Stable", []),
        ("Alacritty", "org.alacritty", []),
        ("Kitty", "net.kovidgoyal.kitty", []),
        ("Hyper", "co.zeit.hyper", []),
        ("WezTerm", "com.github.wez.wezterm", []),
        ("Ghostty", "com.mitchellh.ghostty", []),
        ("Tabby", "org.tabby", [])
    ]

    private static let searchRoots: [String] = [
        "/Applications",
        "/System/Applications/Utilities",
        NSHomeDirectory() + "/Applications"
    ]

    /// Fast path: only resolve known bundle IDs. Safe for launch.
    static func scanKnown() -> [TerminalApp] {
        var results: [TerminalApp] = []
        var seenPaths = Set<String>()

        for known in knownApps {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: known.bundleID) else {
                continue
            }
            let path = url.path
            guard seenPaths.insert(path).inserted else { continue }
            results.append(
                TerminalApp(
                    name: known.name,
                    path: path,
                    bundleIdentifier: known.bundleID,
                    openArguments: known.args,
                    isDefault: known.bundleID == "com.apple.Terminal",
                    isCustom: false
                )
            )
        }

        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Full scan including Applications folders. Call off the main thread.
    static func scan() -> [TerminalApp] {
        var results = scanKnown()
        var seenPaths = Set(results.map(\.path))

        for root in searchRoots {
            let rootURL = URL(fileURLWithPath: root)
            guard FileManager.default.fileExists(atPath: root) else { continue }

            // Only top-level .app bundles — avoid deep recursive walks that freeze UI.
            guard let contents = try? FileManager.default.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for item in contents where item.pathExtension == "app" {
                let name = item.deletingPathExtension().lastPathComponent.lowercased()
                let looksLikeTerminal =
                    name.contains("term") ||
                    name.contains("warp") ||
                    name.contains("kitty") ||
                    name.contains("hyper") ||
                    name.contains("alacritty") ||
                    name.contains("ghostty") ||
                    name.contains("tabby") ||
                    name.contains("wez")

                guard looksLikeTerminal else { continue }
                let path = item.path
                guard seenPaths.insert(path).inserted else { continue }

                let bundle = Bundle(url: item)
                let bundleID = bundle?.bundleIdentifier
                let displayName = bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? item.deletingPathExtension().lastPathComponent

                results.append(
                    TerminalApp(
                        name: displayName,
                        path: path,
                        bundleIdentifier: bundleID,
                        openArguments: [],
                        isDefault: false,
                        isCustom: false
                    )
                )
            }
        }

        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func merge(scanned: [TerminalApp], existing: [TerminalApp]) -> [TerminalApp] {
        var merged = existing
        let existingPaths = Set(existing.map(\.path))
        let existingIDs = Set(existing.compactMap(\.bundleIdentifier))

        for app in scanned {
            let already =
                existingPaths.contains(app.path) ||
                (app.bundleIdentifier.map { existingIDs.contains($0) } ?? false)
            if !already {
                merged.append(app)
            }
        }

        if !merged.contains(where: \.isDefault) {
            if let idx = merged.firstIndex(where: { $0.bundleIdentifier == "com.apple.Terminal" }) {
                merged[idx].isDefault = true
            } else if !merged.isEmpty {
                merged[0].isDefault = true
            }
        }

        return merged.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
