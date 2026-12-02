import Darwin
import Foundation

public enum FocusHistoryCSV {
    private static let columns = ["finished_at", "duration_seconds"]
    private static let maximumFileBytes = 4 * 1_024 * 1_024
    private static let maximumSessions = 50_000
    private static let maximumRowBytes = 512

    public struct Import: Sendable {
        fileprivate let sessions: [FocusSession]
    }

    private enum FormatError: LocalizedError {
        case regularFile
        case fileSize
        case encoding
        case header
        case tooManyRows
        case historyLimit
        case row(Int, String)

        var errorDescription: String? {
            switch self {
            case .regularFile: "Choose a regular CSV file."
            case .fileSize: "Choose a CSV file no larger than 4 MiB."
            case .encoding: "Save the CSV in UTF-8 and try again."
            case .header: "The CSV needs finished_at and duration_seconds columns, with an optional id column."
            case .tooManyRows: "A CSV file can contain up to 50,000 session rows."
            case .historyLimit: "Import can add sessions up to a total history of 50,000 sessions."
            case let .row(number, field): "Check the \(field) value in row \(number)."
            }
        }
    }

    private struct SessionKey: Hashable {
        let finishedAtMilliseconds: Double
        let durationSeconds: Int

        init(_ session: FocusSession) {
            finishedAtMilliseconds = (session.finishedAt.timeIntervalSinceReferenceDate * 1_000).rounded()
            durationSeconds = session.durationSeconds
        }
    }

    public static func encode(_ sessions: [FocusSession]) -> Data {
        let formatter = timestampFormatter()
        let rows = sessions.sorted { $0.finishedAt < $1.finishedAt }.map { session in
            "\(formatter.string(from: session.finishedAt)),\(session.durationSeconds),\(session.id.uuidString)"
        }
        let header = (columns + ["id"]).joined(separator: ",")
        return Data((([header] + rows).joined(separator: "\n") + "\n").utf8)
    }

