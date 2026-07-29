import Foundation

/// Gitea / Forgejo compatible Git hosting endpoint (local or remote).
enum GitHostKind: String, Codable, CaseIterable, Identifiable {
    case gitea
    case forgejo

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gitea: return "Gitea"
        case .forgejo: return "Forgejo"
        }
    }
}

struct GitHost: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    /// e.g. https://git.example.com or http://127.0.0.1:3000 (no trailing slash preferred)
    var baseURL: String
    var kind: GitHostKind
    /// Empty = current token user. Org/user login for org/user-owned repos.
    var defaultOwner: String
    var isDefault: Bool

    init(
        id: UUID = UUID(),
        name: String,
        baseURL: String,
        kind: GitHostKind = .gitea,
        defaultOwner: String = "",
        isDefault: Bool = false
    ) {
        self.id = id
        self.name = name
        self.baseURL = Self.normalizeBaseURL(baseURL)
        self.kind = kind
        self.defaultOwner = defaultOwner.trimmingCharacters(in: .whitespacesAndNewlines)
        self.isDefault = isDefault
    }

    var apiBaseURL: URL? {
        guard var url = URL(string: baseURL) else { return nil }
        // Ensure we can append /api/v1/...
        if url.path.hasSuffix("/") {
            url.deleteLastPathComponent()
        }
        return url
    }

    static func normalizeBaseURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }
}
