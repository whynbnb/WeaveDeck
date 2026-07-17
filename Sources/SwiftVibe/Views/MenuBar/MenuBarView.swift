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

        Menu(store.localization.text("menu.recent")) {
            if store.recentEntries.isEmpty {
                Text(store.localization.text("menu.no.recent"))
            } else {
                ForEach(store.recentEntries) { entry in
                    Menu(entry.name) {
                        Button(store.localization.text("action.open.terminal")) {
                            store.openEntry(entry)
                        }
                        if store.isHerdrActive {
                            Button(store.localization.text("action.open.herdr")) {
                                store.openInHerdr(entry)
                            }
                        }
                        Button(store.localization.text("action.open.finder")) {
                            store.openInFinder(entry)
                        }
                    }
                }
            }
        }

        Divider()

        Button(store.localization.text("action.quit")) {
            NSApp.terminate(nil)
        }
    }
}
