import AppKit
import SwiftUI

/// Flat tile board for local git status + Gitea/Forgejo API sync.
/// GitHub (local origin) and Gitea/Forgejo (hosts) are parallel, not exclusive.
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
                                onPushRemote: {
                                    store.pushToRemote(for: entry)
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
        // Base: only real git repos that opted into the Git page (workspaces default off).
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
                return info?.provider == .gitea
                    || info?.provider == .forgejo
                    || info?.matchedHostID != nil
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
    let onPushRemote: () -> Void
    let onOpenLibrary: () -> Void
    let onOpenRemoteWeb: (String) -> Void

    private var isRepo: Bool {
        info?.isRepository == true || entry.isGitRepository
    }

    /// GitHub origin and Gitea hosts can both apply to one path.
    private var badges: [String] {
        var keys: [String] = []
        if !isRepo {
            keys.append("git.provider.none")
        } else if let provider = info?.provider {
            switch provider {
            case .github:
                keys.append("git.provider.github")
            case .gitea:
                keys.append("git.provider.gitea")
            case .forgejo:
                keys.append("git.provider.forgejo")
            case .other:
                keys.append("git.provider.other")
            case .none:
                keys.append("git.provider.none")
            }
        } else {
            keys.append("git.provider.none")
        }
        // Parallel: show Gitea/Forgejo host availability even when origin is GitHub.
        if store.hasGitHosts, info?.provider == .github || info?.matchedHostID == nil && isRepo {
            if !keys.contains("git.provider.gitea") && !keys.contains("git.provider.forgejo") {
                // Indicate hosts are available for create/sync, not exclusive with GitHub.
                keys.append("git.provider.hosts")
            }
        }
        return keys
    }

    private var canSyncAPI: Bool {
        guard let info else { return false }
        return info.matchedHostID != nil || info.provider == .gitea || info.provider == .forgejo
    }

    /// A host-matching remote (origin or gitea/forgejo) is already configured.
    private var isLinkedToHost: Bool {
        guard let info else { return false }
        return info.matchedHostID != nil
            && !(info.hostRemoteURL?.isEmpty ?? true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 10)

            Divider()

            // Fixed middle band so short/tall content still lines up across the grid.
            VStack(alignment: .leading, spacing: 8) {
                if !isRepo {
                    Text(store.localization.text("git.card.not.repo"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if store.hasGitHosts {
                        Text(store.localization.text("git.card.can.create"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    localSection
                    remoteHints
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
            Image(systemName: entry.kind.systemImage)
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
                (info?.lastCommit?.isEmpty == false ? info!.lastCommit! : "—")
            )
            if let t = info?.lastLocalSync {
                Text("\(store.localization.text("git.card.local.sync")) · \(t.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var remoteHints: some View {
        if let info {
            if info.provider == .github {
                Text(store.localization.text("git.card.github.manual"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            if canSyncAPI || info.matchedHostID != nil || info.provider == .gitea || info.provider == .forgejo {
                apiBlock(info)
                    .padding(.top, 4)
            } else if store.hasGitHosts {
                Text(store.localization.text("git.card.hosts.available"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func apiBlock(_ info: AppStore.GitInfo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.localization.text("git.card.api"))
                .font(.caption.weight(.semibold))
            if info.isSyncing {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(store.localization.text("git.card.syncing"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if let err = info.apiError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            } else if let full = info.apiFullName {
                row(store.localization.text("git.card.remote.name"), full)
                if let branch = info.apiDefaultBranch {
                    row(store.localization.text("git.card.remote.branch"), branch)
                }
                let vis = (info.apiPrivate == true)
                    ? store.localization.text("githost.private")
                    : store.localization.text("git.card.public")
                row(store.localization.text("git.card.visibility"), vis)
                if let html = info.apiHTMLURL, !html.isEmpty {
                    Button(store.localization.text("git.action.open.web")) {
                        onOpenRemoteWeb(html)
                    }
                    .controlSize(.small)
                }
            } else {
                Text(store.localization.text("git.card.api.idle"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button(store.localization.text("git.action.open.library"), action: onOpenLibrary)
                .controlSize(.small)
            Button(store.localization.text("git.action.refresh.local"), action: onRefreshLocal)
                .controlSize(.small)
            if canSyncAPI {
                Button(store.localization.text("git.action.sync.one"), action: onSyncAPI)
                    .controlSize(.small)
            }
            Spacer(minLength: 4)
            // Already linked → push (no re-create). Otherwise → create remote repo.
            if store.hasGitHosts {
                if isLinkedToHost {
                    Button(store.localization.text("git.action.push.remote"), action: onPushRemote)
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(store.localization.text("action.create.remote"), action: onCreateRemote)
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                }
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
