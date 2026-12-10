import AppKit
import SwiftUI

/// Custom About window: icon, version, upstream link and license.
struct AboutView: View {
    @EnvironmentObject private var store: AppStore

    private let upstreamURL = URL(string: "https://github.com/whynbnb/WeaveDeck")!
    private let licenseURL = URL(
        string: "https://github.com/whynbnb/WeaveDeck/blob/main/LICENSE"
    )!

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "1.0"
    }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .padding(.top, 26)

            Text(store.localization.text("app.name"))
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .padding(.top, 12)

            Text(
                store.localization.text("about.version")
                    .replacingOccurrences(of: "{v}", with: version)
            )
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.top, 2)

            Text(store.localization.text("about.tagline"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .padding(.horizontal, 36)

            Divider()
                .padding(.horizontal, 32)
                .padding(.vertical, 16)

            VStack(spacing: 8) {
                linkRow(
                    symbol: "arrow.triangle.branch",
                    label: "github.com/whynbnb/WeaveDeck",
                    url: upstreamURL
                )
                linkRow(
                    symbol: "doc.text",
                    label: store.localization.text("about.license"),
                    url: licenseURL
                )
            }
            .padding(.horizontal, 32)

            Spacer(minLength: 20)

            Text(store.localization.text("about.credit"))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Text(store.localization.text("about.copyright"))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .padding(.top, 3)
                .padding(.bottom, 14)
        }
        .frame(width: 380)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func linkRow(symbol: String, label: String, url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                Color.secondary.opacity(0.10),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(url.absoluteString)
    }
}
