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

    @State private var rootGitInfo: GitRepoInfo?
    @State private var isLoadingRootGit = false
    @State private var showCreateRemote = false

    var body: some View {
        VStack(spacing: 0) {
            rightHeader

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if isLoadingRootGit {
                        loadingBox(title: store.localization.text("detail.repo"))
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
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .task(id: entry.id) {
            rootGitInfo = nil
            store.refreshGitInfo(for: entry)
            await loadRootGit()
        }
    }

    private var rightHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(entry.name)
                        .font(.headline)
                        .lineLimit(1)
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
                if !git.tags.isEmpty {
                    Divider()
                    tagList(git.tags)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    /// Git tags for the repository, newest tag first.
    private func tagList(_ tags: [GitTagSummary]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(store.localization.text("status.tags"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(tags) { tag in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "tag")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(tag.name)
                            .font(.callout)
                            .textSelection(.enabled)
                        Spacer(minLength: 12)
                        if let date = tag.date {
                            Text(date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var entryOverviewSection: some View {
        GroupBox(store.localization.text("detail.repo")) {
            VStack(alignment: .leading, spacing: 8) {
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
                Text(store.localization.text("detail.loading"))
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
            isLoadingRootGit = false
            return
        }
        isLoadingRootGit = true
        let path = entry.path
        rootGitInfo = await Task.detached(priority: .utility) {
            GitService.inspect(at: path)
        }.value
        isLoadingRootGit = false
    }
}
