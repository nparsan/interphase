import AppKit
import InterphaseCore
import Observation

enum Chime: String, CaseIterable, Identifiable {
    case off = "Off"
    case glass = "Glass"
    case ping = "Ping"
    case pop = "Pop"
    case tink = "Tink"

    var id: Self { self }
}

struct GoalCelebration: Equatable {
    enum Surface: Equatable { case timer, activity }

    let id = UUID()
    let startedAt = Date()
    let surface: Surface
}

@MainActor
@Observable
final class InterphaseState {
    static let dailyGoalRange = 0...24

    private enum Key {
        static let timer = "timer.v1"
        static let focusChime = "focusChime"
        static let breakChime = "breakChime"
        static let showCountdown = "showCountdown"
        static let timerGlassClarity = "timerGlassClarity"
        static let dailyGoal = "dailyGoalSessions"
        static let goalConfetti = "goalConfetti"
        static let lastGoalCelebration = "lastGoalCelebration"
    }

    private let defaults: UserDefaults
    private(set) var engine: TimerEngine
    private(set) var now = Date()
    private var ticker: Timer?
    private var playingSound: NSSound?
    private var pendingGoalDate: Date?
    var onStatusChange: (() -> Void)?
    var onGoalReached: (() -> Void)?
    var onPhaseCompleted: (() -> Void)?
    var onIntervalStarted: (() -> Void)?
    var onGlassClarityChange: ((Double) -> Void)?
    private(set) var goalCelebration: GoalCelebration?

    var dailyGoalSessions: Int {
        didSet {
            defaults.set(dailyGoalSessions, forKey: Key.dailyGoal)
            pendingGoalDate = nil
            goalCelebration = nil
        }
    }

    var goalConfetti: Bool {
        didSet {
            defaults.set(goalConfetti, forKey: Key.goalConfetti)
            if !goalConfetti {
                pendingGoalDate = nil
                goalCelebration = nil
            }
        }
    }

    var focusChime: Chime {
        didSet { defaults.set(focusChime.rawValue, forKey: Key.focusChime) }
    }

    var breakChime: Chime {
        didSet { defaults.set(breakChime.rawValue, forKey: Key.breakChime) }
    }

    var showCountdown: Bool {
        didSet {
            defaults.set(showCountdown, forKey: Key.showCountdown)
            onStatusChange?()
        }
    }

    var timerGlassClarity: Double {
        didSet {
            defaults.set(timerGlassClarity, forKey: Key.timerGlassClarity)
            onGlassClarityChange?(timerGlassClarity)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        engine = defaults.data(forKey: Key.timer)
            .flatMap { try? JSONDecoder().decode(TimerEngine.self, from: $0) } ?? TimerEngine()
        focusChime = defaults.string(forKey: Key.focusChime).flatMap(Chime.init(rawValue:)) ?? .glass
        breakChime = defaults.string(forKey: Key.breakChime).flatMap(Chime.init(rawValue:)) ?? .pop
        showCountdown = defaults.object(forKey: Key.showCountdown) as? Bool ?? true
        let clarity = defaults.object(forKey: Key.timerGlassClarity) as? Double ?? 1
        timerGlassClarity = clarity.isFinite ? min(max(clarity, 0), 1) : 1
        dailyGoalSessions = min(max(defaults.integer(forKey: Key.dailyGoal), Self.dailyGoalRange.lowerBound),
                                Self.dailyGoalRange.upperBound)
        goalConfetti = defaults.object(forKey: Key.goalConfetti) as? Bool ?? true
        if engine.refresh(at: now, allowAutoStart: false) != nil { persist() }
    }

    var timeText: String {
        let seconds = engine.remainingSeconds(at: now)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    func startTicker() {
        guard ticker == nil else { return }
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    func toggle() {
        let wasReady = engine.status == .ready
        apply { $0.toggle(at: $1) }
        if wasReady && engine.status == .running { onIntervalStarted?() }
    }
    func reset() { apply { $0.reset(at: $1) } }
    func skip() { apply { $0.skip(at: $1) } }
    func select(_ phase: TimerPhase) { apply { $0.select(phase, at: $1) } }

    func importHistory(_ imported: FocusHistoryCSV.Import) throws -> Int {
        let count = try engine.importHistory(imported)
        if count > 0 { persist() }
        return count
    }

    func removeFocusSessions(_ ids: Set<UUID>) {
        if engine.removeFocusSessions(ids) > 0 { persist() }
    }

    func presentGoalCelebration(on surface: GoalCelebration.Surface) {
        guard goalConfetti, let pendingGoalDate else { return }
        self.pendingGoalDate = nil
        if Calendar.current.isDateInToday(pendingGoalDate) {
            let celebration = GoalCelebration(surface: surface)
            goalCelebration = celebration
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                if self?.goalCelebration?.id == celebration.id {
                    self?.goalCelebration = nil
                }
            }
        }
    }

    func changeSettings<Value>(_ keyPath: WritableKeyPath<TimerSettings, Value>, to value: Value) {
        var settings = engine.settings
        settings[keyPath: keyPath] = value
        apply { $0.updateSettings(settings, at: $1) }
    }

    func play(_ chime: Chime) {
        playingSound?.stop()
        guard chime != .off else { return }
        let url = URL(fileURLWithPath: "/System/Library/Sounds")
            .appendingPathComponent(chime.rawValue).appendingPathExtension("aiff")
        playingSound = NSSound(contentsOf: url, byReference: true)
        playingSound?.play()
    }

    private func tick() {
        guard engine.status == .running else { return }
        let current = Date()
        guard engine.remainingSeconds(at: current) != engine.remainingSeconds(at: now) else { return }
        apply(at: current) { $0.refresh(at: $1) }
    }

    private func apply(
        at current: Date = Date(), _ operation: (inout TimerEngine, Date) -> TimerPhase?
    ) {
        var updated = engine
        let completed = operation(&updated, current)
        if updated != engine {
            engine = updated
            persist()
        }
        now = current
        if let completed { play(completed == .focus ? focusChime : breakChime) }
        if completed == .focus { checkDailyGoal(at: current) }
        onStatusChange?()
        if completed != nil { onPhaseCompleted?() }
    }

    private func checkDailyGoal(at current: Date) {
        guard dailyGoalSessions > 0, goalConfetti else { return }
        let lastCelebration = defaults.object(forKey: Key.lastGoalCelebration) as? Date
        guard engine.reachedDailyGoal(dailyGoalSessions, at: current, lastCelebration: lastCelebration) else { return }
        defaults.set(current, forKey: Key.lastGoalCelebration)
        pendingGoalDate = current
        onGoalReached?()
    }

    private func persist() {
        guard let encoded = try? JSONEncoder().encode(engine) else { return }
        defaults.set(encoded, forKey: Key.timer)
    }
}
