import AppKit
import Combine
import Foundation
import UserNotifications

struct RecentTransfer: Identifiable, Hashable {
    let id: UUID
    let url: URL
    let receivedAt: Date

    var displayName: String { url.lastPathComponent }
}

@MainActor
final class AppModel: ObservableObject {
    private static let historyClearedAtKey = "historyClearedAt"
    @Published private(set) var recentTransfers: [RecentTransfer] = []
    @Published private(set) var isListening = false
    @Published private(set) var statusMessage = "正在启动接收服务…"

    let port: UInt16 = 53_317
    let token: String
    let deviceName: String

    private var server: TransferServer?
    private let receivePopup = ReceivePopupController()

    init() {
        token = PairingTokenStore.loadOrCreate()
        deviceName = Host.current().localizedName ?? "Mac"
        requestNotificationPermission()
        loadRecentTransfers()
        startServer()
    }

    var localAddress: String {
        LocalNetworkAddress.preferredIPv4Address() ?? "无局域网地址"
    }

    var pairingPayload: String? {
        guard let host = LocalNetworkAddress.preferredIPv4Address() else { return nil }
        let payload = PairingPayload(
            version: 1,
            name: deviceName,
            host: host,
            port: Int(port),
            token: token
        )
        return try? String(data: JSONEncoder().encode(payload), encoding: .utf8)
    }

    var pairingQRCode: NSImage? {
        guard let pairingPayload else { return nil }
        return QRCodeRenderer.image(for: pairingPayload, size: 210)
    }

    func reveal(_ transfer: RecentTransfer) {
        NSWorkspace.shared.activateFileViewerSelecting([transfer.url])
    }

    func open(_ transfer: RecentTransfer) {
        NSWorkspace.shared.open(transfer.url)
    }

    func revealInbox() {
        let folder = FileStore.inboxRootURL()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    func clearHistory() {
        recentTransfers = []
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.historyClearedAtKey)
    }

    func retryServer() {
        server?.stop()
        startServer()
    }

    private func startServer() {
        let receiver = TransferServer(port: port, token: token, deviceName: deviceName)
        receiver.onStateChange = { [weak self] listening, message in
            Task { @MainActor in
                self?.isListening = listening
                self?.statusMessage = message
            }
        }
        receiver.onReceive = { [weak self] url in
            Task { @MainActor in
                self?.recordReceivedFile(url)
            }
        }
        server = receiver
        receiver.start()
    }

    private func recordReceivedFile(_ url: URL) {
        recentTransfers.insert(
            RecentTransfer(id: UUID(), url: url, receivedAt: Date()),
            at: 0
        )
        recentTransfers = Array(recentTransfers.prefix(20))
        receivePopup.show(url: url)

        let content = UNMutableNotificationContent()
        content.title = "已收到文件"
        content.body = url.lastPathComponent
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func loadRecentTransfers() {
        let clearedAt = UserDefaults.standard.double(forKey: Self.historyClearedAtKey)
        recentTransfers = FileStore.recentFiles(limit: 20)
            .filter { clearedAt == 0 || $0.date.timeIntervalSince1970 > clearedAt }
            .map {
            RecentTransfer(id: UUID(), url: $0.url, receivedAt: $0.date)
        }
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
}
