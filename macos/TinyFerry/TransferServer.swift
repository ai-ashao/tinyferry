import Foundation
import Network

final class TransferServer: @unchecked Sendable {
    typealias StateHandler = @Sendable (Bool, String) -> Void
    typealias ReceiveHandler = @Sendable (URL) -> Void

    var onStateChange: StateHandler?
    var onReceive: ReceiveHandler?

    private let port: UInt16
    private let token: String
    private let deviceName: String
    private let queue = DispatchQueue(label: "io.github.ai-ashao.tinyferry.server")
    private var listener: NWListener?
    private var sessions: [UUID: UploadSession] = [:]

    init(port: UInt16, token: String, deviceName: String) {
        self.port = port
        self.token = token
        self.deviceName = deviceName
    }

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            do {
                let listener = try NWListener(using: .tcp, on: NWEndpoint.Port(rawValue: port)!)
                listener.service = NWListener.Service(name: deviceName, type: "_tinyferry._tcp")
                listener.stateUpdateHandler = { [weak self] state in self?.handle(state) }
                listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
                self.listener = listener
                listener.start(queue: queue)
            } catch {
                onStateChange?(false, "Could not start: \(error.localizedDescription)")
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.sessions.values.forEach { $0.stop() }
            self?.sessions.removeAll()
            self?.listener?.cancel()
            self?.listener = nil
        }
    }

    private func handle(_ state: NWListener.State) {
        switch state {
        case .ready:
            onStateChange?(true, "Ready to receive on port \(port)")
        case let .failed(error):
            onStateChange?(false, "Receiver failed: \(error.localizedDescription)")
        case .cancelled:
            onStateChange?(false, "Receiver stopped")
        default:
            break
        }
    }

    private func accept(_ connection: NWConnection) {
        let identifier = UUID()
        let session = UploadSession(
            connection: connection,
            token: token,
            deviceName: deviceName,
            queue: queue,
            onReceive: onReceive,
            onFinish: { [weak self] in
                self?.queue.async {
                    self?.sessions[identifier] = nil
                }
            }
        )
        sessions[identifier] = session
        session.start()
    }
}

private final class UploadSession: @unchecked Sendable {
    private let connection: NWConnection
    private let token: String
    private let deviceName: String
    private let queue: DispatchQueue
    private let onReceive: TransferServer.ReceiveHandler?
    private let onFinish: @Sendable () -> Void

    private var buffer = Data()
    private var request: HTTPRequestHead?
    private var expectedBytes: Int64 = 0
    private var receivedBytes: Int64 = 0
    private var temporaryURL: URL?
    private var destinationURL: URL?
    private var fileHandle: FileHandle?
    private var finished = false

