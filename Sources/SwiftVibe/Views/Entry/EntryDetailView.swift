import SwiftUI

struct EntryDetailView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        if let entry = store.selectedEntry {
            EntryDetailContent(entry: entry)
        } else {
            EmptyStateView(
                systemImage: "sidebar.left",
                message: store.localization.text("empty.entries")
            )
        }
    }
}

private struct EntryDetailContent: View {
    @EnvironmentObject private var store: AppStore
    let entry: PathEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(entry.name)
                                .font(.largeTitle.weight(.bold))
                            KindTag(kind: entry.kind, L: store.localization)
                        }
                        if !entry.path.isEmpty {
                            Text(entry.displayPath)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        if !entry.tags.isEmpty {
                            FlowTags(tags: entry.tags)
                        }
                    }
                    Spacer()
                    HStack {
                        Button {
                            store.openInFinder(entry)
                        } label: {
                            Label(store.localization.text("action.open.finder"), systemImage: "folder")
                        }
                        .disabled(entry.path.isEmpty)

                        Button {
                            store.openEntry(entry)
                        } label: {
                            Label(store.localization.text("action.open.terminal"), systemImage: "terminal")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(entry.path.isEmpty)
                    }
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        infoRow(store.localization.text("field.kind"), value: store.localization.text(entry.kind.displayKey))
                        if !entry.path.isEmpty {
                            infoRow(
                                store.localization.text("status.git"),
                                value: entry.isGitRepository
                                    ? "Yes"
                                    : store.localization.text("status.not.git")
                            )
                            if let branch = store.gitInfoCache[entry.id]?.branch {
                                infoRow(store.localization.text("status.branch"), value: branch)
                            }
                            if let status = store.gitInfoCache[entry.id]?.status {
                                infoRow("Status", value: status)
                            }
                        }
                        if !entry.notes.isEmpty {
                            infoRow(store.localization.text("field.notes"), value: entry.notes)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }
            }
            .padding(24)
        }
        .task(id: entry.id) {
            store.refreshGitInfo(for: entry)
        }
    }

    private func infoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 100, alignment: .leading)
            Text(value)
                .textSelection(.enabled)
            Spacer()
        }
        .font(.system(size: 13))
    }
}

private struct FlowTags: View {
    let tags: [String]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(Capsule())
            }
        }
    }
}
