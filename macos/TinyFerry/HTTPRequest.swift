import Foundation

struct HTTPRequestHead: Equatable {
    let method: String
    let path: String
    let headers: [String: String]

    var contentLength: Int64? {
        guard let raw = headers["content-length"] else { return nil }
        return Int64(raw)
    }

    var authorizationToken: String? {
        guard let value = headers["authorization"], value.hasPrefix("Bearer ") else { return nil }
        return String(value.dropFirst("Bearer ".count))
    }
}

enum HTTPRequestParser {
    enum ParseError: Error {
        case malformed
        case headerTooLarge
    }

    static let delimiter = Data("\r\n\r\n".utf8)
    static let maximumHeaderSize = 32 * 1_024

    static func parse(_ data: Data) throws -> (head: HTTPRequestHead, bodyOffset: Int)? {
        if data.count > maximumHeaderSize, data.range(of: delimiter) == nil {
            throw ParseError.headerTooLarge
        }
        guard let range = data.range(of: delimiter) else { return nil }
        guard let headerText = String(data: data[..<range.lowerBound], encoding: .utf8) else {
            throw ParseError.malformed
        }
        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { throw ParseError.malformed }
        let pieces = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard pieces.count == 3, pieces[2].hasPrefix("HTTP/1.") else { throw ParseError.malformed }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let separator = line.firstIndex(of: ":") else { throw ParseError.malformed }
            let key = line[..<separator].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { throw ParseError.malformed }
            headers[key] = value
        }

        return (
            HTTPRequestHead(method: String(pieces[0]), path: String(pieces[1]), headers: headers),
            range.upperBound
        )
    }
}

