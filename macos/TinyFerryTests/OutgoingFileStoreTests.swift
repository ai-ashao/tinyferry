import Foundation
import Testing

struct OutgoingFileStoreTests {
    @Test
    func addsDescribesAndRemovesFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileURL = directory.appendingPathComponent("photo.png")
        try Data([1, 2, 3]).write(to: fileURL)

        let store = OutgoingFileStore()
        let added = store.add(urls: [fileURL])
        let file = try #require(added.first)
        #expect(store.descriptors() == [
            OutgoingFileDescriptor(
                id: file.id.uuidString.lowercased(),
                name: "photo.png",
                size: 3,
                mimeType: "image/png"
            )
        ])
        #expect(store.remove(id: file.id))
        #expect(store.descriptors().isEmpty)
    }

    @Test
    func ignoresDirectoriesAndMissingFiles() throws {
        let store = OutgoingFileStore()
        #expect(store.add(urls: [FileManager.default.temporaryDirectory]).isEmpty)
        #expect(store.add(urls: [URL(fileURLWithPath: "/tmp/tinyferry-file-does-not-exist")]).isEmpty)
    }

    @Test
    func refreshesSizeWhenQueuedFileChanges() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileURL = directory.appendingPathComponent("changing.bin")
        try Data([1]).write(to: fileURL)
        let store = OutgoingFileStore()
        let file = try #require(store.add(urls: [fileURL]).first)

        try Data([1, 2, 3, 4]).write(to: fileURL)

        #expect(store.file(id: file.id)?.size == 4)
        #expect(store.descriptors().first?.size == 4)
    }
}
