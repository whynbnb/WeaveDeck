import SwiftUI

struct CreateRemoteRepoView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let entry: PathEntry

    @State private var hostID: UUID?
    @State private var repoName: String = ""
    @State private var owner: String = ""
    @State private var isPrivate = true
    @State private var setRemote = true
    @State private var remoteName = "gitea"
    @State private var pushAfterCreate = true
    @State private var hasOrigin = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.localization.text("dialog.create.remote"))
                .font(.title3.weight(.semibold))

            Text(entry.name)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if store.data.settings.gitHosts.isEmpty {
                Text(store.localization.text("settings.githost.empty"))
                    .foregroundStyle(.secondary)
            } else {
                Picker(store.localization.text("githost.host"), selection: $hostID) {
                    ForEach(store.data.settings.gitHosts) { host in
                        Text("\(host.name) (\(host.kind.displayName))").tag(Optional(host.id))
                    }
                }
                .onChange(of: hostID) { _, newID in
                    if let host = store.data.settings.gitHosts.first(where: { $0.id == newID }) {
                        owner = host.defaultOwner
                        applyDefaultRemoteName(for: host)
                    }
                }

                TextField(store.localization.text("githost.repo.name"), text: $repoName)
                    .textFieldStyle(.roundedBorder)

                TextField(store.localization.text("githost.owner"), text: $owner)
                    .textFieldStyle(.roundedBorder)
                Text(store.localization.text("githost.owner.hint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(store.localization.text("githost.private"), isOn: $isPrivate)

                Toggle(store.localization.text("githost.set.remote"), isOn: $setRemote)

                if setRemote {
                    TextField(store.localization.text("githost.remote.name"), text: $remoteName)
                        .textFieldStyle(.roundedBorder)
                    Text(
                        hasOrigin
                            ? store.localization.text("githost.remote.hint.origin")
                            : store.localization.text("githost.remote.hint")
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Toggle(store.localization.text("githost.push.after"), isOn: $pushAfterCreate)
                    Text(store.localization.text("githost.push.after.hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Spacer()
                Button(store.localization.text("action.cancel")) { dismiss() }
                Button(store.localization.text("action.create.remote")) {
                    create()
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    selectedHost == nil
                        || repoName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || (setRemote && GitService.sanitizeRemoteName(remoteName).isEmpty)
                )
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear {
            repoName = GiteaClient.sanitizeRepoName(entry.name)
            hasOrigin = GitService.hasRemote(at: entry.path, name: "origin")
            if hostID == nil {
                hostID = store.defaultGitHost?.id ?? store.data.settings.gitHosts.first?.id
            }
            if let host = selectedHost {
                owner = host.defaultOwner
                applyDefaultRemoteName(for: host)
            }
        }
        .onChange(of: setRemote) { _, enabled in
            if !enabled { pushAfterCreate = false }
        }
    }

    private var selectedHost: GitHost? {
        guard let hostID else { return nil }
        return store.data.settings.gitHosts.first { $0.id == hostID }
    }

    private func applyDefaultRemoteName(for host: GitHost) {
        // Keep origin free for GitHub; use host kind as default remote name.
        let preferred: String
        switch host.kind {
        case .gitea: preferred = "gitea"
        case .forgejo: preferred = "forgejo"
        }
        if hasOrigin {
            remoteName = preferred
        } else if remoteName.isEmpty || remoteName == "origin" || remoteName == "gitea" || remoteName == "forgejo" {
            // No origin yet: still prefer kind name so GitHub can take origin later.
            remoteName = preferred
        }
    }

    private func create() {
        guard let host = selectedHost else { return }
        let ownerValue = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        store.createRemoteRepository(
            for: entry,
            host: host,
            repoName: repoName,
            owner: ownerValue.isEmpty ? nil : ownerValue,
            isPrivate: isPrivate,
            setRemote: setRemote,
            remoteName: remoteName,
            pushAfterCreate: setRemote && pushAfterCreate
        )
        dismiss()
    }
}
