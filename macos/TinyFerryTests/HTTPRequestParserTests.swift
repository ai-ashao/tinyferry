import Foundation
import Testing
@testable import TinyFerry

struct HTTPRequestParserTests {
    @Test
    func parsesUploadRequestAndBodyOffset() throws {
        let raw = Data("POST /v1/files HTTP/1.1\r\nContent-Length: 3\r\nX-TinyFerry-Name: shot.png\r\n\r\nabc".utf8)
        let result = try HTTPRequestParser.parse(raw)
        let parsed = try #require(result)
        #expect(parsed.head.method == "POST")
        #expect(parsed.head.path == "/v1/files")
        #expect(parsed.head.contentLength == 3)
        #expect(raw.subdata(in: parsed.bodyOffset..<raw.endIndex) == Data("abc".utf8))
    }

    @Test
    func returnsNilForIncompleteHeader() throws {
        let raw = Data("GET /v1/status HTTP/1.1\r\nAuthorization: Bearer token\r\n".utf8)
        #expect(try HTTPRequestParser.parse(raw) == nil)
    }
}
