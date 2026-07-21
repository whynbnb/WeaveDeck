import AppKit
import Foundation

/// Opens a path in herdr:
/// - if herdr server is running: create/focus workspace via CLI socket API
/// - otherwise: launch herdr TUI in the configured terminal
enum HerdrLauncher {
    static func resolveBinary(configuredPath: String?) -> String? {
        if let configuredPath, !configuredPath.isEmpty {
            let expanded = (configuredPath as NSString).expandingTildeInPath
            if FileManager.default.isExecutableFile(atPath: expanded) {
                return expanded
            }
        }

        let candidates = [
            "/opt/homebrew/bin/herdr",
            "/usr/local/bin/herdr",
            NSHomeDirectory() + "/.cargo/bin/herdr",
            NSHomeDirectory() + "/.local/bin/herdr"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = ["herdr"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let path = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let path, FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        } catch {}
        return nil
    }

    static func isAvailable(configuredPath: String?) -> Bool {
        resolveBinary(configuredPath: configuredPath) != nil
    }

    static func isServerRunning(binary: String) -> Bool {
        guard let output = try? runCLI(binary: binary, arguments: ["status"], timeout: 3) else {
            return false
        }
        // `herdr status` text: "server:\n  status: running"
        return output.contains("status: running") || output.contains("status:running")
    }

    /// Named + default sessions from `herdr session list --json`.
    static func listSessions(herdrBinary: String?) throws -> [SessionInfo] {
        guard let binary = resolveBinary(configuredPath: herdrBinary) else {
            throw LaunchError.herdrNotFound
        }
        let output = try runCLI(binary: binary, arguments: ["session", "list", "--json"], timeout: 5)
        return parseSessions(output)
    }

    /// Start herdr when no session is running: open TUI in the configured terminal.
    static func startSession(
        sessionName: String?,
        herdrBinary: String?,
        terminal: TerminalApp?
    ) throws {
        guard let binary = resolveBinary(configuredPath: herdrBinary) else {
            throw LaunchError.herdrNotFound
        }
        if isServerRunning(binary: binary) {
            // Already up — attach a client UI instead of spawning another server.
            try attachSession(sessionName: sessionName, herdrBinary: binary, terminal: terminal)
            return
        }
        let command = buildSessionLaunchCommand(binary: binary, sessionName: sessionName)
        try TerminalLauncher.runCommand(command, with: terminal)
    }

    /// Focus existing herdr host terminal, or attach a new client if none found.
    static func attachSession(
        sessionName: String?,
        herdrBinary: String?,
        terminal: TerminalApp?
    ) throws {
        guard let binary = resolveBinary(configuredPath: herdrBinary) else {
            throw LaunchError.herdrNotFound
        }
        guard isServerRunning(binary: binary) || hasAnyRunningSession(binary: binary) else {
            throw LaunchError.sessionNotRunning
        }

        // Simple: just bring the host terminal app forward.
        if focusExistingClient() {
            return
        }

        // No client UI found: open herdr in configured terminal.
        let command = buildSessionAttachCommand(binary: binary, sessionName: sessionName)
        try TerminalLauncher.runCommand(command, with: terminal)
    }

    /// Bundle ID of the terminal that hosts a live herdr client (process-tree walk).
    static func hostTerminalBundleID() -> String? {
        findHostTerminalBundleID()
    }

    /// Bring host terminal forward. Safe off-main for discovery; activation hops to main.
    @discardableResult
    static func focusExistingClient() -> Bool {
        guard let bundleID = findHostTerminalBundleID() else {
            focusLog("no host")
            return false
        }
        return activateTerminal(bundleID: bundleID)
    }

    /// Activate a terminal app by bundle id via open + NSRunningApplication.
    @discardableResult
    static func activateTerminal(bundleID: String) -> Bool {
        focusLog("activateTerminal \(bundleID)")

        // 1) /usr/bin/open -b — most reliable from menu-bar apps.
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-b", bundleID]
        open.standardOutput = FileHandle.nullDevice
        open.standardError = FileHandle.nullDevice
        try? open.run()

        // 2) AppKit on main (after menu tracking ends).
        let work = {
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            guard let app = apps.first(where: { !$0.isTerminated }) else { return }
            app.unhide()
            if #available(macOS 14.0, *) {
                NSApp.yieldActivation(to: app)
                _ = app.activate(from: NSRunningApplication.current, options: [.activateAllWindows])
            } else {
                _ = app.activate(options: [.activateAllWindows])
            }
            if let url = app.bundleURL {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
            }
        }
        if Thread.isMainThread {
            // Defer past current event / menu teardown.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
        }
        return true
    }

