import AppKit
import InterphaseCore
import Observation
import SwiftUI

struct TimerPhaseCue: Equatable {
    let phase: TimerPhase
    let isRunning: Bool
    var previewTime: String? = nil

    var title: String {
        let name = phase == .shortBreak ? "Break" : phase.title
        return "\(name) \(isRunning ? "started" : "ready")"
    }
}

@MainActor
@Observable
final class TimerPanelPlacement {
    fileprivate(set) var isDocked = true
    fileprivate(set) var phaseCue: TimerPhaseCue?
}

@MainActor
final class TimerPanel: NSPanel {
    private enum CuePresentation {
        case previouslyHidden, visible, interactive
    }

    private struct MenuBarAnchor {
        let displayID: CGDirectDisplayID
        let x: CGFloat
    }

    private struct WindowNeighbors {
        let above: Int?
        let below: Int?

        init?(around windowNumber: Int) {
            let numbers = Self.normalWindowNumbers()
            guard let index = numbers.firstIndex(of: windowNumber) else { return nil }
            above = index > 0 ? numbers[index - 1] : nil
            below = index + 1 < numbers.count ? numbers[index + 1] : nil
        }

        @MainActor
        func restore(_ panel: NSWindow) {
            let numbers = Self.normalWindowNumbers()
            if let above, numbers.contains(above) {
                panel.order(.below, relativeTo: above)
            } else if let below, numbers.contains(below) {
                panel.order(.above, relativeTo: below)
            }
        }

        private static func normalWindowNumbers() -> [Int] {
            let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
            let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
            return windows.compactMap { window in
                guard window[kCGWindowLayer as String] as? Int == NSWindow.Level.normal.rawValue else { return nil }
                return window[kCGWindowNumber as String] as? Int
            }
        }
    }

    private weak var statusButton: NSStatusBarButton?
    private let glassView: NSGlassEffectView
    private let passiveBackdrop: NSVisualEffectView
    private let placement = TimerPanelPlacement()
    private var lastMenuBarAnchor: MenuBarAnchor?
    private var pendingDockedDismissal: DispatchWorkItem?
    private var phaseCueTask: Task<Void, Never>?
    private var cuePresentation: CuePresentation?
    private var cueUsesAllSpaces = false
    private var previousWindowNeighbors: WindowNeighbors?
    var isDocked: Bool { placement.isDocked }
    var isShowingPassivePhaseCue: Bool { cuePresentation != nil && cuePresentation != .interactive }

