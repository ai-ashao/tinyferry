import Foundation

enum FileStore {
    static let maximumFileSize: Int64 = 20 * 1_024 * 1_024 * 1_024

    static func inboxRootURL() -> URL {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
        return downloads.appendingPathComponent("TinyFerry", isDirectory: true)
    }

    static func datedInboxURL(now: Date = Date()) -> URL {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return inboxRootURL().appendingPathComponent(formatter.string(from: now), isDirectory: true)
    }

    static func sanitizedFilename(_ value: String) -> String {
        let decoded = value.removingPercentEncoding ?? value
        let normalized = decoded.replacingOccurrences(of: "\\", with: "/")
        let basename = normalized.split(separator: "/", omittingEmptySubsequences: true).last.map(String.init) ?? normalized
        guard !basename.isEmpty, basename != ".", basename != ".." else { return "unnamed-file" }
        let invalid = CharacterSet(charactersIn: ":\0").union(.controlCharacters)
        let components = basename.components(separatedBy: invalid)
        let cleaned = components.joined(separator: "_").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned != ".", cleaned != ".." else { return "unnamed-file" }
        return String(cleaned.prefix(240))
    }

    static func allocateDestination(filename: String, now: Date = Date()) throws -> URL {
        let directory = datedInboxURL(now: now)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safeName = sanitizedFilename(filename)
        let original = URL(fileURLWithPath: safeName)
        let stem = original.deletingPathExtension().lastPathComponent
        let ext = original.pathExtension

        for index in 0...9_999 {
            let suffix = index == 0 ? "" : " (\(index))"
            let candidateName = ext.isEmpty ? "\(stem)\(suffix)" : "\(stem)\(suffix).\(ext)"
            let candidate = directory.appendingPathComponent(candidateName)
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        throw CocoaError(.fileWriteFileExists)
    }

    static func recentFiles(limit: Int) -> [(url: URL, date: Date)] {
        let root = inboxRootURL()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var files: [(URL, Date)] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            files.append((url, values.contentModificationDate ?? .distantPast))
        }
        return files.sorted { $0.1 > $1.1 }.prefix(limit).map { $0 }
    }
}
