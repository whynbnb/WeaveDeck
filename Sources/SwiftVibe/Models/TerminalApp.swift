import Foundation

struct TerminalApp: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var path: String
    var bundleIdentifier: String?
    var openArguments: [String]
    var isDefault: Bool
    var isCustom: Bool

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        bundleIdentifier: String? = nil,
        openArguments: [String] = [],
        isDefault: Bool = false,
        isCustom: Bool = false
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.bundleIdentifier = bundleIdentifier
        self.openArguments = openArguments
        self.isDefault = isDefault
        self.isCustom = isCustom
    }

    var exists: Bool {
        FileManager.default.fileExists(atPath: path)
    }
}
