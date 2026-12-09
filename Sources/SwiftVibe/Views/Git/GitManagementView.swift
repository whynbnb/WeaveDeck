import AppKit
import SwiftUI

/// Flat tile board for local git status + Gitea/Forgejo API sync.
/// A repo can have multiple host remotes — each is shown + pushed independently.
struct GitManagementView: View {
    @EnvironmentObject private var store: AppStore
    @State private var createRemoteFor: PathEntry?
    @State private var filter: GitFilter = .all

    private enum GitFilter: String, CaseIterable, Identifiable {
        case all
        case repos
        case dirty
        case github
        case gitea
        case noRemote

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .all: return "git.filter.all"
            case .repos: return "git.filter.repos"
            case .dirty: return "git.filter.dirty"
            case .github: return "git.filter.github"
            case .gitea: return "git.filter.gitea"
            case .noRemote: return "git.filter.noremote"
            }
        }
    }

    private let cardMinHeight: CGFloat = 268

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            if visibleEntries.isEmpty {
                EmptyStateView(
                    systemImage: "arrow.triangle.branch",
                    message: store.localization.text("git.page.empty")
                )
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [
                            GridItem(.adaptive(minimum: 340, maximum: 520), spacing: 14, alignment: .top)
                        ],
                        alignment: .leading,
                        spacing: 14
                    ) {
                        ForEach(visibleEntries) { entry in
                            GitRepoCard(
                                entry: entry,
                                info: store.gitInfoCache[entry.id],
                                minHeight: cardMinHeight,
                                onRefreshLocal: {
                                    store.refreshGitInfo(for: entry, includeAPI: false)
                                },
                                onSyncAPI: {
                                    store.syncRemoteAPIStatus(for: entry)
                                },
                                onCreateRemote: {
                                    createRemoteFor = entry
                                },
                                onPushRemote: { hostID in
                                    store.pushToRemote(for: entry, hostID: hostID)
                                },
                                onOpenLibrary: {
                                    store.openInLibrary(entry.id)
                                },
                                onOpenRemoteWeb: { urlString in
                                    if let url = URL(string: urlString) {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                            )
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .sheet(item: $createRemoteFor) { entry in
            CreateRemoteRepoView(entry: entry)
                .environmentObject(store)
        }
        .onAppear {
            if store.gitInfoCache.isEmpty {
                store.refreshAllGitInfo(includeAPI: store.hasGitHosts)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Text(store.localization.text("git.page.title"))
                .font(.headline)

            Picker("", selection: $filter) {
                ForEach(GitFilter.allCases) { f in
                    Text(store.localization.text(f.titleKey)).tag(f)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 160)

            Spacer()

            if store.isRefreshingAllGit {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                store.refreshAllGitInfo(includeAPI: false)
            } label: {
                Label(
                    store.localization.text("git.action.refresh.local"),
                    systemImage: "arrow.clockwise"
                )
            }
            .disabled(store.isRefreshingAllGit)

            Button {
                store.refreshAllGitInfo(includeAPI: true)
            } label: {
                Label(
                    store.localization.text("git.action.sync.api"),
                    systemImage: "arrow.triangle.2.circlepath"
                )
            }
            .disabled(store.isRefreshingAllGit || !store.hasGitHosts)
            .help(store.localization.text("git.action.sync.api.hint"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var visibleEntries: [PathEntry] {
        let base = store.gitPageEntries
        return base.filter { entry in
            let info = store.gitInfoCache[entry.id]
            switch filter {
            case .all, .repos:
                return true
            case .dirty:
                return (info?.dirtyCount ?? 0) > 0
            case .github:
                return info?.provider == .github
            case .gitea:
                return !(info?.hostLinks.isEmpty ?? true)
            case .noRemote:
                return info?.remote == nil || info?.remote?.isEmpty == true
            }
        }
    }
}

private struct GitRepoCard: View {
    @EnvironmentObject private var store: AppStore
    let entry: PathEntry
    let info: AppStore.GitInfo?
    let minHeight: CGFloat
    let onRefreshLocal: () -> Void
    let onSyncAPI: () -> Void
    let onCreateRemote: () -> Void
    let onPushRemote: (UUID) -> Void
    let onOpenLibrary: () -> Void
    let onOpenRemoteWeb: (String) -> Void

    private var isRepo: Bool {
        info?.isRepository == true || entry.isGitRepository
    }

    private var lastCommitText: String {
        guard let info, let lastCommit = info.lastCommit, !lastCommit.isEmpty else {
            return "—"
        }
        guard let date = info.lastCommitDate else { return lastCommit }
        return "\(lastCommit) · \(store.localization.relativeDate(date))"
    }

    private var badges: [String] {
        var keys: [String] = []
        if !isRepo {
            keys.append("git.provider.none")
        } else if let provider = info?.provider {
            switch provider {
            case .github: keys.append("git.provider.github")
            case .gitea: keys.append("git.provider.gitea")
            case .forgejo: keys.append("git.provider.forgejo")
            case .other: keys.append("git.provider.other")
            case .none: keys.append("git.provider.none")
            }
        } else {
            keys.append("git.provider.none")
        }
        return keys
    }

    private var hasHostLinks: Bool {
        !(info?.hostLinks.isEmpty ?? true)
    }

    /// Gitea/Forgejo hosts this repo doesn't yet have a remote for.
    private var unlinkedHosts: [GitHost] {
        let linkedIDs = Set(info?.hostLinks.map(\.hostID) ?? [])
        return store.data.settings.gitHosts.filter { !linkedIDs.contains($0.id) }
    }

    private func hostName(for link: AppStore.HostLink) -> String {
        store.data.settings.gitHosts.first { $0.id == link.hostID }?.name ?? "?"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 10)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                if !isRepo {
                    Text(store.localization.text("git.card.not.repo"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    localSection
                    remoteSection
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
            .padding(.vertical, 10)

            Divider()

            actions
                .padding(.top, 10)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "folder")
                .foregroundStyle(Color.accentColor)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Text(entry.displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                ForEach(badges, id: \.self) { key in
                    Text(store.localization.text(key))
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(Capsule())
                }
            }
        }
    }

    private var localSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            row(store.localization.text("status.branch"), info?.branch ?? "—")
            row(store.localization.text("status.working.tree"), info?.status ?? "—")
            if let remote = info?.remote, !remote.isEmpty {
                row(store.localization.text("status.remote"), remote)
            } else {
                row(store.localization.text("status.remote"), store.localization.text("git.card.no.origin"))
            }
            row(
                store.localization.text("status.last.commit"),
                lastCommitText
            )
            if let t = info?.lastLocalSync {
                Text("\(store.localization.text("git.card.local.sync")) · \(t.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var remoteSection: some View {
        if let info {
            if info.provider == .github {
                Text(store.localization.text("git.card.github.manual"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            // One block per host-matching remote — each independently synced/pushed.
            ForEach(info.hostLinks) { link in
                hostLinkBlock(link)
                    .padding(.top, 4)
            }
            // Hint when there are unlinked hosts available for create.
            if !unlinkedHosts.isEmpty {
                Text(store.localization.text("git.card.hosts.available"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func hostLinkBlock(_ link: AppStore.HostLink) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(hostName(for: link))
                    .font(.caption.weight(.semibold))
                Text("·")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(link.remoteName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button {
                    onPushRemote(link.hostID)
                } label: {
                    Label(store.localization.text("git.action.push.remote"), systemImage: "arrow.up")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
                .help(store.localization.text("git.action.push.remote"))
            }

            if link.isSyncing {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(store.localization.text("git.card.syncing"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if let err = link.apiError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            } else if let full = link.apiFullName {
                row(store.localization.text("git.card.remote.name"), full)
                if let branch = link.apiDefaultBranch {
                    row(store.localization.text("git.card.remote.branch"), branch)
                }
                let vis = (link.apiPrivate == true)
                    ? store.localization.text("githost.private")
                    : store.localization.text("git.card.public")
                row(store.localization.text("git.card.visibility"), vis)
                if let html = link.apiHTMLURL, !html.isEmpty {
                    Button(store.localization.text("git.action.open.web")) {
                        onOpenRemoteWeb(html)
                    }
                    .controlSize(.mini)
                }
            } else {
                Text(store.localization.text("git.card.api.idle"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.secondary.opacity(0.06))
        )
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button(store.localization.text("git.action.open.library"), action: onOpenLibrary)
                .controlSize(.small)
            Button(store.localization.text("git.action.refresh.local"), action: onRefreshLocal)
                .controlSize(.small)
            if hasHostLinks {
                Button(store.localization.text("git.action.sync.one"), action: onSyncAPI)
                    .controlSize(.small)
            }
            Spacer(minLength: 4)
            // Create only when there are Gitea/Forgejo hosts not yet linked.
            if !unlinkedHosts.isEmpty {
                Button(store.localization.text("action.create.remote"), action: onCreateRemote)
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.caption)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
