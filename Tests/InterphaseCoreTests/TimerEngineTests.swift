import Foundation
import InterphaseCore
import Testing

private let start = Date(timeIntervalSince1970: 1_800_000_000)

@Test func elapsedFocusSurvivesRelaunchAndRecordsExactlyOnce() throws {
    var engine = TimerEngine(settings: .init(autoStartNext: true))
    engine.toggle(at: start)
    let deadline = start.addingTimeInterval(25 * 60)
    var restored = try JSONDecoder().decode(TimerEngine.self, from: JSONEncoder().encode(engine))
    #expect(restored.refresh(at: deadline, allowAutoStart: false) == .focus)
    #expect(restored.phase == .shortBreak)
    #expect(restored.status == .ready)
    #expect(restored.remainingSeconds(at: deadline) == 300)
    #expect(restored.history.first?.finishedAt == deadline)
    #expect(restored.history.first?.durationSeconds == 1500)

    let nextDay = deadline.addingTimeInterval(86_400)
    #expect(restored.refresh(at: nextDay) == nil)
    #expect(restored.history.count == 1)
}

@Test func pauseHoldsRemainingFractionAcrossRelaunch() throws {
    var engine = TimerEngine()
    engine.toggle(at: start)
    let pausedAt = start.addingTimeInterval(20.25)
    engine.toggle(at: pausedAt)
    let resumedAt = start.addingTimeInterval(300)
    engine = try JSONDecoder().decode(TimerEngine.self, from: JSONEncoder().encode(engine))

    #expect(engine.status == .paused)
    #expect(engine.remainingSeconds(at: resumedAt) == 1480)
    #expect(abs(engine.progress(at: resumedAt) - 20.25 / 1500) < 0.000_001)
    engine.toggle(at: resumedAt)
    #expect(engine.refresh(at: resumedAt.addingTimeInterval(1479.5)) == nil)
    #expect(engine.refresh(at: resumedAt.addingTimeInterval(1479.75)) == .focus)
}

@Test func fourthCompletedFocusSchedulesALongBreak() {
    var engine = TimerEngine(settings: .init(focusMinutes: 1))
    var now = start
    for completedCount in 1...4 {
        engine.toggle(at: now)
        now = now.addingTimeInterval(60)
        #expect(engine.refresh(at: now) == .focus)
        #expect(engine.completedFocusCount == completedCount)
        #expect(engine.phase == (completedCount == 4 ? .longBreak : .shortBreak))
        #expect(engine.remainingSeconds(at: now) == (completedCount == 4 ? 900 : 300))
        if completedCount < 4 {
            engine.skip(at: now)
            #expect(engine.phase == .focus)
        }
    }
    engine.toggle(at: now)
    #expect(engine.refresh(at: now.addingTimeInterval(900)) == .longBreak)
    #expect(engine.phase == .focus)
    #expect(engine.history.count == 4)
}

@Test func resetAndSkipDoNotRecordAnUnfinishedFocus() {
    var engine = TimerEngine()
    engine.toggle(at: start)
    let now = start.addingTimeInterval(50)
    engine.select(.longBreak, at: now)
    #expect(engine.phase == .focus)
    engine.reset(at: now)
    #expect(engine.status == .ready)
    #expect(engine.remainingSeconds(at: now) == 1500)
    engine.toggle(at: now)
    engine.skip(at: now.addingTimeInterval(50))
    #expect(engine.status == .ready)
    #expect(engine.phase == .shortBreak)
    #expect(engine.history.isEmpty)
    engine.select(.longBreak, at: now)
    #expect(engine.remainingSeconds(at: now) == 900)
}

@Test func aDurationChangeKeepsAnActiveIntervalIntact() {
    var engine = TimerEngine()
    engine.toggle(at: start)
    let now = start.addingTimeInterval(50)
    engine.updateSettings(.init(focusMinutes: 10, shortBreakMinutes: 9, longBreakMinutes: 350), at: now)
    #expect(engine.settings.longBreakMinutes == 120)
    #expect(engine.remainingSeconds(at: now) == 1450)
    let deadline = start.addingTimeInterval(1500)
    #expect(engine.refresh(at: deadline) == .focus)
    #expect(engine.history.first?.durationSeconds == 1500)
    #expect(engine.remainingSeconds(at: deadline) == 540)
    engine.skip(at: deadline)
    #expect(engine.remainingSeconds(at: deadline) == 600)
}

@Test func autoStartUsesTheLiveDeadlineAndStopsAfterASleepGap() {
    var engine = TimerEngine(settings: .init(focusMinutes: 1, shortBreakMinutes: 1, autoStartNext: true))
    engine.toggle(at: start)
    let liveTick = start.addingTimeInterval(61)
    #expect(engine.refresh(at: liveTick) == .focus)
    #expect(engine.status == .running)
    #expect(engine.remainingSeconds(at: liveTick) == 59)

    let wake = start.addingTimeInterval(3600)
    #expect(engine.refresh(at: wake) == .shortBreak)
    #expect(engine.phase == .focus)
    #expect(engine.status == .ready)
    #expect(engine.history.count == 1)
}
