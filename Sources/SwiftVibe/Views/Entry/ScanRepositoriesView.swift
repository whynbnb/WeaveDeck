import AppKit
import SwiftUI

/// Scans a directory for git working trees, adds the selected ones, and keeps
/// the directory as a persistent scan source.
struct ScanRepositoriesView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    private let request: AppStore.ScanRequest

    @State private var name: String
    @State private var rootPath: String
    @State private var depth: Int
    @State private var excludeText: String
    @State private var results: [GitRepoScanner.Repo] = []
    @State private var selected: Set<String> = []
    @State private var excludedPaths: Set<String> = []
    @State private var isScanning = false
    @State private var hasScanned = false
    @State private var didInitialize = false

    init(request: AppStore.ScanRequest) {
        self.request = request
        _name = State(initialValue: "")
        _rootPath = State(initialValue: request.path)
        _depth = State(initialValue: AppSettings.default.scanDepth)
        _excludeText = State(
            initialValue: AppSettings.defaultScanExcludes.joined(separator: ", ")
        )
    }

    private var isEditingFolder: Bool {
        request.folderID != nil
    }

    private var titleKey: String {
        isEditingFolder ? "scan.title.existing" : "scan.title.new"
    }

    private var saveTitle: String {
        let n = selectedPaths.count
        if n > 0 {
            return store.localization.text("scan.save.and.add")
                .replacingOccurrences(of: "{n}", with: "\(n)")
        }
        return store.localization.text("scan.save")
    }

    private var trimmedRoot: String {
        rootPath.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var excludeList: [String] {
        excludeText
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var selectedPaths: [String] {
        results
            .map(\.path)
            .filter { selected.contains($0) && !isAlreadyAdded($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.localization.text(titleKey))
                .font(.title3.weight(.semibold))

            VStack(alignment: .leading, spacing: 6) {
                Text(store.localization.text("scan.name"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(
                    "",
                    text: $name,
                    prompt: Text(store.localization.text("scan.name.placeholder"))
                )
                .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(store.localization.text("scan.root"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $rootPath,
                        prompt: Text(store.localization.text("scan.root.placeholder"))
                    )
                    .textFieldStyle(.roundedBorder)

                    Button(store.localization.text("scan.choose")) {
                        chooseFolder()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Stepper(
                        value: $depth,
                        in: AppSettings.scanDepthMin...AppSettings.scanDepthMax
                    ) {
                        Text(
                            "\(store.localization.text("scan.depth")): \(depth)"
                        )
                    }
                    Text(store.localization.text("scan.depth.hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField(
                    "",
                    text: $excludeText,
                    prompt: Text(store.localization.text("scan.exclude"))
                )
                .textFieldStyle(.roundedBorder)
                Text(store.localization.text("scan.exclude.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button(store.localization.text("scan.run")) {
                    scan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(trimmedRoot.isEmpty || isScanning)

                if isScanning {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.localization.text("scan.scanning"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if hasScanned {
                    Text(
                        store.localization.text("scan.found")
                            .replacingOccurrences(of: "{n}", with: "\(results.count)")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Spacer(minLength: 0)

                    Button(store.localization.text("scan.select.all")) {
                        selectAll()
                    }
                    .buttonStyle(.link)
                    .disabled(results.isEmpty)
                    Button(store.localization.text("scan.select.none")) {
                        selected.removeAll()
                    }
                    .buttonStyle(.link)
                    .disabled(selected.isEmpty)
                }
            }

            content

            HStack {
                if hasScanned && !results.isEmpty {
                    Text(
                        store.localization.text("scan.selected")
                            .replacingOccurrences(of: "{n}", with: "\(selectedPaths.count)")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button(store.localization.text("action.cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(saveTitle) {
                    save()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(trimmedRoot.isEmpty || isScanning)
            }
        }
        .padding(20)
        .frame(width: 620)
        .onAppear(perform: initialize)
    }

    @ViewBuilder
    private var content: some View {
        if isScanning {
            HStack(spacing: 8) {
                Spacer()
                ProgressView()
                Text(store.localization.text("scan.scanning"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(height: 220)
        } else if hasScanned && results.isEmpty {
            Text(store.localization.text("scan.empty"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 180)
        } else if !results.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                List {
                    ForEach(results) { repo in
                        Toggle(isOn: binding(for: repo)) {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(repo.name)
                                        .font(.body.weight(.medium))
                                        .lineLimit(1)
                                    Text(repo.displayPath)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer(minLength: 4)
                                if isAlreadyAdded(repo.path) {
                                    Text(store.localization.text("scan.already"))
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.secondary.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                                if !selected.contains(repo.path) {
                                    Text(store.localization.text("scan.excluded"))
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.16))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                        .help(repo.path)
                    }
                }
                .listStyle(.inset)
                .frame(height: 300)

                Text(store.localization.text("scan.exclude.projects.hint"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        } else {
            Text(store.localization.text("scan.needs.path"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 180)
        }
    }

    private func initialize() {
        guard !didInitialize else { return }
        didInitialize = true

        if let folderID = request.folderID,
           let folder = store.data.scanFolders.first(where: { $0.id == folderID }) {
            name = folder.name
            rootPath = folder.path
            depth = folder.depth
            excludeText = folder.excludeNames.joined(separator: ", ")
            excludedPaths = Set(folder.excludedPaths.map { ($0 as NSString).expandingTildeInPath })
        } else {
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !trimmedRoot.isEmpty {
                name = URL(fileURLWithPath: trimmedRoot).lastPathComponent
            }
            depth = store.data.settings.scanDepth
            excludeText = store.data.settings.scanExcludeNames.joined(separator: ", ")
        }

        if !trimmedRoot.isEmpty {
            scan()
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            rootPath = url.path
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                name = url.lastPathComponent
            }
            scan()
        }
    }

    private func scan() {
        let path = trimmedRoot
        guard !path.isEmpty else { return }
        let depthValue = depth
        let excludes = excludeList
        isScanning = true
        hasScanned = false
        results = []
        selected = []

        Task {
            let found = await Task.detached(priority: .userInitiated) {
                GitRepoScanner.scan(
                    rootPath: path,
                    maxDepth: depthValue,
                    excludedNames: excludes
                )
            }.value

            guard !Task.isCancelled else { return }
            results = found
            selected = Set(
                found.map(\.path).filter { isAlreadyAdded($0) || !excludedPaths.contains($0) }
            )
            isScanning = false
            hasScanned = true
            store.saveScanSettings(depth: depthValue, excludes: excludes)
        }
    }

    private func selectAll() {
        selected = Set(results.map(\.path))
    }

    private func binding(for repo: GitRepoScanner.Repo) -> Binding<Bool> {
        Binding(
            get: { selected.contains(repo.path) },
            set: { isOn in
                if isOn {
                    selected.insert(repo.path)
                } else {
                    selected.remove(repo.path)
                }
            }
        )
    }

    private func isAlreadyAdded(_ path: String) -> Bool {
        store.data.entries.contains { $0.path == path }
    }

    private func save() {
        let path = trimmedRoot
        guard !path.isEmpty else { return }

        // Compare every discovered repo against the checkbox state so unticking
        // an already-added project removes it and remembers the exclusion.
        let discovered = results.map(\.path)
        var newExcluded = excludedPaths
        var toAdd: [String] = []
        var toRemoveIDs: [UUID] = []
        for repoPath in discovered {
            if selected.contains(repoPath) {
                newExcluded.remove(repoPath)
                if !isAlreadyAdded(repoPath) { toAdd.append(repoPath) }
            } else {
                newExcluded.insert(repoPath)
                if let entry = store.data.entries.first(where: { $0.path == repoPath }) {
                    toRemoveIDs.append(entry.id)
                }
            }
        }

        guard let folderID = store.saveScanFolder(
            id: request.folderID,
            name: name,
            path: path,
            depth: depth,
            excludes: excludeList,
            excludedPaths: Array(newExcluded)
        ) else {
            return
        }

        let removedCount = toRemoveIDs.count
        for id in toRemoveIDs { store.deleteEntry(id) }
        store.saveScanSettings(depth: depth, excludes: excludeList)
        // Folders moved/renamed/deleted since the last scan leave entries
        // whose paths no longer exist; drop those ghosts on rescan.
        let prunedCount = store.pruneMissingEntries()
        let added = store.addDiscoveredRepos(toAdd)
        store.setMainContentMode(.library)
        store.setLibraryScope(.folder(folderID))

        if added > 0 {
            store.showToast(
                store.localization.text("drop.added")
                    .replacingOccurrences(of: "{n}", with: "\(added)")
            )
        } else if removedCount > 0 {
            store.showToast(
                store.localization.text("scan.excluded.count")
                    .replacingOccurrences(of: "{n}", with: "\(removedCount)")
            )
        } else if prunedCount > 0 {
            store.showToast(
                store.localization.text("scan.pruned.count")
                    .replacingOccurrences(of: "{n}", with: "\(prunedCount)")
            )
        } else {
            store.showToast(store.localization.text("scan.folder.saved"))
        }
        dismiss()
    }
}
