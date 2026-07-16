import SwiftUI

struct EntryListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showEditor = false
    @State private var editing: PathEntry?

    var body: some View {
        Group {
            if store.filteredEntries.isEmpty {
                EmptyStateView(
                    systemImage: "folder.badge.plus",
                    message: store.localization.text("empty.entries")
                )
            } else {
                List(store.filteredEntries, selection: selectionBinding) { entry in
                    EntryRow(entry: entry)
                        .tag(entry.id)
                        .contextMenu {
                            Button(store.localization.text("action.open.terminal")) {
                                store.openEntry(entry)
                            }
                            Button(store.localization.text("action.open.finder")) {
                                store.openInFinder(entry)
                            }
                            Divider()
                            Button(store.localization.text("action.edit")) {
                                editing = entry
                                showEditor = true
                            }
                            Button(store.localization.text("action.delete"), role: .destructive) {
                                store.deleteEntry(entry.id)
                            }
                        }
                }
            }
        }
        .navigationTitle(listTitle)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editing = nil
                    showEditor = true
                } label: {
                    Label(store.localization.text("action.add"), systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            EntryEditorView(entry: editing)
                .environmentObject(store)
        }
    }

    private var listTitle: String {
        if let tag = store.data.selectedTag {
            if tag == PathKind.project.rawValue {
                return store.localization.text("kind.project")
            }
            if tag == PathKind.workspace.rawValue {
                return store.localization.text("kind.workspace")
            }
            return tag
        }
        return store.localization.text("nav.library")
    }

    private var selectionBinding: Binding<UUID?> {
        Binding(
            get: { store.data.selectedEntryID },
            set: { store.selectEntry($0) }
        )
    }
}

private struct EntryRow: View {
    @EnvironmentObject private var store: AppStore
    let entry: PathEntry

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: entry.kind.systemImage)
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.body.weight(.medium))
                    KindTag(kind: entry.kind, L: store.localization)
                    ForEach(entry.tags.prefix(3), id: \.self) { tag in
                        Text(tag)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }

                if !entry.path.isEmpty {
                    Text(entry.displayPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            Button {
                store.openEntry(entry)
            } label: {
                Image(systemName: "terminal")
            }
            .buttonStyle(.borderless)
            .help(store.localization.text("action.open.terminal"))
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            store.openEntry(entry)
        }
    }
}

struct KindTag: View {
    let kind: PathKind
    @ObservedObject var L: LocalizationStore

    var body: some View {
        Text(L.text(kind.displayKey))
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(kind == .workspace ? Color.purple.opacity(0.15) : Color.blue.opacity(0.15))
            .foregroundStyle(kind == .workspace ? Color.purple : Color.blue)
            .clipShape(Capsule())
    }
}
