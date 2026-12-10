import AppKit
import Foundation

extension Notification.Name {
    static let showMainWindow = Notification.Name("WeaveDeck.showMainWindow")
}

@MainActor
enum WindowManager {
    static let mainWindowID = "main"
    static let aboutWindowID = "about"

    private static var isOpening = false

    /// Set by a SwiftUI view that has `openWindow`.
    static var openMainWindowAction: (() -> Void)?

    /// Bring existing main window forward, or open the single `Window` scene once.
    static func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if let window = findMainWindow() {
            present(window)
            return
        }

        guard !isOpening else { return }
        isOpening = true

        openMainWindowAction?()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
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

        let size = window.frame.size
        if size.width < 500 || size.height < 400 {
            return false
        }

        return window.styleMask.contains(.titled)
    }
}
