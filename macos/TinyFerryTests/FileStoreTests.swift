import Testing
@testable import TinyFerry

struct FileStoreTests {
    @Test
    func stripsTraversalAndUnsafeCharacters() {
        #expect(FileStore.sanitizedFilename("../../screen:shot.png") == "screen_shot.png")
        #expect(FileStore.sanitizedFilename("..") == "unnamed-file")
    }

    @Test
    func decodesURLFilename() {
        #expect(FileStore.sanitizedFilename("Screenshot%202026.png") == "Screenshot 2026.png")
    }
}

