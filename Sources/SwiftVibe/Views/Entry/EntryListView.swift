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
                    systemImage: "folder.badge.plus",
                    message: store.localization.text("empty.entries")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(store.filteredEntries) { entry in
                            EntryRow(
                                entry: entry,
                                isSelected: store.data.selectedEntryID == entry.id
                            ) {
                                store.selectEntry(entry.id)
                            } onOpen: {
                                store.openEntry(entry)
                            }
                            .contextMenu {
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
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
            }
        }
        .sheet(item: $createRemoteFor) { entry in
            CreateRemoteRepoView(entry: entry)
                .environmentObject(store)
        }
    }
}

private struct EntryRow: View {
    @EnvironmentObject private var store: AppStore
    let entry: PathEntry
    let isSelected: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: entry.kind.systemImage)
                    .font(.body)
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                    .frame(width: 20, alignment: .center)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(entry.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        KindTag(kind: entry.kind, L: store.localization, selected: isSelected)

                        ForEach(entry.tags.prefix(2), id: \.self) { tag in
                            Text(tag)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(
                                    isSelected
                                        ? Color.white.opacity(0.22)
                                        : Color.secondary.opacity(0.12)
                                )
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .clipShape(Capsule())
                        }
                    }

                    Text(entry.path.isEmpty ? " " : entry.displayPath)
                        .font(.caption)
                        .foregroundStyle(
                            entry.path.isEmpty
                                ? Color.clear
                                : (isSelected ? Color.white.opacity(0.85) : Color.secondary)
                        )
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 2) {
                    Image(systemName: "terminal")
                        .foregroundStyle(isSelected ? Color.white : Color.secondary)
                        .frame(width: 26, height: 28)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onOpen)
                        .help(store.localization.text("action.open.terminal"))

                    if store.isHerdrActive {
                        Image(systemName: "rectangle.split.3x1")
                            .foregroundStyle(isSelected ? Color.white : Color.secondary)
                            .frame(width: 26, height: 28)
                            .contentShape(Rectangle())
                            .onTapGesture { store.openInHerdr(entry) }
                            .help(store.localization.text("action.open.herdr"))
                    }

                    if !store.availableEditors.isEmpty {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .foregroundStyle(isSelected ? Color.white : Color.secondary)
                            .frame(width: 26, height: 28)
                            .contentShape(Rectangle())
                            .onTapGesture { store.openInEditor(entry) }
                            .help(store.localization.text("action.open.editor"))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(rowBackground)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded { onOpen() }
        )
    }

    private var rowBackground: Color {
        if isSelected { return Color.accentColor }
        if isHovered { return Color.primary.opacity(0.06) }
        return Color.clear
    }
}

struct KindTag: View {
    let kind: PathKind
    @ObservedObject var L: LocalizationStore
    var selected: Bool = false

    var body: some View {
        Text(L.text(kind.displayKey))
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(
                selected
                    ? Color.white.opacity(0.22)
                    : (kind == .workspace ? Color.purple.opacity(0.15) : Color.blue.opacity(0.15))
            )
            .foregroundStyle(
                selected
                    ? Color.white
                    : (kind == .workspace ? Color.purple : Color.blue)
            )
            .clipShape(Capsule())
            .fixedSize()
    }
}
