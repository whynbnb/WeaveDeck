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

    enum OpenResult: Equatable {
        case focused(workspaceID: String)
        case created(workspaceID: String)
        case launchedTUI
    }

    enum LaunchError: LocalizedError {
        case pathNotFound
        case herdrNotFound
        case failedToLaunch
        case commandFailed(String)

        var errorDescription: String? {
            switch self {
            case .pathNotFound: return "Project path not found"
            case .herdrNotFound: return "herdr not found (install with brew install herdr)"
            case .failedToLaunch: return "Failed to launch herdr"
            case .commandFailed(let msg): return msg
            }
        }
    }
}
