import AppKit
import SwiftUI

/// Floating, non-modal console for push/create operations: live progress +
/// full git log. Stays open until dismissed so error output is readable.
struct PushConsoleView: View {
    @EnvironmentObject private var store: AppStore
    @State private var copied = false

    private var state: AppStore.PushConsoleState { store.pushConsole }

    var body: some View {
        if !state.visible { EmptyView() } else { panel }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            logArea
            Divider()
            footer
        }
        .frame(width: 560, height: 360)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.25), radius: 16, x: 0, y: 6)
        .padding(40)
    }

    private var header: some View {
        HStack(spacing: 10) {
            statusIcon
            VStack(alignment: .leading, spacing: 1) {
                Text(state.title.isEmpty ? "Push" : state.title)
                    .font(.headline)
                Text(statusSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                copied = copyLog()
            } label: {
                Label(store.localization.text("push.console.copy"), systemImage: "doc.on.doc")
            }
            .controlSize(.small)
            .disabled(state.lines.isEmpty)
            if copied {
                Text(store.localization.text("push.console.copied"))
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var statusIcon: some View {
        if state.running {
            ProgressView().controlSize(.small)
        } else if state.ok == true {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if state.ok == false {
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        } else {
            Image(systemName: "circle.dashed")
                .foregroundStyle(.secondary)
        }
    }

    private var statusSubtitle: String {
        if state.running { return store.localization.text("push.console.running") }
        if state.ok == true { return store.localization.text("githost.pushed") }
        if state.ok == false { return store.localization.text("githost.push.failed") }
        return ""
    }

    private var logArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(state.lines.enumerated()), id: \.offset) { idx, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(colorForLine(line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .id(idx)
                    }
                }
                .padding(10)
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
            .onChange(of: state.lines.count) { _ in
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(state.lines.count - 1, anchor: .bottom)
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button(store.localization.text("push.console.close")) {
                store.dismissPushConsole()
            }
            .controlSize(.small)
            .keyboardShortcut(.cancelAction)
            .disabled(state.running)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func colorForLine(_ line: String) -> Color {
        if line.hasPrefix("✓") || line.contains("✓") { return .green }
        if line.hasPrefix("✗") || line.contains("✗") { return .red }
        if line.hasPrefix("[") && (line.contains("run:") || line.contains("git ")) { return .accentColor }
        return .primary.opacity(0.88)
    }

    @discardableResult
    private func copyLog() -> Bool {
        let joined = state.lines.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(joined, forType: .string)
        return true
    }
}
