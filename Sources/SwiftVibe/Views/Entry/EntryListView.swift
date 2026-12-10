import SwiftUI

struct EntryListView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var editor: EntryEditorPresentation?
    @State private var createRemoteFor: PathEntry?
    @State private var showFilter = false
    @State private var showSort = false

    @ViewBuilder
    private func editorMenuButtons(for entry: PathEntry) -> some View {
        let editors = store.availableEditors
        if editors.count == 1, let only = editors.first {
            Button("\(store.localization.text("action.open.editor.named")) \(only.name)") {
                store.openInEditor(entry, editor: only)
            }
        } else if editors.count > 1 {
            Menu(store.localization.text("action.open.editor")) {
                ForEach(editors) { app in
                    Button(app.name) {
                        store.openInEditor(entry, editor: app)
                    }
                }
            }
        }
    }

    var body: some View {
        // Compute the filtered/sorted list once per render instead of several
        // times (body + filter bar + list), which keeps dragging smooth.
        let entries = store.filteredEntries
        VStack(spacing: 0) {
            filterBar(count: entries.count)
            if entries.isEmpty {
                EmptyStateView(
                    systemImage: hasActiveQuery
                        ? "line.3.horizontal.decrease.circle"
                        : emptyState.icon,
                    message: store.localization.text(
                        hasActiveQuery ? "empty.filtered" : emptyState.messageKey
                    ),
                    actionTitle: hasActiveQuery
                        ? store.localization.text("filter.clear")
                        : nil,
                    action: hasActiveQuery
                        ? { clearFilters() }
                        : nil
                )
            } else {
                entryList(entries)
            }
        }
        .onChange(of: store.entryFilter) {
            store.prepareGitInfoForFilter()
        }
        .onAppear {
            store.ensureLibraryGitInfoLoaded()
        }
        .sheet(item: $createRemoteFor) { entry in
            CreateRemoteRepoView(entry: entry)
                .environmentObject(store)
        }
    }

    private var hasActiveQuery: Bool {
        store.entryFilter.isActive || !store.searchText.isEmpty
    }

    private func clearFilters() {
        store.resetEntryFilter()
        store.setSearchText("")
    }

    private var emptyState: (icon: String, messageKey: String) {
        switch store.libraryScope {
        case .favorites:
            return ("star", "empty.favorites")
        case .group:
            return ("square.stack.3d.up", "empty.group")
        case .folder:
            return ("folder.badge.gearshape", "empty.folder")
        case .all:
            return ("folder.badge.plus", "empty.entries")
        }
    }

    private func entryList(_ entries: [PathEntry]) -> some View {
        List(selection: Binding<UUID?>(
            get: { store.data.selectedEntryID },
            set: { store.selectEntry($0) }
        )) {
            if store.entryFilter.sort.isGitBased {
                // Time sorts get grouped into "1d / 7d / 30d / older" buckets.
                ForEach(timeSections(entries)) { section in
                    Section {
                        ForEach(section.entries) { entry in
                            rowView(entry)
                        }
                    } header: {
                        sectionHeader(section.title)
                    }
                }
            } else {
                ForEach(entries) { entry in
                    rowView(entry)
                }
            }
        }
        .listStyle(.inset)
        // Skip the implicit insert/delete animation for entry changes so rows
        // appear immediately at full height (avoids transient insert-time
        // clipping).
        .animation(nil, value: store.data.entries.count)
    }

    private struct TimeSection: Identifiable {
        let id: String
        let title: String
        let entries: [PathEntry]
    }

    /// Bucket already-sorted entries into 1-day / 7-day / 30-day / older groups
    /// using the active time sort's date.
    private func timeSections(_ entries: [PathEntry]) -> [TimeSection] {
        let now = Date()
        let day: TimeInterval = 86_400
        func bucketIndex(_ date: Date?) -> Int {
            guard let date else { return 4 }
            let age = now.timeIntervalSince(date)
            if age < day { return 0 }
            if age < 7 * day { return 1 }
            if age < 30 * day { return 2 }
            return 3
        }

        let keys = ["group.1d", "group.7d", "group.30d", "group.older", "group.none"]
        var buckets = Array(repeating: [PathEntry](), count: keys.count)
        for entry in entries {
            buckets[bucketIndex(store.activeSortDate(for: entry))].append(entry)
        }

        // Newest-first reads top-down by recency; oldest-first flips the
        // buckets, with undated entries always trailing.
        let order = store.entryFilter.sortAscending ? [3, 2, 1, 0, 4] : [0, 1, 2, 3, 4]
        return order.compactMap { index in
            guard !buckets[index].isEmpty else { return nil }
            return TimeSection(
                id: keys[index],
                title: store.localization.text(keys[index]),
                entries: buckets[index]
            )
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(nil)
            .padding(.vertical, 2)
    }

    /// Compact filter bar above the list: active scope + advanced filters/sort.
    private func filterBar(count: Int) -> some View {
        HStack(spacing: 8) {
            scopeLabel

            Text("\(count)")
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.tertiary)

            Spacer(minLength: 0)

            if store.isRefreshingAllGit {
                ProgressView()
                    .controlSize(.small)
                    .help(store.localization.text("filter.git.loading"))
            }

            Button {
                store.forceRefreshLibraryGitInfo()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(store.isRefreshingAllGit)
            .help(store.localization.text("filter.refresh"))

            Button {
                showFilter.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 10, weight: .semibold))
                    Text(filterLabel)
                        .lineLimit(1)
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(
                        store.entryFilter.isActive
                            ? Color.accentColor.opacity(0.15)
                            : Color.primary.opacity(0.05)
                    )
                )
                .foregroundStyle(
                    store.entryFilter.isActive ? Color.accentColor : Color.secondary
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(store.localization.text("filter.advanced"))
            .popover(isPresented: $showFilter, arrowEdge: .bottom) {
                AdvancedFilterView()
                    .environmentObject(store)
            }

            if store.entryFilter.isActive {
                Button {
                    store.resetEntryFilter()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(store.localization.text("filter.clear"))
            }

            Button {
                showSort.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: sortIcon)
                        .font(.system(size: 10, weight: .semibold))
                    Text(store.localization.text(store.entryFilter.sort.titleKey))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.primary.opacity(0.05)))
                .foregroundStyle(.secondary)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(sortHelp)
            .popover(isPresented: $showSort, arrowEdge: .bottom) {
                SortOptionsView()
                    .environmentObject(store)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.025))
    }

    @ViewBuilder
    private var scopeLabel: some View {
        if let folder = store.activeScanFolder {
            Label {
                Text(folder.name)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            } icon: {
                Image(systemName: "folder.badge.gearshape")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
            }
            Button {
                store.rescan(folderID: folder.id)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(store.localization.text("scan.rescan"))
        } else if let group = store.activeGroup {
            Label {
                Text(group.name)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            } icon: {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.teal)
            }
        } else {
            Label {
                Text(store.localization.text("nav.library"))
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            } icon: {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.blue)
            }
            .foregroundStyle(.secondary)
        }
    }

    private var filterLabel: String {
        let base = store.localization.text("filter.advanced")
        let count = store.entryFilter.activeCount
        return count == 0 ? base : "\(base) (\(count))"
    }

    /// Dimension icon reflects the active sort; direction lives in the popover.
    private var sortIcon: String {
        switch store.entryFilter.sort {
        case .name: return "textformat"
        case .tagDate: return "tag"
        case .repoCreated: return "calendar"
        case .lastCommit: return "clock"
        }
    }

    private var sortHelp: String {
        let base = store.localization.text("filter.sort.title")
        guard store.entryFilter.sort.isGitBased else { return base }
        return "\(base) · \(store.localization.text("filter.sort.git.loading.hint"))"
    }

    private func rowView(_ entry: PathEntry) -> some View {
        EntryRow(entry: entry, onOpen: { store.openEntry(entry) })
            .tag(entry.id)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
            .onDrag {
                NSItemProvider(object: entry.id.uuidString as NSString)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    store.deleteEntry(entry.id)
                } label: {
                    Label(store.localization.text("action.delete"), systemImage: "trash")
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button {
                    store.openEntry(entry)
                } label: {
                    Label(store.localization.text("action.open.terminal"), systemImage: "terminal")
                }
                .tint(.accentColor)
            }
            .contextMenu { contextMenu(for: entry) }
    }

    @ViewBuilder
    private func contextMenu(for entry: PathEntry) -> some View {
        Button {
            store.toggleFavorite(entry.id)
        } label: {
            Label(
                store.localization.text(entry.isFavorite ? "action.unfavorite" : "action.favorite"),
                systemImage: entry.isFavorite ? "star.slash" : "star"
            )
        }

        if !store.data.groups.isEmpty {
            Menu(store.localization.text("action.add.to.group")) {
                ForEach(store.data.groups) { group in
                    Button {
                        store.toggleGroupMembership(entryID: entry.id, groupID: group.id)
                    } label: {
                        if store.isEntry(entry.id, inGroup: group.id) {
                            Label(group.name, systemImage: "checkmark")
                        } else {
                            Text(group.name)
                        }
                    }
                }
            }
        }

        if let group = store.activeGroup {
            Button {
                store.removeEntry(entry.id, fromGroup: group.id)
            } label: {
                Label(store.localization.text("action.remove.from.group"), systemImage: "minus.circle")
            }
        }

        Divider()
        Button(store.localization.text("action.open.terminal")) {
            store.openEntry(entry)
        }
        if store.isHerdrActive {
            Button(store.localization.text("action.open.herdr")) {
                store.openInHerdr(entry)
            }
        }
        editorMenuButtons(for: entry)
        Button(store.localization.text("action.open.finder")) {
            store.openInFinder(entry)
        }
        if store.hasGitHosts {
            Divider()
            Button(store.localization.text("action.create.remote")) {
                createRemoteFor = entry
            }
        }
        if entry.isGitRepository {
            Button {
                store.setIncludeInGitPage(
                    entryID: entry.id,
                    !entry.includeInGitPage
                )
            } label: {
                Text(
                    entry.includeInGitPage
                        ? store.localization.text("action.hide.git.page")
                        : store.localization.text("action.show.git.page")
                )
            }
        }
        if store.scanFolder(containingPath: entry.path) != nil {
            Divider()
            Button {
                store.excludeEntryFromScanFolder(entry)
            } label: {
                Label(
                    store.localization.text("action.exclude.from.folder"),
                    systemImage: "eye.slash"
                )
            }
        }
        Divider()
        Button(store.localization.text("action.edit")) {
            editor = .edit(entry)
        }
        Button(store.localization.text("action.delete"), role: .destructive) {
            store.deleteEntry(entry.id)
        }
    }
}

