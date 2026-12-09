import SwiftUI

struct EntryListView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var editor: EntryEditorPresentation?
    @State private var createRemoteFor: PathEntry?
    @State private var collapsedWorkspaces: Set<UUID> = []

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
        Group {
            if store.filteredEntries.isEmpty {
                EmptyStateView(
                    systemImage: store.libraryScope == .favorites ? "star" : "folder.badge.plus",
                    message: store.localization.text(
                        store.libraryScope == .favorites ? "empty.favorites" : "empty.entries"
                    )
                )
            } else {
                entryList
            }
        }
        .sheet(item: $createRemoteFor) { entry in
            CreateRemoteRepoView(entry: entry)
                .environmentObject(store)
        }
    }

    private var entryList: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()
            List(selection: Binding<UUID?>(
                get: { store.data.selectedEntryID },
                set: { store.selectEntry($0) }
            )) {
                ForEach(store.entryTree) { node in
                    if let children = node.children, !children.isEmpty {
                        DisclosureGroup(isExpanded: workspaceExpandedBinding(node.entry.id)) {
                            ForEach(children) { child in
                                rowView(child.entry)
                            }
                        } label: {
                            // Modifiers live on the label itself so they don't bleed
                            // onto the child rows (a group-level contextMenu would
                            // override the children's own context menu).
                            rowView(node.entry)
                        }
                        .tag(node.entry.id)
                    } else {
                        rowView(node.entry)
                    }
                }
            }
            .listStyle(.inset)
            // Skip the implicit insert/delete animation for entry changes so rows
            // appear immediately at full height (avoids transient insert-time
            // clipping). Disclosure expand/collapse is unaffected — it's driven by
            // collapsedWorkspaces, not entries.count.
            .animation(nil, value: store.data.entries.count)
        }
    }

    /// Compact filter bar above the list: type + tag. Replaces the old
    /// sidebar type/tag sections, freeing the sidebar for view navigation.
    private var filterBar: some View {
        HStack(spacing: 10) {
            Picker("", selection: Binding(
                get: { store.data.selectedKind },
                set: { store.setSelectedKind($0) }
            )) {
                Text(store.localization.text("filter.all.types")).tag(PathKind?.none)
                ForEach(PathKind.allCases) { kind in
                    Text(store.localization.text(kind.displayKey)).tag(PathKind?.some(kind))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer(minLength: 0)

            Menu {
                Button(store.localization.text("filter.all.tags")) {
                    store.setSelectedTag(nil)
                }
                if !store.tagCounts.isEmpty {
                    Divider()
                    ForEach(store.tagCounts, id: \.tag) { item in
                        Button {
                            store.setSelectedTag(item.tag)
                        } label: {
                            if store.data.selectedTag?.caseInsensitiveCompare(item.tag) == .orderedSame {
                                Label(item.tag, systemImage: "checkmark")
                            } else {
                                Text(item.tag)
                            }
                        }
                    }
                }
            } label: {
                Label(currentTagLabel, systemImage: "tag")
                    .lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private var currentTagLabel: String {
        if let tag = store.data.selectedTag, !tag.isEmpty { return tag }
        return store.localization.text("filter.all.tags")
    }

    /// All workspaces start expanded; user can collapse individually.
    private func workspaceExpandedBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { !collapsedWorkspaces.contains(id) },
            set: { expanded in
                if expanded {
                    collapsedWorkspaces.remove(id)
                } else {
                    collapsedWorkspaces.insert(id)
                }
            }
        )
    }

    private func rowView(_ entry: PathEntry) -> some View {
        EntryRow(entry: entry, onOpen: { store.openEntry(entry) })
            .tag(entry.id)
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

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: entry.kind.systemImage)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 18, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if entry.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.yellow)
                            .layoutPriority(1)
                    }

                    Text(entry.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)

                    KindTag(kind: entry.kind, L: store.localization)
                        .layoutPriority(0.5)

                    if !entry.tags.isEmpty {
                        // Tags degrade gracefully when space is tight: show up
                        // to 2, then 1, then none. Full tags remain in the detail
                        // view regardless. fixedSize prevents them from
                        // compressing — they either render fully or are omitted.
                        // EmptyView (not Color.clear) as the final fallback so the
                        // wrapper reports a clean zero without a 0x0 frame that
                        // confused the List's row-height estimate on insert.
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

                // Always render the path line, using a space placeholder when
                // empty. Gating this with `if !entry.path.isEmpty` collapsed the
                // row to a single line (~30pt vs ~37pt), which read as a
                // "half-height" new row. Reserving the line keeps every row a
                // consistent two-line height.
                Text(entry.path.isEmpty ? " " : entry.displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) {
                actionButton("terminal", help: "action.open.terminal") {
                    store.openEntry(entry)
                }
                if store.isHerdrActive {
                    actionButton("rectangle.split.3x1", help: "action.open.herdr") {
                        store.openInHerdr(entry)
                    }
                }
                if !store.availableEditors.isEmpty {
                    actionButton("chevron.left.forwardslash.chevron.right", help: "action.open.editor") {
                        store.openInEditor(entry)
                    }
                }
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture(count: 2).onEnded { onOpen() })
    }

    private func actionButton(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(store.localization.text(help))
    }
}

struct KindTag: View {
    let kind: PathKind
    @ObservedObject var L: LocalizationStore

    private var color: Color { kind == .workspace ? .purple : .blue }

    var body: some View {
        Text(L.text(kind.displayKey))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(color, in: Capsule())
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
