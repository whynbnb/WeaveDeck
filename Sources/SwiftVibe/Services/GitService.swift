import Foundation

struct GitRepoInfo: Equatable {
    var isRepository: Bool
    var branch: String?
    var status: String?
    var remote: String?
    var lastCommit: String?
    var dirtyCount: Int?
}

/// Inferred hosting provider from origin URL (local git only for GitHub).
enum GitRemoteProvider: String, Equatable {
    case none
    case github
    case gitea
    case forgejo
    case other

    var displayKey: String {
        switch self {
        case .none: return "git.provider.none"
        case .github: return "git.provider.github"
        case .gitea: return "git.provider.gitea"
        case .forgejo: return "git.provider.forgejo"
        case .other: return "git.provider.other"
        }
    }
}

struct ParsedGitRemote: Equatable {
    var url: String
    var host: String?
    var owner: String?
    var repo: String?
    var provider: GitRemoteProvider
}

enum GitService {
    static func isRepository(at path: String) -> Bool {
        let gitPath = (path as NSString).appendingPathComponent(".git")
        return FileManager.default.fileExists(atPath: gitPath)
    }

    static func currentBranch(at path: String) -> String? {
        run(arguments: ["-C", path, "rev-parse", "--abbrev-ref", "HEAD"], timeout: 2)
    }

    static func shortStatus(at path: String) -> String? {
        guard let output = run(arguments: ["-C", path, "status", "--porcelain", "-uno"], timeout: 3) else {
            return nil
        }
        let lines = output.split(separator: "\n")
        if lines.isEmpty { return "clean" }
        return "\(lines.count) changes"
    }

    /// `git init` if needed (no-op when already a repo).
    @discardableResult
    static func ensureRepository(at path: String) -> Bool {
        if isRepository(at: path) { return true }
        return run(arguments: ["-C", path, "init"], timeout: 5) != nil
            || runExitOK(arguments: ["-C", path, "init"], timeout: 5)
    }

    /// Set or add a named remote URL (e.g. `origin`, `gitea`, `forgejo`).
    @discardableResult
    static func setRemote(at path: String, name: String, url: String) -> Bool {
        guard isRepository(at: path) else { return false }
        let remoteName = sanitizeRemoteName(name)
        guard !remoteName.isEmpty else { return false }
        if run(arguments: ["-C", path, "remote", "get-url", remoteName], timeout: 2) != nil {
            return runExitOK(
                arguments: ["-C", path, "remote", "set-url", remoteName, url],
                timeout: 3
            )
        }
        return runExitOK(
            arguments: ["-C", path, "remote", "add", remoteName, url],
            timeout: 3
        )
    }

    /// Whether a remote name already exists.
    static func hasRemote(at path: String, name: String) -> Bool {
        guard isRepository(at: path) else { return false }
        return run(arguments: ["-C", path, "remote", "get-url", name], timeout: 2) != nil
    }

    static func sanitizeRemoteName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = trimmed.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        return String(cleaned)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-."))
    }

    @discardableResult
    static func setOriginRemote(at path: String, url: String) -> Bool {
        setRemote(at: path, name: "origin", url: url)
    }

    /// Full snapshot for a path. Safe to call off main thread.
    static func inspect(at path: String) -> GitRepoInfo {
        guard isRepository(at: path) else {
            return GitRepoInfo(
                isRepository: false,
                branch: nil,
                status: nil,
                remote: nil,
                lastCommit: nil,
                dirtyCount: nil
            )
        }

        let branch = currentBranch(at: path)
        let porcelain = run(arguments: ["-C", path, "status", "--porcelain", "-uno"], timeout: 3)
        let dirtyCount = porcelain.map { $0.split(separator: "\n").filter { !$0.isEmpty }.count }
        let status: String? = {
            guard let dirtyCount else { return nil }
            return dirtyCount == 0 ? "clean" : "\(dirtyCount) changes"
        }()
        let remote = run(arguments: ["-C", path, "remote", "get-url", "origin"], timeout: 2)
        let lastCommit = run(
            arguments: ["-C", path, "log", "-1", "--pretty=format:%h %s (%cr)"],
            timeout: 2
        )

        return GitRepoInfo(
            isRepository: true,
            branch: branch,
            status: status,
            remote: remote,
            lastCommit: lastCommit,
            dirtyCount: dirtyCount
        )
    }

    /// Parse `origin` URL into host/owner/repo + provider hint.
    static func parseRemoteURL(_ raw: String?) -> ParsedGitRemote? {
        guard let raw, !raw.isEmpty else { return nil }
        var url = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // git@host:owner/repo.git
        if url.hasPrefix("git@"), let colon = url.firstIndex(of: ":") {
            let hostPart = String(url[url.index(url.startIndex, offsetBy: 4)..<colon])
            var pathPart = String(url[url.index(after: colon)...])
            if pathPart.hasSuffix(".git") { pathPart = String(pathPart.dropLast(4)) }
            let parts = pathPart.split(separator: "/").map(String.init)
            let owner = parts.count >= 2 ? parts[parts.count - 2] : parts.first
            let repo = parts.last
            return ParsedGitRemote(
                url: raw,
                host: hostPart,
                owner: owner,
                repo: repo,
                provider: provider(forHost: hostPart)
            )
        }

        // ssh://git@host/owner/repo.git
        if url.hasPrefix("ssh://") {
            url = String(url.dropFirst(6))
            if url.hasPrefix("git@") { url = String(url.dropFirst(4)) }
        }

        // https://host/owner/repo.git
        if let u = URL(string: url), let host = u.host {
            var path = u.path
            if path.hasPrefix("/") { path = String(path.dropFirst()) }
            if path.hasSuffix(".git") { path = String(path.dropLast(4)) }
            let parts = path.split(separator: "/").map(String.init)
            let owner = parts.count >= 2 ? parts[parts.count - 2] : parts.first
            let repo = parts.last
            return ParsedGitRemote(
                url: raw,
                host: host,
                owner: owner,
                repo: repo,
                provider: provider(forHost: host)
            )
        }

        return ParsedGitRemote(url: raw, host: nil, owner: nil, repo: nil, provider: .other)
    }

    static func provider(forHost host: String) -> GitRemoteProvider {
        let h = host.lowercased()
        if h == "github.com" || h.hasSuffix(".github.com") { return .github }
        return .other
    }

    /// Match origin host against configured Gitea/Forgejo hosts.
    static func matchGitHost(remoteURL: String?, hosts: [GitHost]) -> GitHost? {
        guard let parsed = parseRemoteURL(remoteURL), let remoteHost = parsed.host?.lowercased() else {
            return nil
        }
        for host in hosts {
            guard let base = URL(string: host.baseURL), let hostName = base.host?.lowercased() else {
                continue
            }
            if remoteHost == hostName || remoteHost.hasSuffix(".\(hostName)") {
                return host
            }
        }
        return nil
    }

    private static func run(arguments: [String], timeout: TimeInterval) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = arguments
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        do {
            try process.run()
        } catch {
            return nil
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }

        guard process.terminationStatus == 0 else { return nil }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func runExitOK(arguments: [String], timeout: TimeInterval) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return false
        }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            return false
        }
        return process.terminationStatus == 0
    }
}
