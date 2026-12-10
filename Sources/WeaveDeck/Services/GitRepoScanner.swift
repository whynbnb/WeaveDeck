import Foundation

/// Finds git working trees inside a directory.
///
/// Depth 1 means "direct subfolders only". The scan stops descending as soon as
/// a directory itself contains `.git`, so a repo's internals are never treated
/// as separate repositories.
enum GitRepoScanner {
    struct Repo: Identifiable, Hashable {
        let path: String
        let name: String

        var id: String { path }

        var displayPath: String {
            path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        }
    }

    private static let maxResults = 1000

    static func scan(
        rootPath: String,
        maxDepth: Int,
        excludedNames: [String]
    ) -> [Repo] {
        let expanded = (rootPath as NSString).expandingTildeInPath
        guard !expanded.isEmpty else { return [] }
        let root = URL(fileURLWithPath: expanded)

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return []
        }

        let depthLimit = AppSettings.clampScanDepth(maxDepth)
        let excluded = Set(
            excludedNames
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
        let fm = FileManager.default
        var results: [Repo] = []

        func hasGit(_ url: URL) -> Bool {
            fm.fileExists(atPath: url.appendingPathComponent(".git").path)
        }

        func visit(_ url: URL, depth: Int) {
            guard results.count < maxResults else { return }

            if hasGit(url) {
                results.append(
                    Repo(
                        path: url.path,
                        name: url.lastPathComponent
                    )
                )
                return
            }

            guard depth < depthLimit else { return }
            guard let children = try? fm.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: []
            ) else {
                return
            }

            let directories = children
                .filter { child in
                    // Skip hidden folders (`.git`, `.build`, `.venv`, …) and
                    // symlinks (avoids cycles and duplicate paths).
                    guard !child.lastPathComponent.hasPrefix(".") else { return false }
                    guard !excluded.contains(child.lastPathComponent.lowercased()) else { return false }
                    let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    return values?.isDirectory == true && values?.isSymbolicLink != true
                }
                .sorted {
                    $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
                }

            for child in directories {
                visit(child, depth: depth + 1)
                if results.count >= maxResults { return }
            }
        }

        visit(root, depth: 0)
        return results
    }
}
