import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ReceivePopupController {
    private let contentSize = NSSize(width: 390, height: 460)
    private var panel: NSPanel?

    func show(url: URL) {
        let content = ReceivePopupView(url: url) { [weak self] in
            self?.panel?.close()
        }

        let panel = panel ?? makePanel()
        panel.contentViewController = NSHostingController(rootView: content)
        NSApplication.shared.activate(ignoringOtherApps: true)
        panel.setContentSize(contentSize)
        panel.contentMinSize = contentSize
        panel.contentMaxSize = contentSize
        panel.contentView?.layoutSubtreeIfNeeded()
        position(panel)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: contentSize),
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
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else {
            panel.center()
            return
        }
        let visible = screen.visibleFrame
        let frame = panel.frame
        let margin: CGFloat = 20
        let x = min(
            max(visible.minX + margin, visible.maxX - frame.width - margin),
            visible.maxX - frame.width
        )
        let y = min(
            max(visible.minY, visible.maxY - frame.height - margin),
            visible.maxY - frame.height
        )
        panel.setFrameOrigin(NSPoint(x: x, y: y))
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
