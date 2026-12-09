import AppKit
import SwiftUI

struct EntryDetailView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        Group {
            if let entry = store.selectedEntry {
                EntryDetailContent(entry: entry)
                    .id(entry.id)
            } else {
                EmptyStateView(
                    systemImage: "sidebar.left",
                    message: store.localization.text("empty.entries")
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct EntryDetailContent: View {
    @EnvironmentObject private var store: AppStore
    let entry: PathEntry

    @State private var topFraction: CGFloat = 0.58
    @State private var dragStartFraction: CGFloat = 0.58
    @State private var selectedNode: FileSystemNode?
    @State private var nodeGitInfo: GitRepoInfo?
    @State private var isLoadingNodeGit = false
    @State private var rootGitInfo: GitRepoInfo?
    @State private var showCreateRemote = false

    var body: some View {
        VStack(spacing: 0) {
            rightHeader

            Divider()

            GeometryReader { geo in
                let total = max(geo.size.height, 1)
                let handle: CGFloat = 6
                let topHeight = min(max(total * topFraction, 120), total - 100 - handle)
                let bottomHeight = total - topHeight - handle

                VStack(spacing: 0) {
                    WorkspaceBrowserView(
                        rootPath: entry.path,
                        selectedNode: $selectedNode
                    )
                    .environmentObject(store)
                    .frame(width: geo.size.width, height: topHeight)
                    .clipped()

                    splitHandle(totalHeight: total)

                    lowerInfoPanel
                        .frame(width: geo.size.width, height: max(bottomHeight, 100))
                        .clipped()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .task(id: entry.id) {
            selectedNode = nil
            nodeGitInfo = nil
            rootGitInfo = nil
            store.refreshGitInfo(for: entry)
            await loadRootGit()
        }
        .task(id: selectedNode?.id) {
            await loadNodeGit()
        }
    }

    private var rightHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(entry.name)
                        .font(.headline)
                        .lineLimit(1)
                    KindTag(kind: entry.kind, L: store.localization)
                }
                if !entry.path.isEmpty {
                    Text(entry.displayPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            if !entry.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(entry.tags.prefix(3), id: \.self) { tag in
                        TagChip(text: tag)
                    }
                }
            }

            HStack(spacing: 4) {
                Button {
                    store.toggleFavorite(entry.id)
                } label: {
                    Image(systemName: entry.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(entry.isFavorite ? Color.yellow : Color.secondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless)
                .help(store.localization.text(entry.isFavorite ? "action.unfavorite" : "action.favorite"))

                Button {
                    store.openInFinder(entry)
                } label: {
                    Image(systemName: "folder")
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless)
                .help(store.localization.text("action.open.finder"))
                .disabled(entry.path.isEmpty)

                Button {
                    store.openEntry(entry)
                } label: {
                    Image(systemName: "terminal")
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless)
                .help(store.localization.text("action.open.terminal"))
                .disabled(entry.path.isEmpty)

                if store.isHerdrActive {
                    Button {
                        store.openInHerdr(entry)
                    } label: {
                        Image(systemName: "rectangle.split.3x1")
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.borderless)
                    .help(store.localization.text("action.open.herdr"))
                    .disabled(entry.path.isEmpty)
                }

                if !store.availableEditors.isEmpty {
                    Button {
                        store.openInEditor(entry)
                    } label: {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.borderless)
                    .help(store.localization.text("action.open.editor"))
                    .disabled(entry.path.isEmpty)
                    .contextMenu {
                        ForEach(store.availableEditors) { app in
                            Button(app.name) {
                                store.openInEditor(entry, editor: app)
                            }
                        }
                    }
                }

                if store.hasGitHosts {
                    Button {
                        showCreateRemote = true
                    } label: {
                        Image(systemName: "cylinder.split.1x2")
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.borderless)
                    .help(store.localization.text("action.create.remote"))
                    .disabled(entry.path.isEmpty)
                }
            }
        }
        .sheet(isPresented: $showCreateRemote) {
            CreateRemoteRepoView(entry: entry)
                .environmentObject(store)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func splitHandle(totalHeight: CGFloat) -> some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 6)
            .overlay(
                Capsule()
                    .fill(Color.secondary.opacity(0.35))
                    .frame(width: 36, height: 3)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        guard totalHeight > 0 else { return }
                        let next = dragStartFraction + value.translation.height / totalHeight
                        topFraction = min(0.82, max(0.22, next))
                    }
                    .onEnded { _ in
                        dragStartFraction = topFraction
                    }
            )
            .onHover { hovering in
                if hovering { NSCursor.resizeUpDown.push() }
                else { NSCursor.pop() }
            }
    }

    private var lowerInfoPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let node = selectedNode {
                    if node.isDirectory {
                        if isLoadingNodeGit {
                            loadingBox(title: store.localization.text("workspace.item.info"))
                        } else if let git = nodeGitInfo, git.isRepository {
                            gitRepoSection(
                                title: store.localization.text("detail.git.repo"),
                                pathLabel: node.displayPath,
                                name: node.name,
                                git: git
                            )
                        } else {
                            folderSection(node)
                        }
                    } else {
                        fileSection(node)
                    }
                } else if let git = rootGitInfo, git.isRepository {
                    gitRepoSection(
                        title: store.localization.text("detail.repo"),
                        pathLabel: entry.displayPath,
                        name: entry.name,
                        git: git
                    )
                } else {
                    entryOverviewSection
                }

                if !entry.notes.isEmpty {
                    GroupBox(store.localization.text("field.notes")) {
                        Text(entry.notes)
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(4)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func folderSection(_ node: FileSystemNode) -> some View {
        GroupBox(store.localization.text("workspace.item.folder")) {
            VStack(alignment: .leading, spacing: 8) {
                Label(node.name, systemImage: "folder.fill").font(.headline)
                detailRow(store.localization.text("field.path"), node.displayPath)
                detailRow(
                    store.localization.text("workspace.item.type"),
                    store.localization.text("workspace.item.folder")
                )
                if let modified = node.modifiedAt {
                    detailRow(
                        store.localization.text("workspace.item.modified"),
                        modified.formatted(date: .abbreviated, time: .shortened)
                    )
                }
                detailRow(store.localization.text("workspace.item.children"), "\(node.children.count)")
                detailRow(store.localization.text("status.git"), store.localization.text("status.not.git"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func fileSection(_ node: FileSystemNode) -> some View {
        GroupBox(store.localization.text("workspace.item.file")) {
            VStack(alignment: .leading, spacing: 8) {
                Label(node.name, systemImage: node.systemImage).font(.headline)
                detailRow(store.localization.text("field.path"), node.displayPath)
                detailRow(
                    store.localization.text("workspace.item.type"),
                    store.localization.text("workspace.item.file")
                )
                if let size = node.formattedSize {
                    detailRow(store.localization.text("workspace.item.size"), size)
                }
                if let modified = node.modifiedAt {
                    detailRow(
                        store.localization.text("workspace.item.modified"),
                        modified.formatted(date: .abbreviated, time: .shortened)
                    )
                }
                let ext = (node.name as NSString).pathExtension
                if !ext.isEmpty {
                    detailRow(store.localization.text("workspace.item.extension"), ext)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func gitRepoSection(title: String, pathLabel: String, name: String, git: GitRepoInfo) -> some View {
        GroupBox(title) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Label(name, systemImage: "shippingbox.fill").font(.headline)
                    Text(store.localization.text("status.git"))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.15))
                        .foregroundStyle(.green)
                        .clipShape(Capsule())
                }
                detailRow(store.localization.text("field.path"), pathLabel)
                detailRow(store.localization.text("status.git"), "Yes")
                if let branch = git.branch {
                    detailRow(store.localization.text("status.branch"), branch)
                }
                if let status = git.status {
                    detailRow(store.localization.text("status.working.tree"), status)
                }
                if let remote = git.remote {
                    detailRow(store.localization.text("status.remote"), remote)
                }
                if let lastCommit = git.lastCommit {
                    detailRow(store.localization.text("status.last.commit"), lastCommit)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private var entryOverviewSection: some View {
        GroupBox(store.localization.text("detail.repo")) {
            VStack(alignment: .leading, spacing: 8) {
                detailRow(
                    store.localization.text("field.kind"),
                    store.localization.text(entry.kind.displayKey)
                )
                if entry.path.isEmpty {
                    detailRow(store.localization.text("field.path"), store.localization.text("status.missing"))
                } else {
                    detailRow(store.localization.text("field.path"), entry.displayPath)
                    detailRow(store.localization.text("status.git"), store.localization.text("status.not.git"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func loadingBox(title: String) -> some View {
        GroupBox(title) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(store.localization.text("workspace.scanning"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)
            Text(value)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func loadRootGit() async {
        guard !entry.path.isEmpty else {
            rootGitInfo = nil
            return
        }
        let path = entry.path
        rootGitInfo = await Task.detached(priority: .utility) {
            GitService.inspect(at: path)
        }.value
    }

    private func loadNodeGit() async {
        guard let node = selectedNode, node.isDirectory else {
            nodeGitInfo = nil
            isLoadingNodeGit = false
            return
        }
        isLoadingNodeGit = true
        nodeGitInfo = nil
        let path = node.path
        let info = await Task.detached(priority: .utility) {
            GitService.inspect(at: path)
        }.value
        guard selectedNode?.id == node.id else { return }
        nodeGitInfo = info
        isLoadingNodeGit = false
    }
}
