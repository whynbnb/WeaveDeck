import AppKit
import SwiftUI

/// MenuBarExtra content for macOS 26/27.
/// Do NOT use `.environmentObject` here — it can stack-overflow in menu styling.
struct MenuBarView: View {
    @ObservedObject var store: AppStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let recent = store.recentlyAddedEntries
        let frequent = store.frequentLaunchEntries

        Button(store.localization.text("action.show.window")) {
            showMainWindow()
        }

        if recent.isEmpty {
            Text(store.localization.text("menu.no.recent"))
        } else {
            ForEach(recent) { entry in
                Button(entry.name) { launch(entry) }
            }
        }

        if frequent.isEmpty {
            Text(store.localization.text("menu.no.frequent"))
        } else {
            ForEach(frequent) { entry in
                Button("\(entry.name) (\(entry.launchCount))") { launch(entry) }
            }
        }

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
        WindowManager.openMainWindowAction = {
            openWindow(id: WindowManager.mainWindowID)
        }
        WindowManager.showMainWindow()
    }

    private func launch(_ entry: PathEntry) {
        if store.isHerdrActive {
            store.openInHerdr(entry)
        } else {
            store.openEntry(entry)
        }
    }
}
