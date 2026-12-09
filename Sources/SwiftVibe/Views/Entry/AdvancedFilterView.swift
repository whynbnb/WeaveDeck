import SwiftUI

/// Popover content for multi-criteria filtering.
struct AdvancedFilterView: View {
    @EnvironmentObject private var store: AppStore

    private var favoriteBinding: Binding<Bool> {
        Binding(
            get: { store.entryFilter.favoriteOnly },
            set: { store.entryFilter.favoriteOnly = $0 }
        )
    }

    private var remoteBinding: Binding<EntryFilter.Remote> {
        Binding(
            get: { store.entryFilter.remote },
            set: { store.entryFilter.remote = $0 }
        )
    }

    private var workTreeBinding: Binding<EntryFilter.WorkTree> {
        Binding(
            get: { store.entryFilter.workTree },
            set: { store.entryFilter.workTree = $0 }
        )
    }

    private var pathBinding: Binding<EntryFilter.PathState> {
        Binding(
            get: { store.entryFilter.pathState },
            set: { store.entryFilter.pathState = $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(store.localization.text("filter.advanced"))
                    .font(.headline)
                Spacer()
                Button(store.localization.text("filter.reset")) {
                    store.resetEntryFilter()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(
                    store.entryFilter.isActive ? Color.accentColor : Color.secondary
                )
                .disabled(!store.entryFilter.isActive)
            }

            Toggle(
                store.localization.text("filter.favorite.only"),
                isOn: favoriteBinding
            )
            .toggleStyle(.switch)

            Divider()

            VStack(alignment: .leading, spacing: 7) {
                Text(store.localization.text("filter.tags"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if store.tagCounts.isEmpty {
                    Text(store.localization.text("filter.tags.empty"))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 74), spacing: 6)],
                        alignment: .leading,
                        spacing: 6
                    ) {
                        ForEach(store.tagCounts, id: \.tag) { item in
                            tagButton(item.tag)
                        }
                    }
                }
            }

            Divider()

            pickerSection(
                title: store.localization.text("filter.remote"),
                selection: remoteBinding,
                options: EntryFilter.Remote.allCases
            ) { option in
                Text(store.localization.text(option.titleKey))
            }

            pickerSection(
                title: store.localization.text("filter.worktree"),
                selection: workTreeBinding,
                options: EntryFilter.WorkTree.allCases
            ) { option in
                Text(store.localization.text(option.titleKey))
            }

            pickerSection(
                title: store.localization.text("filter.path"),
                selection: pathBinding,
                options: EntryFilter.PathState.allCases
            ) { option in
                Text(store.localization.text(option.titleKey))
            }

            if store.entryFilter.needsGitInfo && store.isRefreshingAllGit {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.localization.text("filter.git.loading"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .frame(width: 380)
    }

    private func tagButton(_ tag: String) -> some View {
        let isSelected = store.entryFilter.tags.contains {
            $0.caseInsensitiveCompare(tag) == .orderedSame
        }

        return Button {
            if let index = store.entryFilter.tags.firstIndex(where: {
                $0.caseInsensitiveCompare(tag) == .orderedSame
            }) {
                store.entryFilter.tags.remove(at: index)
            } else {
                store.entryFilter.tags.insert(tag)
            }
        } label: {
            Text(tag)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(
                    isSelected ? Color.accentColor : Color.secondary.opacity(0.14),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private func pickerSection<Option: Hashable & Identifiable>(
        title: String,
        selection: Binding<Option>,
        options: [Option],
        @ViewBuilder label: @escaping (Option) -> Text
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("", selection: selection) {
                ForEach(options) { option in
                    label(option).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }
}
