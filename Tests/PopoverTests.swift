import AppKit

@MainActor
func checkMenuBarPopover() throws {
    let controller = MenuBarController(settings: .shared, registry: .shared)
    defer { controller.statusItems.forEach { NSStatusBar.system.removeStatusItem($0) } }
    guard let item = controller.statusItems.first, let menu = item.menu, let button = item.button else {
        throw CheckFailure("Status item has no native menu to keep the menu bar visible")
    }

    func duringTracking(after delay: TimeInterval, _ body: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(fire: Date().addingTimeInterval(delay), interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated { body() }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        return timer
    }

    // Send events to the menu content directly. AppKit can otherwise interpret
    // synthetic clicks as outside the status menu when the menu bar auto-hides.
    func click(x: CGFloat, y: CGFloat) {
        guard let view = menu.items.first?.view, let window = view.window else { return }
        let point = view.convert(NSPoint(x: x, y: view.isFlipped ? y : view.bounds.height - y), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1) else { continue }
            if type == .leftMouseDown {
                view.mouseDown(with: event)
            } else {
                view.mouseUp(with: event)
            }
        }
    }

    func bounds() -> NSRect? {
        guard button.isHighlighted, let view = menu.items.first?.view,
              let window = view.window, window.isVisible, let screen = window.screen else { return nil }
        let rect = window.convertToScreen(view.convert(view.bounds, to: nil))
        let bar = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
        guard screen.frame.contains(rect), rect.maxY <= screen.frame.maxY - bar + 1,
              rect.width >= 360, rect.height > 85 else { return nil }
        return rect
    }

    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    for useShortcut in [false, true] {
        var before: NSRect?
        var after: NSRect?
        let change = duringTracking(after: 0.45) {
            before = bounds()
            guard let view = menu.items.first?.view, let window = view.window else { return }
            // Simulate a provider update and interact only with the preview's own menu.
            ProviderRegistry.shared.objectWillChange.send()
            let selectCodex = button.identifier?.rawValue == "cursor"
            if useShortcut {
                let key = selectCodex ? "2" : "1"
                guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: key, charactersIgnoringModifiers: key,
                    isARepeat: false, keyCode: selectCodex ? 19 : 18) else { return }
                view.keyDown(with: event)
                return
            }
            let x: CGFloat = selectCodex ? 115 : 35
            click(x: x, y: 24)
        }
        let finish = duringTracking(after: 1) {
            after = bounds()
            menu.cancelTracking()
        }
        button.performClick(nil)
        change.invalidate()
        finish.invalidate()
        guard let before, let after else {
            throw CheckFailure("Status menu lost its highlight or moved offscreen")
        }
        guard abs(before.maxY - after.maxY) < 2, before.height != after.height else {
            let input = useShortcut ? "Shortcut" : "Click"
            throw CheckFailure("\(input) did not resize in place from \(before) to \(after)")
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        guard !button.isHighlighted, menu.items.first?.view == nil else {
            throw CheckFailure("Status item stayed active after closing the menu")
        }
    }

    // An embedded SwiftUI Menu can swallow gear clicks during native menu tracking.
    let preferences = AppWindows.shared.preferences
    defer { preferences.orderOut(nil) }
    let gear = duringTracking(after: 0.4) {
        click(x: 337, y: 24)
    }
    let settings = duringTracking(after: 0.8) {
        click(x: 260, y: 62)
    }
    let timeout = duringTracking(after: 1.5) { menu.cancelTracking() }
    button.performClick(nil)
    [gear, settings, timeout].forEach { $0.invalidate() }
    RunLoop.main.run(until: Date().addingTimeInterval(0.35))
    guard preferences.isVisible, !button.isHighlighted, menu.items.first?.view == nil else {
        throw CheckFailure("Clicking the gear and Settings did not open preferences")
    }
    print("Passed native status menu tracking, click, shortcut, resize, reopen and settings checks")
}

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
