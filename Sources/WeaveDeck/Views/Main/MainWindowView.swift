import SwiftUI
import UniformTypeIdentifiers

struct MainWindowView: View {
    @EnvironmentObject private var store: AppStore
    @State private var isDropTargeted = false
    @State private var editor: EntryEditorPresentation?
    @State private var groupPrompt: GroupPrompt?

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
        .sheet(item: editorBinding, onDismiss: {
            store.openQueuedScanIfNeeded()
        }) { presentation in
            EntryEditorView(
                presentation: presentation,
                suggestedTags: Array(store.entryFilter.tags).sorted()
            )
            .environmentObject(store)
        }
        .sheet(item: $store.scanRequest) { request in
            ScanRepositoriesView(request: request)
                .environmentObject(store)
        }
        .sheet(item: $groupPrompt) { prompt in
            groupSheet(for: prompt)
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
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.requestScan()
                } label: {
                    Label(
                        store.localization.text("action.add.directory"),
                        systemImage: "folder.badge.plus"
                    )
                }
                .help(store.localization.text("action.add.directory"))

                Button {
                    editor = .add(draft: nil)
                } label: {
                    Label(
                        store.localization.text("action.add.project"),
                        systemImage: "plus"
                    )
                }
                .help(store.localization.text("action.add.project"))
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
                    tint: .blue,
                    count: store.data.entries.count,
                    isSelected: store.mainContentMode == .library && store.libraryScope == .all
                ) {
                    store.setMainContentMode(.library)
                    store.setLibraryScope(.all)
                }
                FilterRow(
                    title: store.localization.text("nav.favorites"),
                    systemImage: "star",
                    tint: .yellow,
                    count: store.favoriteEntries.count,
                    isSelected: store.mainContentMode == .library && store.libraryScope == .favorites
                ) {
                    store.setMainContentMode(.library)
                    store.setLibraryScope(.favorites)
                }
                FilterRow(
                    title: store.localization.text("nav.git"),
                    systemImage: "arrow.triangle.branch",
                    tint: .purple,
                    count: store.gitPageEntries.count,
                    isSelected: store.mainContentMode == .git
                ) {
                    store.setMainContentMode(.git)
                }
            }

            Section(store.localization.text("nav.workspaces")) {
                ForEach(store.data.groups) { group in
                    FilterRow(
                        title: group.name,
                        systemImage: "square.stack.3d.up",
                        tint: .teal,
                        count: store.entryCount(in: group),
                        isSelected: store.mainContentMode == .library
                            && store.libraryScope == .group(group.id)
                    ) {
                        store.setMainContentMode(.library)
                        store.setLibraryScope(.group(group.id))
                    }
                    .contextMenu {
                        Button(store.localization.text("group.rename")) {
                            groupPrompt = .rename(group)
                        }
                        Divider()
                        Button(store.localization.text("group.delete"), role: .destructive) {
                            store.deleteGroup(group.id)
                        }
                    }
                    .onDrop(of: [UTType.text, UTType.fileURL], isTargeted: nil) { providers in
                        handleGroupDrop(providers, into: group.id)
                    }
                }

                Button {
                    groupPrompt = .create
                } label: {
                    Label(store.localization.text("group.new"), systemImage: "plus")
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Section(store.localization.text("nav.directories")) {
                ForEach(store.data.scanFolders) { folder in
                    FilterRow(
                        title: folder.name,
                        systemImage: "folder.badge.gearshape",
                        tint: .orange,
                        count: store.entryCount(inFolder: folder),
                        isSelected: store.mainContentMode == .library
                            && store.libraryScope == .folder(folder.id)
                    ) {
                        store.setMainContentMode(.library)
                        store.setLibraryScope(.folder(folder.id))
                    }
                    .contextMenu {
                        Button(store.localization.text("scan.rescan")) {
                            store.rescan(folderID: folder.id)
                        }
                        Divider()
                        Button(
                            store.localization.text("scan.remove"),
                            role: .destructive
                        ) {
                            store.removeScanFolder(folder.id)
                        }
                    }
                    .help(folder.path)
                }

                Button {
                    store.requestScan()
                } label: {
                    Label(
                        store.localization.text("action.add.directory"),
                        systemImage: "plus"
                    )
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.sidebar)
        .navigationBarBackButtonHidden(true)
    }

    private func handleGroupDrop(_ providers: [NSItemProvider], into groupID: UUID) -> Bool {
        guard !providers.isEmpty else { return false }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                // An entry dragged out of the list: link it to this workspace.
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    guard let raw = object as? NSString,
                          let entryID = UUID(uuidString: raw as String) else { return }
                    DispatchQueue.main.async {
                        store.addEntry(entryID, toGroup: groupID)
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                // A folder dropped from Finder: add it to the library and link
                // it to this workspace in one step.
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
                        var isDir: ObjCBool = false
                        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
                              isDir.boolValue else { return }
                        let expanded = (url.path as NSString).expandingTildeInPath
                        guard PathEntry.isGitRepository(at: expanded) else {
                            store.showToast(store.localization.text("drop.not.git"))
                            return
                        }

                        if !store.data.entries.contains(where: { $0.path == expanded }) {
                            guard store.addEntryDirectly(path: expanded, autoJoinActiveGroup: false),
                                  let entry = store.data.entries.first(where: { $0.path == expanded }) else { return }
                            store.addEntry(entry.id, toGroup: groupID)
                            store.showToast(
                                store.localization.text("drop.added")
                                    .replacingOccurrences(of: "{n}", with: "1")
                            )
                        } else if let entry = store.data.entries.first(where: { $0.path == expanded }) {
                            store.addEntry(entry.id, toGroup: groupID)
                        }
                    }
                }
            }
        }
        return true
    }

    @ViewBuilder
    private func groupSheet(for prompt: GroupPrompt) -> some View {
        switch prompt {
        case .create:
            GroupNameSheet(
                title: store.localization.text("group.new.title"),
                actionTitle: store.localization.text("action.create"),
                initialName: ""
            ) { name in
                if let id = store.createGroup(name: name) {
                    store.setMainContentMode(.library)
                    store.setLibraryScope(.group(id))
                }
            }
        case .rename(let group):
            GroupNameSheet(
                title: store.localization.text("group.rename.title"),
                actionTitle: store.localization.text("action.save"),
                initialName: group.name
            ) { name in
                store.renameGroup(group.id, to: name)
            }
        }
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
    var tint: Color = .accentColor
    let count: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 18, alignment: .center)
                Text(title)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .badge(count)
        .listRowBackground(
            Group {
                if isSelected {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor.opacity(0.2))
                        .padding(.horizontal, 4)
                }
            }
        )
    }
}

private enum GroupPrompt: Identifiable {
    case create
    case rename(PathGroup)

    var id: String {
        switch self {
        case .create: return "create"
        case .rename(let group): return "rename-\(group.id.uuidString)"
        }
    }
}

private struct GroupNameSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let title: String
    let actionTitle: String
    let onSave: (String) -> Void

    @State private var name: String

    init(
        title: String,
        actionTitle: String,
        initialName: String,
        onSave: @escaping (String) -> Void
    ) {
        self.title = title
        self.actionTitle = actionTitle
        self.onSave = onSave
        _name = State(initialValue: initialName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)

            TextField(
                "",
                text: $name,
                prompt: Text(store.localization.text("group.name"))
            )
            .textFieldStyle(.roundedBorder)
            .onSubmit(save)

            HStack {
                Spacer()
                Button(store.localization.text("action.cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(actionTitle, action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSave(trimmed)
        dismiss()
    }
}


