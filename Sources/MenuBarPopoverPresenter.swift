import AppKit

@MainActor
final class MenuBarPopoverPresenter: NSObject, NSPopoverDelegate {
    private weak var current: NSPopover?

    // NSPopover follows its parent window even when macOS slides the menu bar
    // offscreen. Keep a stationary, non-interactive anchor on the clicked display.
    private lazy var anchor: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        return panel
    }()

    func show(_ popover: NSPopover, from sender: NSView) {
        guard let window = sender.window, let view = anchor.contentView else { return }
        let button = window.convertToScreen(sender.convert(sender.bounds, to: nil))
        let point: NSPoint
        if let screen = window.screen, screen.frame.intersects(button), button.maxY >= screen.visibleFrame.maxY - 1 {
            point = NSPoint(x: button.midX, y: button.minY)
        } else {
            // A system-hosted status item can report a placeholder frame outside the screen.
            let click = NSEvent.mouseLocation
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(click) }) else { return }
            let inset = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
            point = NSPoint(x: click.x, y: min(screen.visibleFrame.maxY, screen.frame.maxY - inset))
        }

        anchor.setFrame(NSRect(x: point.x - 1, y: point.y - 1, width: 2, height: 1), display: false)
        anchor.orderFrontRegardless()
        current = popover
        popover.delegate = self
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        if !popover.isShown { hideAnchor() }
    }

    func popoverDidClose(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover, popover === current else { return }
        hideAnchor()
    }

    private func hideAnchor() {
        current = nil
        anchor.orderOut(nil)
    }
}
