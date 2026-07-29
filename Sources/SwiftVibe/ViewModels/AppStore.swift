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
    @Published var isScanningEditors: Bool = false
    @Published var isRefreshingAllGit = false
    /// Main window: library (filters + list) or flat Git management.
    @Published var mainContentMode: MainContentMode = .library
    /// Cached herdr session status for menu bar (never queried during menu rebuild).
    @Published private(set) var herdrSessionCache = HerdrSessionCache()
    /// When set, UI presents the add-entry sheet with path prefilled.
    @Published var pendingNewEntryDraft: EntryDraft?

    let localization = LocalizationStore()
    private var persistTask: Task<Void, Never>?
    private var herdrRefreshTask: Task<Void, Never>?
    private var herdrPollTask: Task<Void, Never>?
    private var herdrRefreshQueued = false

    enum MainContentMode: String, Equatable {
        case library
        case git
    }

    /// Local git snapshot + optional Gitea/Forgejo API status (in-memory only).
    struct GitInfo: Equatable {
        var isRepository: Bool = false
        var branch: String?
        var status: String?
        var remote: String?
        var lastCommit: String?
        var dirtyCount: Int?
        var provider: GitRemoteProvider = .none
        var remoteOwner: String?
        var remoteRepo: String?
        var matchedHostID: UUID?
        var apiFullName: String?
        var apiPrivate: Bool?
        var apiEmpty: Bool?
        var apiDefaultBranch: String?
        var apiHTMLURL: String?
        var apiError: String?
        var lastLocalSync: Date?
        var lastAPISync: Date?
        var isSyncing: Bool = false
    }

    struct EntryDraft: Equatable, Identifiable {
        let id = UUID()
        var path: String
        var name: String
        var kind: PathKind
        var tags: [String] = []
    }

    /// In-memory herdr status; menu reads this only.
    struct HerdrSessionCache: Equatable {
        var sessions: [HerdrLauncher.SessionInfo] = []
        var serverRunning: Bool = false
        var lastUpdated: Date?
        var isRefreshing: Bool = false
        var lastError: String?

        var anyRunning: Bool {
            serverRunning || sessions.contains(where: \.running)
        }

        var runningSessions: [HerdrLauncher.SessionInfo] {
            sessions.filter(\.running)
        }
    }

    init() {
        let loaded = PersistenceService.load()
        self.data = loaded
        localization.language = loaded.settings.language
        if loaded.settings.herdrEnabled {
            startHerdrPolling()
            refreshHerdrSessions(force: true)
        }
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
        let limit = AppSettings.clampMenuLimit(data.settings.recentLimit)
        return Array(
            data.entries
                .filter { $0.lastOpenedAt != nil }
                .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
                .prefix(limit)
        )
    }

    /// Most recently added entries (by createdAt); count from settings.recentLimit.
    var recentlyAddedEntries: [PathEntry] {
        let limit = AppSettings.clampMenuLimit(data.settings.recentLimit)
        return Array(
            data.entries
                .sorted { $0.createdAt > $1.createdAt }
                .prefix(limit)
        )
    }

    /// Most frequently launched (terminal + herdr); count from settings.frequentLimit.
    var frequentLaunchEntries: [PathEntry] {
        let limit = AppSettings.clampMenuLimit(data.settings.frequentLimit)
        return Array(
            data.entries
                .filter { $0.launchCount > 0 }
                .sorted {
                    if $0.launchCount != $1.launchCount {
                        return $0.launchCount > $1.launchCount
                    }
                    return ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast)
                }
                .prefix(limit)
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

    var defaultEditor: EditorApp? {
        guard let id = data.settings.defaultEditorID else { return nil }
        return data.settings.editors.first { $0.id == id }
    }

    /// Installed editors that still exist on disk (for menus).
    var availableEditors: [EditorApp] {
        data.settings.editors.filter(\.exists)
    }

    var defaultGitHost: GitHost? {
        if let id = data.settings.defaultGitHostID,
           let host = data.settings.gitHosts.first(where: { $0.id == id }) {
            return host
        }
        return data.settings.gitHosts.first
    }

    var hasGitHosts: Bool {
        !data.settings.gitHosts.isEmpty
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
        openPathInHerdr(path: entry.path, label: entry.name, recordEntryID: entry.id)
    }

    /// Open any directory path in herdr (e.g. monorepo subfolder from the tree).
    /// If path matches a library entry, reuses it and bumps launch count.
    func openPathInHerdr(path: String, label: String? = nil, recordEntryID: UUID? = nil) {
        guard isHerdrActive else {
            showToast(localization.text("settings.herdr.status.missing"))
            return
        }
        let expanded = (path as NSString).expandingTildeInPath
        guard !expanded.isEmpty, FileManager.default.fileExists(atPath: expanded) else {
            showToast(localization.text("status.missing"))
            return
        }

        let matched = data.entries.first { $0.path == expanded }
        let name = label
            ?? matched?.name
            ?? URL(fileURLWithPath: expanded).lastPathComponent
        let entryID = recordEntryID ?? matched?.id
        let terminal = defaultTerminal
        let binary = data.settings.herdrPath
        let session: String? = data.settings.herdrUseNamedSession ? name : nil
        let L = localization

        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try HerdrLauncher.open(
                        path: expanded,
                        label: name,
                        sessionName: session,
                        herdrBinary: binary.isEmpty ? nil : binary,
                        terminal: terminal
                    )
                }.value
                if let entryID {
                    recordLaunch(entryID: entryID)
                }
                switch result {
                case .focused(let ws):
                    showToast(L.text("herdr.focused") + ": \(name) (\(ws))")
                case .created(let ws):
                    showToast(L.text("herdr.created") + ": \(name) (\(ws))")
                case .launchedTUI:
                    showToast(L.text("action.open.herdr") + ": \(name)")
                }
                refreshHerdrSessions(force: true)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    /// Open any directory in the default terminal (no launch count unless library match).
    func openPathInTerminal(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        guard !expanded.isEmpty else {
            showToast(localization.text("status.missing"))
            return
        }
        let terminal = defaultTerminal
        let matchedID = data.entries.first { $0.path == expanded }?.id
        let name = URL(fileURLWithPath: expanded).lastPathComponent
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try TerminalLauncher.open(path: expanded, with: terminal)
                }.value
                if let matchedID {
                    recordLaunch(entryID: matchedID)
                }
                showToast(localization.text("action.open.terminal") + ": \(name)")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    /// Whether any herdr session is running (from cache only — safe for menu rebuild).
    var isHerdrSessionRunning: Bool {
        herdrSessionCache.anyRunning
    }

    var runningHerdrSessions: [HerdrLauncher.SessionInfo] {
        herdrSessionCache.runningSessions
    }

    /// Background refresh of herdr session list. Never call from menuNeedsUpdate.
    func refreshHerdrSessions(force: Bool = false) {
        guard isHerdrActive else {
            herdrSessionCache = HerdrSessionCache()
            StatusItemController.shared.updateHerdrTooltip()
            return
        }
        if herdrSessionCache.isRefreshing {
            herdrRefreshQueued = true
            return
        }
        if !force,
           let last = herdrSessionCache.lastUpdated,
           Date().timeIntervalSince(last) < 4 {
            return
        }

        var pending = herdrSessionCache
        pending.isRefreshing = true
        herdrSessionCache = pending

        let binary = data.settings.herdrPath
        let configured: String? = binary.isEmpty ? nil : binary

        herdrRefreshTask?.cancel()
        herdrRefreshTask = Task { [weak self] in
            let snapshot: HerdrSessionCache = await Task.detached(priority: .utility) {
                var cache = HerdrSessionCache()
                guard let path = HerdrLauncher.resolveBinary(configuredPath: configured) else {
                    cache.lastError = "herdr not found"
                    cache.lastUpdated = Date()
                    return cache
                }
                cache.serverRunning = HerdrLauncher.isServerRunning(binary: path)
                do {
                    cache.sessions = try HerdrLauncher.listSessions(herdrBinary: configured)
                } catch {
                    cache.lastError = error.localizedDescription
                    // Server running but list failed — still mark as running.
                    if cache.serverRunning {
                        cache.sessions = [
                            HerdrLauncher.SessionInfo(name: "default", running: true, isDefault: true)
                        ]
                    }
                }
                cache.lastUpdated = Date()
                return cache
            }.value

            guard let self, !Task.isCancelled else { return }
            var done = snapshot
            done.isRefreshing = false
            self.herdrSessionCache = done
            StatusItemController.shared.updateHerdrTooltip()

            if self.herdrRefreshQueued {
                self.herdrRefreshQueued = false
                self.refreshHerdrSessions(force: true)
            }
        }
    }

    func startHerdrPolling() {
        herdrPollTask?.cancel()
        guard data.settings.herdrEnabled else { return }
        herdrPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 12_000_000_000)
                guard let self, !Task.isCancelled else { return }
                if self.isHerdrActive {
                    self.refreshHerdrSessions(force: false)
                }
            }
        }
    }

    func stopHerdrPolling() {
        herdrPollTask?.cancel()
        herdrPollTask = nil
        herdrRefreshTask?.cancel()
        herdrRefreshTask = nil
        herdrSessionCache = HerdrSessionCache()
        StatusItemController.shared.updateHerdrTooltip()
    }

    /// Start herdr in default terminal when no session is running.
    func startHerdrSession(name: String? = nil) {
        guard isHerdrActive else {
            showToast(localization.text("settings.herdr.status.missing"))
            return
        }
        let terminal = defaultTerminal
        let binary = data.settings.herdrPath
        let L = localization
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try HerdrLauncher.startSession(
                        sessionName: name,
                        herdrBinary: binary.isEmpty ? nil : binary,
                        terminal: terminal
                    )
                }.value
                showToast(L.text("herdr.session.started"))
                refreshHerdrSessions(force: true)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    /// Focus: bring a known terminal app to the front.
    /// Must stay main-thread and free of process scans (`ps`) — those freeze the UI.
    func focusHerdrSession(name: String? = nil) {
        guard isHerdrActive else {
            showToast(localization.text("settings.herdr.status.missing"))
            return
        }

        var candidates: [String] = []
        if let id = defaultTerminal?.bundleIdentifier, !id.isEmpty {
            candidates.append(id)
        }
        candidates.append(contentsOf: [
            "net.kovidgoyal.kitty",
            "com.googlecode.iterm2",
            "com.apple.Terminal",
            "com.mitchellh.ghostty",
            "com.github.wez.wezterm",
            "dev.warp.Warp-Stable"
        ])
        var seen = Set<String>()
        candidates = candidates.filter { seen.insert($0).inserted }

        for bundleID in candidates {
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            guard let app = apps.first(where: { !$0.isTerminated }) else { continue }
            app.unhide()
            if #available(macOS 14.0, *) {
                NSApp.yieldActivation(to: app)
                _ = app.activate(from: NSRunningApplication.current, options: [.activateAllWindows])
            } else {
                _ = app.activate(options: [.activateAllWindows])
            }
            if let url = app.bundleURL {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
            }
            // Fire-and-forget open -b (do not wait).
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-b", bundleID]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try? p.run()
            showToast(localization.text("herdr.session.focused") + ": \(name ?? "default")")
            return
        }

        if let term = defaultTerminal, term.exists {
            NSWorkspace.shared.open(URL(fileURLWithPath: term.path))
            showToast(localization.text("herdr.session.focused") + ": \(name ?? "default")")
            return
        }

        showToast(localization.text("herdr.session.idle"))
    }

    /// Stop herdr session (nil / "default" stops default server).
    func stopHerdrSession(name: String? = nil) {
        guard isHerdrActive else {
            showToast(localization.text("settings.herdr.status.missing"))
            return
        }
        let binary = data.settings.herdrPath
        let L = localization
        let display = name ?? "default"
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try HerdrLauncher.stopSession(
                        sessionName: name,
                        herdrBinary: binary.isEmpty ? nil : binary
                    )
                }.value
                showToast(L.text("herdr.session.stopped") + ": \(display)")
                refreshHerdrSessions(force: true)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    /// Cached binary presence — avoid `which`/path checks on every menu open.
    private var herdrBinaryAvailableCache: Bool?
    private var herdrBinaryCachePathKey: String = ""

    /// Binary exists on disk (configured path or auto-detect). Cached.
    var isHerdrAvailable: Bool {
        let key = data.settings.herdrPath
        if herdrBinaryAvailableCache != nil, herdrBinaryCachePathKey == key {
            return herdrBinaryAvailableCache!
        }
        let ok = HerdrLauncher.isAvailable(configuredPath: key.isEmpty ? nil : key)
        herdrBinaryAvailableCache = ok
        herdrBinaryCachePathKey = key
        return ok
    }

    /// Feature is usable: switch on + binary found.
    var isHerdrActive: Bool {
        data.settings.herdrEnabled && isHerdrAvailable
    }

    func invalidateHerdrBinaryCache() {
        herdrBinaryAvailableCache = nil
        herdrBinaryCachePathKey = ""
    }

    func openInFinder(_ entry: PathEntry) {
        guard !entry.path.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)])
        // Finder open does not count as terminal/herdr launch.
        markSelected(entryID: entry.id)
    }

    /// Open entry in preferred/default editor, or a specific one.
    func openInEditor(_ entry: PathEntry, editor: EditorApp? = nil) {
        let resolved = editor ?? defaultEditor ?? availableEditors.first
        guard let resolved else {
            showToast(localization.text("settings.editors.empty"))
            return
        }
        openPathInEditor(path: entry.path, editor: resolved, recordEntryID: entry.id)
    }

    func openPathInEditor(path: String, editor: EditorApp, recordEntryID: UUID? = nil) {
        let expanded = (path as NSString).expandingTildeInPath
        guard !expanded.isEmpty else {
            showToast(localization.text("status.missing"))
            return
        }
        let matchedID = recordEntryID ?? data.entries.first { $0.path == expanded }?.id
        let name = URL(fileURLWithPath: expanded).lastPathComponent
        let editorName = editor.name
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try EditorLauncher.open(path: expanded, with: editor)
                }.value
                if let matchedID {
                    recordLaunch(entryID: matchedID)
                }
                showToast(localization.text("action.open.editor") + ": \(editorName) · \(name)")
            } catch {
                showToast(error.localizedDescription)
            }
        }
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

    func scanEditors() {
        guard !isScanningEditors else { return }
        isScanningEditors = true
        let custom = data.settings.editors.filter(\.isCustom)
        let previousDefaultID = data.settings.defaultEditorID
        let previousEditors = data.settings.editors

        Task {
            let result = await Task.detached(priority: .utility) {
                let scanned = EditorScanner.scan()
                return EditorScanner.merge(scanned: scanned, existingCustom: custom)
            }.value

            let merged = result

            mutate { data in
                if let defaultID = previousDefaultID {
                    if merged.contains(where: { $0.id == defaultID }) {
                        data.settings.defaultEditorID = defaultID
                    } else if let old = previousEditors.first(where: { $0.id == defaultID }),
                              let match = merged.first(where: {
                                  $0.path == old.path || $0.bundleIdentifier == old.bundleIdentifier
                              }) {
                        data.settings.defaultEditorID = match.id
                    }
                } else if data.settings.defaultEditorID == nil,
                          let first = merged.first {
                    data.settings.defaultEditorID = first.id
                }
                data.settings.editors = merged
            }
            isScanningEditors = false
            showToast(localization.text("action.scan.editors") + ": \(merged.count)")
        }
    }

    func addEditor(_ editor: EditorApp) {
        mutate { data in
            var item = editor
            item.isCustom = true
            data.settings.editors.append(item)
            if data.settings.defaultEditorID == nil {
                data.settings.defaultEditorID = item.id
            }
        }
    }

    func removeEditor(_ id: UUID) {
        mutate { data in
            data.settings.editors.removeAll { $0.id == id }
            if data.settings.defaultEditorID == id {
                data.settings.defaultEditorID = data.settings.editors.first?.id
            }
        }
    }

    func setDefaultEditor(_ id: UUID?) {
        mutate { data in
            data.settings.defaultEditorID = id
        }
    }

    // MARK: - Git hosts (Gitea / Forgejo)

    func addGitHost(_ host: GitHost, token: String) -> Bool {
        mutate { data in
            var item = host
            item.baseURL = GitHost.normalizeBaseURL(item.baseURL)
            if data.settings.gitHosts.isEmpty {
                item.isDefault = true
                data.settings.defaultGitHostID = item.id
            }
            data.settings.gitHosts.append(item)
            if item.isDefault {
                data.settings.defaultGitHostID = item.id
                for i in data.settings.gitHosts.indices {
                    data.settings.gitHosts[i].isDefault = data.settings.gitHosts[i].id == item.id
                }
            }
        }
        guard !token.isEmpty else {
            showToast(localization.text("githost.error.token"))
            return false
        }
        let ok = KeychainStore.saveToken(token, hostID: host.id)
        if ok {
            showToast(localization.text("githost.token.saved"))
        } else {
            showToast(localization.text("githost.token.save.failed"))
        }
        objectWillChange.send()
        return ok
    }

    func updateGitHost(_ host: GitHost, token: String?) -> Bool {
        mutate { data in
            guard let idx = data.settings.gitHosts.firstIndex(where: { $0.id == host.id }) else { return }
            var item = host
            item.baseURL = GitHost.normalizeBaseURL(item.baseURL)
            data.settings.gitHosts[idx] = item
            if item.isDefault {
                data.settings.defaultGitHostID = item.id
                for i in data.settings.gitHosts.indices {
                    data.settings.gitHosts[i].isDefault = data.settings.gitHosts[i].id == item.id
                }
            }
        }
        var ok = true
        if let token {
            if token.isEmpty {
                KeychainStore.deleteToken(hostID: host.id)
            } else {
                ok = KeychainStore.saveToken(token, hostID: host.id)
                if ok {
                    showToast(localization.text("githost.token.saved"))
                } else {
                    showToast(localization.text("githost.token.save.failed"))
                }
            }
        }
        objectWillChange.send()
        return ok
    }

    func hasToken(for hostID: UUID) -> Bool {
        KeychainStore.hasToken(hostID: hostID)
    }

    func removeGitHost(_ id: UUID) {
        KeychainStore.deleteToken(hostID: id)
        mutate { data in
            data.settings.gitHosts.removeAll { $0.id == id }
            if data.settings.defaultGitHostID == id {
                data.settings.defaultGitHostID = data.settings.gitHosts.first?.id
                if let first = data.settings.gitHosts.first {
                    for i in data.settings.gitHosts.indices {
                        data.settings.gitHosts[i].isDefault = data.settings.gitHosts[i].id == first.id
                    }
                }
            }
        }
    }

    func setDefaultGitHost(_ id: UUID?) {
        mutate { data in
            data.settings.defaultGitHostID = id
            for i in data.settings.gitHosts.indices {
                data.settings.gitHosts[i].isDefault = data.settings.gitHosts[i].id == id
            }
        }
    }

    func token(for hostID: UUID) -> String? {
        KeychainStore.loadToken(hostID: hostID)
    }

    func testGitHost(_ host: GitHost, token: String) async -> Result<String, Error> {
        do {
            let user = try await GiteaClient.testConnection(host: host, token: token)
            return .success(user.login)
        } catch {
            return .failure(error)
        }
    }

    /// Create remote repo on host and optionally wire a local git remote (name customizable).
    func createRemoteRepository(
        for entry: PathEntry,
        host: GitHost,
        repoName: String,
        owner: String?,
        isPrivate: Bool,
        setRemote: Bool,
        remoteName: String
    ) {
        guard let token = KeychainStore.loadToken(hostID: host.id), !token.isEmpty else {
            showToast(localization.text("githost.error.token"))
            return
        }
        let path = entry.path
        let L = localization
        let remoteLabel = GitService.sanitizeRemoteName(remoteName)
        Task {
            do {
                let created = try await GiteaClient.createRepository(
                    host: host,
                    token: token,
                    name: repoName,
                    owner: owner,
                    isPrivate: isPrivate,
                    description: entry.notes,
                    autoInit: false
                )
                var remoteSet = false
                if setRemote, !path.isEmpty, !created.cloneURL.isEmpty, !remoteLabel.isEmpty {
                    remoteSet = await Task.detached(priority: .utility) {
                        _ = GitService.ensureRepository(at: path)
                        return GitService.setRemote(
                            at: path,
                            name: remoteLabel,
                            url: created.cloneURL
                        )
                    }.value
                    refreshGitInfo(for: entry)
                }
                var msg = L.text("githost.created") + ": \(created.fullName)"
                if setRemote {
                    msg += remoteSet ? " · \(remoteLabel)" : " · \(remoteLabel)?"
                }
                showToast(msg)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    func updateSettings(_ transform: (inout AppSettings) -> Void) {
        let wasEnabled = data.settings.herdrEnabled
        let oldPath = data.settings.herdrPath
        mutate { data in
            transform(&data.settings)
        }
        localization.language = data.settings.language
        let enabled = data.settings.herdrEnabled
        if data.settings.herdrPath != oldPath {
            invalidateHerdrBinaryCache()
        }
        if enabled != wasEnabled || data.settings.herdrPath != oldPath {
            if enabled {
                startHerdrPolling()
                refreshHerdrSessions(force: true)
            } else {
                stopHerdrPolling()
            }
        }
        StatusItemController.shared.setVisible(data.settings.showMenuBarIcon)
    }

    func setMainContentMode(_ mode: MainContentMode) {
        mainContentMode = mode
        if mode == .git {
            refreshAllGitInfo(includeAPI: false)
        }
    }

    /// Local git inspect for one entry; optionally also hit Gitea/Forgejo API.
    func refreshGitInfo(for entry: PathEntry, includeAPI: Bool = false) {
        guard !entry.path.isEmpty, entry.exists else {
            gitInfoCache[entry.id] = nil
            return
        }
        guard entry.isGitRepository else {
            gitInfoCache[entry.id] = GitInfo(isRepository: false, lastLocalSync: Date())
            return
        }

        let path = entry.path
        let id = entry.id
        let hosts = data.settings.gitHosts
        var pending = gitInfoCache[id] ?? GitInfo()
        pending.isSyncing = true
        gitInfoCache[id] = pending

        Task {
            let local = await Task.detached(priority: .utility) {
                GitService.inspect(at: path)
            }.value

            var info = GitInfo(
                isRepository: local.isRepository,
                branch: local.branch,
                status: local.status,
                remote: local.remote,
                lastCommit: local.lastCommit,
                dirtyCount: local.dirtyCount,
                lastLocalSync: Date(),
                isSyncing: includeAPI
            )

            if let parsed = GitService.parseRemoteURL(local.remote) {
                info.remoteOwner = parsed.owner
                info.remoteRepo = parsed.repo
                if let matched = GitService.matchGitHost(remoteURL: local.remote, hosts: hosts) {
                    info.matchedHostID = matched.id
                    info.provider = matched.kind == .forgejo ? .forgejo : .gitea
                } else {
                    info.provider = parsed.provider
                }
            } else {
                info.provider = .none
            }

            gitInfoCache[id] = info

            if includeAPI {
                await syncRemoteAPIStatus(entryID: id)
            } else {
                var done = gitInfoCache[id] ?? info
                done.isSyncing = false
                gitInfoCache[id] = done
            }
        }
    }

    /// Refresh all library paths (local git). API only when `includeAPI`.
    func refreshAllGitInfo(includeAPI: Bool = false) {
        isRefreshingAllGit = true
        let entries = data.entries
        Task {
            for entry in entries {
                refreshGitInfo(for: entry, includeAPI: includeAPI)
                // Small stagger so we don't spawn hundreds of simultaneous processes.
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
            // Wait roughly for last jobs; UI also updates progressively.
            try? await Task.sleep(nanoseconds: 400_000_000)
            isRefreshingAllGit = false
            if includeAPI {
                showToast(localization.text("git.sync.done"))
            }
        }
    }

    /// Gitea/Forgejo only: fetch remote repo metadata via API.
    func syncRemoteAPIStatus(entryID: UUID) async {
        guard var info = gitInfoCache[entryID] else { return }
        guard let hostID = info.matchedHostID,
              let host = data.settings.gitHosts.first(where: { $0.id == hostID }),
              let owner = info.remoteOwner,
              let repo = info.remoteRepo
        else {
            info.isSyncing = false
            if info.provider == .github {
                info.apiError = nil
            } else if info.remote != nil, info.matchedHostID == nil {
                info.apiError = localization.text("git.api.no.host")
            }
            gitInfoCache[entryID] = info
            return
        }

        guard let token = KeychainStore.loadToken(hostID: hostID), !token.isEmpty else {
            info.isSyncing = false
            info.apiError = localization.text("githost.error.token")
            gitInfoCache[entryID] = info
            return
        }

        info.isSyncing = true
        gitInfoCache[entryID] = info

        do {
            let remote = try await GiteaClient.getRepository(
                host: host,
                token: token,
                owner: owner,
                repo: repo
            )
            info.apiFullName = remote.fullName
            info.apiPrivate = remote.privateRepo
            info.apiEmpty = remote.empty
            info.apiDefaultBranch = remote.defaultBranch
            info.apiHTMLURL = remote.htmlURL
            info.apiError = nil
            info.lastAPISync = Date()
        } catch {
            info.apiError = error.localizedDescription
        }
        info.isSyncing = false
        gitInfoCache[entryID] = info
    }

    func syncRemoteAPIStatus(for entry: PathEntry) {
        Task {
            // Ensure local snapshot first.
            if gitInfoCache[entry.id] == nil {
                refreshGitInfo(for: entry, includeAPI: true)
            } else {
                await syncRemoteAPIStatus(entryID: entry.id)
            }
        }
    }

    func openInLibrary(_ entryID: UUID) {
        mainContentMode = .library
        selectEntry(entryID)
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
