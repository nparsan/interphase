import Darwin
import Foundation
import InterphaseCore
import Testing

@Test func csvRoundTripsAndSkipsDuplicateSessions() throws {
    let finishedAt = Date(timeIntervalSince1970: 1_800_001_500.678)
    var engine = TimerEngine()
    engine.toggle(at: finishedAt.addingTimeInterval(-1_500))
    engine.refresh(at: finishedAt)

    let exported = FocusHistoryCSV.encode(engine.history)
    #expect(try engine.importHistoryCSV(exported) == 0)

    var restored = TimerEngine()
    #expect(try restored.importHistoryCSV(exported) == 1)
    #expect(try restored.importHistoryCSV(exported) == 0)
    let restoredSession = try #require(restored.history.first)
    #expect(restoredSession.id == engine.history.first?.id)
    #expect(restoredSession.durationSeconds == 1_500)
    #expect(abs(restoredSession.finishedAt.timeIntervalSince(finishedAt)) < 0.002)
}

@Test func spreadsheetCSVAcceptsTwoColumnsAndRejectsInvalidRowsAtomically() throws {
    var engine = TimerEngine()
    let row = "\"2026-12-01T16:00:00-08:00\",\"1500\""
    let header = "\u{FEFF}finished_at,duration_seconds\r\n"
    let valid = Data((header + row + "\r\n").utf8)
    #expect(try engine.importHistoryCSV(valid) == 1)
    #expect(try engine.importHistoryCSV(valid) == 0)

    let malformed = Data((header + "2026-12-02T00:15:00Z,600\r\nnot-a-date,60").utf8)
    #expect(throws: (any Error).self) { try engine.importHistoryCSV(malformed) }
    #expect(engine.history.count == 1)
}

@Test(arguments: [
    "2026-02-30T16:00:00Z,600",
    "2026-12-01T16:00:00Z trailing text,600",
    "2026-12-01T24:00:00Z,600",
    "1582-10-10T00:00:00Z,600",
    "9999-12-31T23:59:59-01:00,600",
    "2026-12-01T16:00:00Z,=1+1",
    "2026-12-01T16:00:00Z,7201",
    "2026-12-01T16:00:00Z,600,extra",
    String(repeating: " ", count: 513)
])
func csvRejectsMalformedRowsWithoutChangingHistory(_ invalid: String) throws {
    let header = "finished_at,duration_seconds\n"
    var engine = TimerEngine()
    try engine.importHistoryCSV(Data((header + "2026-12-01T15:00:00Z,1500\n").utf8))
    engine.toggle(at: Date(timeIntervalSince1970: 1_800_000_000))
    let before = engine
    let malformed = header + "2026-12-01T16:00:00Z,600\n" + invalid + "\n"

    #expect(throws: (any Error).self) { try engine.importHistoryCSV(Data(malformed.utf8)) }
    #expect(engine == before)
}

@Test func csvExportsCanonicalValuesAndDeduplicatesEquivalentTimestamps() throws {
    let header = "finished_at,duration_seconds,id\n"
    let id = "12345678-1234-1234-1234-123456789abc"
    var engine = TimerEngine()

    let imported = header + "\"2024-02-29T09:30:00.123-05:30\",+600,\(id)\n"
    #expect(try engine.importHistoryCSV(Data(imported.utf8)) == 1)
    let exported = String(decoding: FocusHistoryCSV.encode(engine.history), as: UTF8.self)
    #expect(exported == header + "2024-02-29T15:00:00.123Z,600,\(id.uppercased())\n")

    let duplicate = header + "2024-02-29T15:00:00.123+0000,600,\n"
    #expect(try engine.importHistoryCSV(Data(duplicate.utf8)) == 0)
    let malformedID = header + "2024-02-29T15:00:00Z,600,\(id) extra\n"
    #expect(throws: (any Error).self) { try engine.importHistoryCSV(Data(malformedID.utf8)) }
}

@Test func csvFileImportRequiresABoundedRegularFile() throws {
    let files = FileManager.default
    let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: directory) }
    let normal = directory.appendingPathComponent("regular.csv")
    let symlink = directory.appendingPathComponent("symlink.csv")
    let pipe = directory.appendingPathComponent("pipe.csv")
    let oversized = directory.appendingPathComponent("oversized.csv")
    let valid = Data("finished_at,duration_seconds\n2026-12-01T16:00:00Z,600\n".utf8)
    try valid.write(to: normal)
    try files.createSymbolicLink(at: symlink, withDestinationURL: normal)
    let createdPipe = pipe.withUnsafeFileSystemRepresentation { path in
        path.map { mkfifo($0, S_IRUSR | S_IWUSR) } ?? -1
    }
    try #require(createdPipe == 0)
    try Data().write(to: oversized)
    let file = try FileHandle(forWritingTo: oversized)
    try file.truncate(atOffset: 4 * 1_024 * 1_024 + 1)
    try file.close()

    var engine = TimerEngine()
    #expect(try engine.importHistory(FocusHistoryCSV.read(from: normal)) == 1)
    for rejected in [symlink, pipe, directory, oversized] {
        #expect(throws: (any Error).self) { try FocusHistoryCSV.read(from: rejected) }
    }
    #expect(throws: (any Error).self) { try engine.importHistoryCSV(Data(repeating: 65, count: 4 * 1_024 * 1_024 + 1)) }
    #expect(throws: (any Error).self) { try engine.importHistoryCSV(Data([0xFF])) }
    #expect(engine.history.count == 1)
}

