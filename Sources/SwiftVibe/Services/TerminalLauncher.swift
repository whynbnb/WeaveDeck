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

    private static func openWithApp(_ terminal: TerminalApp, directory: String) throws {
        if terminal.bundleIdentifier == "com.apple.Terminal" {
            try openWithSystemTerminal(directory: directory)
            return
        }

        if terminal.bundleIdentifier == "com.googlecode.iterm2" {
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

        // Generic: open the app; directory is passed via open -a
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", terminal.path, "--args", directory]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private static func openWithSystemTerminal(directory: String) throws {
        // Prefer non-AppleScript path first for reliability/speed.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = [
            "-a", "Terminal",
            directory
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            return
        } catch {
            // Fallback
        }

        try runAppleScript("""
        tell application "Terminal"
            activate
            do script "cd \(escape(directory)) && clear"
        end tell
        """)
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
