import Foundation
import UniformTypeIdentifiers

struct OutgoingFile: Identifiable, Hashable, Sendable {
    let id: UUID
    let url: URL
    let size: Int64
    let mimeType: String

    var displayName: String { url.lastPathComponent }
}

struct OutgoingFileDescriptor: Codable, Equatable, Sendable {
    let id: String
    let name: String
    let size: Int64
    let mimeType: String
}

final class OutgoingFileStore: @unchecked Sendable {
    private let lock = NSLock()
    private var files: [OutgoingFile] = []

    @discardableResult
    func add(urls: [URL]) -> [OutgoingFile] {
        let additions = urls.compactMap(Self.makeOutgoingFile)
        lock.withLock {
            files.append(contentsOf: additions)
        }
        return additions
    }

    func allFiles() -> [OutgoingFile] {
        lock.withLock {
            files = files.compactMap(Self.refresh)
            return files
        }
    }

    func descriptors() -> [OutgoingFileDescriptor] {
        allFiles().map {
            OutgoingFileDescriptor(
                id: $0.id.uuidString.lowercased(),
                name: $0.displayName,
                size: $0.size,
                mimeType: $0.mimeType
            )
        }
    }

    func file(id: UUID) -> OutgoingFile? {
        lock.withLock {
            guard let index = files.firstIndex(where: { $0.id == id }),
                  let refreshed = Self.refresh(files[index])
            else {
                files.removeAll { $0.id == id }
                return nil
            }
            files[index] = refreshed
            return refreshed
        }
    }

    @discardableResult
    func remove(id: UUID) -> Bool {
        lock.withLock {
            let previousCount = files.count
            files.removeAll { $0.id == id }
            return files.count != previousCount
        }
    }

    private static func makeOutgoingFile(url: URL) -> OutgoingFile? {
        guard url.isFileURL,
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true,
              let fileSize = values.fileSize
        else { return nil }

        let type = UTType(filenameExtension: url.pathExtension)
        return OutgoingFile(
            id: UUID(),
            url: url.standardizedFileURL,
            size: Int64(fileSize),
            mimeType: type?.preferredMIMEType ?? "application/octet-stream"
        )
    }

    private static func refresh(_ file: OutgoingFile) -> OutgoingFile? {
        guard let values = try? file.url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true,
              let fileSize = values.fileSize
        else { return nil }
        return OutgoingFile(
            id: file.id,
            url: file.url,
            size: Int64(fileSize),
            mimeType: file.mimeType
        )
    }
}
