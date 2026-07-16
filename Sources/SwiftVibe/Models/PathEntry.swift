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

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        kind: PathKind = .project,
        tags: [String] = [],
        notes: String = "",
        lastOpenedAt: Date? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.kind = kind
        self.tags = tags
        self.notes = notes
        self.lastOpenedAt = lastOpenedAt
        self.createdAt = createdAt
    }

    var exists: Bool {
        FileManager.default.fileExists(atPath: path)
    }

    var isGitRepository: Bool {
        FileManager.default.fileExists(atPath: (path as NSString).appendingPathComponent(".git"))
    }

    var displayPath: String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    var allTags: [String] {
        [kind.rawValue] + tags
    }
}
