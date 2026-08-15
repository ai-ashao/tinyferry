import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MenuContentView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            pairingSection
            Divider()
            outgoingSection
            Divider()
            recentSection
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 360)
    }

    private var outgoingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("发送到 Android")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("选择文件") { model.chooseOutgoingFiles() }
                    .buttonStyle(.link)
            }

            if model.outgoingTransfers.isEmpty {
                Label("拖入文件，然后在 Android 上点击接收", systemImage: "arrow.down.doc")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .center)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                    .dropDestination(for: URL.self) { urls, _ in
                        model.queueOutgoingFiles(urls)
                    }
            } else {
                VStack(spacing: 4) {
                    ForEach(model.outgoingTransfers.prefix(4)) { file in
                        HStack(spacing: 9) {
                            FileThumbnail(url: file.url)
                            Text(file.displayName)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Button {
                                model.removeOutgoingFile(file)
                            } label: {
                                Image(systemName: "xmark.circle")
                            }
                            .buttonStyle(.plain)
                            .help("从待发送列表移除")
                        }
                        .padding(.vertical, 3)
                    }
                    if model.outgoingTransfers.count > 4 {
                        Text("另有 \(model.outgoingTransfers.count - 4) 个文件")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.queueOutgoingFiles(urls)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: model.isListening ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle")
                .foregroundStyle(model.isListening ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("TinyFerry")
                    .font(.headline)
                Text(model.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if !model.isListening {
                Button("重试") { model.retryServer() }
            }
        }
    }

    @ViewBuilder
    private var pairingSection: some View {
        if let image = model.pairingQRCode {
            HStack(alignment: .center, spacing: 14) {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 128, height: 128)
                    .accessibilityLabel("配对二维码")
                VStack(alignment: .leading, spacing: 8) {
                    Text("配对 Android")
                        .font(.subheadline.weight(.semibold))
                    Text("在 Android 上打开 TinyFerry，扫描一次即可完成配对。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Label("\(model.localAddress):\(model.port)", systemImage: "network")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
        } else {
            ContentUnavailableView(
                "未找到局域网地址",
                systemImage: "wifi.exclamationmark",
                description: Text("请将这台 Mac 连接到 Wi-Fi，然后重试。")
            )
            .frame(height: 120)
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("最近文件")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("打开接收文件夹") { model.revealInbox() }
                    .buttonStyle(.link)
            }

            if model.recentTransfers.isEmpty {
                Text("从 Android 发送的文件会显示在这里。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .center)
            } else {
                VStack(spacing: 4) {
                    ForEach(model.recentTransfers.prefix(6)) { transfer in
                        recentRow(transfer)
                    }
                }
            }
        }
    }

    private func recentRow(_ transfer: RecentTransfer) -> some View {
        HStack(spacing: 9) {
            FileThumbnail(url: transfer.url)
            VStack(alignment: .leading, spacing: 2) {
                Text(transfer.displayName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            Spacer()
            Button {
                model.reveal(transfer)
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.plain)
            .help("在访达中显示")
        }
        .contentShape(Rectangle())
        .onTapGesture { model.open(transfer) }
        .onDrag {
            NSItemProvider(contentsOf: transfer.url) ?? NSItemProvider(object: transfer.url as NSURL)
        }
        .padding(.vertical, 4)
    }

    private var footer: some View {
        HStack {
            Button("清空记录") { model.clearHistory() }
                .disabled(model.recentTransfers.isEmpty)
            Spacer()
            Button("退出 TinyFerry") { NSApplication.shared.terminate(nil) }
        }
        .font(.caption)
    }
}

private struct FileThumbnail: View {
    let url: URL

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 28, height: 28)
    }
}