    /// Walk herdr → parent chain; return bundle id of first known terminal app.
    private static func findHostTerminalBundleID() -> String? {
        let snapshot = processSnapshot()
        let clients = snapshot.values.filter { isHerdrClientCommand($0.args) }
        focusLog("clients=\(clients.map { "\($0.pid):\($0.args)" })")

        let terminalBases: [String: String] = [
            "kitty": "net.kovidgoyal.kitty",
            "iterm2": "com.googlecode.iterm2",
            "iterm": "com.googlecode.iterm2",
            "terminal": "com.apple.Terminal",
            "ghostty": "com.mitchellh.ghostty",
            "wezterm": "com.github.wez.wezterm",
            "wezterm-gui": "com.github.wez.wezterm",
            "alacritty": "org.alacritty",
            "warp": "dev.warp.Warp-Stable"
        ]

        for client in clients {
            var pid: pid_t? = client.pid
            var seen = Set<pid_t>()
            while let current = pid, current > 1, !seen.contains(current) {
                seen.insert(current)
                guard let proc = snapshot[current] else { break }
                let argv0 = proc.args.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
                    .first
                    .map(String.init) ?? proc.args
                // Strip leading "-" from login shells (-fish, -zsh).
                var base = (argv0 as NSString).lastPathComponent.lowercased()
                if base.hasPrefix("-") {
                    base = String(base.dropFirst())
                }
                if let bundleID = terminalBases[base] {
                    focusLog("host pid=\(current) \(base) → \(bundleID)")
                    return bundleID
                }
                // Also match full path containing Terminal.app / kitty.app
                let lower = argv0.lowercased()
                if lower.contains("kitty.app") { return "net.kovidgoyal.kitty" }
                if lower.contains("iterm.app") || lower.contains("iterm2") { return "com.googlecode.iterm2" }
                if lower.contains("terminal.app") { return "com.apple.Terminal" }
                if lower.contains("ghostty.app") { return "com.mitchellh.ghostty" }
                pid = proc.ppid
            }
        }
        return nil
    }

