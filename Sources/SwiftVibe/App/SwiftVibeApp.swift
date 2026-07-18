import AppKit
import SwiftUI

@main
struct SwiftVibeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore()

    var body: some Scene {
        Window("SwiftVibe", id: WindowManager.mainWindowID) {
            MainWindowView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .background(OpenWindowRegistrar())
                .onAppear {
                    StatusItemController.shared.install(store: store)
                }
                .onReceive(store.$data.map(\.settings.showMenuBarIcon).removeDuplicates()) { visible in
                    StatusItemController.shared.setVisible(visible)
                }
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        // AppKit NSStatusItem handles the menu bar icon + menu (system alignment).
        // Avoid SwiftUI MenuBarExtra here — unstable menu styling on macOS 26/27.

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .preferredColorScheme(store.data.settings.theme.colorScheme)
                .background(OpenWindowRegistrar())
                .onAppear {
                    StatusItemController.shared.install(store: store)
                }
        }
    }
}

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
    }
}
