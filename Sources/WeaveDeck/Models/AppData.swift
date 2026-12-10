import Foundation

/// A logical workspace: a named collection of library entries.
/// Membership is explicit (by entry ID) rather than derived from directory
/// nesting, so paths in the list are all equal.
struct PathGroup: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var entryIDs: [UUID]
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        entryIDs: [UUID] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.entryIDs = entryIDs
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, entryIDs, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        entryIDs = try c.decodeIfPresent([UUID].self, forKey: .entryIDs) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

struct AppData: Codable, Equatable {
    /// Bumped whenever the persisted shape changes. Older/unknown versions are
    /// discarded on load instead of migrated.
    static let currentVersion = 1

    var dataVersion: Int
    var entries: [PathEntry]
    var settings: AppSettings
    var selectedEntryID: UUID?
    /// Logical workspaces (explicit collections of entries).
    var groups: [PathGroup]
    /// Long-lived scan roots. Rescanning adds newly discovered repositories.
    var scanFolders: [ScanFolder]

    static let empty = AppData(
        dataVersion: currentVersion,
        entries: [],
        settings: .default,
        selectedEntryID: nil,
        groups: [],
        scanFolders: []
    )

    enum CodingKeys: String, CodingKey {
        case dataVersion, entries, settings, selectedEntryID, groups, scanFolders
    }

    init(
        dataVersion: Int = AppData.currentVersion,
        entries: [PathEntry],
        settings: AppSettings,
        selectedEntryID: UUID?,
        groups: [PathGroup] = [],
        scanFolders: [ScanFolder] = []
    ) {
        self.dataVersion = dataVersion
        self.entries = entries
        self.settings = settings
        self.selectedEntryID = selectedEntryID
        self.groups = groups
        self.scanFolders = scanFolders
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dataVersion = try c.decodeIfPresent(Int.self, forKey: .dataVersion) ?? 0
        entries = try c.decodeIfPresent([PathEntry].self, forKey: .entries) ?? []
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? .default
        selectedEntryID = try c.decodeIfPresent(UUID.self, forKey: .selectedEntryID)
        groups = try c.decodeIfPresent([PathGroup].self, forKey: .groups) ?? []
        scanFolders = try c.decodeIfPresent([ScanFolder].self, forKey: .scanFolders) ?? []
    }
}

/// A directory kept around for repeated repository scanning.
struct ScanFolder: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var path: String
    var depth: Int
    var excludeNames: [String]
    /// Specific repository paths excluded from the library for this directory,
    /// so a rescan doesn't re-add projects the user hid.
    var excludedPaths: [String]
    var createdAt: Date
    var lastScannedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        depth: Int = 1,
        excludeNames: [String] = AppSettings.defaultScanExcludes,
        excludedPaths: [String] = [],
        createdAt: Date = Date(),
        lastScannedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.depth = AppSettings.clampScanDepth(depth)
        self.excludeNames = excludeNames
        self.excludedPaths = excludedPaths
        self.createdAt = createdAt
        self.lastScannedAt = lastScannedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, path, depth, excludeNames, excludedPaths, createdAt, lastScannedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        path = try c.decode(String.self, forKey: .path)
        depth = AppSettings.clampScanDepth(try c.decodeIfPresent(Int.self, forKey: .depth) ?? 1)
        excludeNames = try c.decodeIfPresent([String].self, forKey: .excludeNames)
            ?? AppSettings.defaultScanExcludes
        excludedPaths = try c.decodeIfPresent([String].self, forKey: .excludedPaths) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        lastScannedAt = try c.decodeIfPresent(Date.self, forKey: .lastScannedAt)
    }
}
