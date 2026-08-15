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
            recentSection
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 360)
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
                Button("Retry") { model.retryServer() }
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
                    .accessibilityLabel("Pairing QR code")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pair Android")
                        .font(.subheadline.weight(.semibold))
                    Text("Open TinyFerry on Android and scan this code once.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Label("\(model.localAddress):\(model.port)", systemImage: "network")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
        } else {
            ContentUnavailableView(
                "No local address",
                systemImage: "wifi.exclamationmark",
                description: Text("Connect this Mac to Wi-Fi, then try again.")
            )
            .frame(height: 120)
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recent files")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Open inbox") { model.revealInbox() }
                    .buttonStyle(.link)
            }

            if model.recentTransfers.isEmpty {
                Text("Files sent from Android will appear here.")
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
                Text(transfer.receivedAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.reveal(transfer)
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.plain)
            .help("Show in Finder")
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
            Button("Clear history") { model.clearHistory() }
                .disabled(model.recentTransfers.isEmpty)
            Spacer()
            Button("Quit TinyFerry") { NSApplication.shared.terminate(nil) }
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

