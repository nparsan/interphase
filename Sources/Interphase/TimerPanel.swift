import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class TimerPanelPlacement {
    fileprivate(set) var isDocked = true
}

@MainActor
final class TimerPanel: NSPanel {
    private weak var statusButton: NSStatusBarButton?
    private let placement = TimerPanelPlacement()
    var isDocked: Bool { placement.isDocked }

    init(statusButton: NSStatusBarButton, content: (TimerPanelPlacement) -> TimerView) {
        self.statusButton = statusButton
        let size = NSSize(width: 314, height: 242)
        super.init(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        title = "Interphase Timer"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        applyWindowBehavior()

        let panelBounds = NSRect(origin: .zero, size: size)
        let glass = NSGlassEffectView(frame: panelBounds)
        glass.style = .clear
        glass.cornerRadius = 24
        glass.contentView = NSHostingView(rootView: content(placement))
        contentView = glass
        setContentSize(size)
    }

    override var canBecomeKey: Bool { true }

    override func resignKey() {
        super.resignKey()
        // Let AppKit finish assigning focus to the next window before ordering this one out.
        DispatchQueue.main.async { [weak self] in
            guard let self, !isKeyWindow else { return }
            dismissIfDocked()
        }
    }

    func show() {
        if isDocked {
            if let target = dockingTarget() { setFrameOrigin(target.frame.origin) }
        } else if !NSScreen.screens.contains(where: { $0.visibleFrame.contains(dragRegionCenter) }) {
            center()
        }
        makeKeyAndOrderFront(nil)
    }

    func dismissIfDocked() {
        if isDocked { orderOut(nil) }
    }

    func detach() {
        guard isDocked else { return }
        placement.isDocked = false
        applyWindowBehavior()
    }

    func dock() {
        guard let target = dockingTarget() else { return }
        dock(at: target.frame.origin)
    }

    func finishDragging() {
        let snapArea = frame.insetBy(dx: -35, dy: 0)
        guard let target = dockingTarget(),
              target.screen.frame.contains(NSEvent.mouseLocation),
              abs(frame.maxY - target.frame.maxY) <= 45,
              (snapArea.minX...snapArea.maxX).contains(target.anchorX)
        else { return }
        dock(at: target.frame.origin)
    }

    override func cancelOperation(_ sender: Any?) { orderOut(sender) }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown,
           event.charactersIgnoringModifiers == "\u{1B}",
           shortcutModifiers(event).isEmpty {
            cancelOperation(nil)
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isKeyWindow,
           event.charactersIgnoringModifiers == "q",
           shortcutModifiers(event) == .command {
            NSApp.terminate(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    private func shortcutModifiers(_ event: NSEvent) -> NSEvent.ModifierFlags {
        event.modifierFlags.intersection([.command, .control, .option, .shift])
    }

    private var dragRegionCenter: NSPoint {
        NSPoint(x: frame.midX, y: frame.maxY - 30)
    }

    private func dock(at origin: NSPoint) {
        placement.isDocked = true
        applyWindowBehavior()
        setFrameOrigin(origin)
    }

    private func applyWindowBehavior() {
        level = isDocked ? .floating : .normal
        collectionBehavior = isDocked
            ? [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
            : [.managed]
    }

    private func dockingTarget() -> (frame: NSRect, anchorX: CGFloat, screen: NSScreen)? {
        let mouse = NSEvent.mouseLocation
        let host = statusButton?.window
        let pointerScreen = NSScreen.screens.first { $0.frame.contains(mouse) }
        guard let screen = host?.screen ?? pointerScreen ?? NSScreen.main else { return nil }

        let anchor = statusButton.flatMap { button in
            host?.convertToScreen(button.convert(button.bounds, to: nil))
        }
        let available = screen.visibleFrame.insetBy(dx: 8, dy: 0)
        let anchorX = anchor?.midX ?? available.maxX
        let maxX = max(available.minX, available.maxX - frame.width)
        let x = min(max(available.minX, anchorX - frame.width / 2), maxX)
        let menuBarBottom = min(available.maxY, screen.frame.maxY - NSStatusBar.system.thickness)
        let y = max(available.minY, menuBarBottom - frame.height - 6)
        return (NSRect(origin: NSPoint(x: x, y: y), size: frame.size), anchorX, screen)
    }
}

struct TimerDragRegion: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        private var start: (pointer: NSPoint, origin: NSPoint)?
        private var moved = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            start = (NSEvent.mouseLocation, window.frame.origin)
            moved = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start, let panel = window as? TimerPanel else { return }
            let pointer = NSEvent.mouseLocation
            let dx = pointer.x - start.pointer.x
            let dy = pointer.y - start.pointer.y
            guard moved || hypot(dx, dy) >= 5 else { return }
            if !moved {
                moved = true
                panel.detach()
            }
            panel.setFrameOrigin(NSPoint(x: start.origin.x + dx, y: start.origin.y + dy))
        }

        override func mouseUp(with event: NSEvent) {
            if moved { (window as? TimerPanel)?.finishDragging() }
            start = nil
            moved = false
        }
    }
}
