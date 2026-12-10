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

/// Default action when clicking a path in the menu bar (without opening submenu).
enum MenuBarClickAction: String, Codable, CaseIterable, Identifiable {
    case terminal
    case herdr
    case finder

    var id: String { rawValue }

    var displayKey: String {
        switch self {
        case .terminal: return "settings.menubar.click.terminal"
        case .herdr: return "settings.menubar.click.herdr"
        case .finder: return "settings.menubar.click.finder"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var theme: AppTheme
    var language: AppLanguage
    /// nil means system Terminal.app
    var defaultTerminalID: UUID?
    var terminals: [TerminalApp]
    /// Editors / IDEs (VS Code, Cursor, Xcode, …) for opening paths.
    var editors: [EditorApp]
    /// Preferred editor for one-click open; nil = none (pick from list only).
    var defaultEditorID: UUID?
    var showMenuBarIcon: Bool
    /// Click path items in menu bar → run this action immediately.
    var menuBarClickAction: MenuBarClickAction
    var launchAtLogin: Bool
    /// Menu bar "Recently Added" count (also used by recent-opened helper).
    var recentLimit: Int
    /// Menu bar "Frequently Opened" count.
    var frequentLimit: Int
    /// Master switch for herdr integration.
    var herdrEnabled: Bool
    /// Optional absolute path to herdr binary; empty = auto-detect.
    var herdrPath: String
    /// Use `herdr --session <entry-name>` for reattachable sessions.
    var herdrUseNamedSession: Bool
    /// Gitea / Forgejo hosts (token in Keychain by host id).
    var gitHosts: [GitHost]
    var defaultGitHostID: UUID?
    /// Directory levels a repository scan descends (1 = direct children only).
    var scanDepth: Int
    /// Folder names skipped while scanning for git repositories.
    var scanExcludeNames: [String]
    /// Persisted library filter + sort, restored on launch.
    var entryFilter: EntryFilter

    static let menuListMin = 1
    static let menuListMax = 20
    static let scanDepthMin = 1
    static let scanDepthMax = 6

    /// Sensible defaults for repository scanning.
    static let defaultScanExcludes = [
        "node_modules", "Pods", "DerivedData", "vendor", "dist", "build",
        ".build", ".venv", "venv", "target", ".cache"
    ]

    static let `default` = AppSettings(
        theme: .system,
        language: .system,
        defaultTerminalID: nil,
        terminals: [],
        editors: [],
        defaultEditorID: nil,
        showMenuBarIcon: true,
        menuBarClickAction: .terminal,
        launchAtLogin: false,
        recentLimit: 5,
        frequentLimit: 5,
        herdrEnabled: true,
        herdrPath: "",
        herdrUseNamedSession: true,
        gitHosts: [],
        defaultGitHostID: nil,
        scanDepth: 1,
        scanExcludeNames: defaultScanExcludes
    )

    enum CodingKeys: String, CodingKey {
        case theme, language, defaultTerminalID, terminals, editors, defaultEditorID
        case showMenuBarIcon, menuBarClickAction, launchAtLogin, recentLimit, frequentLimit
        case herdrEnabled, herdrPath, herdrUseNamedSession
        case gitHosts, defaultGitHostID
        case scanDepth, scanExcludeNames
        case entryFilter
    }

    init(
        theme: AppTheme,
        language: AppLanguage,
        defaultTerminalID: UUID?,
        terminals: [TerminalApp],
        editors: [EditorApp],
        defaultEditorID: UUID?,
        showMenuBarIcon: Bool,
        menuBarClickAction: MenuBarClickAction,
        launchAtLogin: Bool,
        recentLimit: Int,
        frequentLimit: Int,
        herdrEnabled: Bool,
        herdrPath: String,
        herdrUseNamedSession: Bool,
        gitHosts: [GitHost],
        defaultGitHostID: UUID?,
        scanDepth: Int = 1,
        scanExcludeNames: [String] = AppSettings.defaultScanExcludes,
        entryFilter: EntryFilter = EntryFilter()
    ) {
        self.theme = theme
        self.language = language
        self.defaultTerminalID = defaultTerminalID
        self.terminals = terminals
        self.editors = editors
        self.defaultEditorID = defaultEditorID
        self.showMenuBarIcon = showMenuBarIcon
        self.menuBarClickAction = menuBarClickAction
        self.launchAtLogin = launchAtLogin
        self.recentLimit = Self.clampMenuLimit(recentLimit)
        self.frequentLimit = Self.clampMenuLimit(frequentLimit)
        self.herdrEnabled = herdrEnabled
        self.herdrPath = herdrPath
        self.herdrUseNamedSession = herdrUseNamedSession
        self.gitHosts = gitHosts
        self.defaultGitHostID = defaultGitHostID
        self.scanDepth = Self.clampScanDepth(scanDepth)
        self.scanExcludeNames = scanExcludeNames
        self.entryFilter = entryFilter
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(AppTheme.self, forKey: .theme) ?? .system
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        defaultTerminalID = try c.decodeIfPresent(UUID.self, forKey: .defaultTerminalID)
        terminals = try c.decodeIfPresent([TerminalApp].self, forKey: .terminals) ?? []
        editors = try c.decodeIfPresent([EditorApp].self, forKey: .editors) ?? []
        defaultEditorID = try c.decodeIfPresent(UUID.self, forKey: .defaultEditorID)
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        menuBarClickAction = try c.decodeIfPresent(MenuBarClickAction.self, forKey: .menuBarClickAction) ?? .terminal
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        // Legacy default was 8 for recentLimit but menu always showed 5.
        recentLimit = Self.clampMenuLimit(try c.decodeIfPresent(Int.self, forKey: .recentLimit) ?? 5)
        frequentLimit = Self.clampMenuLimit(try c.decodeIfPresent(Int.self, forKey: .frequentLimit) ?? 5)
        herdrEnabled = try c.decodeIfPresent(Bool.self, forKey: .herdrEnabled) ?? true
        herdrPath = try c.decodeIfPresent(String.self, forKey: .herdrPath) ?? ""
        herdrUseNamedSession = try c.decodeIfPresent(Bool.self, forKey: .herdrUseNamedSession) ?? true
        gitHosts = try c.decodeIfPresent([GitHost].self, forKey: .gitHosts) ?? []
        defaultGitHostID = try c.decodeIfPresent(UUID.self, forKey: .defaultGitHostID)
        scanDepth = Self.clampScanDepth(try c.decodeIfPresent(Int.self, forKey: .scanDepth) ?? 1)
        scanExcludeNames = try c.decodeIfPresent([String].self, forKey: .scanExcludeNames)
            ?? Self.defaultScanExcludes
        entryFilter = try c.decodeIfPresent(EntryFilter.self, forKey: .entryFilter)
            ?? EntryFilter()
    }

    static func clampMenuLimit(_ value: Int) -> Int {
        min(max(value, menuListMin), menuListMax)
    }

    static func clampScanDepth(_ value: Int) -> Int {
        min(max(value, scanDepthMin), scanDepthMax)
    }
}
