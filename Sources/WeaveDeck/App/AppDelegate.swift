import AppKit

/// Owns the shared AppStore and installs the status item at true app launch.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Single source of truth for the whole process.
    let store = AppStore()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Regular app (Dock + status item). Keep this early.
        NSApp.setActivationPolicy(.regular)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Install status item once, at launch — not when a window appears.
        StatusItemController.shared.install(store: store)
        StatusItemController.shared.setVisible(store.data.settings.showMenuBarIcon)
        // Warm herdr status cache (async; menu never blocks on CLI).
        if store.isHerdrActive {
            store.startHerdrPolling()
            store.refreshHerdrSessions(force: true)
        }

        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stopHerdrPolling()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowManager.showMainWindow()
        return true
    }
}
