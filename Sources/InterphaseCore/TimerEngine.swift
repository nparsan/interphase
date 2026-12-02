import Foundation

public enum TimerPhase: String, CaseIterable, Codable, Identifiable, Sendable {
    case focus
    case shortBreak
    case longBreak

    public var id: Self { self }

    public var title: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short Break"
        case .longBreak: "Long Break"
        }
    }
}

public enum TimerStatus: Equatable, Sendable {
    case ready
    case running
    case paused
}

public struct TimerSettings: Codable, Equatable, Sendable {
    public static let minuteRange = 1...120

    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var autoStartNext: Bool

    public init(
        focusMinutes: Int = 25,
        shortBreakMinutes: Int = 5,
        longBreakMinutes: Int = 15,
        autoStartNext: Bool = false
    ) {
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.autoStartNext = autoStartNext
    }

    fileprivate var normalized: Self {
        .init(
            focusMinutes: Self.clampMinutes(focusMinutes),
            shortBreakMinutes: Self.clampMinutes(shortBreakMinutes),
            longBreakMinutes: Self.clampMinutes(longBreakMinutes),
            autoStartNext: autoStartNext
        )
    }

    private static func clampMinutes(_ minutes: Int) -> Int {
        min(max(minutes, minuteRange.lowerBound), minuteRange.upperBound)
    }

    fileprivate func durationSeconds(for phase: TimerPhase) -> Int {
        let minutes = switch phase {
        case .focus: focusMinutes
        case .shortBreak: shortBreakMinutes
        case .longBreak: longBreakMinutes
        }
        return Self.clampMinutes(minutes) * 60
    }
}

public struct FocusSession: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let finishedAt: Date
    public let durationSeconds: Int

    public init(id: UUID = UUID(), finishedAt: Date, durationSeconds: Int) {
        self.id = id
        self.finishedAt = finishedAt
        self.durationSeconds = durationSeconds
    }
}

public struct TimerEngine: Codable, Equatable, Sendable {
    public static let focusSessionsPerCycle = 4

    private enum Countdown: Codable, Equatable, Sendable {
        case ready
        case running(deadline: Date)
        case paused(remaining: TimeInterval)
    }

    public private(set) var settings: TimerSettings
    public private(set) var phase: TimerPhase
    public private(set) var history: [FocusSession]

    private var countdown: Countdown
    private var durationSeconds: Int
    // When history is edited, keep the live timer's cycle independent of the activity totals.
    private var trackedCycleFocusCount: Int?

    public init(settings: TimerSettings = .init()) {
        self.settings = settings.normalized
        phase = .focus
        history = []
        countdown = .ready
        durationSeconds = settings.durationSeconds(for: .focus)
    }

    public var status: TimerStatus {
        switch countdown {
        case .ready: .ready
        case .running: .running
        case .paused: .paused
        }
    }

    public var completedFocusCount: Int { history.count }
    public var cycleFocusCount: Int { trackedCycleFocusCount ?? completedFocusCount }

    /// Checked after a live focus completion, never during history import or correction.
    public func reachedDailyGoal(
        _ target: Int, at now: Date, lastCelebration: Date?, calendar: Calendar = .current
    ) -> Bool {
        guard let last = history.last,
              calendar.isDate(last.finishedAt, inSameDayAs: now),
              lastCelebration.map({ !calendar.isDate($0, inSameDayAs: now) }) ?? true
        else { return false }
        return history.count(where: { calendar.isDate($0.finishedAt, inSameDayAs: now) }) == target
    }

    @discardableResult
    public mutating func importHistoryCSV(_ data: Data) throws -> Int {
        try importHistory(FocusHistoryCSV.decode(data))
    }

    @discardableResult
    public mutating func importHistory(_ imported: FocusHistoryCSV.Import) throws -> Int {
        let additions = try FocusHistoryCSV.newSessions(in: imported, excluding: history)
        if !additions.isEmpty {
            trackedCycleFocusCount = cycleFocusCount
            history.append(contentsOf: additions)
        }
        return additions.count
    }

    @discardableResult
    public mutating func removeFocusSessions(_ ids: Set<UUID>) -> Int {
        let countBefore = completedFocusCount
        let countForCycle = cycleFocusCount
        history.removeAll { ids.contains($0.id) }
        let removed = countBefore - completedFocusCount
        if removed > 0 { trackedCycleFocusCount = countForCycle }
        return removed
    }

    public func remainingSeconds(at now: Date) -> Int {
        Int(remaining(at: now).rounded(.up))
    }

    /// Elapsed fraction in the current phase, from zero to one.
    public func progress(at now: Date) -> Double {
        1 - remaining(at: now) / Double(durationSeconds)
    }

    /// Returns the phase that just completed, if any.
    @discardableResult
    public mutating func toggle(at now: Date) -> TimerPhase? {
        if let completed = refresh(at: now) { return completed }
        switch countdown {
        case .ready, .paused:
            countdown = .running(deadline: now.addingTimeInterval(remaining(at: now)))
        case .running:
            countdown = .paused(remaining: remaining(at: now))
        }
        return nil
    }

    @discardableResult
    public mutating func reset(at now: Date) -> TimerPhase? {
        let completed = refresh(at: now, allowAutoStart: false)
        prepare(phase)
        return completed
    }

    @discardableResult
    public mutating func skip(at now: Date) -> TimerPhase? {
        if let completed = refresh(at: now, allowAutoStart: false) { return completed }
        prepare(phase == .focus ? .shortBreak : .focus)
        return nil
    }

    @discardableResult
    public mutating func select(_ phase: TimerPhase, at now: Date) -> TimerPhase? {
        let completed = refresh(at: now, allowAutoStart: false)
        if countdown == .ready { prepare(phase) }
        return completed
    }

    @discardableResult
    public mutating func updateSettings(_ settings: TimerSettings, at now: Date) -> TimerPhase? {
        let completed = refresh(at: now)
        self.settings = settings.normalized
        if countdown == .ready { prepare(phase) }
        return completed
    }

    /// Reconcile a deadline using the supplied clock. On restoration, disable auto-start so
    /// the elapsed phase is recorded without starting a new interval while the app was closed.
    @discardableResult
    public mutating func refresh(at now: Date, allowAutoStart: Bool = true) -> TimerPhase? {
        guard case let .running(deadline) = countdown, deadline <= now else { return nil }

        let completed = phase
        switch completed {
        case .focus:
            if let count = trackedCycleFocusCount { trackedCycleFocusCount = count + 1 }
            history.append(.init(finishedAt: deadline, durationSeconds: durationSeconds))
            let reachedLongBreak = cycleFocusCount.isMultiple(of: Self.focusSessionsPerCycle)
            prepare(reachedLongBreak ? .longBreak : .shortBreak)
        case .shortBreak, .longBreak:
            prepare(.focus)
        }

        // A live timer may refresh slightly late. After a longer gap, leave the next phase ready.
        if settings.autoStartNext, allowAutoStart, now.timeIntervalSince(deadline) <= 3 {
            countdown = .running(deadline: deadline.addingTimeInterval(Double(durationSeconds)))
        }
        return completed
    }

    private func remaining(at now: Date) -> TimeInterval {
        switch countdown {
        case .ready: Double(durationSeconds)
        case let .running(deadline): min(Double(durationSeconds), max(0, deadline.timeIntervalSince(now)))
        case let .paused(remaining): remaining
        }
    }

    private mutating func prepare(_ phase: TimerPhase) {
        self.phase = phase
        durationSeconds = settings.durationSeconds(for: phase)
        countdown = .ready
    }
}
