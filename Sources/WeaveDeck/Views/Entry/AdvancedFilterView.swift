import SwiftUI

/// Popover content for multi-criteria filtering.
struct AdvancedFilterView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(
                    store.localization.text("filter.advanced"),
                    systemImage: "line.3.horizontal.decrease.circle.fill"
                )
                .font(.system(size: 13, weight: .semibold))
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
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    favoritesToggle
                    customTagsSection

                    Divider()

                    pickerSection(
                        title: store.localization.text("filter.remote"),
                        selection: remoteBinding,
                        options: EntryFilter.Remote.allCases
                    ) { Text(store.localization.text($0.titleKey)) }

                    pickerSection(
                        title: store.localization.text("filter.worktree"),
                        selection: workTreeBinding,
                        options: EntryFilter.WorkTree.allCases
                    ) { Text(store.localization.text($0.titleKey)) }

                    pickerSection(
                        title: store.localization.text("filter.path"),
                        selection: pathBinding,
                        options: EntryFilter.PathState.allCases
                    ) { Text(store.localization.text($0.titleKey)) }

                    Divider()

                    pickerSection(
                        title: store.localization.text("filter.gittags"),
                        selection: gitTagBinding,
                        options: EntryFilter.GitTagState.allCases
                    ) { Text(store.localization.text($0.titleKey)) }

                    pickerSection(
                        title: store.localization.text("filter.provider"),
                        selection: providerBinding,
                        options: EntryFilter.Provider.allCases
                    ) { Text(store.localization.text($0.titleKey)) }

                    pickerSection(
                        title: store.localization.text("filter.recent"),
                        selection: recentBinding,
                        options: EntryFilter.Recent.allCases
                    ) { Text(store.localization.text($0.titleKey)) }
                }
                .padding(14)
            }

            Divider()

            HStack(spacing: 8) {
                if store.entryFilter.needsGitInfo && store.isRefreshingAllGit {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.localization.text("filter.git.loading"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(store.filteredEntries.count) \(store.localization.text("filter.results"))")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Button(store.localization.text("filter.done")) {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(width: 440, height: 580)
    }

    // MARK: - Sections

    private var favoritesToggle: some View {
        Toggle(isOn: favoriteBinding) {
            HStack(spacing: 7) {
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.yellow)
                Text(store.localization.text("filter.favorite.only"))
                    .font(.system(size: 12))
                Spacer()
                Text("\(store.favoriteEntries.count)")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
    }

    private var customTagsSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(store.localization.text("filter.tags"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            if store.tagCounts.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.localization.text("filter.tags.empty"))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Text(store.localization.text("filter.tags.empty.hint"))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 76), spacing: 6)],
                    alignment: .leading,
                    spacing: 6
                ) {
                    ForEach(store.tagCounts, id: \.tag) { item in
                        tagButton(item.tag)
                    }
                }
            }
        }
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
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 8)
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
                .font(.system(size: 11, weight: .medium))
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

    // MARK: - Bindings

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

    private var gitTagBinding: Binding<EntryFilter.GitTagState> {
        Binding(
            get: { store.entryFilter.gitTagState },
            set: { store.entryFilter.gitTagState = $0 }
        )
    }

    private var providerBinding: Binding<EntryFilter.Provider> {
        Binding(
            get: { store.entryFilter.provider },
            set: { store.entryFilter.provider = $0 }
        )
    }

    private var recentBinding: Binding<EntryFilter.Recent> {
        Binding(
            get: { store.entryFilter.recent },
            set: { store.entryFilter.recent = $0 }
        )
    }
}
