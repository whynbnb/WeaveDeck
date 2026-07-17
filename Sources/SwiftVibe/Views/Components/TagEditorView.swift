import SwiftUI

/// Chip-style tag editor: add via field + button / Return, remove via ×, suggest existing tags.
struct TagEditorView: View {
    @Binding var tags: [String]
    var suggestions: [String] = []
    var placeholder: String = ""
    var addTitle: String = "Add"

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    private var availableSuggestions: [String] {
        let existing = Set(tags.map { $0.lowercased() })
        let q = draft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return suggestions.filter { tag in
            let lower = tag.lowercased()
            guard !existing.contains(lower) else { return false }
            if q.isEmpty { return true }
            return lower.contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        TagChip(text: tag, removable: true) {
                            remove(tag)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                TextField(placeholder, text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .focused($isFocused)
                    .onSubmit { addDraft() }

                Button(addTitle) {
                    addDraft()
                }
                .disabled(!canAdd)
            }

            if !availableSuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(availableSuggestions.prefix(12), id: \.self) { tag in
                            Button {
                                append(tag)
                            } label: {
                                TagChip(text: tag, removable: false, style: .suggestion)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var canAdd: Bool {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return false }
        guard PathKind(rawValue: value.lowercased()) == nil else { return false }
        return !tags.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
    }

    private func addDraft() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAdd else { return }
        append(value)
        draft = ""
        isFocused = true
    }

    private func append(_ value: String) {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        guard PathKind(rawValue: cleaned.lowercased()) == nil else { return }
        guard !tags.contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame }) else { return }
        tags.append(cleaned)
    }

    private func remove(_ tag: String) {
        tags.removeAll { $0 == tag }
    }
}

struct TagChip: View {
    enum Style {
        case normal
        case suggestion
    }

    let text: String
    var removable: Bool = false
    var style: Style = .normal
    var onRemove: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                .font(.caption.weight(.medium))
                .lineLimit(1)

            if removable {
                Button {
                    onRemove?()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(background)
        .foregroundStyle(foreground)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(border, lineWidth: style == .suggestion ? 1 : 0)
        )
    }

    private var background: Color {
        switch style {
        case .normal: return Color.accentColor.opacity(0.14)
        case .suggestion: return Color.clear
        }
    }

    private var foreground: Color {
        switch style {
        case .normal: return Color.accentColor
        case .suggestion: return Color.secondary
        }
    }

    private var border: Color {
        Color.secondary.opacity(0.35)
    }
}

/// Simple wrapping layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        let maxWidth = proposal.width ?? .infinity
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            width = max(width, x - spacing)
        }

        let height = y + rowHeight
        return (CGSize(width: width, height: height), frames)
    }
}
