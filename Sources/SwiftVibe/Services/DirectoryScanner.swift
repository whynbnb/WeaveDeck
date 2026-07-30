import Foundation

enum DirectoryScanner {
    private static let skippedNames: Set<String> = [
        ".git", ".svn", ".hg",
        "node_modules", ".build", "build", "DerivedData",
        "Pods", ".gradle", "target", "dist", "out",
        ".swiftpm", "xcuserdata", ".idea", ".vscode",
        "__pycache__", ".tox", ".venv", "venv",
        "Carthage", "vendor"
    ]

    private static let maxDepth = 6
    private static let maxNodes = 2500

    static func scan(rootPath: String) -> FileSystemScanResult {
        let expanded = (rootPath as NSString).expandingTildeInPath
        var totalFiles = 0
        var totalDirectories = 0
        var nodeCount = 0
        var truncated = false

        let children = scanDirectory(
            path: expanded,
            depth: 0,
            totalFiles: &totalFiles,
            totalDirectories: &totalDirectories,
            nodeCount: &nodeCount,
            truncated: &truncated
        )

        return FileSystemScanResult(
            rootPath: expanded,
            nodes: children,
            totalFiles: totalFiles,
            totalDirectories: totalDirectories,
            truncated: truncated
        )
    }

    private static func scanDirectory(
        path: String,
        depth: Int,
        totalFiles: inout Int,
        totalDirectories: inout Int,
        nodeCount: inout Int,
        truncated: inout Bool
    ) -> [FileSystemNode] {
        guard depth < maxDepth else {
            truncated = true
            return []
        }

        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: path) else {
            return []
        }

        // Phase 1: list all direct children as nodes (no recursion yet).
        // This guarantees siblings stay visible even when an earlier sibling's
        // deep subtree exhausts the node budget — a depth-first scan would
        // otherwise silently drop later siblings (e.g. a workspace with a huge
        // assets/ folder would hide the sibling project directory entirely).
        var nodes: [FileSystemNode] = []
        for name in names.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
            if shouldSkip(name) { continue }

            let full = (path as NSString).appendingPathComponent(name)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: full, isDirectory: &isDir) else { continue }

            if nodeCount >= maxNodes {
                truncated = true
                break
            }

            nodeCount += 1
            let attrs = try? fm.attributesOfItem(atPath: full)
            let modified = attrs?[.modificationDate] as? Date
            let size = attrs?[.size] as? Int64

            if isDir.boolValue {
                totalDirectories += 1
                nodes.append(
                    FileSystemNode(
                        id: full,
                        name: name,
                        path: full,
                        isDirectory: true,
                        fileSize: nil,
                        modifiedAt: modified,
                        children: [] // filled in phase 2
                    )
                )
            } else {
                totalFiles += 1
                nodes.append(
                    FileSystemNode(
                        id: full,
                        name: name,
                        path: full,
                        isDirectory: false,
                        fileSize: size,
                        modifiedAt: modified,
                        children: []
                    )
                )
            }
        }

        // Phase 2: recurse into each subdirectory (budget permitting).
        for i in nodes.indices where nodes[i].isDirectory {
            if nodeCount >= maxNodes {
                truncated = true
                break
            }
            nodes[i].children = scanDirectory(
                path: nodes[i].path,
                depth: depth + 1,
                totalFiles: &totalFiles,
                totalDirectories: &totalDirectories,
                nodeCount: &nodeCount,
                truncated: &truncated
            )
        }

        return nodes.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func shouldSkip(_ name: String) -> Bool {
        if skippedNames.contains(name) { return true }
        // Skip hidden files/folders except a few useful ones.
        if name.hasPrefix(".") {
            let allowed: Set<String> = [".gitignore", ".env", ".env.example", ".editorconfig"]
            return !allowed.contains(name)
        }
        return false
    }
}
