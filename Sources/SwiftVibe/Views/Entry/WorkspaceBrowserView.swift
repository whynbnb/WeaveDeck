import AppKit
import SwiftUI

/// File/folder tree for an entry path. Shows children of root directly (no extra root node).
struct WorkspaceBrowserView: View {
    @EnvironmentObject private var store: AppStore
    let rootPath: String
    @Binding var selectedNode: FileSystemNode?

    @State private var scanResult: FileSystemScanResult?
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var hoveredNodeID: String?

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            content
        }
        .task(id: rootPath) {
            selectedNode = nil
            await load(force: true)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text(store.localization.text("workspace.contents"))
                .font(.subheadline.weight(.semibold))
            Spacer()
            if isLoading {
                ProgressView()
                    .controlSize(.small)
            } else if let scanResult {
                Text(summaryText(scanResult))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Button {
                Task { await load(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help(store.localization.text("workspace.refresh"))
            .disabled(isLoading || rootPath.isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var content: some View {
        if rootPath.isEmpty {
            placeholder(store.localization.text("status.missing"))
        } else if let loadError {
            placeholder(loadError)
        } else if isLoading && scanResult == nil {
            VStack(spacing: 8) {
                ProgressView()
                Text(store.localization.text("workspace.scanning"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let nodes = scanResult?.nodes, !nodes.isEmpty {
            // Direct children of root — no synthetic root folder row.
            List {
                OutlineGroup(nodes, children: \.childrenOptional) { node in
                    Button {
                        selectedNode = node
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: node.systemImage)
                                .foregroundStyle(node.isDirectory ? Color.accentColor : Color.secondary)
                            Text(node.name)
                                .lineLimit(1)
                                .foregroundStyle(
                                    selectedNode?.id == node.id ? Color.accentColor : Color.primary
                                )
                            if node.isDirectory, store.isEntry(at: node.path) {
                                Text(store.localization.text("workspace.in.library"))
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.blue.opacity(0.12))
                                    .foregroundStyle(Color.blue)
                                    .clipShape(Capsule())
                            }
                            Spacer(minLength: 0)
                            if node.isDirectory, hoveredNodeID == node.id {
                                if store.isEntry(at: node.path) {
                                    Button {
                                        if let entry = store.data.entries.first(where: {
                                            $0.path == (node.path as NSString).expandingTildeInPath
                                        }) {
                                            store.openInLibrary(entry.id)
                                        }
                                    } label: {
                                        Image(systemName: "books.vertical")
                                    }
                                    .buttonStyle(.borderless)
                                    .help(store.localization.text("workspace.action.open.library"))
                                } else if PathEntry.isGitRepository(at: node.path) {
                                    Button {
                                        // One-click add (no form). Edit later if needed.
                                        if store.addEntryDirectly(path: node.path) {
                                            store.showToast(
                                                store.localization.text("drop.added")
                                                    .replacingOccurrences(of: "{n}", with: "1")
                                            )
                                        } else {
                                            store.showToast(store.localization.text("drop.not.git"))
                                        }
                                    } label: {
                                        Image(systemName: "plus.circle")
                                    }
                                    .buttonStyle(.borderless)
                                    .help(store.localization.text("workspace.action.add.library"))
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        withAnimation(.easeInOut(duration: 0.1)) {
                            hoveredNodeID = hovering ? node.id : nil
                        }
                    }
                    .listRowBackground(
                        selectedNode?.id == node.id
                            ? Color.accentColor.opacity(0.12)
                            : Color.clear
                    )
                    .contextMenu {
                        if node.isDirectory {
                            Button(store.localization.text("workspace.action.add.library")) {
                                store.beginAddEntry(path: node.path)
                            }
                            .disabled(!PathEntry.isGitRepository(at: node.path))
                            if store.isHerdrActive {
                                Button(store.localization.text("action.open.herdr")) {
                                    store.openPathInHerdr(path: node.path)
                                }
                            }
                            Button(store.localization.text("action.open.terminal")) {
                                store.openPathInTerminal(node.path)
                            }
                            editorContextButtons(path: node.path)
                            Divider()
                        } else {
                            editorContextButtons(path: node.path)
                            Divider()
                        }
                        Button(store.localization.text("action.open.finder")) {
                            reveal(node)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        } else {
            placeholder(store.localization.text("workspace.empty"))
        }
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func summaryText(_ result: FileSystemScanResult) -> String {
        var parts = [
            "\(result.totalDirectories) \(store.localization.text("workspace.item.folder"))",
            "\(result.totalFiles) \(store.localization.text("workspace.item.file"))"
        ]
        if result.truncated {
            parts.append(store.localization.text("workspace.truncated"))
        }
        return parts.joined(separator: " · ")
    }

    private func load(force: Bool) async {
        if !force, scanResult != nil { return }
        guard !rootPath.isEmpty else {
            scanResult = nil
            return
        }
        isLoading = true
        loadError = nil
        let path = rootPath
        let result = await Task.detached(priority: .utility) {
            DirectoryScanner.scan(rootPath: path)
        }.value
        scanResult = result
        if let selected = selectedNode {
            selectedNode = findNode(id: selected.id, in: result.nodes)
        }
        isLoading = false
        if !FileManager.default.fileExists(atPath: (path as NSString).expandingTildeInPath) {
            loadError = store.localization.text("status.missing")
        }
    }

    private func findNode(id: String, in nodes: [FileSystemNode]) -> FileSystemNode? {
        for node in nodes {
            if node.id == id { return node }
            if let found = findNode(id: id, in: node.children) { return found }
        }
        return nil
    }

    private func reveal(_ node: FileSystemNode) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: node.path)])
    }

    @ViewBuilder
    private func editorContextButtons(path: String) -> some View {
        let editors = store.availableEditors
        if editors.count == 1, let only = editors.first {
            Button("\(store.localization.text("action.open.editor.named")) \(only.name)") {
                store.openPathInEditor(path: path, editor: only)
            }
        } else if editors.count > 1 {
            Menu(store.localization.text("action.open.editor")) {
                ForEach(editors) { app in
                    Button(app.name) {
                        store.openPathInEditor(path: path, editor: app)
                    }
                }
            }
        }
    }
}

private extension FileSystemNode {
    var childrenOptional: [FileSystemNode]? {
        isDirectory ? children : nil
    }
}
