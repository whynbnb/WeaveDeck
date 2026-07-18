import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(store.localization.text("action.show.window")) {
            showMainWindow()
        }

        Divider()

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
        .onAppear {
            WindowManager.openMainWindowAction = {
                openWindow(id: WindowManager.mainWindowID)
            }
        }
    }

    private func showMainWindow() {
        // Always go through one path to avoid stacked openWindow calls.
        WindowManager.openMainWindowAction = {
            openWindow(id: WindowManager.mainWindowID)
        }
        WindowManager.showMainWindow()
    }

    @ViewBuilder
    private func flatEntryButton(_ entry: PathEntry, showCount: Bool = false) -> some View {
        Button {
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
