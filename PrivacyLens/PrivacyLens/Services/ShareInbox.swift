import Foundation

/// Shared location where the Share extension drops imported reports for the app.
/// Everything stays inside the app's own container (App Group container). No data leaves the device.
enum ShareInbox {
    static let appGroup = "group.com.frankie.privacylens"
    static let folderName = "PendingImports"

    static let allowedExtensions: Set<String> = ["ndjson", "jsonl", "json"]

    static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static func pendingDirectory() -> URL? {
        guard let base = containerURL() else { return nil }
        let dir = base.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func sanitizeFileName(_ name: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
        let cleaned = name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        var result = String(cleaned)
        if result.isEmpty { result = "Shared" }
        if !result.lowercased().hasSuffix(".ndjson") {
            result = (result as NSString).deletingPathExtension + ".ndjson"
        }
        return result
    }

    /// Copies a file into the shared inbox. Returns true on success.
    static func storePending(from source: URL, fileName: String) -> Bool {
        guard let dir = pendingDirectory() else { return false }
        let destination = dir.appendingPathComponent(sanitizeFileName(fileName))
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: source, to: destination)
            return true
        } catch {
            return false
        }
    }

    static func pendingFiles() -> [URL] {
        guard let dir = pendingDirectory() else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { allowedExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