@Test func csvLimitsStoredHistoryAndAcceptsDuplicatesAtTheLimit() throws {
    let header = "finished_at,duration_seconds\n"
    let rows = (0..<50_000).map { index in
        "2026-12-0\(index / 7_200 + 1)T16:00:00Z,\(index % 7_200 + 1)\n"
    }.joined()
    let original = Data((header + rows).utf8)
    let addition = "2026-12-08T16:00:00Z,600\n"
    var engine = TimerEngine()
    #expect(try engine.importHistoryCSV(original) == 50_000)
    #expect(try engine.importHistoryCSV(Data((header + "2026-12-01T16:00:00Z,1\n").utf8)) == 0)
    #expect(throws: (any Error).self) { try engine.importHistoryCSV(Data((header + addition).utf8)) }
    #expect(throws: (any Error).self) { try engine.importHistoryCSV(Data((header + rows + addition).utf8)) }
    #expect(engine.history.count == 50_000)
}

@Test func csvExportUsesPrivatePermissionsAndLeavesSymlinkReferentsIntact() throws {
    let files = FileManager.default
    let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: directory) }
    let destination = directory.appendingPathComponent("export.csv")
    let original = directory.appendingPathComponent("original.txt")
    let existingDirectory = directory.appendingPathComponent("existing.csv", isDirectory: true)
    try Data("Original contents".utf8).write(to: original)
    try files.createSymbolicLink(at: destination, withDestinationURL: original)
    try files.createDirectory(at: existingDirectory, withIntermediateDirectories: false)

    var engine = TimerEngine()
    try engine.importHistoryCSV(Data("finished_at,duration_seconds\n2026-12-01T16:00:00Z,600\n".utf8))
    try FocusHistoryCSV.write(engine.history, to: destination)

    #expect(try String(contentsOf: original, encoding: .utf8) == "Original contents")
    let attributes = try files.attributesOfItem(atPath: destination.path)
    #expect(attributes[.type] as? FileAttributeType == .typeRegular)
    #expect(attributes[.posixPermissions] as? Int == 0o600)
    #expect(try Data(contentsOf: destination) == FocusHistoryCSV.encode(engine.history))
    #expect(throws: (any Error).self) { try FocusHistoryCSV.write(engine.history, to: existingDirectory) }
    #expect(try files.attributesOfItem(atPath: existingDirectory.path)[.type] as? FileAttributeType == .typeDirectory)
}

@Test func correctingAndRestoringHistoryLeavesTheCurrentCycleIntact() throws {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let deadline = start.addingTimeInterval(1_500)
    var engine = TimerEngine()
    engine.toggle(at: start)

    let imported = Data("finished_at,duration_seconds\n2026-12-01T16:00:00Z,1500\n".utf8)
    #expect(try engine.importHistoryCSV(imported) == 1)
    #expect(engine.remainingSeconds(at: start.addingTimeInterval(8)) == 1_492)
    #expect(engine.cycleFocusCount == 0)

    let importedID = try #require(engine.history.first?.id)
    #expect(engine.removeFocusSessions([importedID]) == 1)
    #expect(engine.removeFocusSessions([importedID]) == 0)
    engine.refresh(at: deadline)
    #expect(engine.cycleFocusCount == 1)

    let completedID = try #require(engine.history.first?.id)
    #expect(engine.removeFocusSessions([completedID]) == 1)
    let saved = try JSONEncoder().encode(engine)
    let restored = try JSONDecoder().decode(TimerEngine.self, from: saved)
    #expect(restored.history.isEmpty)
    #expect(restored.cycleFocusCount == 1)
    #expect(restored.phase == .shortBreak)
}

@Test func dailyGoalMatchesTheThresholdOnceOnTheCurrentLocalDay() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let formatter = ISO8601DateFormatter()
    let finish = try #require(formatter.date(from: "2026-12-02T01:30:00Z"))
    let imported = Data("finished_at,duration_seconds\n2026-12-02T00:00:00Z,1500\n".utf8)
    var engine = TimerEngine()
    try engine.importHistoryCSV(imported)
    engine.toggle(at: finish.addingTimeInterval(-1_500))
    engine.refresh(at: finish)

    #expect(engine.reachedDailyGoal(2, at: finish, lastCelebration: nil, calendar: calendar))
    #expect(!engine.reachedDailyGoal(1, at: finish, lastCelebration: nil, calendar: calendar))
    #expect(!engine.reachedDailyGoal(2, at: finish, lastCelebration: finish, calendar: calendar))
    #expect(!engine.reachedDailyGoal(2, at: finish.addingTimeInterval(86_400), lastCelebration: nil, calendar: calendar))
}
