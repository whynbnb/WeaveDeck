import Foundation

struct GitRepoInfo: Equatable {
    var isRepository: Bool
    var branch: String?
    var status: String?
    var remote: String?
    var lastCommit: String?
    var dirtyCount: Int?
    var lastCommitHash: String?
    var lastCommitSubject: String?
    var lastCommitDate: Date?
    /// Repository birth: root commit date, falling back to the folder's
    /// filesystem creation date when the repo has no commits.
    var createdDate: Date?
    /// Nearest reachable tag (git describe) and commits on HEAD since it.
    var nearestTag: String?
    var commitsSinceTag: Int?
    var tags: [GitTagSummary] = []
}

/// A tag with the date it was created, newest first in `GitRepoInfo.tags`.
struct GitTagSummary: Equatable, Identifiable {
    var name: String
    var date: Date?

    var id: String { name }
}

/// Inferred hosting provider from origin URL (local git only for GitHub).
enum GitRemoteProvider: String, Equatable, Codable {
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
    /// Whether the path is inside a git working tree — the `.git` dir may be in
    /// this directory or any ancestor (matches git's own discovery behavior).
    static func isRepository(at path: String) -> Bool {
        var url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        let fm = FileManager.default
        while url.path != "/" {
            if fm.fileExists(atPath: url.appendingPathComponent(".git").path) { return true }
            url = url.deletingLastPathComponent()
        }
        return false
    }

    static func currentBranch(at path: String) -> String? {
        run(arguments: ["-C", path, "rev-parse", "--abbrev-ref", "HEAD"], timeout: 2)
    }

    /// Whether the repo has at least one commit on HEAD.
    static func hasCommits(at path: String) -> Bool {
        run(arguments: ["-C", path, "rev-parse", "--verify", "HEAD"], timeout: 2) != nil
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

    /// Get the URL for a named remote, or nil.
    static func remoteURL(at path: String, name: String) -> String? {
        guard isRepository(at: path) else { return nil }
        return run(arguments: ["-C", path, "remote", "get-url", name], timeout: 2)
    }

    /// All configured remotes as `(name, url)`. Empty when not a repo.
    static func allRemotes(at path: String) -> [(name: String, url: String)] {
        guard isRepository(at: path) else { return [] }
        guard let output = run(arguments: ["-C", path, "remote", "-v"], timeout: 3) else {
            return []
        }
        var seen: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: "\t")
            guard parts.count >= 2 else { continue }
            let name = String(parts[0])
            // `git remote -v` repeats each remote twice (fetch + push): "name\turl (fetch)".
            let urlToken = String(parts[1])
            guard let url = urlToken.split(separator: " ").first else { continue }
            if seen[name] == nil { seen[name] = String(url) }
        }
        return seen.sorted { $0.key < $1.key }.map { (name: $0.key, url: $0.value) }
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

    /// Embed token in HTTPS clone URL for one-shot push (Gitea/Forgejo).
    /// Gitea/Forgejo expect the literal username `oauth2` with the token as
    /// password — NOT the GitHub `<token>:x-oauth-basic` format.
    static func authenticatedHTTPSCloneURL(cloneURL: String, token: String) -> String? {
        guard cloneURL.hasPrefix("http://") || cloneURL.hasPrefix("https://"),
              var components = URLComponents(string: cloneURL)
        else { return nil }
        components.user = "oauth2"
        components.password = token
        return components.string
    }

    struct PushResult: Equatable {
        var ok: Bool
        var message: String
    }

