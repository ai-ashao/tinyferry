import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ReceivePopupController {
    private var panel: NSPanel?

    func show(url: URL) {
        let content = ReceivePopupView(url: url) { [weak self] in
            self?.panel?.close()
        }

        let panel = panel ?? makePanel()
        panel.contentViewController = NSHostingController(rootView: content)
        position(panel)
        NSApplication.shared.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 390, height: 460),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "TinyFerry"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        return panel
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            panel.center()
            return
        }
        let visible = screen.visibleFrame
        let frame = panel.frame
        panel.setFrameOrigin(
            NSPoint(
                x: visible.maxX - frame.width - 20,
                y: visible.maxY - frame.height - 20
            )
        )
    }
}

private struct ReceivePopupView: View {
    let url: URL
    let close: () -> Void

    @State private var copied = false

    private var isImage: Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }

    private var previewImage: NSImage {
        if isImage, let image = NSImage(contentsOf: url) {
            return image
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Label("已收到文件", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                Text(url.lastPathComponent)
                    .font(.subheadline)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }

            preview

            HStack(spacing: 10) {
                Button(copied ? "已复制" : (isImage ? "复制图片" : "复制文件")) {
                    copyToPasteboard()
                    copied = true
                }
                .keyboardShortcut("c", modifiers: .command)
                .buttonStyle(.borderedProminent)

                Button("在访达中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("关闭", action: close)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 390, height: 460)
    }

    @ViewBuilder
    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.65))
            Image(nsImage: previewImage)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .padding(isImage ? 8 : 72)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(.separator, lineWidth: 1)
        }
    }

    private func copyToPasteboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if isImage, let image = NSImage(contentsOf: url) {
            pasteboard.writeObjects([image])
        } else {
            pasteboard.writeObjects([url as NSURL])
        }
    }
}
