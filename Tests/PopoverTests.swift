import AppKit
import SwiftUI

@MainActor
func checkMenuBarPopover() throws {
    guard let screen = NSScreen.main else { throw CheckFailure("No screen available") }
    let bar = NSStatusBar.system.thickness
    let frame = NSRect(x: screen.frame.midX, y: screen.frame.maxY - bar, width: 100, height: bar)
    let buttonWindow = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
    buttonWindow.isOpaque = false
    buttonWindow.backgroundColor = .clear
    buttonWindow.ignoresMouseEvents = true
    let button = NSView(frame: NSRect(origin: .zero, size: frame.size))
    buttonWindow.contentView = button
    buttonWindow.orderFrontRegardless()
    let shown = buttonWindow.frame
    let presenter = MenuBarPopoverPresenter()
    let popover = NSPopover()
    popover.behavior = .transient
    popover.animates = false
    let host = NSHostingController(rootView: Text("AI Usage").frame(width: 360, height: 48))
    host.sizingOptions = []
    popover.contentViewController = host
    defer {
        popover.close()
        buttonWindow.orderOut(nil)
    }

    func measure() throws -> NSRect {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        guard popover.isShown, let window = host.view.window else { throw CheckFailure("Popover closed") }
        let bounds = window.convertToScreen(host.view.convert(host.view.bounds, to: nil))
        guard screen.frame.contains(bounds) else {
            throw CheckFailure("Popover clipped by \(bounds.maxY - screen.frame.maxY) pt at top of screen")
        }
        return bounds
    }

    let height = min(574, screen.visibleFrame.height - 100)
    popover.contentSize = NSSize(width: 360, height: height)
    presenter.show(popover, from: button)
    let initial = try measure()
    guard let parent = host.view.window?.parent, host.view.window?.ignoresMouseEvents == false else {
        throw CheckFailure("Missing anchor or non-interactive popover")
    }
    guard abs(initial.midX - shown.midX) < 2, initial.maxY <= shown.minY else {
        throw CheckFailure("Popover did not open under the indicator")
    }

    // Move the status item above the screen as the full-screen menu bar retracts.
    for y in [screen.frame.maxY + 2 * bar, shown.minY] {
        buttonWindow.setFrameOrigin(NSPoint(x: shown.minX, y: y))
        for size in [height, height - 90, height] {
            popover.contentSize = NSSize(width: 360, height: size)
            let current = try measure()
            guard abs(current.midX - initial.midX) < 2, abs(current.maxY - initial.maxY) < 2 else {
                throw CheckFailure("Header moved from \(initial) to \(current)")
            }
        }
    }
    popover.close()
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    guard !parent.isVisible else { throw CheckFailure("Invisible anchor stayed on screen after close") }
    buttonWindow.setFrameOrigin(NSPoint(x: shown.minX - 100, y: shown.minY))
    presenter.show(popover, from: button)
    let reopened = try measure()
    guard abs(reopened.midX - buttonWindow.frame.midX) < 2 else {
        throw CheckFailure("Popover reopened over the previous indicator")
    }
    print("Passed popover auto-hide, resize, close and reopen checks")
}

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
