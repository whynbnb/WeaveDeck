import AppKit
import Foundation

extension Notification.Name {
    static let showMainWindow = Notification.Name("SwiftVibe.showMainWindow")
}

@MainActor
enum WindowManager {
    static let mainWindowID = "main"

    private static var isOpening = false

    /// Registered by a SwiftUI view that owns `openWindow`.
    static var openMainWindowAction: (() -> Void)?

    /// Show existing main window, or open the single-instance Window scene once.
    static func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if let window = findMainWindow() {
            present(window)
            return
        }

        // Avoid stacked openWindow calls.
        guard !isOpening else { return }
        isOpening = true

        openMainWindowAction?()
        NotificationCenter.default.post(name: .showMainWindow, object: nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            isOpening = false
            if let window = findMainWindow() {
                present(window)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    static func findMainWindow() -> NSWindow? {
        let windows = NSApp.windows.filter(isMainContentWindow)
        return windows.first(where: \.isVisible)
            ?? windows.first(where: \.isMiniaturized)
            ?? windows.first
    }

    private static func present(_ window: NSWindow) {
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func isMainContentWindow(_ window: NSWindow) -> Bool {
        guard window.canBecomeKey else { return false }

        let className = String(describing: type(of: window))
        if className.contains("StatusBar")
            || className.contains("MenuBarExtra")
            || className.contains("NSPopupMenu")
            || className.contains("NSStatusBar")
        {
            return false
        }

        if window.styleMask.contains(.utilityWindow)
            || window.styleMask.contains(.nonactivatingPanel)
        {
            return false
        }

        // Settings and other small panels.
        let size = window.frame.size
        if size.width < 500 || size.height < 400 {
            return false
        }

        return window.styleMask.contains(.titled)
    }
}
