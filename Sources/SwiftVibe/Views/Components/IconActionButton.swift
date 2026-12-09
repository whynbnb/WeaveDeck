import SwiftUI

/// Compact icon button with a subtle hover highlight, used in list rows and
/// the detail header.
struct IconActionButton: View {
    let systemImage: String
    var help: String = ""
    var tint: Color = .primary
    var size: CGFloat = 28
    var isEnabled: Bool = true
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.46, weight: .medium))
                .foregroundStyle(isEnabled ? tint : Color.secondary.opacity(0.5))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .fill(Color.primary.opacity(isHovering && isEnabled ? 0.08 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .help(help)
    }
}
