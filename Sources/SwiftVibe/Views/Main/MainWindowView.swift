import SwiftUI

enum SidebarItem: Hashable {
    case library
    case settings
}

struct MainWindowView: View {
    @EnvironmentObject private var store: AppStore
    @State private var destination: SidebarItem = .library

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
        .overlay(alignment: .bottom) {
            if let toast = store.toastMessage {
                ToastView(message: toast)
                    .padding(.bottom, 20)
            }
        }
        .frame(minWidth: 900, minHeight: 560)
        .preferredColorScheme(store.data.settings.theme.colorScheme)
    }

    private var customTags: [String] {
        store.allTags.filter { $0 != PathKind.project.rawValue && $0 != PathKind.workspace.rawValue }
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
