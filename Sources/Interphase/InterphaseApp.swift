import AppKit
import InterphaseCore
import SwiftUI
import UniformTypeIdentifiers

@main
enum InterphaseApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = InterphaseDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class InterphaseDelegate: NSObject, NSApplicationDelegate {
    private let state = InterphaseState()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var timerPanel: TimerPanel?
    private var activityWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var isTransferringHistory = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemPressed)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            timerPanel = TimerPanel(statusButton: button, glassClarity: state.timerGlassClarity) { placement in
                TimerView(
                    state: state,
                    placement: placement,
                    showActivity: { [weak self] in self?.showActivity() },
                    showSettings: { [weak self] in self?.showSettings() },
                    dock: { [weak self] in self?.timerPanel?.dock() },
                    hide: { [weak self] in self?.timerPanel?.orderOut(nil) },
                    quit: { NSApp.terminate(nil) },
                    previewBreakCue: { [weak self] in self?.previewBreakCue(isRunning: $0) }
                )
            }
        }

        state.onStatusChange = { [weak self] in self?.updateStatusItem() }
        state.onGlassClarityChange = { [weak self] in self?.timerPanel?.setGlassClarity($0) }
        state.onGoalReached = { [weak self] in self?.showGoalOnActiveWindow() }
        state.onPhaseCompleted = { [weak self] in self?.showPhaseCue() }
        state.onIntervalStarted = { [weak self] in
            guard let self, let timerPanel,
                  timerPanel.isShowingPassivePhaseCue || !timerPanel.isVisible || !timerPanel.occlusionState.contains(.visible) else { return }
            showPhaseCue()
        }
        updateStatusItem()
        state.startTicker()
        InterphaseShortcuts.install(
            toggle: { [weak self] in self?.state.toggle() },
            showTimer: { [weak self] in self?.showTimer() },
            showActivity: { [weak self] in self?.showActivity() }
        )
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showTimer()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        showGoalOnActiveWindow()
    }

    @objc private func statusItemPressed(_ sender: NSStatusBarButton) {
        guard let timerPanel else { return }
        timerPanel.rememberMenuBarAnchor()
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            showQuickActions(from: sender)
            return
        }
        let shouldDismiss = timerPanel.isDocked && timerPanel.isVisible && !timerPanel.isShowingPassivePhaseCue
        // Present after AppKit finishes dispatching the status bar button's click.
        DispatchQueue.main.async { [weak self] in
            if shouldDismiss {
                self?.timerPanel?.dismissIfDocked()
            } else {
                self?.showTimer()
            }
        }
    }

    private func showQuickActions(from button: NSStatusBarButton) {
        let status = state.engine.status
        let timerAction = switch status {
        case .ready: "Start"
        case .running: "Pause"
        case .paused: "Resume"
        }
        let menu = NSMenu()
        let toggle = menu.addItem(withTitle: timerAction, action: #selector(toggleFromMenu(_:)), keyEquivalent: "")
        toggle.target = self
        toggle.representedObject = status
        menu.addItem(.separator())
        menu.addItem(withTitle: "Activity", action: #selector(showActivity), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Interphase", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        let bottom = button.isFlipped ? button.bounds.maxY : button.bounds.minY
        menu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: bottom), in: button)
    }

    @objc private func toggleFromMenu(_ sender: NSMenuItem) {
        guard let status = sender.representedObject as? TimerStatus, status == state.engine.status else { return }
        state.toggle()
    }

    private func showTimer() {
        timerPanel?.show()
        if timerPanel?.isVisible == true { state.presentGoalCelebration(on: .timer) }
    }

    private func showPhaseCue() {
        timerPanel?.showPhaseCue(.init(phase: state.engine.phase, isRunning: state.engine.status == .running))
        if timerPanel?.isVisible == true { state.presentGoalCelebration(on: .timer) }
    }

    private func previewBreakCue(isRunning: Bool) {
        #if DEBUG
        let seconds = state.engine.settings.shortBreakMinutes * 60 - (isRunning ? 1 : 0)
        timerPanel?.showPhaseCue(.init(
            phase: .shortBreak,
            isRunning: isRunning,
            previewTime: String(format: "%02d:%02d", seconds / 60, seconds % 60)
        ))
        #endif
    }

    private func showGoalOnActiveWindow() {
        if timerPanel?.isKeyWindow == true {
            state.presentGoalCelebration(on: .timer)
        } else if NSApp.isActive && activityWindow?.isKeyWindow == true {
            state.presentGoalCelebration(on: .activity)
        }
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        timerPanel?.rememberMenuBarAnchor()
        let status = state.engine.status
        let active = status != .ready
        button.image = StatusItemIcon.image(progress: state.engine.progress(at: state.now))
        button.imagePosition = .imageLeading
        if active && state.showCountdown {
            button.attributedTitle = NSAttributedString(string: state.timeText, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            ])
        } else {
            button.title = ""
        }
        let description: String
        switch status {
        case .ready: description = "Interphase"
        case .running: description = "\(state.engine.phase.title), \(state.timeText)"
        case .paused: description = "Paused, \(state.engine.phase.title), \(state.timeText)"
        }
        button.toolTip = description
        button.setAccessibilityLabel(description)
    }

    @objc private func showActivity() {
        timerPanel?.dismissIfDocked()
        if activityWindow == nil {
            activityWindow = makeWindow(
                title: "Activity",
                size: NSSize(width: 880, height: 510),
                minimum: NSSize(width: 680, height: 470),
                content: ActivityWindow(
                    state: state,
                    importCSV: { [weak self] in self?.importHistory() },
                    exportCSV: { [weak self] in self?.exportHistory() }
                )
            )
            activityWindow?.titleVisibility = .hidden
        }
        bringForward(activityWindow)
        if activityWindow?.isVisible == true { state.presentGoalCelebration(on: .activity) }
    }

    private func importHistory() {
        guard let window = activityWindow, !isTransferringHistory else { return }
        isTransferringHistory = true
        let panel = NSOpenPanel()
        panel.title = "Import Focus History"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self, weak window] response in
            guard let self else { return }
            guard response == .OK, let window, let url = panel.url else {
                isTransferringHistory = false
                return
            }
            Task {
                defer { isTransferringHistory = false }
                do {
                    let imported = try await Task.detached(priority: .userInitiated) {
                        try FocusHistoryCSV.read(from: url)
                    }.value
                    let count = try state.importHistory(imported)
                    let message = switch count {
                    case 0: "No new sessions"
                    case 1: "Imported 1 session"
                    default: "Imported \(count) sessions"
                    }
                    if window.isVisible { showHistoryAlert(message, in: window) }
                } catch {
                    if window.isVisible {
                        showHistoryAlert("Couldn’t import CSV", detail: error.localizedDescription, in: window)
                    }
                }
            }
        }
    }

    private func exportHistory() {
        guard let window = activityWindow, !isTransferringHistory else { return }
        isTransferringHistory = true
        let panel = NSSavePanel()
        panel.title = "Export Focus History"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "Interphase History.csv"
        panel.beginSheetModal(for: window) { [weak self, weak window] response in
            guard let self else { return }
            guard response == .OK, let window, let url = panel.url else {
                isTransferringHistory = false
                return
            }
            let history = state.engine.history
            Task {
                defer { isTransferringHistory = false }
                do {
                    try await Task.detached(priority: .userInitiated) {
                        try FocusHistoryCSV.write(history, to: url)
                    }.value
                } catch {
                    if window.isVisible {
                        showHistoryAlert("Couldn’t export CSV", detail: error.localizedDescription, in: window)
                    }
                }
            }
        }
    }

    private func showHistoryAlert(_ message: String, detail: String = "", in window: NSWindow) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        alert.beginSheetModal(for: window)
    }

    @objc private func showSettings() {
        timerPanel?.dismissIfDocked()
        if settingsWindow == nil {
            settingsWindow = makeWindow(
                title: "Interphase Settings",
                size: NSSize(width: 460, height: 355),
                minimum: nil,
                content: SettingsView(state: state)
            )
        }
        guard let settingsWindow else { return }
        let wasHidden = !settingsWindow.isVisible
        bringForward(settingsWindow)
        if wasHidden { settingsWindow.makeFirstResponder(nil) }
    }

    private func makeWindow<Content: View>(
        title: String, size: NSSize, minimum: NSSize?, content: Content
    ) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled, .closable]
        if minimum != nil { style.formUnion([.miniaturizable, .resizable]) }
        let window = UtilityWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: style,
            backing: .buffered, defer: false
        )
        window.openSettings = { [weak self] in self?.showSettings() }
        window.title = title
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.moveToActiveSpace)
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = []
        window.contentViewController = controller
        window.setContentSize(size)
        if let minimum { window.contentMinSize = minimum }
        window.center()
        return window
    }

    private func bringForward(_ window: NSWindow?) {
        guard let window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        // Select the requested window before activation can restore a window in another Space.
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

private final class UtilityWindow: NSWindow {
    var openSettings: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard isKeyWindow, attachedSheet == nil, modifiers == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "w": performClose(nil)
        case ",": openSettings?()
        case "q": NSApp.terminate(nil)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}

private struct ActivityWindow: View {
    let state: InterphaseState
    let importCSV: () -> Void
    let exportCSV: () -> Void

    var body: some View {
        DashboardView(
            sessions: state.engine.history,
            dailyGoalSessions: state.dailyGoalSessions,
            importCSV: importCSV,
            exportCSV: exportCSV,
            removeSessions: state.removeFocusSessions
        )
        .overlay {
            GoalConfetti(celebration: state.goalCelebration?.surface == .activity ? state.goalCelebration : nil)
        }
    }
}
