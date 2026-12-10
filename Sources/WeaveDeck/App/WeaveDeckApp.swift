import AppKit
import SwiftUI

@main
struct WeaveDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    /// Same store instance as AppDelegate (status item + UI share state).
    private var store: AppStore { appDelegate.store }

    var body: some Scene {
        Window("WeaveDeck", id: WindowManager.mainWindowID) {
            MainWindowView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .background(OpenWindowRegistrar())
                .onReceive(store.$data.map(\.settings.showMenuBarIcon).removeDuplicates()) { visible in
                    StatusItemController.shared.setVisible(visible)
                }
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(store.localization)
                .preferredColorScheme(store.data.settings.theme.colorScheme)
                .background(OpenWindowRegistrar())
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