    init(statusButton: NSStatusBarButton, glassClarity: Double, content: (TimerPanelPlacement) -> TimerView) {
        self.statusButton = statusButton
        let size = NSSize(width: 314, height: 242)
        let bounds = NSRect(origin: .zero, size: size)
        glassView = NSGlassEffectView(frame: bounds)
        passiveBackdrop = NSVisualEffectView(frame: bounds)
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

        glassView.style = .clear
        setGlassClarity(glassClarity)
        glassView.cornerRadius = 24
        glassView.contentView = NSHostingView(rootView: content(placement).environment(\.appearsActive, true))

        passiveBackdrop.material = .popover
        passiveBackdrop.blendingMode = .behindWindow
        passiveBackdrop.state = .active
        passiveBackdrop.maskImage = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 24, yRadius: 24).fill()
            return true
        }
        passiveBackdrop.isHidden = true

        let surface = NSView(frame: bounds)
        surface.addSubview(passiveBackdrop)
        surface.addSubview(glassView)
        contentView = surface
        setContentSize(size)
    }

    func setGlassClarity(_ clarity: Double) {
        glassView.tintColor = clarity == 1 ? nil : NSColor.windowBackgroundColor.withAlphaComponent(0.52 * (1 - clarity))
    }

    override var canBecomeKey: Bool { cuePresentation == nil || cuePresentation == .interactive }

    override func resignKey() {
        super.resignKey()
        guard isDocked else { return }
        cancelPendingDockedDismissal()
        // Let AppKit finish assigning focus to the next window before ordering this one out.
        let dismissal = DispatchWorkItem { [weak self] in
            guard let self else { return }
            pendingDockedDismissal = nil
            if !isKeyWindow { dismissIfDocked() }
        }
        pendingDockedDismissal = dismissal
        DispatchQueue.main.async(execute: dismissal)
    }

    func show() {
        cancelPendingDockedDismissal()
        makeCueInteractive()
        positionForPresentation()
        makeKeyAndOrderFront(nil)
    }

    func showPhaseCue(_ cue: TimerPhaseCue) {
        let wasAboutToHide = pendingDockedDismissal != nil && !isKeyWindow
        cancelPendingDockedDismissal()
        if placement.phaseCue == nil {
            cueUsesAllSpaces = !isDocked && !isOnActiveSpace
            if !isVisible || wasAboutToHide {
                cuePresentation = .previouslyHidden
                if !isVisible { positionForPresentation(preferSavedAnchor: true) }
            } else if isKeyWindow {
                cuePresentation = .interactive
            } else {
                cuePresentation = .visible
                if !isDocked && isOnActiveSpace {
                    previousWindowNeighbors = WindowNeighbors(around: windowNumber)
                }
            }
        }
        placement.phaseCue = cue
        // The native glass compositor treats non-key windows differently. Keep a live
        // desktop material behind it during an alert without activating the timer.
        passiveBackdrop.isHidden = cuePresentation == .interactive
        applyWindowBehavior()
        if !isKeyWindow { orderFrontRegardless() }

        phaseCueTask?.cancel()
        phaseCueTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            guard let self else { return }
            if self.cuePresentation == .previouslyHidden {
                self.orderOut(nil)
            } else {
                let neighbors = self.isShowingPassivePhaseCue ? self.previousWindowNeighbors : nil
                self.clearPhaseCue()
                neighbors?.restore(self)
            }
        }
    }

    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        cancelPendingDockedDismissal()
        clearPhaseCue()
    }

    private func cancelPendingDockedDismissal() {
        pendingDockedDismissal?.cancel()
        pendingDockedDismissal = nil
    }

    private func clearPhaseCue() {
        guard placement.phaseCue != nil else { return }
        phaseCueTask?.cancel()
        phaseCueTask = nil
        cuePresentation = nil
        cueUsesAllSpaces = false
        previousWindowNeighbors = nil
        placement.phaseCue = nil
        passiveBackdrop.isHidden = true
        applyWindowBehavior()
    }

    private func makeCueInteractive() {
        if cuePresentation != nil {
            cuePresentation = .interactive
            passiveBackdrop.isHidden = true
        }
    }

    private func positionForPresentation(preferSavedAnchor: Bool = false) {
        if isDocked {
            if let target = dockingTarget(preferSavedAnchor: preferSavedAnchor) { setFrameOrigin(target.frame.origin) }
        } else if !NSScreen.screens.contains(where: { $0.visibleFrame.contains(dragRegionCenter) }) {
            center()
        }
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
        if event.type == .leftMouseDown || event.type == .rightMouseDown,
           cuePresentation != nil, cuePresentation != .interactive {
            makeCueInteractive()
            makeKey()
        }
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
        let desiredLevel: NSWindow.Level = isDocked || placement.phaseCue != nil ? .floating : .normal
        if level != desiredLevel { level = desiredLevel }

        let behavior: NSWindow.CollectionBehavior
        if isDocked {
            behavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        } else if cueUsesAllSpaces {
            behavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        } else {
            behavior = [.managed]
        }
        if collectionBehavior != behavior { collectionBehavior = behavior }
    }

    func rememberMenuBarAnchor() {
        if let live = liveMenuBarAnchor() { lastMenuBarAnchor = live.anchor }
    }

    private func dockingTarget(preferSavedAnchor: Bool = false) -> (frame: NSRect, anchorX: CGFloat, screen: NSScreen)? {
        let screens = NSScreen.screens
        let saved = lastMenuBarAnchor.flatMap { anchor in
            screens.first { self.displayID(for: $0) == anchor.displayID && ($0.frame.minX...$0.frame.maxX).contains(anchor.x) }
                .map { (anchor: anchor, screen: $0) }
        }
        // Automatic cues can arrive while the countdown is changing the status item's width.
        let live = preferSavedAnchor && saved != nil ? nil : liveMenuBarAnchor()
        if let live { lastMenuBarAnchor = live.anchor }
        let anchor = live ?? saved
        let mouse = NSEvent.mouseLocation
        let pointerScreen = screens.first { $0.frame.contains(mouse) }
        guard let screen = anchor?.screen ?? pointerScreen ?? NSScreen.main else { return nil }
        let available = screen.visibleFrame.insetBy(dx: 8, dy: 0)
        let anchorX = anchor?.anchor.x ?? available.maxX
        let maxX = max(available.minX, available.maxX - frame.width)
        let x = min(max(available.minX, anchorX - frame.width / 2), maxX)
        let y = max(available.minY, menuBarBottom(on: screen) - frame.height - 6)
        return (NSRect(origin: NSPoint(x: x, y: y), size: frame.size), anchorX, screen)
    }

    private func liveMenuBarAnchor() -> (anchor: MenuBarAnchor, screen: NSScreen)? {
        guard let button = statusButton, let host = button.window, let screen = host.screen,
              let displayID = displayID(for: screen) else { return nil }
        let rect = host.convertToScreen(button.convert(button.bounds, to: nil))
        guard !rect.isEmpty, rect.midX.isFinite, rect.midY.isFinite,
              (screen.frame.minX...screen.frame.maxX).contains(rect.midX),
              rect.maxY >= menuBarBottom(on: screen) - 4, rect.minY <= screen.frame.maxY + 4
        else { return nil }
        return (MenuBarAnchor(displayID: displayID, x: rect.midX), screen)
    }

    private func menuBarBottom(on screen: NSScreen) -> CGFloat {
        min(screen.visibleFrame.maxY, screen.frame.maxY - NSStatusBar.system.thickness)
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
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
