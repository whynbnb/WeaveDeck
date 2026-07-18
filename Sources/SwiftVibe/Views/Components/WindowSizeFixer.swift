import AppKit
import SwiftUI

/// Forces the hosting NSWindow content size (Settings scene ignores SwiftUI ideal frame).
struct WindowSizeFixer: NSViewRepresentable {
    var width: CGFloat
    var height: CGFloat
    var minWidth: CGFloat
    var minHeight: CGFloat

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.isHidden = true
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            apply(to: nsView.window)
        }
    }

    private func apply(to window: NSWindow?) {
        guard let window else { return }
        window.contentMinSize = NSSize(width: minWidth, height: minHeight)
        window.contentMaxSize = NSSize(width: 10_000, height: 10_000)

        let current = window.contentLayoutRect.size
        let target = NSSize(width: width, height: height)
        if abs(current.width - target.width) > 1 || abs(current.height - target.height) > 1 {
            window.setContentSize(target)
        }
    }
}