    private static func focusLog(_ message: String) {
        // Same place as appdata — known writable.
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("SwiftVibe")
        guard let dir else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("herdr-focus.log")
        let line = "[\(Date())] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: file.path),
           let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: file)
        }
    }

    /// Stop a named session, or the default server when name is nil / "default".
    static func stopSession(sessionName: String?, herdrBinary: String?) throws {
        guard let binary = resolveBinary(configuredPath: herdrBinary) else {
            throw LaunchError.herdrNotFound
        }
        let name = (sessionName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            $0.isEmpty ? nil : $0
        }

        if let name, name.lowercased() != "default" {
            _ = try runCLI(
                binary: binary,
                arguments: ["session", "stop", name, "--json"],
                timeout: 8
            )
            return
        }

        // Default session / headless server.
        if isServerRunning(binary: binary) {
            _ = try? runCLI(binary: binary, arguments: ["server", "stop"], timeout: 8)
        }
        // Also try session stop default for named-default layouts.
        _ = try? runCLI(
            binary: binary,
            arguments: ["session", "stop", "default", "--json"],
            timeout: 8
        )
    }

    /// Prefer controlling the live herdr session; fall back to terminal TUI.
    static func open(
        path projectPath: String,
        label: String,
        sessionName: String?,
        herdrBinary: String?,
        terminal: TerminalApp?
    ) throws -> OpenResult {
        let expanded = (projectPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expanded) else {
            throw LaunchError.pathNotFound
        }
        guard let binary = resolveBinary(configuredPath: herdrBinary) else {
            throw LaunchError.herdrNotFound
        }

        if isServerRunning(binary: binary) {
            let action = try openInRunningServer(
                binary: binary,
                directory: expanded,
                label: label
            )
            // Surface the existing client UI without spawning another terminal.
            _ = focusExistingClient()
            return action
        }

        // No server: start herdr TUI from this directory in a terminal.
        let command = buildTUICommand(binary: binary, directory: expanded, sessionName: sessionName)
        try TerminalLauncher.runCommand(command, with: terminal)
        return .launchedTUI
    }

    private static func openInRunningServer(
        binary: String,
        directory: String,
        label: String
    ) throws -> OpenResult {
        let normalizedTarget = normalizePath(directory)

        // 1) Prefer matching by pane cwd (most accurate).
        if let existing = try findWorkspaceID(binary: binary, matchingPath: normalizedTarget) {
            _ = try runCLI(
                binary: binary,
                arguments: ["workspace", "focus", existing],
                timeout: 5
            )
            return .focused(workspaceID: existing)
        }

        // 2) Match by workspace label.
        if let byLabel = try findWorkspaceID(binary: binary, matchingLabel: label) {
            _ = try runCLI(
                binary: binary,
                arguments: ["workspace", "focus", byLabel],
                timeout: 5
            )
            return .focused(workspaceID: byLabel)
        }

        // 3) Create a new workspace in the running session.
        let output = try runCLI(
            binary: binary,
            arguments: [
                "workspace", "create",
                "--cwd", directory,
                "--label", label,
                "--focus"
            ],
            timeout: 8
        )
        let id = parseWorkspaceID(fromCreateOrList: output) ?? "?"
        return .created(workspaceID: id)
    }

    private static func findWorkspaceID(binary: String, matchingPath: String) throws -> String? {
        let listJSON = try runCLI(binary: binary, arguments: ["workspace", "list"], timeout: 5)
        let workspaces = parseWorkspaceSummaries(listJSON)

        for ws in workspaces {
            let paneJSON = try runCLI(
                binary: binary,
                arguments: ["pane", "list", "--workspace", ws.id],
                timeout: 5
            )
            let paths = parsePaneCWDs(paneJSON)
            if paths.contains(where: { pathsMatch($0, matchingPath) }) {
                return ws.id
            }
        }
        return nil
    }

    private static func findWorkspaceID(binary: String, matchingLabel: String) throws -> String? {
        let listJSON = try runCLI(binary: binary, arguments: ["workspace", "list"], timeout: 5)
        let workspaces = parseWorkspaceSummaries(listJSON)
        let target = matchingLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return workspaces.first { $0.label.lowercased() == target }?.id
    }

    // MARK: - JSON helpers (lightweight, no extra deps)

    private struct WorkspaceSummary {
        let id: String
        let label: String
    }

    private static func parseWorkspaceSummaries(_ json: String) -> [WorkspaceSummary] {
        guard let data = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let list = result["workspaces"] as? [[String: Any]]
        else { return [] }

        return list.compactMap { item in
            guard let id = item["workspace_id"] as? String else { return nil }
            let label = (item["label"] as? String) ?? id
            return WorkspaceSummary(id: id, label: label)
        }
    }

    private static func parsePaneCWDs(_ json: String) -> [String] {
        guard let data = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let panes = result["panes"] as? [[String: Any]]
        else { return [] }

        var paths: [String] = []
        for pane in panes {
            if let cwd = pane["cwd"] as? String { paths.append(normalizePath(cwd)) }
            if let fg = pane["foreground_cwd"] as? String { paths.append(normalizePath(fg)) }
        }
        return paths
    }

    private static func parseWorkspaceID(fromCreateOrList json: String) -> String? {
        guard let data = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any]
        else { return nil }

        if let workspace = result["workspace"] as? [String: Any],
           let id = workspace["workspace_id"] as? String {
            return id
        }
        return result["workspace_id"] as? String
    }

    private static func normalizePath(_ path: String) -> String {
        let expanded = (path as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded).resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static func pathsMatch(_ a: String, _ b: String) -> Bool {
        normalizePath(a) == normalizePath(b)
    }

    // MARK: - CLI

    @discardableResult
    private static func runCLI(
        binary: String,
        arguments: [String],
        timeout: TimeInterval
    ) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        // Avoid inheriting nested herdr client socket overrides.
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "HERDR_SOCKET_PATH")
        env.removeValue(forKey: "HERDR_CLIENT_SOCKET_PATH")
        // Clear HERDR_ENV so CLI talks to the real server session, not a nested pane assumption.
        env.removeValue(forKey: "HERDR_ENV")
        process.environment = env

        do {
            try process.run()
        } catch {
            throw LaunchError.failedToLaunch
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            throw LaunchError.failedToLaunch
        }

        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()
        let out = String(data: outData, encoding: .utf8) ?? ""
        let err = String(data: errData, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let message = err.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                throw LaunchError.commandFailed(message)
            }
            throw LaunchError.failedToLaunch
        }

        let combined = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return combined.isEmpty ? err.trimmingCharacters(in: .whitespacesAndNewlines) : combined
    }

    static func buildTUICommand(binary: String, directory: String, sessionName: String?) -> String {
        var parts = [
            "cd \(shellEscape(directory))",
            "clear"
        ]
        var herdr = shellEscape(binary)
        if let sessionName, !sessionName.isEmpty {
            herdr += " --session \(shellEscape(sanitizeSessionName(sessionName)))"
        }
        parts.append(herdr)
        return parts.joined(separator: " && ")
    }

    /// Launch herdr session TUI (no project cd) in terminal.
    static func buildSessionLaunchCommand(binary: String, sessionName: String?) -> String {
        var herdr = shellEscape(binary)
        if let sessionName, !sessionName.isEmpty, sessionName.lowercased() != "default" {
            herdr += " --session \(shellEscape(sanitizeSessionName(sessionName)))"
        }
        return "clear && \(herdr)"
    }

    /// Attach client UI to an existing session.
    static func buildSessionAttachCommand(binary: String, sessionName: String?) -> String {
        let herdr = shellEscape(binary)
        if let sessionName, !sessionName.isEmpty, sessionName.lowercased() != "default" {
            return "clear && \(herdr) session attach \(shellEscape(sanitizeSessionName(sessionName)))"
        }
        // Default session: bare `herdr` attaches/focuses the running server TUI.
        return "clear && \(herdr)"
    }

    static func sanitizeSessionName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(cleaned)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return collapsed.isEmpty ? "swiftvibe" : String(collapsed.prefix(48))
    }

    private static func shellEscape(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func hasAnyRunningSession(binary: String) -> Bool {
        if isServerRunning(binary: binary) { return true }
        guard let sessions = try? listSessions(herdrBinary: binary) else { return false }
        return sessions.contains(where: \.running)
    }

    private struct ProcRow {
        let pid: pid_t
        let ppid: pid_t
        let args: String
    }

    private static func processSnapshot() -> [pid_t: ProcRow] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,ppid=,args="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return [:]
        }
        guard process.terminationStatus == 0 else { return [:] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return [:] }

        var map: [pid_t: ProcRow] = [:]
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
                .map(String.init)
            guard parts.count >= 3,
                  let pid = pid_t(parts[0]),
                  let ppid = pid_t(parts[1])
            else { continue }
            map[pid] = ProcRow(pid: pid, ppid: ppid, args: parts[2])
        }
        return map
    }

    private static func isHerdrClientCommand(_ args: String) -> Bool {
        let argv0 = args.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? args
        let base = (argv0 as NSString).lastPathComponent
        guard base == "herdr" else { return false }
        if args.contains(" server") || args.hasSuffix(" server") { return false }
        let rest = args.dropFirst(argv0.count).trimmingCharacters(in: .whitespaces)
        if rest.isEmpty { return true }
        let first = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? rest
        let blocked: Set<String> = [
            "session", "workspace", "pane", "tab", "api", "status",
            "completion", "config", "channel", "notification", "agent",
            "wait", "integration", "worktree", "update", "server"
        ]
        return !blocked.contains(first)
    }

    private static func parseSessions(_ json: String) -> [SessionInfo] {
        guard let data = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["sessions"] as? [[String: Any]]
        else { return [] }

        return list.compactMap { item in
            guard let name = item["name"] as? String else { return nil }
            let running = (item["running"] as? Bool) ?? false
            let isDefault = (item["default"] as? Bool) ?? (name.lowercased() == "default")
            return SessionInfo(name: name, running: running, isDefault: isDefault)
        }
    }

    struct SessionInfo: Equatable, Identifiable {
        var id: String { name }
        let name: String
        let running: Bool
        let isDefault: Bool
    }

    enum OpenResult: Equatable {
        case focused(workspaceID: String)
        case created(workspaceID: String)
        case launchedTUI
    }

    enum LaunchError: LocalizedError {
        case pathNotFound
        case herdrNotFound
        case failedToLaunch
        case sessionNotRunning
        case commandFailed(String)

        var errorDescription: String? {
            switch self {
            case .pathNotFound: return "Project path not found"
            case .herdrNotFound: return "herdr not found (install with brew install herdr)"
            case .failedToLaunch: return "Failed to launch herdr"
            case .sessionNotRunning: return "No herdr session is running"
            case .commandFailed(let msg): return msg
            }
        }
    }
}
