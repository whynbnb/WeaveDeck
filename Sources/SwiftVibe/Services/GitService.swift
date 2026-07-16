import Foundation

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
}
