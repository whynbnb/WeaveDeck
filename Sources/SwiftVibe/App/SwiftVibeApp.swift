import AppKit
import SwiftUI

@main
struct SwiftVibeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore()

    var body: some Scene {
        // Single-instance window — openWindow reuses it instead of stacking copies.
        Window(store.localization.text("app.name"), id: WindowManager.mainWindowID) {
            MainWindowView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .background(OpenWindowRegistrar())
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra("SwiftVibe", systemImage: "sparkles.rectangle.stack.fill") {
            MenuBarView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .background(OpenWindowRegistrar())
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .preferredColorScheme(store.data.settings.theme.colorScheme)
                .background(OpenWindowRegistrar())
        }
    }
}

/// Keeps a single openWindow registration for recreating the main Window after close.
private struct OpenWindowRegistrar: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear {
                WindowManager.openMainWindowAction = {
                    openWindow(id: WindowManager.mainWindowID)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .showMainWindow)) { _ in
                openWindow(id: WindowManager.mainWindowID)
            }
    }
}
