import Foundation

/// Persisted, display-oriented snapshot of a repo's git info. Letting the
/// library show tags/branches/commit dates instantly on launch avoids rescanning
/// every repository and watching the list populate.
struct CachedGitInfo: Codable, Sendable {
    var isRepository: Bool
    var branch: String?
    var status: String?
    var remote: String?
    var lastCommit: String?
    var lastCommitHash: String?
    var lastCommitSubject: String?
    var lastCommitDate: Date?
    var dirtyCount: Int?
    var tags: [String]
    var latestTagDate: Date?
    var createdDate: Date?
    var nearestTag: String?
    var commitsSinceTag: Int?
    var provider: GitRemoteProvider
    var lastLocalSync: Date?
}

/// On-disk store for `CachedGitInfo`, keyed by repository path so the cache
/// survives entries being re-added with new IDs.
enum GitInfoCacheStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("SwiftVibe", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("git-info-cache.json")
    }

    static func load() -> [String: CachedGitInfo] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: CachedGitInfo].self, from: data)) ?? [:]
    }

    static func save(_ map: [String: CachedGitInfo]) {
        guard let data = try? JSONEncoder().encode(map) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