    /// Push current branch to remote (`git push -u <remote> <branch>`).
    /// When `authHeader` is set (e.g. `Authorization: token <tok>`), it's passed
    /// via `http.extraHeader` so the remote URL stays clean — no token embedding,
    /// no credential-helper interference. This is the same auth scheme the
    /// Gitea/Forgejo REST API uses.
    static func push(
        at path: String,
        remote: String,
        branch: String? = nil,
        setUpstream: Bool = true,
        timeout: TimeInterval = 45,
        authHeader: String? = nil
    ) -> PushResult {
        guard isRepository(at: path) else {
            return PushResult(ok: false, message: "Not a Git repository")
        }
        let remoteName = sanitizeRemoteName(remote)
        guard !remoteName.isEmpty else {
            return PushResult(ok: false, message: "Invalid remote name")
        }
        let branchName = (branch?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            $0.isEmpty ? nil : $0
        } ?? currentBranch(at: path) ?? "HEAD"

        // Disable credential helpers for this invocation so the extraHeader is
        // the ONLY source of credentials. Never prompt on stdin.
        var args = ["-C", path, "-c", "credential.helper="]
        if let authHeader, !authHeader.isEmpty {
            args += ["-c", "http.extraHeader=\(authHeader)"]
        }
        // Auto-exempt LAN/private hosts from a configured global proxy — a proxy
        // can't reach internal IPs and returns 502. Public hosts keep the proxy.
        let resolvedURL = remoteURL(at: path, name: remoteName)
        if let resolvedURL, Self.isPrivateOrLANHost(resolvedURL) {
            args += ["-c", "http.proxy=", "-c", "https.proxy="]
        }
        args.append("push")
        if setUpstream {
            args.append("-u")
        }
        args += [remoteName, branchName]

        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_ASKPASS"] = ""
        env["SSH_ASKPASS"] = ""

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = args
        process.environment = env
        process.standardOutput = FileHandle.nullDevice
        let stderr = Pipe()
        process.standardError = stderr

        let stderrBox = LockedData()
        let drainThread = Thread {
            let chunk = stderr.fileHandleForReading.readDataToEndOfFile()
            stderrBox.append(chunk)
        }
        drainThread.start()

        // Watchdog: kill the process if it doesn't exit within `timeout`.
        let watchdog = DispatchSource.makeTimerSource()
        watchdog.schedule(deadline: .now() + timeout)
        watchdog.setEventHandler {
            if process.isRunning { process.terminate() }
        }
        watchdog.resume()

        do {
            try process.run()
        } catch {
            watchdog.cancel()
            return PushResult(ok: false, message: "Failed to run git push: \(error.localizedDescription)")
        }
        process.waitUntilExit()
        watchdog.cancel()
        drainThread.cancel()

        let timedOut = process.isRunning
        let err = stderrBox.string()
        let combined = err.trimmingCharacters(in: .whitespacesAndNewlines)
        let remoteURL = GitService.remoteURL(at: path, name: remoteName)
        NSLog("[SwiftVibe] git push path=\(path) remote=\(remoteName) branch=\(branchName) url=\(remoteURL ?? "?") exit=\(process.terminationStatus) timedOut=\(timedOut) stderr=\(combined)")

        if timedOut {
            return PushResult(ok: false, message: "git push timed out (\(Int(timeout))s)\n\(combined)")
        }
        if process.terminationStatus == 0 {
            return PushResult(ok: true, message: combined.isEmpty ? "ok" : combined)
        }
        return PushResult(
            ok: false,
            message: combined.isEmpty
                ? "git push failed (exit \(process.terminationStatus))"
                : "exit \(process.terminationStatus): \(combined)"
        )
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

        var lastCommitHash: String?
        var lastCommitSubject: String?
        var lastCommitDate: Date?
        if let commit = run(
            arguments: ["-C", path, "log", "-1", "--pretty=format:%h%x09%s%x09%ct"],
            timeout: 2
        ), !commit.isEmpty {
            let parts = commit.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            lastCommitHash = parts.first.map(String.init)
            if parts.count > 1 { lastCommitSubject = String(parts[1]) }
            if parts.count > 2 {
                lastCommitDate = Double(parts[2]).map { Date(timeIntervalSince1970: $0) }
            }
        }
        let lastCommit = [lastCommitHash, lastCommitSubject]
            .compactMap { $0 }
            .joined(separator: " ")

        let createdDate: Date? = {
            // Repository birth = root commit date.
            if let output = run(
                arguments: ["-C", path, "log", "--max-parents=0", "-1", "--format=%ct"],
                timeout: 2
            ), let seconds = Double(output.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return Date(timeIntervalSince1970: seconds)
            }
            // No commits yet: use when the folder was created on disk.
            return folderCreationDate(at: path)
        }()

        let ahead = commitsSinceNearestTag(at: path)

        return GitRepoInfo(
            isRepository: true,
            branch: branch,
            status: status,
            remote: remote,
            lastCommit: lastCommit.isEmpty ? nil : lastCommit,
            dirtyCount: dirtyCount,
            lastCommitHash: lastCommitHash,
            lastCommitSubject: lastCommitSubject,
            lastCommitDate: lastCommitDate,
            createdDate: createdDate,
            nearestTag: ahead.tag,
            commitsSinceTag: ahead.count,
            tags: tags(at: path)
        )
    }

