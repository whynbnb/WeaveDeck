import Foundation

/// External editor / IDE used to open project paths (VS Code, Cursor, Xcode, …).
struct EditorApp: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var path: String
    var bundleIdentifier: String?
    var isCustom: Bool

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        bundleIdentifier: String? = nil,
        isCustom: Bool = false
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.bundleIdentifier = bundleIdentifier
        self.isCustom = isCustom
    }

    var exists: Bool {
        FileManager.default.fileExists(atPath: path)
    }
}
