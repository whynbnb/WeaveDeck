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
        guard nodeCount < maxNodes else {
            truncated = true
            return []
        }

        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: path) else {
            return []
        }

        var result: [FileSystemNode] = []

        for name in names.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
            if nodeCount >= maxNodes {
                truncated = true
                break
            }
            if shouldSkip(name) { continue }

            let full = (path as NSString).appendingPathComponent(name)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: full, isDirectory: &isDir) else { continue }

            nodeCount += 1
            let attrs = try? fm.attributesOfItem(atPath: full)
            let modified = attrs?[.modificationDate] as? Date
            let size = attrs?[.size] as? Int64

            if isDir.boolValue {
                totalDirectories += 1
                let kids = scanDirectory(
                    path: full,
                    depth: depth + 1,
                    totalFiles: &totalFiles,
                    totalDirectories: &totalDirectories,
                    nodeCount: &nodeCount,
                    truncated: &truncated
                )
                result.append(
                    FileSystemNode(
                        id: full,
                        name: name,
                        path: full,
                        isDirectory: true,
                        fileSize: nil,
                        modifiedAt: modified,
                        children: kids
                    )
                )
            } else {
                totalFiles += 1
                result.append(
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

        return result.sorted { lhs, rhs in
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
