import AppKit
import Combine
import SwiftUI

@MainActor
final class StatusBarAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = AppModel()
    private var statusItem: NSStatusItem?
    private var panel: NSPanel?
    private var hostingController: NSHostingController<MenuContentView>?
    private var modelChanges: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureStatusItem()
        configurePanel()
        modelChanges = model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.resizePanelKeepingTopEdge() }
        }
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = item.button else { return }
        let image = NSImage(systemSymbolName: "arrow.left.arrow.right.circle.fill", accessibilityDescription: "TinyFerry")
        image?.isTemplate = true
        button.image = image
        button.toolTip = "TinyFerry"
        button.target = self
        button.action = #selector(togglePanel)
        statusItem = item
    }

    private func configurePanel() {
        let controller = NSHostingController(rootView: MenuContentView(model: model))
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 480),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "TinyFerry"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentViewController = controller
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        hostingController = controller
        self.panel = panel
        resizePanelKeepingTopEdge()
    }

    @objc private func togglePanel() {
        guard let panel else { return }
        if panel.isVisible {
            panel.orderOut(nil)
            return
        }

        resizePanelKeepingTopEdge()
        positionPanelBelowStatusItem()
        panel.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func resizePanelKeepingTopEdge() {
        guard let panel, let hostingController else { return }
        hostingController.view.layoutSubtreeIfNeeded()
        let oldTop = panel.frame.maxY
        let fittingHeight = hostingController.view.fittingSize.height
        let maximumHeight = (panel.screen ?? NSScreen.main)?.visibleFrame.height ?? fittingHeight
        let contentHeight = min(fittingHeight, maximumHeight - 32)
        panel.setContentSize(NSSize(width: 360, height: max(contentHeight, 240)))
        if panel.isVisible {
            panel.setFrameOrigin(NSPoint(x: panel.frame.minX, y: oldTop - panel.frame.height))
        }
    }

    private func positionPanelBelowStatusItem() {
        guard let panel,
              let buttonWindow = statusItem?.button?.window,
              let screen = buttonWindow.screen ?? NSScreen.main
        else {
            panel?.center()
            return
        }

        let visibleFrame = screen.visibleFrame
        let anchorFrame = buttonWindow.frame
        let idealX = anchorFrame.midX - panel.frame.width / 2
        let x = min(max(idealX, visibleFrame.minX + 8), visibleFrame.maxX - panel.frame.width - 8)
        let idealY = anchorFrame.minY - panel.frame.height - 6
        let y = max(idealY, visibleFrame.minY + 8)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func windowWillClose(_ notification: Notification) {
        panel?.orderOut(nil)
    }
}
