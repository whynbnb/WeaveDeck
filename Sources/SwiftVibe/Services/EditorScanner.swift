import AppKit
import Foundation

enum EditorScanner {
    private static let knownApps: [(name: String, bundleID: String)] = [
        ("Visual Studio Code", "com.microsoft.VSCode"),
        ("Visual Studio Code - Insiders", "com.microsoft.VSCodeInsiders"),
        ("Cursor", "com.todesktop.230313mzl4w4u92"),
        ("Zed", "dev.zed.Zed"),
        ("Zed Preview", "dev.zed.Zed-Preview"),
        ("Xcode", "com.apple.dt.Xcode"),
        ("Sublime Text", "com.sublimetext.4"),
        ("Sublime Text", "com.sublimetext.3"),
        ("Nova", "com.panic.Nova"),
        ("BBEdit", "com.barebones.bbedit"),
        ("TextMate", "com.macromates.TextMate"),
        ("JetBrains Toolbox", "com.jetbrains.toolbox")
    ]

    private static let searchRoots: [String] = [
        "/Applications",
        NSHomeDirectory() + "/Applications"
    ]

    /// Resolve known editor bundle IDs.
    static func scanKnown() -> [EditorApp] {
        var results: [EditorApp] = []
        var seenPaths = Set<String>()
        var seenIDs = Set<String>()

        for known in knownApps {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: known.bundleID) else {
                continue
            }
            let path = url.path
            guard seenPaths.insert(path).inserted else { continue }
            guard seenIDs.insert(known.bundleID).inserted else { continue }
            results.append(
                EditorApp(
                    name: known.name,
                    path: path,
                    bundleIdentifier: known.bundleID,
                    isCustom: false
                )
            )
        }

        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Known IDs plus heuristic scan of Applications.
    static func scan() -> [EditorApp] {
        var results = scanKnown()
        var seenPaths = Set(results.map(\.path))
        var seenIDs = Set(results.compactMap(\.bundleIdentifier))

        for root in searchRoots {
            let rootURL = URL(fileURLWithPath: root)
            guard FileManager.default.fileExists(atPath: root) else { continue }
            guard let contents = try? FileManager.default.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for item in contents where item.pathExtension == "app" {
                let name = item.deletingPathExtension().lastPathComponent.lowercased()
                let looksLikeEditor =
                    name.contains("code")
                    || name.contains("cursor")
                    || name.contains("zed")
                    || name.contains("xcode")
                    || name.contains("sublime")
                    || name.contains("nova")
                    || name.contains("bbedit")
                    || name.contains("textmate")
                    || name.contains("fleet")
                    || name.contains("intellij")
                    || name.contains("webstorm")
                    || name.contains("pycharm")
                    || name.contains("goland")
                    || name.contains("rider")
                    || name.contains("clion")
                    || name.contains("android studio")
                    || name.contains("windsurf")
                    || name.contains("antigravity")

                guard looksLikeEditor else { continue }
                let path = item.path
                guard seenPaths.insert(path).inserted else { continue }

                let bundle = Bundle(url: item)
                let bundleID = bundle?.bundleIdentifier
                if let bundleID, !seenIDs.insert(bundleID).inserted { continue }

                let displayName = bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? item.deletingPathExtension().lastPathComponent

                results.append(
                    EditorApp(
                        name: displayName,
                        path: path,
                        bundleIdentifier: bundleID,
                        isCustom: false
                    )
                )
            }
        }

        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func merge(scanned: [EditorApp], existingCustom: [EditorApp]) -> [EditorApp] {
        var merged = existingCustom
        let existingPaths = Set(existingCustom.map(\.path))
        let existingIDs = Set(existingCustom.compactMap(\.bundleIdentifier))

        for app in scanned {
            let already =
                existingPaths.contains(app.path)
                || (app.bundleIdentifier.map { existingIDs.contains($0) } ?? false)
            if !already {
                merged.append(app)
            }
        }

        return merged.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
