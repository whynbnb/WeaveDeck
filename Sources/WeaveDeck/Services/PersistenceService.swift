import Foundation

enum PersistenceService {
    private static var appSupportURL: URL {
        AppPaths.appSupportDirectory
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
            // No backward compatibility: anything without the current schema
            // version is discarded (settings and entries included).
            struct VersionProbe: Decodable {
                var dataVersion: Int?
            }
            let probe = try JSONDecoder().decode(VersionProbe.self, from: raw)
            guard probe.dataVersion == AppData.currentVersion else {
                // Outdated schema: discard it (no migration) and write a fresh
                // empty store so we don't retry on every launch.
                save(.empty)
                return .empty
            }
            return try JSONDecoder().decode(AppData.self, from: raw)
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
}
