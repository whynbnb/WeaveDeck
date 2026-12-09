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
    @State private var showAllTags = false

    private let maxVisibleTags = 4

    var body: some View {
        VStack(spacing: 0) {
            detailHeader

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    repositoryCard

                    if !entry.notes.isEmpty {
                        notesCard
                    }

                    usageCard
                }
                .frame(maxWidth: 820, alignment: .leading)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .center)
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

    // MARK: - Header

    private var detailHeader: some View {
        HStack(alignment: .center, spacing: 14) {
            ProjectIconTile(seed: entry.path, size: 48)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text(entry.name)
                        .font(.system(size: 20, weight: .semibold))
                        .lineLimit(1)

                    if entry.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.yellow)
                    }
                }

                HStack(spacing: 5) {
                    Image(systemName: "folder")
                        .font(.system(size: 9, weight: .medium))
                    Text(entry.displayPath)
                        .font(.system(size: 11))
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundStyle(.secondary)

                if !entry.tags.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(entry.tags.prefix(5), id: \.self) { tag in
                            TagChip(text: tag)
                        }
                        if entry.tags.count > 5 {
                            Text("+\(entry.tags.count - 5)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                        }
                    }
                    .padding(.top, 1)
                }
            }

            Spacer(minLength: 8)

            headerActions
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $showCreateRemote) {
            CreateRemoteRepoView(entry: entry)
                .environmentObject(store)
        }
    }

    private var headerActions: some View {
        HStack(spacing: 2) {
            IconActionButton(
                systemImage: entry.isFavorite ? "star.fill" : "star",
                help: store.localization.text(entry.isFavorite ? "action.unfavorite" : "action.favorite"),
                tint: entry.isFavorite ? .yellow : .secondary,
                size: 28
            ) {
                store.toggleFavorite(entry.id)
            }

            IconActionButton(
                systemImage: "folder",
                help: store.localization.text("action.open.finder"),
                tint: .secondary,
                size: 28,
                isEnabled: !entry.path.isEmpty
            ) {
                store.openInFinder(entry)
            }

            IconActionButton(
                systemImage: "terminal",
                help: store.localization.text("action.open.terminal"),
                tint: .secondary,
                size: 28,
                isEnabled: !entry.path.isEmpty
            ) {
                store.openEntry(entry)
            }

            if store.isHerdrActive {
                IconActionButton(
                    systemImage: "rectangle.split.3x1",
                    help: store.localization.text("action.open.herdr"),
                    tint: .secondary,
                    size: 28,
                    isEnabled: !entry.path.isEmpty
                ) {
                    store.openInHerdr(entry)
                }
            }

            if !store.availableEditors.isEmpty {
                IconActionButton(
                    systemImage: "chevron.left.forwardslash.chevron.right",
                    help: store.localization.text("action.open.editor"),
                    tint: .secondary,
                    size: 28,
                    isEnabled: !entry.path.isEmpty
                ) {
                    store.openInEditor(entry)
                }
            }

            if store.hasGitHosts {
                IconActionButton(
                    systemImage: "cylinder.split.1x2",
                    help: store.localization.text("action.create.remote"),
                    tint: .secondary,
                    size: 28,
                    isEnabled: !entry.path.isEmpty
                ) {
                    showCreateRemote = true
                }
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    // MARK: - Repository card

    private var repositoryCard: some View {
        detailCard(
            title: store.localization.text("detail.repo"),
            icon: "shippingbox.fill"
        ) {
            if isLoadingRootGit {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.localization.text("detail.loading"))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else if let git = rootGitInfo, git.isRepository {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 7) {
                        statusPill(
                            icon: "arrow.triangle.branch",
                            text: git.branch ?? "—",
                            tint: .blue
                        )
                        workTreePill(git)
                        if let host = GitService.parseRemoteURL(git.remote)?.host,
                           !host.isEmpty {
                            statusPill(icon: "network", text: host, tint: .secondary)
                        }
                        Spacer(minLength: 0)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        detailRow(store.localization.text("field.path"), entry.displayPath)
                        if let remote = git.remote {
                            detailRow(
                                store.localization.text("status.remote"),
                                remote,
                                monospaced: true
                            )
                        }
                    }

                    if git.lastCommit != nil {
                        Divider()
                        commitSection(git)
                    }

                    if !git.tags.isEmpty {
                        Divider()
                        tagsSection(git.tags)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if entry.path.isEmpty {
                        detailRow(
                            store.localization.text("field.path"),
                            store.localization.text("status.missing")
                        )
                    } else {
                        detailRow(store.localization.text("field.path"), entry.displayPath)
                        detailRow(
                            store.localization.text("status.git"),
                            store.localization.text("status.not.git")
                        )
                    }
                }
            }
        }
    }

    private func workTreePill(_ git: GitRepoInfo) -> some View {
        let dirtyCount = git.dirtyCount ?? 0
        let isClean = dirtyCount == 0
        let text: String = {
            if isClean {
                return store.localization.text("status.clean")
            }
            return store.localization
                .text("status.changes")
                .replacingOccurrences(of: "{n}", with: "\(dirtyCount)")
        }()
        return statusPill(
            icon: "circle.fill",
            text: text,
            tint: isClean ? .green : .orange
        )
    }

    private func statusPill(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(0.12)))
        .foregroundStyle(tint)
    }

    private func commitSection(_ git: GitRepoInfo) -> some View {
        let hash = git.lastCommitHash ?? ""
        let message = git.lastCommitSubject ?? git.lastCommit ?? ""

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(store.localization.text("status.last.commit"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let date = git.lastCommitDate {
                    Text(store.localization.relativeDate(date))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .help(store.localization.fullDate(date))
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if !hash.isEmpty {
                    Text(hash)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }

                Text(message)
                    .font(.system(size: 12))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func tagsSection(_ tags: [GitTagSummary]) -> some View {
        let visible = Array(tags.prefix(maxVisibleTags))

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(store.localization.text("status.tags"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(store.localization.text("detail.tags.order"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)

                if tags.count > maxVisibleTags {
                    Button {
                        showAllTags = true
                    } label: {
                        HStack(spacing: 3) {
                            Text(store.localization.text("detail.tags.all"))
                                .font(.system(size: 11, weight: .medium))
                            Text("\(tags.count)")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                        }
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help(store.localization.text("detail.tags.all.hint"))
                    .popover(isPresented: $showAllTags, arrowEdge: .bottom) {
                        allTagsPopover(tags)
                    }
                }
            }

            FlowLayout(spacing: 6) {
                ForEach(visible) { tag in
                    tagPill(tag)
                }
            }
        }
    }

    private func allTagsPopover(_ tags: [GitTagSummary]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "tag.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(store.localization.text("status.tags"))
                    .font(.system(size: 12, weight: .semibold))
                Text("\(tags.count)")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
                Spacer(minLength: 0)
                Text(store.localization.text("detail.tags.order"))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(tags.enumerated()), id: \.element.id) { index, tag in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "tag.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                            Text(tag.name)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                                .textSelection(.enabled)
                            Spacer(minLength: 12)
                            if let date = tag.date {
                                Text(store.localization.fullDate(date))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .help(store.localization.relativeDate(date))
                            }
                        }
                        .padding(.vertical, 7)
                        .padding(.horizontal, 2)

                        if index < tags.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }
            .frame(maxHeight: 320)
        }
        .padding(12)
        .frame(width: 360)
    }

    private func tagPill(_ tag: GitTagSummary) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "tag.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text(tag.name)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        )
        .help(
            tag.date.map { "\(tag.name) · \(store.localization.fullDate($0))" } ?? tag.name
        )
    }

    private var notesCard: some View {
        detailCard(
            title: store.localization.text("field.notes"),
            icon: "note.text"
        ) {
            Text(entry.notes)
                .font(.system(size: 12))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var usageCard: some View {
        detailCard(
            title: store.localization.text("detail.usage"),
            icon: "clock.arrow.circlepath"
        ) {
            VStack(alignment: .leading, spacing: 8) {
                detailRow(
                    store.localization.text("detail.added"),
                    store.localization.fullDate(entry.createdAt)
                )
                if let lastOpenedAt = entry.lastOpenedAt {
                    detailRow(
                        store.localization.text("detail.last.opened"),
                        store.localization.fullDate(lastOpenedAt)
                    )
                } else {
                    detailRow(
                        store.localization.text("detail.last.opened"),
                        store.localization.text("detail.never")
                    )
                }
                detailRow(
                    store.localization.text("detail.launch.count"),
                    "\(entry.launchCount)"
                )
                detailRow(
                    store.localization.text("detail.git.page"),
                    store.localization.text(
                        entry.includeInGitPage ? "detail.shown" : "detail.hidden"
                    )
                )
            }
        }
    }

    // MARK: - Building blocks

    private func detailCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)

            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.8)
        )
    }

    private func detailRow(_ title: String, _ value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 68, alignment: .leading)

            Text(value)
                .font(
                    monospaced
                        ? .system(size: 11, design: .monospaced)
                        : .system(size: 12)
                )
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