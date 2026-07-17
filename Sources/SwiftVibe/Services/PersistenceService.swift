import Foundation

enum PersistenceService {
    private static var appSupportURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("SwiftVibe", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static var dataURL: URL {
        appSupportURL.appendingPathComponent("appdata.json")
    }

    static func load() -> AppData {
        guard FileManager.default.fileExists(atPath: dataURL.path) else {
            return .empty
        }
        do {
            let raw = try Data(contentsOf: dataURL)
            if let data = try? JSONDecoder().decode(AppData.self, from: raw) {
                return data
            }
            return migrateLegacy(raw) ?? .empty
        } catch {
            return .empty
        }
    }

    static func save(_ appData: AppData) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(appData)
            try data.write(to: dataURL, options: .atomic)
        } catch {}
    }

    /// Migrate old project/workspace split format.
    private static func migrateLegacy(_ raw: Data) -> AppData? {
        struct LegacyProject: Codable {
            var id: UUID
            var name: String
            var path: String
            var notes: String?
            var tags: [String]?
            var lastOpenedAt: Date?
            var createdAt: Date?
        }
        struct LegacyWorkspace: Codable {
            var id: UUID
            var name: String
            var theme: String?
            var notes: String?
            var createdAt: Date?
            var lastOpenedAt: Date?
        }
        struct LegacyData: Codable {
            var projects: [LegacyProject]?
            var workspaces: [LegacyWorkspace]?
            var settings: AppSettings?
            var selectedProjectID: UUID?
        }

        guard let legacy = try? JSONDecoder().decode(LegacyData.self, from: raw) else {
            return nil
        }

        var entries: [PathEntry] = []
        for p in legacy.projects ?? [] {
            entries.append(
                PathEntry(
                    id: p.id,
                    name: p.name,
                    path: p.path,
                    kind: .project,
                    tags: p.tags ?? [],
                    notes: p.notes ?? "",
                    lastOpenedAt: p.lastOpenedAt,
                    createdAt: p.createdAt ?? Date()
                )
            )
        }
        for w in legacy.workspaces ?? [] {
            var tags: [String] = []
            if let theme = w.theme, !theme.isEmpty { tags.append(theme) }
            entries.append(
                PathEntry(
                    id: w.id,
                    name: w.name,
                    path: "",
                    kind: .workspace,
                    tags: tags,
                    notes: w.notes ?? "",
                    lastOpenedAt: w.lastOpenedAt,
                    createdAt: w.createdAt ?? Date()
                )
            )
        }

        return AppData(
            entries: entries,
            settings: legacy.settings ?? .default,
            selectedEntryID: legacy.selectedProjectID,
            selectedKind: nil,
            selectedTag: nil
        )
    }
}
