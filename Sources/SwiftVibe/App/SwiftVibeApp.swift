import SwiftUI

@main
struct SwiftVibeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            MainWindowView()
                .environmentObject(store)
                .environmentObject(store.localization)
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra("SwiftVibe", systemImage: "sparkles.rectangle.stack.fill") {
            MenuBarView()
                .environmentObject(store)
                .environmentObject(store.localization)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .frame(minWidth: 560, minHeight: 420)
                .preferredColorScheme(store.data.settings.theme.colorScheme)
        }
    }
}
