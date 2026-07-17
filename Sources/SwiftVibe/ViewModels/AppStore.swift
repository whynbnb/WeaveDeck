import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var data: AppData
    @Published var searchText: String = ""
    @Published var toastMessage: String?
    @Published var gitInfoCache: [UUID: GitInfo] = [:]
    @Published var isScanningTerminals: Bool = false
    /// When set, UI presents the add-entry sheet with path prefilled.
    @Published var pendingNewEntryDraft: EntryDraft?

    let localization = LocalizationStore()
    private var persistTask: Task<Void, Never>?

    struct GitInfo: Equatable {
        var branch: String?
        var status: String?
    }

    struct EntryDraft: Equatable, Identifiable {
        let id = UUID()
        var path: String
        var name: String
        var kind: PathKind
    }

    init() {
        let loaded = PersistenceService.load()
        self.data = loaded
        localization.language = loaded.settings.language
    }

    var allTags: [String] {
        var set = Set<String>()
        for entry in data.entries {
            set.insert(entry.kind.rawValue)
            entry.tags.forEach { set.insert($0) }
        }
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var filteredEntries: [PathEntry] {
        var list = data.entries.sorted {
            ($0.lastOpenedAt ?? $0.createdAt) > ($1.lastOpenedAt ?? $1.createdAt)
        }

        if let tag = data.selectedTag, !tag.isEmpty {
            list = list.filter { $0.kind.rawValue == tag || $0.tags.contains(tag) }
        }

        guard !searchText.isEmpty else { return list }
        let q = searchText.lowercased()
        return list.filter {
            $0.name.lowercased().contains(q) ||
            $0.path.lowercased().contains(q) ||
            $0.notes.lowercased().contains(q) ||
            $0.allTags.joined(separator: " ").lowercased().contains(q)
        }
    }

    var recentEntries: [PathEntry] {
        Array(
            data.entries
                .filter { $0.lastOpenedAt != nil }
                .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
                .prefix(data.settings.recentLimit)
        )
    }

    var selectedEntry: PathEntry? {
        guard let id = data.selectedEntryID else { return nil }
        return data.entries.first { $0.id == id }
    }

    var defaultTerminal: TerminalApp? {
        guard let id = data.settings.defaultTerminalID else { return nil }
        return data.settings.terminals.first { $0.id == id }
    }

    func setSearchText(_ text: String) {
        searchText = text
    }

    func setSelectedTag(_ tag: String?) {
        mutate { $0.selectedTag = tag }
    }

    /// Open add sheet with a dropped (or otherwise provided) directory path.
    func beginAddEntry(path: String, kind: PathKind? = nil) {
        let expanded = (path as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue else {
            showToast(localization.text("drop.invalid"))
            return
        }

        if data.entries.contains(where: { $0.path == expanded }) {
            showToast(localization.text("drop.duplicate"))
            return
        }

        let resolvedKind: PathKind = {
            if let kind { return kind }
            if let selected = data.selectedTag, let fromTag = PathKind(rawValue: selected) {
                return fromTag
            }
            return .project
        }()

        pendingNewEntryDraft = EntryDraft(
            path: expanded,
            name: URL(fileURLWithPath: expanded).lastPathComponent,
            kind: resolvedKind
        )
    }

    func clearPendingDraft() {
        pendingNewEntryDraft = nil
    }

    func handleDroppedURLs(_ urls: [URL]) {
        let directories = urls.filter { url in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        }
        guard let first = directories.first else {
            showToast(localization.text("drop.invalid"))
            return
        }
        beginAddEntry(path: first.path)
    }

    func selectEntry(_ id: UUID?) {
        guard data.selectedEntryID != id else { return }
        var copy = data
        copy.selectedEntryID = id
        data = copy
        schedulePersist()
        if let id, let entry = data.entries.first(where: { $0.id == id }) {
            refreshGitInfo(for: entry)
        }
    }

    func addEntry(_ entry: PathEntry) {
        mutate { data in
            data.entries.append(entry)
            data.selectedEntryID = entry.id
        }
    }

    func updateEntry(_ entry: PathEntry) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == entry.id }) else { return }
            data.entries[idx] = entry
        }
    }

    func deleteEntry(_ id: UUID) {
        mutate { data in
            data.entries.removeAll { $0.id == id }
            if data.selectedEntryID == id {
                data.selectedEntryID = data.entries.first?.id
            }
        }
        gitInfoCache[id] = nil
    }

    func openEntry(_ entry: PathEntry) {
        guard !entry.path.isEmpty else {
            showToast(localization.text("status.missing"))
            return
        }
        let terminal = defaultTerminal
        let path = entry.path
        let name = entry.name
        let id = entry.id

        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try TerminalLauncher.open(path: path, with: terminal)
                }.value
                markOpened(entryID: id)
                showToast(localization.text("action.open.terminal") + ": \(name)")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func openInFinder(_ entry: PathEntry) {
        guard !entry.path.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)])
        markOpened(entryID: entry.id)
    }

    func scanTerminals() {
        guard !isScanningTerminals else { return }
        isScanningTerminals = true
        let custom = data.settings.terminals.filter(\.isCustom)
        let previousDefaultID = data.settings.defaultTerminalID
        let previousTerminals = data.settings.terminals

        Task {
            let result = await Task.detached(priority: .utility) {
                let scanned = TerminalScanner.scan()
                return TerminalScanner.merge(scanned: scanned, existing: custom)
            }.value

            var merged = result
            if let defaultID = previousDefaultID,
               !merged.contains(where: { $0.id == defaultID }),
               let old = previousTerminals.first(where: { $0.id == defaultID }),
               let match = merged.firstIndex(where: {
                   $0.path == old.path || $0.bundleIdentifier == old.bundleIdentifier
               }) {
                for i in merged.indices { merged[i].isDefault = false }
                merged[match].isDefault = true
            }

            mutate { data in
                if let defaultID = previousDefaultID,
                   !merged.contains(where: { $0.id == defaultID }),
                   let old = previousTerminals.first(where: { $0.id == defaultID }),
                   let match = merged.first(where: {
                       $0.path == old.path || $0.bundleIdentifier == old.bundleIdentifier
                   }) {
                    data.settings.defaultTerminalID = match.id
                }
                data.settings.terminals = merged
            }
            isScanningTerminals = false
            showToast(localization.text("action.scan.terminals") + ": \(merged.count)")
        }
    }

    func addTerminal(_ terminal: TerminalApp) {
        mutate { data in
            var item = terminal
            item.isCustom = true
            data.settings.terminals.append(item)
        }
    }

    func removeTerminal(_ id: UUID) {
        mutate { data in
            data.settings.terminals.removeAll { $0.id == id }
            if data.settings.defaultTerminalID == id {
                data.settings.defaultTerminalID = nil
            }
        }
    }

    func setDefaultTerminal(_ id: UUID?) {
        mutate { data in
            data.settings.defaultTerminalID = id
            for i in data.settings.terminals.indices {
                data.settings.terminals[i].isDefault = data.settings.terminals[i].id == id
            }
        }
    }

    func updateSettings(_ transform: (inout AppSettings) -> Void) {
        mutate { data in
            transform(&data.settings)
        }
        localization.language = data.settings.language
    }

    func refreshGitInfo(for entry: PathEntry) {
        guard !entry.path.isEmpty, entry.exists, entry.isGitRepository else {
            gitInfoCache[entry.id] = nil
            return
        }
        let path = entry.path
        let id = entry.id
        Task {
            let info = await Task.detached(priority: .utility) {
                GitInfo(
                    branch: GitService.currentBranch(at: path),
                    status: GitService.shortStatus(at: path)
                )
            }.value
            gitInfoCache[id] = info
        }
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }

    private func markOpened(entryID: UUID) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == entryID }) else { return }
            data.entries[idx].lastOpenedAt = Date()
            data.selectedEntryID = entryID
        }
    }

    private func mutate(_ body: (inout AppData) -> Void) {
        var copy = data
        body(&copy)
        data = copy
        schedulePersist()
    }

    private func schedulePersist() {
        persistTask?.cancel()
        let snapshot = data
        persistTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await Task.detached(priority: .utility) {
                PersistenceService.save(snapshot)
            }.value
        }
    }
}
