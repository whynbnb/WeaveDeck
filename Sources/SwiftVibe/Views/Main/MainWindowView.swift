import SwiftUI
import UniformTypeIdentifiers

struct MainWindowView: View {
    @EnvironmentObject private var store: AppStore
    @State private var isDropTargeted = false
    @State private var editor: EntryEditorPresentation?

var body: some View {
        Group {
            if store.mainContentMode == .library {
                librarySplit
            } else {
                gitSplit
            }
        }
        .overlay {
            if isDropTargeted {
                ZStack {
                    Color.accentColor.opacity(0.12)
                    VStack(spacing: 10) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 36, weight: .light))
                        Text(store.localization.text("drop.hint"))
                            .font(.headline)
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(24)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toastMessage {
                ToastView(message: toast)
                    .padding(.bottom, 20)
            }
        }
        .overlay {
            if store.pushConsole.visible {
                ZStack {
                    Color.black.opacity(0.18)
                        .ignoresSafeArea()
                        .onTapGesture {
                            if !store.pushConsole.running {
                                store.dismissPushConsole()
                            }
                        }
                    PushConsoleView()
                }
                .transition(.opacity)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .sheet(item: editorBinding) { presentation in
            EntryEditorView(
                presentation: presentation,
                selectedKind: store.data.selectedKind,
                selectedTag: store.data.selectedTag
            )
            .environmentObject(store)
        }
        .frame(minWidth: 960, minHeight: 600)
        .preferredColorScheme(store.data.settings.theme.colorScheme)
    }

    /// Library: classic 3-column split.
    private var librarySplit: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 240)
                .navigationTitle(store.localization.text("app.name"))
        } content: {
            EntryListView(editor: $editor)
                .navigationSplitViewColumnWidth(min: 300, ideal: 320, max: 360)
                .navigationTitle(store.localization.text("app.name"))
                .navigationBarBackButtonHidden(true)
        } detail: {
            EntryDetailView()
                .navigationSplitViewColumnWidth(min: 420, ideal: 560, max: 1200)
                .navigationTitle(store.localization.text("app.name"))
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editor = .add(draft: nil)
                } label: {
                    Label(store.localization.text("action.add"), systemImage: "plus")
                }
            }
        }
        .searchable(
            text: Binding(
                get: { store.searchText },
                set: { store.setSearchText($0) }
            ),
            placement: .toolbar,
            prompt: Text(store.localization.text("search.placeholder"))
        )
    }

    /// Git: sidebar + single full-width board (no empty detail column).
    private var gitSplit: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 240)
                .navigationTitle(store.localization.text("app.name"))
        } detail: {
            GitManagementView()
                .navigationTitle(store.localization.text("git.page.title"))
                .navigationBarBackButtonHidden(true)
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var sidebar: some View {
        List {
            Section(store.localization.text("nav.views")) {
                FilterRow(
                    title: store.localization.text("nav.library"),
                    systemImage: "books.vertical",
                    count: store.data.entries.count,
                    isSelected: store.mainContentMode == .library
                ) {
                    store.setMainContentMode(.library)
                }
                FilterRow(
                    title: store.localization.text("nav.git"),
                    systemImage: "arrow.triangle.branch",
                    count: store.gitPageEntries.count,
                    isSelected: store.mainContentMode == .git
                ) {
                    store.setMainContentMode(.git)
                }
            }

            if store.mainContentMode == .library {
                Section(store.localization.text("nav.type")) {
                    FilterRow(
                        title: store.localization.text("filter.all.types"),
                        systemImage: "square.stack",
                        count: store.data.entries.count,
                        isSelected: store.data.selectedKind == nil
                    ) {
                        store.setSelectedKind(nil)
                    }

                    ForEach(PathKind.allCases) { kind in
                        FilterRow(
                            title: store.localization.text(kind.displayKey),
                            systemImage: kind.systemImage,
                            count: store.count(forKind: kind),
                            isSelected: store.data.selectedKind == kind
                        ) {
                            store.setSelectedKind(kind)
                        }
                    }
                }

                Section(store.localization.text("nav.tags")) {
                    FilterRow(
                        title: store.localization.text("filter.all.tags"),
                        systemImage: "line.3.horizontal.decrease.circle",
                        count: store.data.entries.count,
                        isSelected: store.data.selectedTag == nil
                    ) {
                        store.setSelectedTag(nil)
                    }

                    if store.tagCounts.isEmpty {
                        Text(store.localization.text("tags.empty"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.tagCounts, id: \.tag) { item in
                            FilterRow(
                                title: item.tag,
                                systemImage: "tag",
                                count: item.count,
                                isSelected: store.data.selectedTag?.caseInsensitiveCompare(item.tag) == .orderedSame
                            ) {
                                store.setSelectedTag(item.tag)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationBarBackButtonHidden(true)
    }

    private var editorBinding: Binding<EntryEditorPresentation?> {
        Binding(
            get: {
                if let editor { return editor }
                return store.pendingNewEntryDraft.map { EntryEditorPresentation.add(draft: $0) }
            },
            set: { newValue in
                editor = newValue
                if newValue == nil {
                    store.clearPendingDraft()
                }
            }
        )
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        for provider in fileProviders {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL? = {
                    if let data = item as? Data {
                        return URL(dataRepresentation: data, relativeTo: nil)
                    }
                    if let url = item as? URL {
                        return url
                    }
                    if let str = item as? String {
                        return URL(fileURLWithPath: str)
                    }
                    return nil
                }()

                guard let url else { return }
                DispatchQueue.main.async {
                    self.store.handleDroppedURLs([url])
                }
            }
        }
        return true
    }
}

private struct FilterRow: View {
    let title: String
    let systemImage: String
    let count: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Label(title, systemImage: systemImage)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(count)")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.12))
                    )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
    }
}