    /// `git describe` yields `<tag>-<n>-g<hash>`; return the tag and how many
    /// commits HEAD is ahead of it. nil when the repo has no reachable tags.
    private static func commitsSinceNearestTag(at path: String) -> (tag: String?, count: Int?) {
        guard let output = run(
            arguments: ["-C", path, "describe", "--tags", "--long"],
            timeout: 3
        ) else { return (nil, nil) }
        let text = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let gRange = text.range(of: "-g", options: .backwards) else { return (nil, nil) }
        let head = String(text[text.startIndex..<gRange.lowerBound])
        guard let dash = head.range(of: "-", options: .backwards) else { return (nil, nil) }
        let tag = String(head[head.startIndex..<dash.lowerBound])
        let count = Int(head[dash.upperBound...])
        return (tag.isEmpty ? nil : tag, count)
    }

    private static func folderCreationDate(at path: String) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.creationDate] as? Date
    }

    /// Tags ordered by creation time (newest first). Annotated tags use the
    /// tagger date; lightweight tags fall back to the commit's committer date.
    static func tags(at path: String) -> [GitTagSummary] {
        guard let output = run(
            arguments: [
                "-C", path, "for-each-ref",
                "--sort=-creatordate",
                "--format=%(refname:short)\t%(creatordate:unix)",
                "refs/tags"
            ],
            timeout: 3
        ) else { return [] }

        return output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard let rawName = parts.first else { return nil }
            let name = rawName.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            let date: Date? = parts.count > 1
                ? Double(parts[1]).map { Date(timeIntervalSince1970: $0) }
                : nil
            return GitTagSummary(name: name, date: date)
        }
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

    /// Whether a remote URL points at a LAN/private host (RFC1918, loopback,
    /// link-local). Used to auto-exempt such hosts from a configured HTTP proxy,
    /// which can't reach internal IPs and would return 502.
    static func isPrivateOrLANHost(_ remoteURL: String) -> Bool {
        guard let comps = URLComponents(string: remoteURL),
              let host = comps.host?.lowercased(), !host.isEmpty
        else { return false }
        if host == "localhost" { return true }

        // IPv4: 10/8, 172.16/12, 192.168/16, 127/8 (loopback), 169.254/16 (link-local).
        let parts = host.split(separator: ".").compactMap { Int($0) }
        if parts.count == 4 {
            let a = parts[0], b = parts[1]
            if a == 10 { return true }
            if a == 172, (16...31).contains(b) { return true }
            if a == 192, b == 168 { return true }
            if a == 127 { return true }
            if a == 169, b == 254 { return true }
            return false
        }
        // IPv6 loopback / link-local / unique-local.
        if host.contains(":") {
            if host == "::1" { return true }
            if host.hasPrefix("fe80:") || host.hasPrefix("fe8")
                || host.hasPrefix("fea") || host.hasPrefix("feb") { return true }
            if host.hasPrefix("fc") || host.hasPrefix("fd") { return true }
        }
        return false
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

/// Lock-protected byte buffer used while draining a child process pipe from a
/// background thread.
private final class LockedData: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    func string() -> String {
        lock.lock()
        defer { lock.unlock() }
        return String(data: data, encoding: .utf8) ?? ""
    }
}
