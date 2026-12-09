import Foundation

struct PathEntry: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var path: String
    var tags: [String]
    var notes: String
    var lastOpenedAt: Date?
    var createdAt: Date
    /// Shared count for terminal + herdr launches.
    var launchCount: Int
    /// Appear on the Git board.
    var includeInGitPage: Bool
    /// Pinned to the top of the list and menu bar.
    var isFavorite: Bool

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        tags: [String] = [],
        notes: String = "",
        lastOpenedAt: Date? = nil,
        createdAt: Date = Date(),
        launchCount: Int = 0,
        includeInGitPage: Bool = true,
        isFavorite: Bool = false
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.tags = tags
        self.notes = notes
        self.lastOpenedAt = lastOpenedAt
        self.createdAt = createdAt
        self.launchCount = launchCount
        self.includeInGitPage = includeInGitPage
        self.isFavorite = isFavorite
    }

    enum CodingKeys: String, CodingKey {
        case id, name, path, tags, notes, lastOpenedAt, createdAt, launchCount, includeInGitPage
        case isFavorite
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        path = try c.decode(String.self, forKey: .path)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        lastOpenedAt = try c.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        launchCount = try c.decodeIfPresent(Int.self, forKey: .launchCount) ?? 0
        includeInGitPage = try c.decodeIfPresent(Bool.self, forKey: .includeInGitPage) ?? true
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }

    /// Eligible for the Git management page.
    var appearsOnGitPage: Bool {
        isGitRepository && includeInGitPage
    }

    var exists: Bool {
        FileManager.default.fileExists(atPath: path)
    }

    /// Whether this path is inside a git working tree (the `.git` dir may be
    /// in this directory or any ancestor — matches git's own lookup behavior).
    var isGitRepository: Bool {
        Self.isGitRepository(at: path)
    }

    static func isGitRepository(at path: String) -> Bool {
        let expanded = (path as NSString).expandingTildeInPath
        guard !expanded.isEmpty else { return false }
        var url = URL(fileURLWithPath: expanded)
        let fm = FileManager.default
        while url.path != "/" {
            if fm.fileExists(atPath: url.appendingPathComponent(".git").path) { return true }
            url = url.deletingLastPathComponent()
        }
        return false
    }

    var displayPath: String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }
}
