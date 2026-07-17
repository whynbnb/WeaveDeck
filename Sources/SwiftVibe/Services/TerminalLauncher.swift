import AppKit
import Foundation

enum TerminalLauncher {
    /// Opens project directory. When `terminal` is nil, uses system Terminal.app.
    static func open(path projectPath: String, with terminal: TerminalApp?) throws {
        let expanded = (projectPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expanded) else {
            throw LaunchError.pathNotFound
        }

        if let terminal, terminal.exists {
            try openWithApp(terminal, directory: expanded)
        } else {
            try openWithSystemTerminal(directory: expanded)
        }
    }

    /// Run an arbitrary shell command in the **selected** terminal (not always system Terminal).
    static func runCommand(_ command: String, with terminal: TerminalApp?) throws {
        if let terminal, terminal.exists {
            try runCommandWithApp(terminal, command: command)
            return
        }
        try runCommandInSystemTerminal(command)
    }

    private static func openWithApp(_ terminal: TerminalApp, directory: String) throws {
        if isAppleTerminal(terminal) {
            try openWithSystemTerminal(directory: directory)
            return
        }

        if isITerm(terminal) {
            try runAppleScript("""
            tell application "iTerm"
                activate
                try
                    tell current window
                        create tab with default profile
                        tell current session
                            write text "cd \(escape(directory)) && clear"
                        end tell
                    end tell
                on error
                    create window with default profile
                    tell current session of current window
                        write text "cd \(escape(directory)) && clear"
                    end tell
                end try
            end tell
            """)
            return
        }

        // Prefer launching terminal binary with working directory when possible.
        if let exe = executableURL(for: terminal) {
            try launchProcess(
                executable: exe,
                arguments: directoryArgs(for: terminal, directory: directory),
                currentDirectory: directory
            )
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-na", terminal.path, "--args", directory]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private static func openWithSystemTerminal(directory: String) throws {
        try runAppleScript("""
        tell application "Terminal"
            activate
            do script "cd \(escape(directory)) && clear"
        end tell
        """)
    }

    private static func runCommandWithApp(_ terminal: TerminalApp, command: String) throws {
        if isAppleTerminal(terminal) {
            try runCommandInSystemTerminal(command)
            return
        }

        if isITerm(terminal) {
            try runAppleScript("""
            tell application "iTerm"
                activate
                try
                    tell current window
                        create tab with default profile
                        tell current session
                            write text "\(escape(command))"
                        end tell
                    end tell
                on error
                    create window with default profile
                    tell current session of current window
                        write text "\(escape(command))"
                    end tell
                end try
            end tell
            """)
            return
        }

        // Kitty / Ghostty / WezTerm / Alacritty / Warp / generic: launch their binary.
        if let exe = executableURL(for: terminal) {
            let args = commandArgs(for: terminal, command: command)
            try launchProcess(executable: exe, arguments: args, currentDirectory: nil)
            activateApp(terminal)
            return
        }

        // Last resort for odd apps: `open -na App --args` with shell -lc
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = [
            "-na", terminal.path,
            "--args",
            "-e", "zsh", "-lc", command
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        activateApp(terminal)
    }

    private static func runCommandInSystemTerminal(_ command: String) throws {
        try runAppleScript("""
        tell application "Terminal"
            activate
            do script "\(escape(command))"
        end tell
        """)
    }

    // MARK: - Per-terminal argument recipes

    private static func isAppleTerminal(_ terminal: TerminalApp) -> Bool {
        terminal.bundleIdentifier == "com.apple.Terminal"
            || terminal.name.caseInsensitiveCompare("Terminal") == .orderedSame
    }

    private static func isITerm(_ terminal: TerminalApp) -> Bool {
        terminal.bundleIdentifier == "com.googlecode.iterm2"
            || terminal.name.localizedCaseInsensitiveContains("iterm")
    }

    private static func executableURL(for terminal: TerminalApp) -> URL? {
        let appURL = URL(fileURLWithPath: terminal.path)
        let macOS = appURL.appendingPathComponent("Contents/MacOS", isDirectory: true)
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: macOS,
            includingPropertiesForKeys: nil
        ) else { return nil }

        // Prefer known names.
        let preferred = ["kitty", "ghostty", "wezterm", "alacritty", "warp", "Hyper", "tabby"]
        for name in preferred {
            let candidate = macOS.appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }

        // First executable file in MacOS/
        for item in items {
            if FileManager.default.isExecutableFile(atPath: item.path) {
                return item
            }
        }
        return nil
    }

    private static func directoryArgs(for terminal: TerminalApp, directory: String) -> [String] {
        let id = terminal.bundleIdentifier ?? ""
        let name = terminal.name.lowercased()

        if id.contains("kitty") || name.contains("kitty") {
            return ["--directory", directory]
        }
        if id.contains("ghostty") || name.contains("ghostty") {
            return ["--working-directory=\(directory)"]
        }
        if id.contains("wezterm") || name.contains("wez") {
            return ["start", "--cwd", directory]
        }
        if id.contains("alacritty") || name.contains("alacritty") {
            return ["--working-directory", directory]
        }
        // Warp and others: no standard cwd flag; open shell and cd via command path when needed.
        return []
    }

    private static func commandArgs(for terminal: TerminalApp, command: String) -> [String] {
        let id = terminal.bundleIdentifier ?? ""
        let name = terminal.name.lowercased()
        let shell = ["/bin/zsh", "-lc", command]

        if id.contains("kitty") || name.contains("kitty") {
            // kitty shell command
            return ["-e"] + shell
        }
        if id.contains("ghostty") || name.contains("ghostty") {
            // ghostty -e runs a command
            return ["-e"] + shell
        }
        if id.contains("wezterm") || name.contains("wez") {
            return ["start", "--"] + shell
        }
        if id.contains("alacritty") || name.contains("alacritty") {
            return ["-e"] + shell
        }
        if id.contains("warp") || name.contains("warp") {
            // Warp doesn't expose a stable CLI for arbitrary commands; open via open + zsh -c in new window is limited.
            // Try: warp-cli is not universal. Fall back to launching Warp with shell args if present.
            return ["-e"] + shell
        }

        // Generic GUI terminal binary
        return ["-e"] + shell
    }

    private static func launchProcess(
        executable: URL,
        arguments: [String],
        currentDirectory: String?
    ) throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let currentDirectory {
            process.currentDirectoryURL = URL(fileURLWithPath: currentDirectory)
        }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private static func activateApp(_ terminal: TerminalApp) {
        if let bundleID = terminal.bundleIdentifier {
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            apps.first?.activate(options: [.activateAllWindows])
            return
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: terminal.path))
    }

    private static func runAppleScript(_ source: String) throws {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            throw LaunchError.failedToLaunch
        }
        _ = script.executeAndReturnError(&error)
        if error != nil {
            throw LaunchError.failedToLaunch
        }
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    enum LaunchError: LocalizedError {
        case pathNotFound
        case terminalNotFound
        case failedToLaunch

        var errorDescription: String? {
            switch self {
            case .pathNotFound: return "Project path not found"
            case .terminalNotFound: return "Terminal app not found"
            case .failedToLaunch: return "Failed to launch terminal"
            }
        }
    }
}
