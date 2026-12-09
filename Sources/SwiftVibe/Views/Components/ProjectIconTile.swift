import SwiftUI

/// Deterministic, softly tinted tile that gives each project a visual identity
/// without tying it to a file type. The color is derived from the seed (usually
/// the project path) so it stays stable across launches.
struct ProjectIconTile: View {
    let seed: String
    var size: CGFloat = 28
    var systemImage: String = "folder.fill"

    private static let palette: [Color] = [
        .blue, .indigo, .purple, .pink, .orange, .teal, .green, .cyan
    ]

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(tint.opacity(0.16))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(tint.opacity(0.16), lineWidth: 0.8)
            )
            .overlay(
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(tint)
            )
            .frame(width: size, height: size)
    }

    private var tint: Color {
        guard !seed.isEmpty else { return .gray }
        let hash = seed.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let index = hash % Self.palette.count
        return Self.palette[abs(index)]
    }

    private var cornerRadius: CGFloat {
        size >= 40 ? 12 : 8
    }
}
