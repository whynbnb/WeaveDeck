import Foundation

enum PathKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case project
    case workspace

    var id: String { rawValue }

    var displayKey: String {
        switch self {
        case .project: return "kind.project"
        case .workspace: return "kind.workspace"
        }
    }

    var systemImage: String {
        switch self {
        case .project: return "folder"
        case .workspace: return "square.grid.2x2"
        }
    }
}

struct PathEntry: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var path: String
    var kind: PathKind
    var tags: [String]
    var notes: String
    var lastOpenedAt: Date?
    var createdAt: Date
    /// Shared count for terminal + herdr launches.
    var launchCount: Int
    /// Appear on the Git board. Workspace defaults false (container of projects).
    var includeInGitPage: Bool
    /// Pinned to the top of the list and menu bar.
    var isFavorite: Bool

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        kind: PathKind = .project,
        tags: [String] = [],
        notes: String = "",
        lastOpenedAt: Date? = nil,
        createdAt: Date = Date(),
        launchCount: Int = 0,
        includeInGitPage: Bool? = nil,
        isFavorite: Bool = false
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.kind = kind
        self.tags = tags
        self.notes = notes
        self.lastOpenedAt = lastOpenedAt
        self.createdAt = createdAt
        self.launchCount = launchCount
        self.includeInGitPage = includeInGitPage ?? (kind != .workspace)
        self.isFavorite = isFavorite
    }

    enum CodingKeys: String, CodingKey {
        case id, name, path, kind, tags, notes, lastOpenedAt, createdAt, launchCount, includeInGitPage
        case isFavorite
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        path = try c.decode(String.self, forKey: .path)
        kind = try c.decodeIfPresent(PathKind.self, forKey: .kind) ?? .project
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        lastOpenedAt = try c.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        launchCount = try c.decodeIfPresent(Int.self, forKey: .launchCount) ?? 0
        // Legacy: projects on Git board by default; workspaces off.
        includeInGitPage = try c.decodeIfPresent(Bool.self, forKey: .includeInGitPage)
            ?? (kind != .workspace)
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
        var url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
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
