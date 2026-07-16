import Foundation
import SwiftUI

enum AppTheme: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayKey: String {
        switch self {
        case .system: return "settings.theme.system"
        case .light: return "settings.theme.light"
        case .dark: return "settings.theme.dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case english = "en"
    case chinese = "zh-Hans"

    var id: String { rawValue }

    var displayKey: String {
        switch self {
        case .system: return "settings.language.system"
        case .english: return "settings.language.english"
        case .chinese: return "settings.language.chinese"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var theme: AppTheme
    var language: AppLanguage
    /// nil means system Terminal.app
    var defaultTerminalID: UUID?
    var terminals: [TerminalApp]
    var showMenuBarIcon: Bool
    var launchAtLogin: Bool
    var recentLimit: Int

    static let `default` = AppSettings(
        theme: .system,
        language: .system,
        defaultTerminalID: nil,
        terminals: [],
        showMenuBarIcon: true,
        launchAtLogin: false,
        recentLimit: 8
    )
}
