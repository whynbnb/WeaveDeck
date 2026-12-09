import SwiftUI

struct EntryListView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var editor: EntryEditorPresentation?
    @State private var createRemoteFor: PathEntry?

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
                    systemImage: emptyState.icon,
                    message: store.localization.text(emptyState.messageKey)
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

    private var entryList: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()
            List(selection: Binding<UUID?>(
                get: { store.data.selectedEntryID },
                set: { store.selectEntry($0) }
            )) {
                ForEach(store.filteredEntries) { entry in
                    rowView(entry)
                }
            }
            .listStyle(.inset)
            // Skip the implicit insert/delete animation for entry changes so rows
            // appear immediately at full height (avoids transient insert-time
            // clipping).
            .animation(nil, value: store.data.entries.count)
        }
    }

    /// Compact filter bar above the list: active scope + tag filter.
    private var filterBar: some View {
        HStack(spacing: 10) {
            if let folder = store.activeScanFolder {
                Label(folder.name, systemImage: "folder.badge.gearshape")
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Button {
                    store.rescan(folderID: folder.id)
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help(store.localization.text("scan.rescan"))
            } else if let group = store.activeGroup {
                Label(group.name, systemImage: "square.stack.3d.up")
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            } else {
                Label(
                    store.localization.text("nav.library"),
                    systemImage: "books.vertical"
                )
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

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

    private func rowView(_ entry: PathEntry) -> some View {
        EntryRow(entry: entry, onOpen: { store.openEntry(entry) })
            .tag(entry.id)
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
            Image(systemName: "folder")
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
