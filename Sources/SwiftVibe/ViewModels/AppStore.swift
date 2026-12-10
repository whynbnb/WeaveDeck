import AppKit
import Foundation
import SwiftUI

/// Multi-criteria library filter (persisted in app settings).
struct EntryFilter: Equatable, Codable {
    enum Remote: String, CaseIterable, Identifiable, Codable {
        case any
        case has
        case none

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .any: return "filter.remote.any"
            case .has: return "filter.remote.has"
            case .none: return "filter.remote.none"
            }
        }
    }

    enum WorkTree: String, CaseIterable, Identifiable, Codable {
        case any
        case dirty
        case clean

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .any: return "filter.worktree.any"
            case .dirty: return "filter.worktree.dirty"
            case .clean: return "filter.worktree.clean"
            }
        }
    }

    enum PathState: String, CaseIterable, Identifiable, Codable {
        case any
        case exists
        case missing

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .any: return "filter.path.any"
            case .exists: return "filter.path.exists"
            case .missing: return "filter.path.missing"
            }
        }
    }

    enum Sort: String, CaseIterable, Identifiable, Codable {
        case name
        case tagDate
        case repoCreated
        case lastCommit

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .name: return "filter.sort.name"
            case .tagDate: return "filter.sort.tagdate"
            case .repoCreated: return "filter.sort.repocreated"
            case .lastCommit: return "filter.sort.lastcommit"
            }
        }

        /// Sorts that need each repo's git metadata.
        var isGitBased: Bool {
            switch self {
            case .name: return false
            case .tagDate, .repoCreated, .lastCommit: return true
            }
        }
    }

    enum GitTagState: String, CaseIterable, Identifiable, Codable {
        case any
        case has
        case none

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .any: return "filter.gittags.any"
            case .has: return "filter.gittags.has"
            case .none: return "filter.gittags.none"
            }
        }
    }

    enum Provider: String, CaseIterable, Identifiable, Codable {
        case any
        case github
        case gitea
        case local
        case other

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .any: return "filter.provider.any"
            case .github: return "filter.provider.github"
            case .gitea: return "filter.provider.gitea"
            case .local: return "filter.provider.local"
            case .other: return "filter.provider.other"
            }
        }
    }

    enum Recent: String, CaseIterable, Identifiable, Codable {
        case any
        case week
        case month
        case never

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .any: return "filter.recent.any"
            case .week: return "filter.recent.week"
            case .month: return "filter.recent.month"
            case .never: return "filter.recent.never"
            }
        }
    }

    var favoriteOnly = false
    /// Match any of these custom tags (case-insensitive).
    var tags: Set<String> = []
    var remote: Remote = .any
    var workTree: WorkTree = .any
    var pathState: PathState = .any
    var gitTagState: GitTagState = .any
    var provider: Provider = .any
    var recent: Recent = .any
    var sort: Sort = .name
    /// Name sorts default A→Z; time sorts default newest-first.
    var sortAscending = true

    /// Picking a sort resets its direction to the natural one.
    mutating func applySort(_ newSort: Sort) {
        sort = newSort
        sortAscending = newSort == .name
    }

    var isActive: Bool {
        favoriteOnly
            || !tags.isEmpty
            || remote != .any
            || workTree != .any
            || pathState != .any
            || gitTagState != .any
            || provider != .any
            || recent != .any
    }

    var activeCount: Int {
        var count = 0
        if favoriteOnly { count += 1 }
        if !tags.isEmpty { count += 1 }
        if remote != .any { count += 1 }
        if workTree != .any { count += 1 }
        if pathState != .any { count += 1 }
        if gitTagState != .any { count += 1 }
        if provider != .any { count += 1 }
        if recent != .any { count += 1 }
        return count
    }

    var needsGitInfo: Bool {
        remote != .any
            || workTree != .any
            || gitTagState != .any
            || provider != .any
            || sort.isGitBased
    }
}

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var data: AppData
    @Published var searchText: String = ""
    /// Filtering + sorting; changes are written back to settings so they
    /// survive relaunches.
    @Published var entryFilter = EntryFilter() {
        didSet {
            guard entryFilter != data.settings.entryFilter else { return }
            mutate { $0.settings.entryFilter = entryFilter }
        }
    }
    @Published var toastMessage: String?
    @Published var gitInfoCache: [UUID: GitInfo] = [:]
    @Published var isScanningTerminals: Bool = false
    @Published var isScanningEditors: Bool = false
    @Published var isRefreshingAllGit = false
    /// Main window: library (filters + list) or flat Git management.
    @Published var mainContentMode: MainContentMode = .library
    /// Library sub-scope: all entries or only favorites.
    @Published var libraryScope: LibraryScope = .all
    /// Cached herdr session status for menu bar (never queried during menu rebuild).
    @Published private(set) var herdrSessionCache = HerdrSessionCache()
    /// When set, UI presents the add-entry sheet with path prefilled.
    @Published var pendingNewEntryDraft: EntryDraft?
    /// When set, UI presents the repository scanner sheet.
    @Published var scanRequest: ScanRequest?
    private var queuedScanPath: String?
    /// Whether the one-time library git warm-up has run this session.
    private var didKickLibraryGitRefresh = false
    /// Debounced writer for the persisted git-info cache.
    private var gitCachePersistTask: Task<Void, Never>?
    /// In-flight silent background refresh (front-of-list first).
    private var backgroundRefreshTask: Task<Void, Never>?
    /// When the last background refresh started, to throttle app-activation runs.
    private var lastBackgroundRefreshAt: Date?
    /// When each entry was last inspected (in-memory, for selection throttling).
    private var gitInfoCheckedAt: [UUID: Date] = [:]
    private var activationObserver: NSObjectProtocol?

    struct ScanRequest: Identifiable, Equatable {
        let id = UUID()
        var path: String
        /// nil = adding a new directory; otherwise rescan/edit this saved folder.
        var folderID: UUID?
    }

    /// Floating push/create console: live progress + git log.
    struct PushConsoleState: Equatable {
        var running: Bool = false
        var title: String = ""
        var lines: [String] = []
        /// nil = still running, true = success, false = failed.
        var ok: Bool? = nil
        var visible: Bool = false
    }
    @Published var pushConsole = PushConsoleState()

    let localization = LocalizationStore()
    private var persistTask: Task<Void, Never>?
    private var herdrRefreshTask: Task<Void, Never>?
    private var herdrPollTask: Task<Void, Never>?
    private var herdrRefreshQueued = false

    enum MainContentMode: String, Equatable {
        case library
        case git
    }

    /// Library sub-scope in the sidebar.
    enum LibraryScope: Equatable {
        case all
        case favorites
        case group(UUID)
        case folder(UUID)
    }

    /// Local git snapshot + optional Gitea/Forgejo API status (in-memory only).
    /// One host-matching remote (e.g. a `gitea` remote pointing at a Gitea host).
    /// A repo can have multiple — each tracks its own API status and push target.
    struct HostLink: Equatable, Identifiable {
        var id: String { "\(hostID.uuidString)-\(remoteName)" }
        var hostID: UUID
        var remoteName: String
        var remoteURL: String
        var owner: String?
        var repo: String?
        var apiFullName: String?
        var apiPrivate: Bool?
        var apiEmpty: Bool?
        var apiDefaultBranch: String?
        var apiHTMLURL: String?
        var apiError: String?
        var lastAPISync: Date?
        var isSyncing: Bool = false
    }

    struct GitInfo: Equatable {
        var isRepository: Bool = false
        var branch: String?
        var status: String?
        var remote: String?
        var lastCommit: String?
        var lastCommitHash: String?
        var lastCommitSubject: String?
        var lastCommitDate: Date?
        var dirtyCount: Int?
        var tags: [String] = []
        /// Newest tag's creation date, used for the tag-time sort.
        var latestTagDate: Date?
        /// Repository birth (root commit date, else folder creation).
        var createdDate: Date?
        /// Nearest reachable tag and commits on HEAD since it.
        var nearestTag: String?
        var commitsSinceTag: Int?
        var provider: GitRemoteProvider = .none
        var hostLinks: [HostLink] = []
        var lastLocalSync: Date?
        var isSyncing: Bool = false
    }

    struct EntryDraft: Equatable, Identifiable {
        let id = UUID()
        var path: String
        var name: String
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
        self.entryFilter = loaded.settings.entryFilter
        // Seed from the on-disk git cache so tags/branches/commit dates appear
        // immediately, before any background refresh runs.
        let cached = GitInfoCacheStore.load()
        if !cached.isEmpty {
            var seeded: [UUID: GitInfo] = [:]
            for entry in loaded.entries {
                if let snapshot = cached[entry.path] {
                    seeded[entry.id] = Self.gitInfo(from: snapshot)
                }
            }
            self.gitInfoCache = seeded
        }
        // Clean up ghosts left by folders the user moved or deleted inside a
        // saved scan directory. Done after seeding so the rewritten cache keeps
        // the info for the entries that remain.
        pruneMissingEntries()
        localization.language = loaded.settings.language
        if loaded.settings.herdrEnabled {
            startHerdrPolling()
            refreshHerdrSessions(force: true)
        }
        // Refresh cached git info when the app comes back to the foreground so
        // dirty/commit state doesn't sit stale after editing or committing in
        // another app.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshOnActivation()
            }
        }
    }

    private func refreshOnActivation() {
        guard !isRefreshingAllGit, backgroundRefreshTask == nil else { return }
        if let last = lastBackgroundRefreshAt,
           Date().timeIntervalSince(last) < 10 {
            return
        }
        // A folder may have been moved in Finder while we were in the
        // background; drop the ghost before refreshing the rest.
        pruneMissingEntries()
        backgroundRefreshGitInfo()
    }

    // MARK: - Git cache conversion

    private static func gitInfo(from cached: CachedGitInfo) -> GitInfo {
        GitInfo(
            isRepository: cached.isRepository,
            branch: cached.branch,
            status: cached.status,
            remote: cached.remote,
            lastCommit: cached.lastCommit,
            lastCommitHash: cached.lastCommitHash,
            lastCommitSubject: cached.lastCommitSubject,
            lastCommitDate: cached.lastCommitDate,
            dirtyCount: cached.dirtyCount,
            tags: cached.tags,
            latestTagDate: cached.latestTagDate,
            createdDate: cached.createdDate,
            nearestTag: cached.nearestTag,
            commitsSinceTag: cached.commitsSinceTag,
            provider: cached.provider,
            lastLocalSync: cached.lastLocalSync
        )
    }

    private static func snapshot(from info: GitInfo) -> CachedGitInfo {
        CachedGitInfo(
            isRepository: info.isRepository,
            branch: info.branch,
            status: info.status,
            remote: info.remote,
            lastCommit: info.lastCommit,
            lastCommitHash: info.lastCommitHash,
            lastCommitSubject: info.lastCommitSubject,
            lastCommitDate: info.lastCommitDate,
            dirtyCount: info.dirtyCount,
            tags: info.tags,
            latestTagDate: info.latestTagDate,
            createdDate: info.createdDate,
            nearestTag: info.nearestTag,
            commitsSinceTag: info.commitsSinceTag,
            provider: info.provider,
            lastLocalSync: info.lastLocalSync
        )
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

    /// Favorited entries, newest-activity first.
    var favoriteEntries: [PathEntry] {
        data.entries
            .filter { $0.isFavorite }
            .sorted {
                ($0.lastOpenedAt ?? $0.createdAt) > ($1.lastOpenedAt ?? $1.createdAt)
            }
    }

    /// The logical workspace currently selected in the sidebar, if any.
    var activeGroup: PathGroup? {
        guard case .group(let id) = libraryScope else { return nil }
        return data.groups.first { $0.id == id }
    }

    /// The saved scan directory currently selected in the sidebar, if any.
    var activeScanFolder: ScanFolder? {
        guard case .folder(let id) = libraryScope else { return nil }
        return data.scanFolders.first { $0.id == id }
    }

    func entryCount(in group: PathGroup) -> Int {
        let ids = Set(group.entryIDs)
        return data.entries.filter { ids.contains($0.id) }.count
    }

    /// Number of library entries living under a saved scan directory.
    func entryCount(inFolder folder: ScanFolder) -> Int {
        let root = (folder.path as NSString).expandingTildeInPath
        guard !root.isEmpty, root != "/" else { return 0 }
        return data.entries.filter { entry in
            let path = (entry.path as NSString).expandingTildeInPath
            return path == root || path.hasPrefix(root + "/")
        }.count
    }

    func isEntry(_ entryID: UUID, inGroup groupID: UUID) -> Bool {
        data.groups.first(where: { $0.id == groupID })?.entryIDs.contains(entryID) ?? false
    }

    func setLibraryScope(_ scope: LibraryScope) {
        if libraryScope != scope { libraryScope = scope }
    }

    /// Pin/unpin an entry to the top of the list and menu bar.
    func toggleFavorite(_ id: UUID) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == id }) else { return }
            data.entries[idx].isFavorite.toggle()
        }
    }

    // MARK: - Logical workspaces

    @discardableResult
    func createGroup(name: String) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let group = PathGroup(name: trimmed)
        mutate { $0.groups.append(group) }
        return group.id
    }

    func renameGroup(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutate { data in
            guard let idx = data.groups.firstIndex(where: { $0.id == id }) else { return }
            data.groups[idx].name = trimmed
        }
    }

    func deleteGroup(_ id: UUID) {
        mutate { data in
            data.groups.removeAll { $0.id == id }
        }
        if case .group(let current) = libraryScope, current == id {
            libraryScope = .all
        }
    }

    func addEntry(_ entryID: UUID, toGroup groupID: UUID) {
        guard !isEntry(entryID, inGroup: groupID) else { return }
        mutate { data in
            guard let idx = data.groups.firstIndex(where: { $0.id == groupID }) else { return }
            data.groups[idx].entryIDs.append(entryID)
        }
    }

    func removeEntry(_ entryID: UUID, fromGroup groupID: UUID) {
        mutate { data in
            guard let idx = data.groups.firstIndex(where: { $0.id == groupID }) else { return }
            data.groups[idx].entryIDs.removeAll { $0 == entryID }
        }
    }

    func toggleGroupMembership(entryID: UUID, groupID: UUID) {
        if isEntry(entryID, inGroup: groupID) {
            removeEntry(entryID, fromGroup: groupID)
        } else {
            addEntry(entryID, toGroup: groupID)
        }
    }

    var filteredEntries: [PathEntry] {
        var list = data.entries

        switch libraryScope {
        case .all:
            break
        case .favorites:
            list = list.filter { $0.isFavorite }
        case .group(let id):
            let ids = Set(data.groups.first(where: { $0.id == id })?.entryIDs ?? [])
            list = list.filter { ids.contains($0.id) }
        case .folder(let id):
            if let folder = data.scanFolders.first(where: { $0.id == id }) {
                let root = (folder.path as NSString).expandingTildeInPath
                if root.isEmpty || root == "/" {
                    list = []
                } else {
                    list = list.filter { entry in
                        let path = (entry.path as NSString).expandingTildeInPath
                        return path == root || path.hasPrefix(root + "/")
                    }
                }
            } else {
                list = []
            }
        }

        // Advanced filters.
        if entryFilter.favoriteOnly {
            list = list.filter { $0.isFavorite }
        }
        if !entryFilter.tags.isEmpty {
            let wanted = Set(entryFilter.tags.map { $0.lowercased() })
            list = list.filter { entry in
                entry.tags.contains { wanted.contains($0.lowercased()) }
            }
        }
        switch entryFilter.remote {
        case .any:
            break
        case .has:
            list = list.filter { gitInfoCache[$0.id]?.remote?.isEmpty == false }
        case .none:
            list = list.filter { entry in
                guard let info = gitInfoCache[entry.id] else { return false }
                return info.remote?.isEmpty != false
            }
        }
        switch entryFilter.workTree {
        case .any:
            break
        case .dirty:
            list = list.filter { (gitInfoCache[$0.id]?.dirtyCount ?? 0) > 0 }
        case .clean:
            list = list.filter { gitInfoCache[$0.id]?.dirtyCount == 0 }
        }
        switch entryFilter.pathState {
        case .any:
            break
        case .exists:
            list = list.filter { $0.exists }
        case .missing:
            list = list.filter { !$0.exists }
        }
        switch entryFilter.gitTagState {
        case .any:
            break
        case .has:
            list = list.filter { !(gitInfoCache[$0.id]?.tags.isEmpty ?? true) }
        case .none:
            list = list.filter { entry in
                guard let info = gitInfoCache[entry.id] else { return false }
                return info.tags.isEmpty
            }
        }
        switch entryFilter.provider {
        case .any:
            break
        case .github:
            list = list.filter { gitInfoCache[$0.id]?.provider == .github }
        case .gitea:
            list = list.filter {
                let provider = gitInfoCache[$0.id]?.provider
                return provider == .gitea || provider == .forgejo
            }
        case .local:
            list = list.filter {
                guard let info = gitInfoCache[$0.id] else { return false }
                return info.isRepository && info.provider == .none
            }
        case .other:
            list = list.filter { gitInfoCache[$0.id]?.provider == .other }
        }
        switch entryFilter.recent {
        case .any:
            break
        case .week:
            let cutoff = Date().addingTimeInterval(-7 * 24 * 60 * 60)
            list = list.filter { ($0.lastOpenedAt ?? .distantPast) >= cutoff }
        case .month:
            let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
            list = list.filter { ($0.lastOpenedAt ?? .distantPast) >= cutoff }
        case .never:
            list = list.filter { $0.lastOpenedAt == nil }
        }

        let ascending = entryFilter.sortAscending
        list.sort { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            switch entryFilter.sort {
            case .name:
                let cmp = a.name.localizedCaseInsensitiveCompare(b.name)
                if cmp != .orderedSame {
                    return ascending ? cmp == .orderedAscending : cmp == .orderedDescending
                }
                let pathCompare = a.path.localizedCaseInsensitiveCompare(b.path)
                return ascending ? pathCompare == .orderedAscending : pathCompare == .orderedDescending
            case .tagDate, .repoCreated, .lastCommit:
                let aDate = sortDate(for: a, sort: entryFilter.sort)
                let bDate = sortDate(for: b, sort: entryFilter.sort)
                switch (aDate, bDate) {
                case let (x?, y?):
                    if x != y { return ascending ? x < y : x > y }
                case (_?, nil):
                    return true   // dated entries before undated
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
                // Tie (or both missing): fall back to name for a stable order.
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        }

        guard !searchText.isEmpty else { return list }
        let q = searchText.lowercased()
        return list.filter {
            $0.name.lowercased().contains(q) ||
            $0.path.lowercased().contains(q) ||
            $0.notes.lowercased().contains(q) ||
            $0.tags.joined(separator: " ").lowercased().contains(q)
        }
    }

    /// Date used for a git-based sort dimension, read from the git cache.
    /// Tag-time falls back to the repository creation date when a repo has
    /// no tags, per the sort's definition.
    private func sortDate(for entry: PathEntry, sort: EntryFilter.Sort) -> Date? {
        let info = gitInfoCache[entry.id]
        switch sort {
        case .tagDate:
            return info?.latestTagDate ?? info?.createdDate
        case .repoCreated:
            return info?.createdDate
        case .lastCommit:
            return info?.lastCommitDate
        case .name:
            return nil
        }
    }

    /// Date used by the currently selected sort (nil for the name sort or when
    /// the repo has no such date). Used to bucket the list into time sections.
    func activeSortDate(for entry: PathEntry) -> Date? {
        sortDate(for: entry, sort: entryFilter.sort)
    }

    /// Fetch local git info when a filter needs remote/working-tree state and
    /// the cache doesn't have it yet.
    func prepareGitInfoForFilter() {
        guard entryFilter.needsGitInfo, !isRefreshingAllGit else { return }
        let missing = data.entries.contains { gitInfoCache[$0.id] == nil }
        guard missing else { return }
        refreshAllGitInfo(includeAPI: false)
    }

    func resetEntryFilter() {
        entryFilter = EntryFilter()
    }

    /// Kick the one-time, silent background git refresh when the library
    /// appears. Cached data is already shown; this only updates it.
    func ensureLibraryGitInfoLoaded() {
        guard !didKickLibraryGitRefresh else { return }
        didKickLibraryGitRefresh = true
        backgroundRefreshGitInfo()
    }

    /// Entries in display order (front of the list first), followed by any
    /// entries hidden by the current filter/scope.
    private func libraryRefreshOrder() -> [PathEntry] {
        let visible = filteredEntries
        let visibleIDs = Set(visible.map(\.id))
        return visible + data.entries.filter { !visibleIDs.contains($0.id) }
    }

    /// Silent refresh: no spinner, no per-row syncing state, front-of-list
    /// first so the projects you are looking at update before the rest.
    func backgroundRefreshGitInfo() {
        guard !isRefreshingAllGit, backgroundRefreshTask == nil else { return }
        lastBackgroundRefreshAt = Date()
        let entries = libraryRefreshOrder()
        backgroundRefreshTask = Task { [weak self] in
            guard let self else { return }
            for entry in entries {
                if Task.isCancelled { break }
                await self.performGitRefresh(for: entry, includeAPI: false, silent: true)
                await Task.yield()
            }
            self.backgroundRefreshTask = nil
        }
    }

    /// User-triggered full refresh of the visible library (front first), with
    /// the progress indicator and a completion toast.
    func forceRefreshLibraryGitInfo() {
        guard !isRefreshingAllGit else { return }
        backgroundRefreshTask?.cancel()
        backgroundRefreshTask = nil
        isRefreshingAllGit = true
        let pruned = pruneMissingEntries()
        let entries = libraryRefreshOrder()
        Task {
            for entry in entries {
                await performGitRefresh(for: entry, includeAPI: false, silent: false)
                await Task.yield()
            }
            isRefreshingAllGit = false
            if pruned > 0 {
                let removed = localization.text("scan.pruned.count")
                    .replacingOccurrences(of: "{n}", with: "\(pruned)")
                showToast(removed + " · " + localization.text("filter.refresh.done"))
            } else {
                showToast(localization.text("filter.refresh.done"))
            }
        }
    }

    /// Persist the git cache (debounced) so tags keep showing next launch.
    private func scheduleGitCachePersist() {
        gitCachePersistTask?.cancel()
        var map: [String: CachedGitInfo] = [:]
        for entry in data.entries {
            guard let info = gitInfoCache[entry.id] else { continue }
            map[entry.path] = Self.snapshot(from: info)
        }
        let snapshot = map
        gitCachePersistTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await Task.detached(priority: .utility) {
                GitInfoCacheStore.save(snapshot)
            }.value
        }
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

    /// Whether an entry already exists at this exact path.
    func isEntry(at path: String) -> Bool {
        let expanded = (path as NSString).expandingTildeInPath
        return data.entries.contains { $0.path == expanded }
    }

    /// Open add sheet with a dropped (or otherwise provided) directory path.
    func beginAddEntry(path: String) {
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

        guard PathEntry.isGitRepository(at: expanded) else {
            showToast(localization.text("drop.not.git"))
            return
        }

        let draftTags = Array(entryFilter.tags).sorted()

        pendingNewEntryDraft = EntryDraft(
            path: expanded,
            name: URL(fileURLWithPath: expanded).lastPathComponent,
            tags: draftTags
        )
    }

    func clearPendingDraft() {
        pendingNewEntryDraft = nil
    }

    /// Add a directory as an entry immediately with sensible defaults (no form).
    /// Used by drag-and-drop and the directory browser's one-click add.
    /// - Parameter autoJoinActiveGroup: join the currently selected logical
    ///   workspace (default). Pass false when the drop target names its own group.
    @discardableResult
    func addEntryDirectly(path: String, autoJoinActiveGroup: Bool = true) -> Bool {
        let expanded = (path as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue else {
            return false
        }
        guard !data.entries.contains(where: { $0.path == expanded }) else { return false }
        guard PathEntry.isGitRepository(at: expanded) else { return false }

        let tags = Array(entryFilter.tags).sorted()

        return addEntry(
            PathEntry(
                name: URL(fileURLWithPath: expanded).lastPathComponent,
                path: expanded,
                tags: tags
            ),
            joiningActiveGroup: autoJoinActiveGroup
        )
    }

    func handleDroppedURLs(_ urls: [URL]) {
        let directories = urls.filter { url in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        }
        guard !directories.isEmpty else {
            showToast(localization.text("drop.invalid"))
            return
        }

        var added = 0
        var scanRoot: String?
        for url in directories {
            let expanded = (url.path as NSString).expandingTildeInPath
            if data.entries.contains(where: { $0.path == expanded }) { continue }
            if PathEntry.isGitRepository(at: expanded) {
                if addEntryDirectly(path: expanded) { added += 1 }
            } else {
                // Not a repo itself: offer to scan inside it for repositories.
                scanRoot = expanded
            }
        }

        if let scanRoot {
            requestScan(path: scanRoot)
            if added > 0 {
                let template = localization.text("drop.added")
                showToast(template.replacingOccurrences(of: "{n}", with: "\(added)"))
            }
            return
        }

        if added > 0 {
            let template = localization.text("drop.added")
            showToast(template.replacingOccurrences(of: "{n}", with: "\(added)"))
        } else {
            showToast(localization.text("drop.duplicate"))
        }
    }

    // MARK: - Repository scanning

    /// Present the add-directory sheet. An empty path lets the user choose a
    /// folder; on save it becomes a persistent scan directory.
    func requestScan(path: String = "") {
        scanRequest = ScanRequest(
            path: (path as NSString).expandingTildeInPath,
            folderID: nil
        )
    }

    /// Open a saved directory to rescan / adjust depth and exclusions.
    func rescan(folderID: UUID) {
        guard let folder = data.scanFolders.first(where: { $0.id == folderID }) else { return }
        scanRequest = ScanRequest(path: folder.path, folderID: folder.id)
    }

    /// Queue a scan to open after the currently presented sheet dismisses.
    func queueScan(path: String) {
        queuedScanPath = (path as NSString).expandingTildeInPath
    }

    func openQueuedScanIfNeeded() {
        guard let path = queuedScanPath else { return }
        queuedScanPath = nil
        requestScan(path: path)
    }

    /// Create or update a saved scan directory. If a folder with the same path
    /// already exists, that one is updated instead of duplicated.
    @discardableResult
    func saveScanFolder(
        id: UUID?,
        name: String,
        path: String,
        depth: Int,
        excludes: [String],
        excludedPaths: [String]? = nil
    ) -> UUID? {
        let expanded = (path as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        guard !expanded.isEmpty,
              FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir),
              isDir.boolValue else {
            showToast(localization.text("scan.invalid.folder"))
            return nil
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmedName.isEmpty
            ? URL(fileURLWithPath: expanded).lastPathComponent
            : trimmedName
        var seen = Set<String>()
        let cleanedExcludes = excludes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0.lowercased()).inserted }
        let newExcludedPaths = excludedPaths.map { paths in
            var seenPaths = Set<String>()
            return paths
                .map { ($0 as NSString).expandingTildeInPath }
                .filter { !$0.isEmpty && seenPaths.insert($0).inserted }
        }

        var resultID = id
        mutate { data in
            let index = id.flatMap { target in
                data.scanFolders.firstIndex(where: { $0.id == target })
            } ?? data.scanFolders.firstIndex(where: { $0.path == expanded })

            if let index {
                data.scanFolders[index].name = resolvedName
                data.scanFolders[index].path = expanded
                data.scanFolders[index].depth = AppSettings.clampScanDepth(depth)
                data.scanFolders[index].excludeNames = cleanedExcludes
                if let newExcludedPaths {
                    data.scanFolders[index].excludedPaths = newExcludedPaths
                }
                data.scanFolders[index].lastScannedAt = Date()
                resultID = data.scanFolders[index].id
            } else {
                let folder = ScanFolder(
                    name: resolvedName,
                    path: expanded,
                    depth: depth,
                    excludeNames: cleanedExcludes,
                    excludedPaths: newExcludedPaths ?? [],
                    lastScannedAt: Date()
                )
                data.scanFolders.append(folder)
                resultID = folder.id
            }
        }
        return resultID
    }

    /// Remove a saved directory (library entries are kept).
    func removeScanFolder(_ id: UUID) {
        mutate { data in
            data.scanFolders.removeAll { $0.id == id }
        }
        if case .folder(let current) = libraryScope, current == id {
            libraryScope = .all
        }
    }

    /// Deepest saved scan directory containing `path`, if any.
    func scanFolder(containingPath path: String) -> ScanFolder? {
        let target = (path as NSString).expandingTildeInPath
        return data.scanFolders
            .filter { folder in
                let root = (folder.path as NSString).expandingTildeInPath
                guard !root.isEmpty, root != "/" else { return false }
                return target == root || target.hasPrefix(root + "/")
            }
            .max { ($0.path as NSString).length < ($1.path as NSString).length }
    }

    /// Drop library entries that live inside a saved scan directory but whose
    /// folder was moved, renamed or deleted. A scan root that is itself
    /// unavailable (e.g. an unmounted volume) is skipped so a missing mount
    /// never wipes the library. Returns how many entries were removed.
    @discardableResult
    func pruneMissingEntries() -> Int {
        let roots = data.scanFolders.compactMap { folder -> String? in
            let root = (folder.path as NSString).expandingTildeInPath
            guard !root.isEmpty, root != "/",
                  FileManager.default.fileExists(atPath: root) else { return nil }
            return root
        }
        guard !roots.isEmpty else { return 0 }

        let stale = data.entries.filter { entry in
            let path = (entry.path as NSString).expandingTildeInPath
            guard !path.isEmpty else { return false }
            guard roots.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) else {
                return false
            }
            return !FileManager.default.fileExists(atPath: path)
        }
        guard !stale.isEmpty else { return 0 }

        let ids = Set(stale.map(\.id))
        mutate { data in
            data.entries.removeAll { ids.contains($0.id) }
            for idx in data.groups.indices {
                data.groups[idx].entryIDs.removeAll { ids.contains($0) }
            }
            if let selected = data.selectedEntryID, ids.contains(selected) {
                data.selectedEntryID = data.entries.first?.id
            }
        }
        for id in ids {
            gitInfoCache[id] = nil
            gitInfoCheckedAt[id] = nil
        }
        scheduleGitCachePersist()
        return stale.count
    }

    /// Remove a project from the library and remember it as excluded for its
    /// scan directory, so a rescan won't bring it back.
    func excludeEntryFromScanFolder(_ entry: PathEntry) {
        guard let folder = scanFolder(containingPath: entry.path) else { return }
        let path = (entry.path as NSString).expandingTildeInPath
        mutate { data in
            if let idx = data.scanFolders.firstIndex(where: { $0.id == folder.id }),
               !data.scanFolders[idx].excludedPaths.contains(path) {
                data.scanFolders[idx].excludedPaths.append(path)
            }
            data.entries.removeAll { $0.id == entry.id }
            for idx in data.groups.indices {
                data.groups[idx].entryIDs.removeAll { $0 == entry.id }
            }
            if data.selectedEntryID == entry.id {
                data.selectedEntryID = data.entries.first?.id
            }
        }
        gitInfoCache[entry.id] = nil
        showToast(localization.text("scan.excluded.one"))
    }

    /// Add scanned repositories, joining the active workspace if any.
    /// Returns how many new entries were added.
    @discardableResult
    func addDiscoveredRepos(_ paths: [String]) -> Int {
        var added = 0
        for path in paths where addEntryDirectly(path: path) {
            added += 1
        }
        return added
    }

    func saveScanSettings(depth: Int, excludes: [String]) {
        var seen = Set<String>()
        let cleaned = excludes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0.lowercased()).inserted }
        mutate { data in
            data.settings.scanDepth = AppSettings.clampScanDepth(depth)
            data.settings.scanExcludeNames = cleaned
        }
    }

    func selectEntry(_ id: UUID?) {
        guard data.selectedEntryID != id else { return }
        // List's selection binding can be written back by SwiftUI while the
        // view hierarchy is updating. Defer the published mutation to the next
        // main-actor turn so it doesn't trigger "Publishing changes from
        // within view updates is not allowed".
        Task { @MainActor [weak self] in
            guard let self, self.data.selectedEntryID != id else { return }
            var copy = self.data
            copy.selectedEntryID = id
            self.data = copy
            self.schedulePersist()
            if let id, let entry = self.data.entries.first(where: { $0.id == id }),
               self.shouldRefreshSelection(id) {
                // Refresh the focused project if its info is missing or stale.
                self.refreshGitInfo(for: entry, silent: true)
            }
        }
    }

    /// Selection refresh is throttled so rapid clicks don't spawn a git process
    /// per click.
    private func shouldRefreshSelection(_ id: UUID) -> Bool {
        guard gitInfoCache[id] != nil else { return true }
        guard let checked = gitInfoCheckedAt[id] else { return true }
        return Date().timeIntervalSince(checked) > 20
    }

    /// Add a library entry. Only git working trees are accepted.
    @discardableResult
    func addEntry(_ entry: PathEntry, joiningActiveGroup: Bool = true) -> Bool {
        guard entry.isGitRepository else {
            showToast(localization.text("drop.not.git"))
            return false
        }
        let activeGroupID: UUID? = {
            guard joiningActiveGroup else { return nil }
            if case .group(let id) = libraryScope { return id }
            return nil
        }()
        // If a directory scope is active and the new entry lives outside it,
        // switch back to the full library so the addition is visible.
        var leaveFolderScope = false
        if case .folder(let id) = libraryScope,
           let folder = data.scanFolders.first(where: { $0.id == id }) {
            let root = (folder.path as NSString).expandingTildeInPath
            let path = (entry.path as NSString).expandingTildeInPath
            if root.isEmpty || root == "/" {
                leaveFolderScope = true
            } else if !(path == root || path.hasPrefix(root + "/")) {
                leaveFolderScope = true
            }
        }

        mutate { data in
            data.entries.append(entry)
            data.selectedEntryID = entry.id
            // Adding while a logical workspace is selected joins it directly.
            if let activeGroupID,
               let idx = data.groups.firstIndex(where: { $0.id == activeGroupID }) {
                data.groups[idx].entryIDs.append(entry.id)
            }
        }
        if leaveFolderScope {
            libraryScope = .all
        }
        return true
    }

    /// Update an entry. Only git working trees are accepted.
    @discardableResult
    func updateEntry(_ entry: PathEntry) -> Bool {
        guard entry.isGitRepository else {
            showToast(localization.text("drop.not.git"))
            return false
        }
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == entry.id }) else { return }
            data.entries[idx] = entry
        }
        return true
    }

    func deleteEntry(_ id: UUID) {
        mutate { data in
            data.entries.removeAll { $0.id == id }
            for idx in data.groups.indices {
                data.groups[idx].entryIDs.removeAll { $0 == id }
            }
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
        // Finding counts as recent access, but not as a terminal/herdr launch.
        recordAccess(entryID: entry.id)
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

    /// Create remote repo on host, wire local remote, optionally push code.
    /// Idempotent: if the repo already exists on the host, fetch it and proceed
    /// to set the remote + push instead of erroring out.
    func createRemoteRepository(
        for entry: PathEntry,
        host: GitHost,
        repoName: String,
        owner: String?,
        isPrivate: Bool,
        setRemote: Bool,
        remoteName: String,
        pushAfterCreate: Bool = true
    ) {
        guard let token = KeychainStore.loadToken(hostID: host.id), !token.isEmpty else {
            showToast(localization.text("githost.error.token"))
            return
        }
        let path = entry.path
        let L = localization
        let remoteLabel = GitService.sanitizeRemoteName(remoteName)
        let cleanName = GiteaClient.sanitizeRepoName(repoName)
        let ownerLabel = owner?.trimmingCharacters(in: .whitespacesAndNewlines) ?? L.text("githost.owner.self")

        beginPushConsole(
            title: "\(L.text("dialog.create.remote")): \(entry.name)",
            firstLine: "host: \(host.name) (\(host.baseURL))"
        )
        appendPushLog("owner: \(ownerLabel)")
        appendPushLog("repo: \(cleanName) (\(isPrivate ? "private" : "public"))")
        appendPushLog("create: POST /api/v1/.../repos")
        Task {
            // 1) Create (or reuse) the remote repository.
            let created: GiteaClient.CreatedRepo
            var existed = false
            do {
                created = try await GiteaClient.createRepository(
                    host: host,
                    token: token,
                    name: repoName,
                    owner: owner,
                    isPrivate: isPrivate,
                    description: entry.notes,
                    autoInit: false
                )
                appendPushLog("created: \(created.fullName)")
            } catch let GiteaClient.APIError.httpStatus(code, body) where code == 409
                || code == 400
                || (body.lowercased().contains("already exist")) {
                appendPushLog("exists (\(code)) — fetching existing repo")
                let resolvedOwner: String
                if let o = owner?.trimmingCharacters(in: .whitespacesAndNewlines), !o.isEmpty {
                    resolvedOwner = o
                } else {
                    let user = try? await GiteaClient.testConnection(host: host, token: token)
                    resolvedOwner = user?.login ?? ""
                }
                guard !resolvedOwner.isEmpty,
                      let existing = try? await GiteaClient.getRepository(
                        host: host,
                        token: token,
                        owner: resolvedOwner,
                        repo: cleanName
                      ),
                      let clone = existing.cloneURL, !clone.isEmpty
                else {
                    appendPushLog(L.text("githost.exists.reuse.failed"))
                    endPushConsole(ok: false, summary: "✗ \(L.text("githost.create.failed"))")
                    return
                }
                existed = true
                created = GiteaClient.CreatedRepo(
                    name: cleanName,
                    fullName: existing.fullName,
                    htmlURL: existing.htmlURL ?? "",
                    cloneURL: clone,
                    sshURL: "",
                    privateRepo: existing.privateRepo
                )
                appendPushLog("reusing: \(created.fullName)")
            } catch {
                appendPushLog("\(L.text("githost.create.failed")): \(error.localizedDescription)")
                endPushConsole(ok: false, summary: "✗ \(L.text("githost.create.failed"))")
                return
            }

            // 2) Wire local remote + push.
            if setRemote, !path.isEmpty, !created.cloneURL.isEmpty, !remoteLabel.isEmpty {
                let authHeader = "Authorization: token \(token)"
                if GitService.isPrivateOrLANHost(created.cloneURL) {
                    appendPushLog("proxy: bypassed (LAN/private host)")
                }
                appendPushLog("ensure repo + set remote \(remoteLabel)")
                let setOK = await Task.detached(priority: .utility) {
                    _ = GitService.ensureRepository(at: path)
                    return GitService.setRemote(at: path, name: remoteLabel, url: created.cloneURL)
                }.value
                appendPushLog(setOK ? "remote set: \(remoteLabel)" : "✗ set remote failed")

                if setOK, pushAfterCreate {
                    let noCommitsMsg = L.text("githost.no.commits")
                    let notRepoMsg = L.text("git.card.not.repo")
                    let precheck = await Task.detached(priority: .utility) { () -> (Bool, String) in
                        guard GitService.isRepository(at: path) else { return (false, notRepoMsg) }
                        guard GitService.hasCommits(at: path) else { return (false, noCommitsMsg) }
                        return (true, GitService.currentBranch(at: path) ?? "HEAD")
                    }.value
                    if !precheck.0 {
                        appendPushLog(precheck.1)
                        endPushConsole(ok: false, summary: "✗ \(L.text("githost.push.failed"))")
                        return
                    }
                    let branch = precheck.1
                    appendPushLog("branch: \(branch)")
                    appendPushLog("run: git -c credential.helper= -c http.extraHeader=\"Authorization: token ***\" push -u \(remoteLabel) \(branch)")
                    let pushResult = await Task.detached(priority: .utility) {
                        GitService.push(
                            at: path,
                            remote: remoteLabel,
                            setUpstream: true,
                            authHeader: authHeader
                        )
                    }.value
                    if !pushResult.message.isEmpty {
                        for line in pushResult.message.split(separator: "\n", omittingEmptySubsequences: true) {
                            appendPushLog(String(line))
                        }
                    }
                    refreshGitInfo(for: entry, includeAPI: true)
                    if pushResult.ok {
                        endPushConsole(ok: true, summary: "✓ \(created.fullName) · \(L.text("githost.pushed"))")
                    } else {
                        endPushConsole(ok: false, summary: "✗ \(L.text("githost.push.failed"))")
                    }
                    return
                }
                refreshGitInfo(for: entry, includeAPI: true)
            }

            // No push requested, or remote not set.
            endPushConsole(
                ok: true,
                summary: existed
                    ? "✓ \(L.text("githost.reused"))"
                    : "✓ \(L.text("githost.created"))"
            )
        }
    }

    /// Push an already-linked entry to a specific Gitea/Forgejo remote.
    /// Uses the existing host-matching remote name + URL; auth via
    /// `http.extraHeader` (same `Authorization: token` scheme as the API),
    /// leaving the configured remote URL clean.
    func pushToRemote(for entry: PathEntry, hostID: UUID) {
        guard let info = gitInfoCache[entry.id],
              let link = info.hostLinks.first(where: { $0.hostID == hostID }),
              let host = data.settings.gitHosts.first(where: { $0.id == hostID })
        else {
            showToast(localization.text("githost.push.no.link"))
            return
        }
        guard let token = KeychainStore.loadToken(hostID: host.id), !token.isEmpty else {
            showToast(localization.text("githost.error.token"))
            return
        }
        let path = entry.path
        let L = localization
        let remoteName = link.remoteName
        let remoteURL = link.remoteURL
        guard !path.isEmpty, !remoteURL.isEmpty else {
            showToast(localization.text("githost.push.no.remote"))
            return
        }
        // Redact token in logs.
        let displayURL = remoteURL.replacingOccurrences(
            of: "://[^@]+@",
            with: "://***@",
            options: .regularExpression
        )
        beginPushConsole(
            title: "\(entry.name) → \(remoteName)",
            firstLine: "host: \(host.name) (\(host.baseURL))"
        )
        appendPushLog("remote: \(remoteName) = \(displayURL)")
        appendPushLog("path: \(path)")
        if GitService.isPrivateOrLANHost(remoteURL) {
            appendPushLog("proxy: bypassed (LAN/private host)")
        }
        let noCommitsMsg = L.text("githost.no.commits")
        let notRepoMsg = L.text("git.card.not.repo")
        let pushedMsg = L.text("githost.pushed")
        let failedMsg = L.text("githost.push.failed")
        let authHeader = "Authorization: token \(token)"
        Task {
            let precheck = await Task.detached(priority: .utility) { () -> (Bool, String) in
                guard GitService.isRepository(at: path) else {
                    return (false, notRepoMsg)
                }
                guard GitService.hasCommits(at: path) else {
                    return (false, noCommitsMsg)
                }
                let branch = GitService.currentBranch(at: path) ?? "HEAD"
                return (true, branch)
            }.value
            if !precheck.0 {
                appendPushLog(precheck.1)
                endPushConsole(ok: false, summary: "✗ \(failedMsg)")
                return
            }
            let branch = precheck.1
            appendPushLog("branch: \(branch)")
            appendPushLog("run: git -c credential.helper= -c http.extraHeader=\"Authorization: token ***\" push -u \(remoteName) \(branch)")
            let pushResult = await Task.detached(priority: .utility) {
                GitService.push(
                    at: path,
                    remote: remoteName,
                    setUpstream: true,
                    authHeader: authHeader
                )
            }.value
            if !pushResult.message.isEmpty {
                // Split multi-line git output into separate log lines.
                for line in pushResult.message.split(separator: "\n", omittingEmptySubsequences: true) {
                    appendPushLog(String(line))
                }
            }
            refreshGitInfo(for: entry, includeAPI: true)
            if pushResult.ok {
                endPushConsole(ok: true, summary: "✓ \(pushedMsg)")
            } else {
                endPushConsole(ok: false, summary: "✗ \(failedMsg)")
            }
        }
    }

    func setIncludeInGitPage(entryID: UUID, _ value: Bool) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == entryID }) else { return }
            data.entries[idx].includeInGitPage = value
        }
    }

    /// Entries shown on the Git board: real repos and opted-in.
    var gitPageEntries: [PathEntry] {
        data.entries
            .filter(\.appearsOnGitPage)
            .sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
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
            refreshAllGitInfo(includeAPI: hasGitHosts)
        }
    }

    /// Local git inspect for one entry; optionally also hit Gitea/Forgejo API.
    /// `silent` skips the per-row syncing state so background refreshes stay
    /// invisible.
    func refreshGitInfo(for entry: PathEntry, includeAPI: Bool = false, silent: Bool = false) {
        Task { await performGitRefresh(for: entry, includeAPI: includeAPI, silent: silent) }
    }

    /// Core refresh. Kept as an `async` method so background callers can run it
    /// one repository at a time instead of spawning a subprocess storm.
    private func performGitRefresh(
        for entry: PathEntry,
        includeAPI: Bool,
        silent: Bool
    ) async {
        guard !entry.path.isEmpty, entry.exists else {
            gitInfoCache[entry.id] = nil
            return
        }
        guard entry.isGitRepository else {
            gitInfoCache[entry.id] = GitInfo(isRepository: false, lastLocalSync: Date())
            scheduleGitCachePersist()
            return
        }

        let path = entry.path
        let id = entry.id
        let hosts = data.settings.gitHosts
        // Capture cached host links so a local-only refresh preserves API status.
        let cachedLinks = gitInfoCache[id]?.hostLinks ?? []
        let previous = gitInfoCache[id]
        defer { gitInfoCheckedAt[id] = Date() }
        if !silent {
            var pending = previous ?? GitInfo()
            pending.isSyncing = true
            gitInfoCache[id] = pending
        }

        let local = await Task.detached(priority: .utility) {
            GitService.inspect(at: path)
        }.value

        var info = GitInfo(
            isRepository: local.isRepository,
            branch: local.branch,
            status: local.status,
            remote: local.remote,
            lastCommit: local.lastCommit,
            lastCommitHash: local.lastCommitHash,
            lastCommitSubject: local.lastCommitSubject,
            lastCommitDate: local.lastCommitDate,
            dirtyCount: local.dirtyCount,
            lastLocalSync: Date(),
            isSyncing: includeAPI
        )
        info.tags = local.tags.map(\.name)
        info.latestTagDate = local.tags.first?.date
        info.createdDate = local.createdDate
        info.nearestTag = local.nearestTag
        info.commitsSinceTag = local.commitsSinceTag

        // Provider badge from origin (GitHub vs Gitea/Forgejo vs other).
        if let parsed = GitService.parseRemoteURL(local.remote) {
            if let matched = GitService.matchGitHost(remoteURL: local.remote, hosts: hosts) {
                info.provider = matched.kind == .forgejo ? .forgejo : .gitea
            } else {
                info.provider = parsed.provider
            }
        } else {
            info.provider = .none
        }

        if local.isRepository {
            if silent {
                // Background refreshes reuse cached remotes instead of spawning
                // another git process per repo.
                info.hostLinks = cachedLinks
            } else {
                // Scan ALL remotes — each host-matching one becomes a HostLink so
                // the card shows per-remote status and push targets them independently.
                var links: [HostLink] = []
                for remote in GitService.allRemotes(at: path) {
                    guard let matched = GitService.matchGitHost(remoteURL: remote.url, hosts: hosts)
                    else { continue }
                    let parsed = GitService.parseRemoteURL(remote.url)
                    var link = HostLink(
                        hostID: matched.id,
                        remoteName: remote.name,
                        remoteURL: remote.url,
                        owner: parsed?.owner,
                        repo: parsed?.repo
                    )
                    // Preserve cached API status for this host across local refreshes.
                    if let cached = cachedLinks.first(where: { $0.hostID == matched.id }) {
                        link.apiFullName = cached.apiFullName
                        link.apiPrivate = cached.apiPrivate
                        link.apiEmpty = cached.apiEmpty
                        link.apiDefaultBranch = cached.apiDefaultBranch
                        link.apiHTMLURL = cached.apiHTMLURL
                        link.apiError = cached.apiError
                        link.lastAPISync = cached.lastAPISync
                    }
                    links.append(link)
                }
                info.hostLinks = links
            }
            // Surface the first host remote URL when origin is absent.
            if (info.remote == nil || info.remote?.isEmpty == true),
               let firstLink = info.hostLinks.first
            {
                info.remote = firstLink.remoteURL
            }
        }

        // During a silent background refresh, skip the @Published write when
        // nothing display-relevant changed. This avoids re-diffing the whole
        // list (and stuttering drags) for repos that didn't change.
        if silent, let previous, Self.displayEqual(previous, info) {
            return
        }

        gitInfoCache[id] = info

        if includeAPI {
            await syncRemoteAPIStatus(entryID: id)
        } else {
            var done = gitInfoCache[id] ?? info
            done.isSyncing = false
            gitInfoCache[id] = done
        }

        scheduleGitCachePersist()
    }

    /// Whether two snapshots look identical in the list/detail UI, ignoring
    /// timestamps and transient flags.
    private static func displayEqual(_ a: GitInfo, _ b: GitInfo) -> Bool {
        a.isRepository == b.isRepository
            && a.branch == b.branch
            && a.status == b.status
            && a.remote == b.remote
            && a.lastCommit == b.lastCommit
            && a.lastCommitHash == b.lastCommitHash
            && a.lastCommitSubject == b.lastCommitSubject
            && a.lastCommitDate == b.lastCommitDate
            && a.dirtyCount == b.dirtyCount
            && a.tags == b.tags
            && a.latestTagDate == b.latestTagDate
            && a.createdDate == b.createdDate
            && a.nearestTag == b.nearestTag
            && a.commitsSinceTag == b.commitsSinceTag
            && a.provider == b.provider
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

    /// Gitea/Forgejo: fetch remote repo metadata via API for every host link.
    func syncRemoteAPIStatus(entryID: UUID) async {
        guard let info = gitInfoCache[entryID] else { return }
        let links = info.hostLinks
        guard !links.isEmpty else {
            if var info = gitInfoCache[entryID] { info.isSyncing = false; gitInfoCache[entryID] = info }
            return
        }

        for link in links {
            guard let host = data.settings.gitHosts.first(where: { $0.id == link.hostID })
            else { continue }

            // Mark this link as syncing.
            if var cur = gitInfoCache[entryID],
               let idx = cur.hostLinks.firstIndex(where: { $0.id == link.id })
            {
                cur.hostLinks[idx].isSyncing = true
                gitInfoCache[entryID] = cur
            }

            var fullName: String?
            var privateRepo: Bool?
            var empty: Bool?
            var defaultBranch: String?
            var htmlURL: String?
            var apiError: String?

            if let owner = link.owner, !owner.isEmpty,
               let repo = link.repo, !repo.isEmpty,
               let token = KeychainStore.loadToken(hostID: host.id), !token.isEmpty
            {
                do {
                    let remote = try await GiteaClient.getRepository(
                        host: host, token: token, owner: owner, repo: repo
                    )
                    fullName = remote.fullName
                    privateRepo = remote.privateRepo
                    empty = remote.empty
                    defaultBranch = remote.defaultBranch
                    htmlURL = remote.htmlURL
                } catch {
                    apiError = error.localizedDescription
                }
            } else if link.owner == nil || link.repo == nil {
                apiError = localization.text("git.api.no.host")
            } else {
                apiError = localization.text("githost.error.token")
            }

            // Write back this link's result.
            if var cur = gitInfoCache[entryID],
               let idx = cur.hostLinks.firstIndex(where: { $0.id == link.id })
            {
                cur.hostLinks[idx].apiFullName = fullName
                cur.hostLinks[idx].apiPrivate = privateRepo
                cur.hostLinks[idx].apiEmpty = empty
                cur.hostLinks[idx].apiDefaultBranch = defaultBranch
                cur.hostLinks[idx].apiHTMLURL = htmlURL
                cur.hostLinks[idx].apiError = apiError
                cur.hostLinks[idx].lastAPISync = Date()
                cur.hostLinks[idx].isSyncing = false
                gitInfoCache[entryID] = cur
            }
        }

        if var cur = gitInfoCache[entryID] { cur.isSyncing = false; gitInfoCache[entryID] = cur }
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
        libraryScope = .all
        selectEntry(entryID)
    }

    func showToast(_ message: String) {
        showToast(message, duration: 2.0)
    }

    func showToast(_ message: String, duration: TimeInterval) {
        toastMessage = message
        let token = message
        Task {
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            if toastMessage == token {
                toastMessage = nil
            }
        }
    }

    // MARK: - Push console

    func beginPushConsole(title: String, firstLine: String? = nil) {
        var state = PushConsoleState()
        state.running = true
        state.title = title
        state.visible = true
        if let firstLine { state.lines = [firstLine] }
        pushConsole = state
    }

    func appendPushLog(_ line: String) {
        var state = pushConsole
        let stamp = Self.logTimestamp.string(from: Date())
        state.lines.append("[\(stamp)] \(line)")
        pushConsole = state
    }

    func endPushConsole(ok: Bool, summary: String? = nil) {
        var state = pushConsole
        state.running = false
        state.ok = ok
        if let summary { state.lines.append(summary) }
        pushConsole = state
    }

    func dismissPushConsole() {
        guard !pushConsole.running else { return }
        pushConsole.visible = false
    }

    func clearPushConsole() {
        pushConsole = PushConsoleState()
    }

    private static let logTimestamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    /// Terminal / herdr launch: bump shared counter + last opened.
    private func recordLaunch(entryID: UUID) {
        mutate { data in
            guard let idx = data.entries.firstIndex(where: { $0.id == entryID }) else { return }
            data.entries[idx].launchCount += 1
            data.entries[idx].lastOpenedAt = Date()
            data.selectedEntryID = entryID
        }
    }

    private func recordAccess(entryID: UUID) {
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
