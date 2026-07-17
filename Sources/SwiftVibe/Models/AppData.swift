import Foundation

struct AppData: Codable, Equatable {
    var entries: [PathEntry]
    var settings: AppSettings
    var selectedEntryID: UUID?
    /// Filters by PathKind (type). nil = all types.
    var selectedKind: PathKind?
    /// Filters by custom tag label. nil = all tags.
    var selectedTag: String?

    static let empty = AppData(
        entries: [],
        settings: .default,
        selectedEntryID: nil,
        selectedKind: nil,
        selectedTag: nil
    )

    enum CodingKeys: String, CodingKey {
        case entries, settings, selectedEntryID, selectedKind, selectedTag
    }

    init(
        entries: [PathEntry],
        settings: AppSettings,
        selectedEntryID: UUID?,
        selectedKind: PathKind?,
        selectedTag: String?
    ) {
        self.entries = entries
        self.settings = settings
        self.selectedEntryID = selectedEntryID
        self.selectedKind = selectedKind
        self.selectedTag = selectedTag
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = try c.decodeIfPresent([PathEntry].self, forKey: .entries) ?? []
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? .default
        selectedEntryID = try c.decodeIfPresent(UUID.self, forKey: .selectedEntryID)
        selectedKind = try c.decodeIfPresent(PathKind.self, forKey: .selectedKind)

        // Legacy: selectedTag may have stored "project"/"workspace"
        let legacyTag = try c.decodeIfPresent(String.self, forKey: .selectedTag)
        if selectedKind == nil, let legacyTag, let kind = PathKind(rawValue: legacyTag) {
            selectedKind = kind
            selectedTag = nil
        } else if let legacyTag, PathKind(rawValue: legacyTag) != nil {
            selectedTag = nil
        } else {
            selectedTag = legacyTag
        }
    }
}