private struct EntryRow: View {
    @EnvironmentObject private var store: AppStore
    let entry: PathEntry
    let onOpen: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ProjectIconTile(seed: entry.path, size: 30)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(entry.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)

                    if entry.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.yellow)
                            .layoutPriority(1)
                    }

                    if let gitTag = latestGitTag {
                        GitTagChip(text: gitTag)
                            .layoutPriority(0)
                    }

                    if !entry.tags.isEmpty {
                        // Tags degrade gracefully when space is tight: show up
                        // to 2, then 1, then none. Full tags remain in the detail
                        // view regardless. fixedSize prevents them from
                        // compressing — they either render fully or are omitted.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 4) {
                                ForEach(entry.tags.prefix(2), id: \.self) { tag in
                                    InlineTag(text: tag)
                                }
                            }
                            HStack(spacing: 4) {
                                ForEach(entry.tags.prefix(1), id: \.self) { tag in
                                    InlineTag(text: tag)
                                }
                            }
                            EmptyView()
                        }
                        .fixedSize()
                        .layoutPriority(0)
                    }
                }

                HStack(spacing: 8) {
                    Text(entry.path.isEmpty ? " " : entry.displayPath)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 6)

                    rowGitMeta
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) {
                IconActionButton(
                    systemImage: "terminal",
                    help: store.localization.text("action.open.terminal"),
                    tint: .secondary,
                    size: 24
                ) {
                    store.openEntry(entry)
                }
                if store.isHerdrActive {
                    IconActionButton(
                        systemImage: "rectangle.split.3x1",
                        help: store.localization.text("action.open.herdr"),
                        tint: .secondary,
                        size: 24
                    ) {
                        store.openInHerdr(entry)
                    }
                }
                if !store.availableEditors.isEmpty {
                    IconActionButton(
                        systemImage: "chevron.left.forwardslash.chevron.right",
                        help: store.localization.text("action.open.editor"),
                        tint: .secondary,
                        size: 24
                    ) {
                        store.openInEditor(entry)
                    }
                }
            }
            .foregroundStyle(.secondary)
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onHover { hovering in
            // No implicit animation here: animating every row's hover while
            // dragging/scrolling across the list caused stutter.
            isHovering = hovering
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded { onOpen() })
    }

    /// Newest git tag for this repo, if it has any.
    private var latestGitTag: String? {
        store.gitInfoCache[entry.id]?.tags.first
    }

    private var gitInfo: AppStore.GitInfo? {
        store.gitInfoCache[entry.id]
    }

    /// Compact "commits ahead of last tag" + only flags a dirty working tree
    /// (clean rows stay quiet to avoid repeating "Clean" everywhere).
    @ViewBuilder
    private var rowGitMeta: some View {
        if let info = gitInfo {
            HStack(spacing: 8) {
                if let ahead = info.commitsSinceTag, ahead > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 8, weight: .bold))
                        Text("\(ahead)")
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.secondary)
                    .help(
                        store.localization.text("row.commits.since.tag")
                            .replacingOccurrences(of: "{n}", with: "\(ahead)")
                            .replacingOccurrences(of: "{tag}", with: info.nearestTag ?? "")
                    )
                }

                if let dirty = info.dirtyCount, dirty > 0 {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 6, height: 6)
                        Text(
                            store.localization.text("row.worktree.dirty")
                                .replacingOccurrences(of: "{n}", with: "\(dirty)")
                        )
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.orange)
                    }
                    .help(
                        store.localization.text("row.worktree.dirty")
                            .replacingOccurrences(of: "{n}", with: "\(dirty)")
                    )
                }
            }
            .fixedSize()
        }
    }
}

/// Latest git tag for a repo, shown inline in the list row. Filled tinted
/// capsule so it stands out from the plain-outlined custom tags.
struct GitTagChip: View {
    let text: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "tag.fill")
                .font(.system(size: 8, weight: .bold))
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(
            Capsule().fill(
                LinearGradient(
                    colors: [Color.accentColor, Color.accentColor.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        )
        .fixedSize()
    }
}

/// Compact inline tag for list rows. Outlined capsule (no fill) so it stays
/// legible over any row background, including the accent-tinted selected row:
/// `.secondary` is a system semantic color that macOS automatically inverts
/// to a light tint inside a selected List row, keeping both text and border
/// visible against the blue highlight.
struct InlineTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(
                Capsule().strokeBorder(Color.secondary.opacity(0.45), lineWidth: 0.8)
            )
    }
}
