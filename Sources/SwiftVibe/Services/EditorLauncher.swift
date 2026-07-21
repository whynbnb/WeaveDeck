import AppKit
import Foundation

enum EditorLauncher {
    /// Open a file or directory in the given editor app.
    static func open(path projectPath: String, with editor: EditorApp) throws {
        let expanded = (projectPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expanded) else {
            throw LaunchError.pathNotFound
        }
        guard editor.exists else {
            throw LaunchError.editorNotFound
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        // -a accepts app path or name; path is more reliable for custom installs.
        process.arguments = ["-a", editor.path, expanded]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            throw LaunchError.failedToLaunch
        }
        if process.terminationStatus != 0 {
            throw LaunchError.failedToLaunch
        }
    }

    enum LaunchError: LocalizedError {
        case pathNotFound
        case editorNotFound
        case failedToLaunch

        var errorDescription: String? {
            switch self {
            case .pathNotFound: return "Path not found"
            case .editorNotFound: return "Editor app not found"
            case .failedToLaunch: return "Failed to open in editor"
            }
        }
    }
}
