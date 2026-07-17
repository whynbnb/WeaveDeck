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
                    Section(store.localization.text("nav.type")) {
                        FilterRow(
                            title: store.localization.text("filter.all.types"),
                            systemImage: "square.stack",
                            isSelected: store.data.selectedKind == nil
                        ) {
                            store.setSelectedKind(nil)
                        }

                        ForEach(PathKind.allCases) { kind in
                            FilterRow(
                                title: store.localization.text(kind.displayKey),
                                systemImage: kind.systemImage,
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
                            isSelected: store.data.selectedTag == nil
                        ) {
                            store.setSelectedTag(nil)
                        }

                        if store.allTags.isEmpty {
                            Text(store.localization.text("tags.empty"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(store.allTags, id: \.self) { tag in
                                FilterRow(
                                    title: tag,
                                    systemImage: "tag",
                                    isSelected: store.data.selectedTag?.caseInsensitiveCompare(tag) == .orderedSame
                                ) {
                                    store.setSelectedTag(tag)
                                }
                            }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 240)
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
            // Fixed middle column width so project/workspace switches don't reflow.
            .navigationSplitViewColumnWidth(min: 300, ideal: 320, max: 340)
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
            .navigationSplitViewColumnWidth(min: 420, ideal: 560, max: 900)
        }
        .navigationSplitViewStyle(.balanced)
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
                selectedKind: store.data.selectedKind,
                selectedTag: store.data.selectedTag
            )
            .environmentObject(store)
        }
        .frame(minWidth: 900, minHeight: 560)
        .preferredColorScheme(store.data.settings.theme.colorScheme)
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
