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
        var tags: [String] = []
    }

    init() {
        let loaded = PersistenceService.load()
        self.data = loaded
        localization.language = loaded.settings.language
    }

    struct TagCount: Equatable {
        let tag: String
        let count: Int
    }

    /// Custom labels with usage counts (excludes type values). Sorted by count desc, then name.
    var tagCounts: [TagCount] {
        var map: [String: Int] = [:]
        var display: [String: String] = [:]
        for entry in data.entries {
            for tag in entry.tags {
                let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                guard PathKind(rawValue: trimmed.lowercased()) == nil else { continue }
                let key = trimmed.lowercased()
                map[key, default: 0] += 1
                if display[key] == nil { display[key] = trimmed }
            }
        }
        return map
            .map { TagCount(tag: display[$0.key] ?? $0.key, count: $0.value) }
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.tag.localizedCaseInsensitiveCompare($1.tag) == .orderedAscending
            }
    }

    /// Custom labels only (excludes type values).
    var allTags: [String] {
        tagCounts.map(\.tag)
    }

    func count(forKind kind: PathKind) -> Int {
        data.entries.filter { $0.kind == kind }.count
    }

    var filteredEntries: [PathEntry] {
        var list = data.entries.sorted {
            ($0.lastOpenedAt ?? $0.createdAt) > ($1.lastOpenedAt ?? $1.createdAt)
        }

        if let kind = data.selectedKind {
            list = list.filter { $0.kind == kind }
        }
        if let tag = data.selectedTag, !tag.isEmpty {
            list = list.filter { $0.tags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) }
        }

        guard !searchText.isEmpty else { return list }
        let q = searchText.lowercased()
        return list.filter {
            $0.name.lowercased().contains(q) ||
            $0.path.lowercased().contains(q) ||
            $0.notes.lowercased().contains(q) ||
            $0.tags.joined(separator: " ").lowercased().contains(q) ||
            $0.kind.rawValue.lowercased().contains(q)
        }
    }

    /// Recently opened (legacy helper).
    var recentEntries: [PathEntry] {
        Array(
            data.entries
                .filter { $0.lastOpenedAt != nil }
                .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
                .prefix(data.settings.recentLimit)
        )
    }

    /// 5 most recently added entries (by createdAt).
    var recentlyAddedEntries: [PathEntry] {
        Array(
            data.entries
                .sorted { $0.createdAt > $1.createdAt }
                .prefix(5)
        )
    }

    /// 5 most frequently launched (terminal + herdr combined count).
    var frequentLaunchEntries: [PathEntry] {
        Array(
            data.entries
                .filter { $0.launchCount > 0 }
                .sorted {
                    if $0.launchCount != $1.launchCount {
                        return $0.launchCount > $1.launchCount
                    }
                    return ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast)
                }
                .prefix(5)
        )
    }

    /// Entries that have launch counts (for settings management).
    var entriesWithLaunchCounts: [PathEntry] {
        data.entries
            .filter { $0.launchCount > 0 }
            .sorted {
                if $0.launchCount != $1.launchCount {
                    return $0.launchCount > $1.launchCount
                }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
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

    func setSelectedKind(_ kind: PathKind?) {
        mutate {
            $0.selectedKind = kind
        }
    }

    func setSelectedTag(_ tag: String?) {
        mutate {
            $0.selectedTag = tag
        }
    }

    func clearFilters() {
        mutate {
            $0.selectedKind = nil
            $0.selectedTag = nil
        }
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

        let resolvedKind = kind ?? data.selectedKind ?? .project
        var draftTags: [String] = []
        if let tag = data.selectedTag {
            draftTags = [tag]
        }

        pendingNewEntryDraft = EntryDraft(
            path: expanded,
            name: URL(fileURLWithPath: expanded).lastPathComponent,
            kind: resolvedKind,
            tags: draftTags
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
                recordLaunch(entryID: id)
                showToast(localization.text("action.open.terminal") + ": \(name)")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    /// Open entry in herdr: focus/create workspace on running server, else launch TUI.
    func openInHerdr(_ entry: PathEntry) {
        guard isHerdrActive else {
            showToast(localization.text("settings.herdr.status.missing"))
            return
        }
        guard !entry.path.isEmpty else {
            showToast(localization.text("status.missing"))
            return
        }
        let terminal = defaultTerminal
        let path = entry.path
        let name = entry.name
        let id = entry.id
        let binary = data.settings.herdrPath
        let session: String? = data.settings.herdrUseNamedSession ? name : nil
        let L = localization

        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try HerdrLauncher.open(
                        path: path,
                        label: name,
                        sessionName: session,
                        herdrBinary: binary.isEmpty ? nil : binary,
                        terminal: terminal
                    )
                }.value
                recordLaunch(entryID: id)
                switch result {
                case .focused(let ws):
                    showToast(L.text("herdr.focused") + ": \(name) (\(ws))")
                case .created(let ws):
                    showToast(L.text("herdr.created") + ": \(name) (\(ws))")
                case .launchedTUI:
                    showToast(L.text("action.open.herdr") + ": \(name)")
                }
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    /// Binary exists on disk (configured path or auto-detect).
    var isHerdrAvailable: Bool {
        HerdrLauncher.isAvailable(
            configuredPath: data.settings.herdrPath.isEmpty ? nil : data.settings.herdrPath
        )
    }

    /// Feature is usable: switch on + binary found.
    var isHerdrActive: Bool {
        data.settings.herdrEnabled && isHerdrAvailable
    }

    func openInFinder(_ entry: PathEntry) {
        guard !entry.path.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)])
        // Finder open does not count as terminal/herdr launch.
        markSelected(entryID: entry.id)
    }

    func clearLaunchCount(for id: UUID) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == id }) else { return }
            data.entries[idx].launchCount = 0
        }
    }

    func clearAllLaunchCounts() {
        mutate { data in
            for i in data.entries.indices {
                data.entries[i].launchCount = 0
            }
        }
        showToast(localization.text("settings.counts.cleared"))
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

    /// Terminal / herdr launch: bump shared counter + last opened.
    private func recordLaunch(entryID: UUID) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == entryID }) else { return }
            data.entries[idx].launchCount += 1
            data.entries[idx].lastOpenedAt = Date()
            data.selectedEntryID = entryID
        }
    }

    private func markSelected(entryID: UUID) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == entryID }) else { return }
            data.selectedEntryID = entryID
            _ = idx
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
