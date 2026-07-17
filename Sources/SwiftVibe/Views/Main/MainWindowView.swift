import SwiftUI
import UniformTypeIdentifiers

enum SidebarItem: Hashable {
    case library
    case settings
}

struct MainWindowView: View {
    @EnvironmentObject private var store: AppStore
    @State private var destination: SidebarItem = .library
    @State private var isDropTargeted = false

    var body: some View {
        NavigationSplitView {
            List(selection: $destination) {
                Section {
                    Label(store.localization.text("nav.library"), systemImage: "tray.full")
                        .tag(SidebarItem.library)
                    Label(store.localization.text("nav.settings"), systemImage: "gearshape")
                        .tag(SidebarItem.settings)
                }

                if destination == .library {
                    Section(store.localization.text("nav.tags")) {
                        TagFilterRow(
                            title: store.localization.text("tag.all"),
                            systemImage: "line.3.horizontal.decrease.circle",
                            isSelected: store.data.selectedTag == nil
                        ) {
                            store.setSelectedTag(nil)
                        }

                        TagFilterRow(
                            title: store.localization.text("kind.project"),
                            systemImage: PathKind.project.systemImage,
                            isSelected: store.data.selectedTag == PathKind.project.rawValue
                        ) {
                            store.setSelectedTag(PathKind.project.rawValue)
                        }

                        TagFilterRow(
                            title: store.localization.text("kind.workspace"),
                            systemImage: PathKind.workspace.systemImage,
                            isSelected: store.data.selectedTag == PathKind.workspace.rawValue
                        ) {
                            store.setSelectedTag(PathKind.workspace.rawValue)
                        }

                        ForEach(customTags, id: \.self) { tag in
                            TagFilterRow(
                                title: tag,
                                systemImage: "tag",
                                isSelected: store.data.selectedTag == tag
                            ) {
                                store.setSelectedTag(tag)
                            }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
            .navigationTitle(store.localization.text("app.name"))
        } content: {
            Group {
                switch destination {
                case .library:
                    EntryListView()
                case .settings:
                    SettingsView()
                }
            }
            .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 440)
        } detail: {
            Group {
                if destination == .settings {
                    EmptyStateView(
                        systemImage: "gearshape",
                        message: store.localization.text("settings.scan.hint")
                    )
                } else {
                    EntryDetailView()
                }
            }
            .navigationSplitViewColumnWidth(min: 360, ideal: 520)
        }
        .searchable(
            text: Binding(
                get: { store.searchText },
                set: { store.setSearchText($0) }
            ),
            prompt: "Search"
        )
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
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .sheet(item: Binding(
            get: {
                store.pendingNewEntryDraft.map { EntryEditorPresentation.add(draft: $0) }
            },
            set: { newValue in
                if newValue == nil {
                    store.clearPendingDraft()
                }
            }
        )) { presentation in
            EntryEditorView(
                presentation: presentation,
                selectedTag: store.data.selectedTag
            )
            .environmentObject(store)
        }
        .frame(minWidth: 900, minHeight: 560)
        .preferredColorScheme(store.data.settings.theme.colorScheme)
    }

    private var customTags: [String] {
        store.allTags.filter { $0 != PathKind.project.rawValue && $0 != PathKind.workspace.rawValue }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        destination = .library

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
                // Security-scoped access not required for local Finder drops of directories.
                DispatchQueue.main.async {
                    self.store.handleDroppedURLs([url])
                }
            }
        }
        return true
    }
}

private struct TagFilterRow: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
    }
}