    init(
        connection: NWConnection,
        token: String,
        deviceName: String,
        queue: DispatchQueue,
        onReceive: TransferServer.ReceiveHandler?,
        onFinish: @escaping @Sendable () -> Void
    ) {
        self.connection = connection
        self.token = token
        self.deviceName = deviceName
        self.queue = queue
        self.onReceive = onReceive
        self.onFinish = onFinish
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            if case let .failed(error) = state { self?.fail(status: 500, message: error.localizedDescription) }
        }
        connection.start(queue: queue)
        receiveNextChunk()
    }

    func stop() {
        guard !finished else { return }
        finished = true
        cleanupTemporaryFile()
        connection.cancel()
    }

    private func receiveNextChunk() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1_024) { [weak self] data, _, isComplete, error in
            guard let self, !finished else { return }
            if let data, !data.isEmpty { consume(data) }
            if let error { fail(status: 500, message: error.localizedDescription); return }
            if isComplete {
                if request?.method == "POST", receivedBytes != expectedBytes {
                    fail(status: 400, message: "Upload ended before Content-Length bytes were received")
                }
                return
            }
            if !finished { receiveNextChunk() }
        }
    }

    private func consume(_ data: Data) {
        if request == nil {
            buffer.append(data)
            do {
                guard let parsed = try HTTPRequestParser.parse(buffer) else { return }
                request = parsed.head
                let body = buffer.subdata(in: parsed.bodyOffset..<buffer.endIndex)
                buffer.removeAll(keepingCapacity: false)
                guard authorizeAndPrepare(parsed.head) else { return }
                if !body.isEmpty { writeBody(body) }
            } catch {
                fail(status: 400, message: "Malformed HTTP request")
            }
        } else {
            writeBody(data)
        }
    }

    private func authorizeAndPrepare(_ head: HTTPRequestHead) -> Bool {
        guard head.authorizationToken == token else {
            fail(status: 401, message: "Invalid pairing token")
            return false
        }
        if head.method == "GET", head.path == "/v1/status" {
            let escapedName = deviceName.replacingOccurrences(of: "\"", with: "\\\"")
            respond(status: 200, reason: "OK", json: "{\"name\":\"\(escapedName)\",\"version\":1}")
            return false
        }
        guard head.method == "POST", head.path == "/v1/files" else {
            fail(status: 404, message: "Unsupported endpoint")
            return false
        }
        guard let length = head.contentLength, length >= 0 else {
            fail(status: 400, message: "Missing or invalid Content-Length")
            return false
        }
        guard length <= FileStore.maximumFileSize else {
            fail(status: 413, message: "File exceeds receiver limit")
            return false
        }
        guard let encodedName = head.headers["x-tinyferry-name"], !encodedName.isEmpty else {
            fail(status: 400, message: "Missing filename")
            return false
        }

        do {
            let destination = try FileStore.allocateDestination(filename: encodedName)
            let temporary = destination.deletingLastPathComponent()
                .appendingPathComponent(".\(UUID().uuidString).tinyferry-part")
            FileManager.default.createFile(atPath: temporary.path, contents: nil)
            fileHandle = try FileHandle(forWritingTo: temporary)
            destinationURL = destination
            temporaryURL = temporary
            expectedBytes = length
            if length == 0 { finishUpload() }
            return true
        } catch {
            fail(status: 409, message: "Could not allocate destination file")
            return false
        }
    }

    private func writeBody(_ data: Data) {
        guard request?.method == "POST", !finished else { return }
        let remaining = expectedBytes - receivedBytes
        guard remaining >= 0, Int64(data.count) <= remaining else {
            fail(status: 400, message: "Body exceeds Content-Length")
            return
        }
        do {
            try fileHandle?.write(contentsOf: data)
            receivedBytes += Int64(data.count)
            if receivedBytes == expectedBytes { finishUpload() }
        } catch {
            fail(status: 500, message: "Could not write upload")
        }
    }

    private func finishUpload() {
        guard let temporaryURL, let destinationURL else {
            fail(status: 500, message: "Upload state is incomplete")
            return
        }
        do {
            try fileHandle?.close()
            fileHandle = nil
            try FileManager.default.moveItem(at: temporaryURL, to: destinationURL)
            onReceive?(destinationURL)
            let encodedName = destinationURL.lastPathComponent
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            respond(status: 201, reason: "Created", json: "{\"ok\":true,\"name\":\"\(encodedName)\"}")
        } catch {
            fail(status: 500, message: "Could not finalize upload")
        }
    }

    private func fail(status: Int, message: String) {
        cleanupTemporaryFile()
        let escaped = message.replacingOccurrences(of: "\"", with: "\\\"")
        respond(status: status, reason: reason(for: status), json: "{\"ok\":false,\"error\":\"\(escaped)\"}")
    }

    private func respond(status: Int, reason: String, json: String) {
        guard !finished else { return }
        finished = true
        let body = Data(json.utf8)
        let header = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var response = Data(header.utf8)
        response.append(body)
        connection.send(content: response, completion: .contentProcessed { [weak self] _ in
            self?.connection.cancel()
            self?.onFinish()
        })
    }

    private func cleanupTemporaryFile() {
        try? fileHandle?.close()
        fileHandle = nil
        if let temporaryURL { try? FileManager.default.removeItem(at: temporaryURL) }
    }

    private func reason(for status: Int) -> String {
        switch status {
        case 400: "Bad Request"
        case 401: "Unauthorized"
        case 404: "Not Found"
        case 409: "Conflict"
        case 413: "Content Too Large"
        default: "Internal Server Error"
        }
    }
}
