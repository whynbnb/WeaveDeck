import Foundation

struct FileSystemNode: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let isDirectory: Bool
    let fileSize: Int64?
    let modifiedAt: Date?
    let children: [FileSystemNode]

    var displayPath: String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    var systemImage: String {
        if isDirectory { return "folder.fill" }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "swift": return "swift"
        case "md", "txt", "rtf": return "doc.text"
        case "json", "yml", "yaml", "toml", "plist": return "curlybraces"
        case "png", "jpg", "jpeg", "gif", "webp", "svg": return "photo"
        case "mp4", "mov", "m4v": return "film"
        case "mp3", "wav", "aac": return "waveform"
        case "zip", "tar", "gz", "rar", "7z": return "doc.zipper"
        case "pdf": return "doc.richtext"
        case "sh", "zsh", "bash": return "terminal"
        default: return "doc"
        }
    }

    var formattedSize: String? {
        guard let fileSize, !isDirectory else { return nil }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}

struct FileSystemScanResult: Equatable {
    var rootPath: String
    var nodes: [FileSystemNode]
    var totalFiles: Int
    var totalDirectories: Int
    var truncated: Bool
}
