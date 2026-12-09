import SwiftUI

/// Small popover for choosing the list sort and its direction.
struct SortOptionsView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.localization.text("filter.sort.title"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 2) {
                ForEach(EntryFilter.Sort.allCases) { sort in
                    sortRow(sort)
                }

                if store.entryFilter.sort == .activity {
                    Text(
                        store.localization.text(
                            store.data.entries.contains { $0.lastOpenedAt != nil }
                                ? "filter.sort.recent.hint"
                                : "filter.sort.recent.empty"
                        )
                    )
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
                }
            }

            Divider()

            Toggle(isOn: ascendingBinding) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.localization.text("filter.sort.ascending"))
                        .font(.system(size: 12))
                    Text(store.localization.text("filter.sort.ascending.hint"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
        }
        .padding(12)
        .frame(width: 236)
    }

    private func sortRow(_ sort: EntryFilter.Sort) -> some View {
        let isSelected = store.entryFilter.sort == sort

        return Button {
            store.entryFilter.applySort(sort)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark" : "arrow.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.clear)
                    .frame(width: 12)
                Text(store.localization.text(sort.titleKey))
                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
            )
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private var ascendingBinding: Binding<Bool> {
        Binding(
            get: { store.entryFilter.sortAscending },
            set: { store.entryFilter.sortAscending = $0 }
        )
    }
}
