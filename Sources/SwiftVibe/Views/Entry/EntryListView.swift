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
                    systemImage: "folder.badge.plus",
                    message: store.localization.text("empty.entries")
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
                    Text(entry.name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    KindTag(kind: entry.kind, L: store.localization)

                    ForEach(entry.tags.prefix(2), id: \.self) { tag in
                        Text(tag)
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.08))
                            .clipShape(Capsule())
                    }
                }

                if !entry.path.isEmpty {
                    Text(entry.displayPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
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

    var body: some View {
        Text(L.text(kind.displayKey))
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                (kind == .workspace ? Color.purple : Color.blue).opacity(0.12)
            )
            .clipShape(Capsule())
            .fixedSize()
    }
}