    public static func write(_ sessions: [FocusSession], to url: URL) throws {
        let name = url.lastPathComponent
        guard url.isFileURL, !name.isEmpty, name != ".", name != "..",
              !name.contains("/"), !name.utf8.contains(0)
        else { throw CocoaError(.fileWriteInvalidFileName) }

        let parent = url.deletingLastPathComponent()
        let directory = try openFile(parent, flags: O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        defer { _ = close(directory) }
        let files = FileManager.default
        let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                    appropriateFor: parent, create: true)
        defer { try? files.removeItem(at: staging) }
        let temporary = staging.appendingPathComponent("history.csv")
        let descriptor = try openFile(temporary, flags: O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
                                      mode: S_IRUSR | S_IWUSR)
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try file.write(contentsOf: encode(sessions))
        try file.close()
        // Install the private file atomically, replacing the destination entry itself.
        try temporary.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw CocoaError(.fileWriteInvalidFileName) }
            guard renameat(AT_FDCWD, path, directory, name) == 0 else { throw fileError() }
        }
    }

    public static func read(from url: URL) throws -> Import {
        guard url.isFileURL else { throw FormatError.regularFile }
        // Open without following a replacement symlink or waiting for a FIFO writer.
        let descriptor: Int32
        do {
            descriptor = try openFile(url, flags: O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        } catch let error as POSIXError where error.code == .ELOOP {
            throw FormatError.regularFile
        }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }

        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0 else { throw fileError() }
        guard (metadata.st_mode & S_IFMT) == S_IFREG else { throw FormatError.regularFile }
        guard metadata.st_size <= maximumFileBytes else { throw FormatError.fileSize }
        // Cap the actual read too, in case the file grows after fstat.
        return try decode(file.read(upToCount: maximumFileBytes + 1) ?? Data())
    }

    private static func openFile(_ url: URL, flags: Int32, mode: mode_t = 0) throws -> Int32 {
        try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { throw CocoaError(.fileReadInvalidFileName) }
            let descriptor = open(path, flags, mode)
            guard descriptor >= 0 else { throw fileError() }
            return descriptor
        }
    }

    private static func fileError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    static func decode(_ data: Data) throws -> Import {
        guard data.count <= maximumFileBytes else { throw FormatError.fileSize }
        guard var text = String(data: data, encoding: .utf8) else { throw FormatError.encoding }
        if text.first == "\u{FEFF}" { text.removeFirst() }

        let formatter = timestampFormatter()
        let wholeSecondsFormatter = ISO8601DateFormatter()
        // Keep offset timestamps in the range that exports can represent with four year digits.
        let earliest = wholeSecondsFormatter.date(from: "0001-01-01T00:00:00Z")
        let end = wholeSecondsFormatter.date(from: "10000-01-01T00:00:00Z")
        guard let earliest, let end else { throw FormatError.header }
        let exportableDates = earliest..<end
        let maximumDuration = TimerSettings.minuteRange.upperBound * 60
        let timestampPattern = #/([0-9]{4})-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])T(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](?:\.[0-9]{1,9})?(?:Z|[+-](?:[01][0-9]|2[0-3]):?[0-5][0-9])/#
        var remaining = text[...]
        var row = 0
        var columnCount: Int?
        var sessions: [FocusSession] = []

        while !remaining.isEmpty {
            let end = remaining.firstIndex(where: \.isNewline) ?? remaining.endIndex
            let line = remaining[..<end]
            remaining = end == remaining.endIndex ? remaining[end...] : remaining[remaining.index(after: end)...]
            row += 1
            guard line.utf8.count <= maximumRowBytes else { throw FormatError.row(row, "row length") }
            if line.allSatisfy(\.isWhitespace) { continue }
            let values = fields(in: line)
            guard let count = columnCount else {
                let header = values.map { $0.lowercased() }
                guard header == columns || header == columns + ["id"] else { throw FormatError.header }
                columnCount = header.count
                continue
            }
            guard sessions.count < maximumSessions else { throw FormatError.tooManyRows }
            guard values.count == count else { throw FormatError.row(row, "column count") }
            let timestamp = values[0]
            guard let match = timestamp.wholeMatch(of: timestampPattern),
                  let year = Int(match.1), let month = Int(match.2), let day = Int(match.3),
                  isValidDay(day, month: month, year: year),
                  let date = formatter.date(from: timestamp) ?? wholeSecondsFormatter.date(from: timestamp),
                  exportableDates.contains(date)
            else {
                throw FormatError.row(row, "finished_at")
            }
            guard let duration = Int(values[1]), (1...maximumDuration).contains(duration) else {
                throw FormatError.row(row, "duration_seconds")
            }

            var id: UUID?
            if values.count == 3, !values[2].isEmpty {
                guard values[2].utf8.count == 36, let parsed = UUID(uuidString: values[2]) else {
                    throw FormatError.row(row, "id")
                }
                id = parsed
            }
            sessions.append(FocusSession(id: id ?? UUID(), finishedAt: date, durationSeconds: duration))
        }
        guard columnCount != nil else { throw FormatError.header }
        return Import(sessions: sessions)
    }

    static func newSessions(in imported: Import, excluding history: [FocusSession]) throws -> [FocusSession] {
        var knownIDs = Set(history.map(\.id))
        var knownTimes = Set(history.map(SessionKey.init))
        let remainingCapacity = max(0, maximumSessions - history.count)
        var additions: [FocusSession] = []
        for session in imported.sessions {
            let key = SessionKey(session)
            guard !knownTimes.contains(key), !knownIDs.contains(session.id) else { continue }
            guard additions.count < remainingCapacity else { throw FormatError.historyLimit }
            knownTimes.insert(key)
            knownIDs.insert(session.id)
            additions.append(session)
        }
        return additions
    }

    private static func isValidDay(_ day: Int, month: Int, year: Int) -> Bool {
        guard year > 0 else { return false }
        // Foundation moves the missing dates at the Gregorian transition forward.
        if year == 1582, month == 10, (5...14).contains(day) { return false }
        let leapYear = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
        let monthLengths = [31, leapYear ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return day <= monthLengths[month - 1]
    }

    private static func timestampFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    // Valid timestamps, durations, and UUIDs do not contain commas or line breaks.
    private static func fields(in line: Substring) -> [String] {
        line.split(separator: ",", maxSplits: 3, omittingEmptySubsequences: false).map { field in
            let value = field.trimmingCharacters(in: .whitespaces)
            if value.count >= 2, value.first == "\"", value.last == "\"" {
                return String(value.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
            }
            return value
        }
    }
}
