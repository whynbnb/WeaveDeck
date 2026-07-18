import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        Button(store.localization.text("action.show.window")) {
            NSApp.activate(ignoringOtherApps: true)
            for window in NSApp.windows where window.canBecomeKey {
                window.makeKeyAndOrderFront(nil)
                break
            }
        }

        Divider()

        // Flat list: 5 recently added
        Text(store.localization.text("menu.recent.added"))
            .font(.caption)
            .foregroundStyle(.secondary)

        if store.recentlyAddedEntries.isEmpty {
            Text(store.localization.text("menu.no.recent"))
                .foregroundStyle(.secondary)
        } else {
            ForEach(store.recentlyAddedEntries) { entry in
                flatEntryButton(entry)
            }
        }

        Divider()

        // Flat list: 5 most launched (terminal + herdr)
        Text(store.localization.text("menu.frequent"))
            .font(.caption)
            .foregroundStyle(.secondary)

        if store.frequentLaunchEntries.isEmpty {
            Text(store.localization.text("menu.no.frequent"))
                .foregroundStyle(.secondary)
        } else {
            ForEach(store.frequentLaunchEntries) { entry in
                flatEntryButton(entry, showCount: true)
            }
        }

        Divider()

        Button(store.localization.text("action.quit")) {
            NSApp.terminate(nil)
        }
    }

    @ViewBuilder
    private func flatEntryButton(_ entry: PathEntry, showCount: Bool = false) -> some View {
        Button {
            // Prefer herdr when active, otherwise terminal.
            if store.isHerdrActive {
                store.openInHerdr(entry)
            } else {
                store.openEntry(entry)
            }
        } label: {
            if showCount {
                Text("\(entry.name)  (\(entry.launchCount))")
            } else {
                Text(entry.name)
            }
        }
    }
}
