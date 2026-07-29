import Foundation

struct GitRepoInfo: Equatable {
    var isRepository: Bool
    var branch: String?
    var status: String?
    var remote: String?
    var lastCommit: String?
    var dirtyCount: Int?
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

    /// Set or add origin remote URL.
    @discardableResult
    static func setOriginRemote(at path: String, url: String) -> Bool {
        guard isRepository(at: path) else { return false }
        if run(arguments: ["-C", path, "remote", "get-url", "origin"], timeout: 2) != nil {
            return runExitOK(
                arguments: ["-C", path, "remote", "set-url", "origin", url],
                timeout: 3
            )
        }
        return runExitOK(
            arguments: ["-C", path, "remote", "add", "origin", url],
            timeout: 3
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
