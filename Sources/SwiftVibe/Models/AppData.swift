import Foundation

struct AppData: Codable, Equatable {
    var entries: [PathEntry]
    var settings: AppSettings
    var selectedEntryID: UUID?
    var selectedTag: String?

    static let empty = AppData(
        entries: [],
        settings: .default,
        selectedEntryID: nil,
        selectedTag: nil
    )
}
