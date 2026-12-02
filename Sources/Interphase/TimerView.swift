import InterphaseCore
import SwiftUI

struct TimerView: View {
    let state: InterphaseState
    let placement: TimerPanelPlacement
    let showActivity: () -> Void
    let showSettings: () -> Void
    let dock: () -> Void
    let hide: () -> Void
    let quit: () -> Void
    let previewBreakCue: (Bool) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isPointerInPanel = false
    @State private var isPointerOverQuit = false
    @FocusState private var closeHasFocus: Bool

    private var status: TimerStatus { state.engine.status }
    private var phase: TimerPhase { state.engine.phase }
    private var dark: Bool { colorScheme == .dark }
    private var phaseCue: TimerPhaseCue? {
        guard let cue = placement.phaseCue else { return nil }
        if cue.previewTime != nil { return cue }
        return cue.phase == phase && status == (cue.isRunning ? .running : .ready) ? cue : nil
    }

    private var previewCue: TimerPhaseCue? {
        guard let cue = placement.phaseCue, cue.previewTime != nil else { return nil }
        return cue
    }
    private var displayedPhase: TimerPhase { previewCue?.phase ?? phase }

    private var phaseSymbol: String {
        switch displayedPhase {
        case .focus: "scope"
        case .shortBreak: "cup.and.saucer"
        case .longBreak: "leaf"
        }
    }

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer(minLength: 12)
                timePane
                Spacer(minLength: 12)
                footer
            }
        }
        .padding(.horizontal, 21)
        .padding(.vertical, 17)
        .frame(width: 314, height: 242)
        .onHover { isPointerInPanel = $0 }
        .overlay {
            GoalConfetti(celebration: state.goalCelebration?.surface == .timer ? state.goalCelebration : nil)
        }
    }

    private var header: some View {
        HStack {
            Menu {
                ForEach(TimerPhase.allCases) { choice in
                    Button {
                        state.select(choice)
                    } label: {
                        if choice == phase {
                            Label(choice.title, systemImage: "checkmark")
                        } else {
                            Text(choice.title)
                        }
                    }
                    .disabled(status != .ready || previewCue != nil)
                }
            } label: {
                Image(systemName: phaseSymbol)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 27, height: 27)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .frame(width: 57, alignment: .leading)
            .help("\(displayedPhase.title) · Change phase")
            .accessibilityLabel("Timer phase, \(displayedPhase.title)")

            Capsule()
                .fill(.primary.opacity(0.25))
                .frame(width: 20, height: 3)
                .frame(maxWidth: .infinity)
                .frame(height: 27)
                .overlay { TimerDragRegion() }
                .help("Drag to detach. Drop near the menu bar to dock.")
                .accessibilityHidden(true)

            HStack(spacing: 0) {
                iconButton("chart.bar.xaxis", label: "Activity", action: showActivity)
                Menu {
                    Button("Settings…", action: showSettings)
                        .keyboardShortcut(",", modifiers: [.command])
                    Divider()
                    Button("Dock to Menu Bar", action: dock)
                    Button("Hide Timer", action: hide)
                        .keyboardShortcut("w", modifiers: [.command])
                    #if DEBUG
                    Divider()
                    Menu("Preview Phase Cue") {
                        Button("Break Ready") { previewBreakCue(false) }
                        Button("Break Started") { previewBreakCue(true) }
                    }
                    #endif
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 28, height: 27)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
                .accessibilityLabel("More")

                if !placement.isDocked {
                    closeButton
                }
            }
        }
        .foregroundStyle(.secondary)
    }

    private var closeButton: some View {
        let isVisible = isPointerInPanel || closeHasFocus
        return Button(action: hide) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 24, height: 24)
                .background(.primary.opacity(0.08), in: Circle())
                .opacity(isVisible ? 1 : 0)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($closeHasFocus)
        .allowsHitTesting(isVisible)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isVisible)
        .help("Close Timer (Esc)")
        .accessibilityLabel("Close Timer")
    }

    private var timePane: some View {
        let progress = previewCue == nil ? state.engine.progress(at: state.now) : 0
        let shape = RoundedRectangle(cornerRadius: 21)
        let cue = phaseCue
        let time = cue?.previewTime ?? state.timeText
        return VStack(spacing: 5) {
            GlassClockFace(time: time, dark: dark, highContrast: contrast == .increased)
                .frame(width: 197, height: cue == nil ? 74 : 65)
            if let cue {
                Text(cue.title.uppercased())
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
            .frame(maxWidth: .infinity)
            .frame(height: 106)
            .background {
                GeometryReader { geometry in
                    let edge = progress * geometry.size.width
                    ZStack(alignment: .leading) {
                        if progress > 0 {
                            illuminatedTime
                                .frame(width: max(1, edge))
                            Rectangle()
                                .fill(.white.opacity(dark ? 0.45 : 0.82))
                                .frame(width: 1)
                                .offset(x: max(0, edge - 1))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .clipShape(shape)
            }
            .glassEffect(.regular, in: shape)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: cue)
            .accessibilityRepresentation { Text("\(cue?.title ?? phase.title), \(time)") }
    }

    private var illuminatedTime: some View {
        LinearGradient(
            colors: dark ? [.white.opacity(0.05), .white.opacity(0.15)] :
                [.black.opacity(0.025), .black.opacity(0.10)],
            startPoint: .leading, endPoint: .trailing
        )
    }

    private var footer: some View {
        HStack(spacing: 9) {
            HStack(spacing: 2) {
                iconButton("arrow.counterclockwise", label: "Reset", width: 37, height: 33, action: state.reset)
                    .disabled(status == .ready)

                Button(action: state.toggle) {
                    Image(systemName: (previewCue?.isRunning ?? (status == .running)) ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(dark ? .black : .white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 47, height: 33)
                        .background(
                            dark ? Color(white: 0.91) : Color(white: 0.17),
                            in: .capsule
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(PlaybackPressStyle(reduceMotion: reduceMotion))
                .help(primaryAction)
                .accessibilityLabel(primaryAction)
                .keyboardShortcut(.space, modifiers: [])

                iconButton("forward.end", label: "Skip", width: 37, height: 33, action: state.skip)
            }
            .disabled(previewCue != nil)
            .padding(3)
            .glassEffect(.regular, in: .capsule)

            Spacer(minLength: 0)
            if state.dailyGoalSessions > 0 {
                DailyGoalProgress(state: state)
                Spacer(minLength: 0)
            }
            iconButton("power", label: "Quit Interphase", width: 28, height: 33, action: quit)
                .foregroundStyle(.primary.opacity(isPointerOverQuit || contrast == .increased ? 1 : 0.65))
                .onHover { isPointerOverQuit = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isPointerOverQuit)
        }
    }

    private var primaryAction: String {
        let displayedStatus = previewCue.map { $0.isRunning ? TimerStatus.running : .ready } ?? status
        return switch displayedStatus {
        case .ready: "Start"
        case .running: "Pause"
        case .paused: "Resume"
        }
    }

    private func iconButton(
        _ symbol: String, label: String, width: CGFloat = 29, height: CGFloat = 27,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: width, height: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct DailyGoalProgress: View {
    let state: InterphaseState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        TimelineView(.everyMinute) { context in
            let day = Calendar.current.dateInterval(of: .day, for: context.date)
            let completed = state.engine.history.count { session in
                guard let day else { return false }
                return session.finishedAt >= day.start && session.finishedAt < day.end
            }
            let target = state.dailyGoalSessions
            let description = "\(completed) of \(target) focus sessions today"
            marks(target: target, completed: completed)
                .help(description)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Daily focus goal")
                .accessibilityValue(description)
        }
    }

    private func marks(target: Int, completed: Int) -> some View {
        let firstRow = target > 12 ? (target + 1) / 2 : target
        let density = min(max(target, 1), 12)
        let width = min(11.0, (76.0 - CGFloat(density - 1) * 2.5) / CGFloat(density))
        return VStack(spacing: 4) {
            row(0..<firstRow, completed: completed, width: width)
            if firstRow < target {
                row(firstRow..<target, completed: completed, width: width)
            }
        }
        .frame(width: 76, height: 28)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: target)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: completed)
    }

    private func row(_ range: Range<Int>, completed: Int, width: CGFloat) -> some View {
        HStack(spacing: 2.5) {
            ForEach(range, id: \.self) { index in
                Capsule()
                    .fill(.primary.opacity(index < completed ? 0.9 : 0))
                    .overlay {
                        Capsule().strokeBorder(.primary.opacity(contrast == .increased ? 0.65 : 0.34), lineWidth: 0.75)
                    }
                    .frame(width: width, height: 4)
            }
        }
    }
}

private struct PlaybackPressStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
