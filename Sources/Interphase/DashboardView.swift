import InterphaseCore
import SwiftUI

struct DashboardView: View {
    let sessions: [FocusSession]
    let dailyGoalSessions: Int
    let importCSV: () -> Void
    let exportCSV: () -> Void
    let removeSessions: (Set<UUID>) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedDate: Date?
    @State private var editingDay: DaySessionsEditor.Day?
    @FocusState private var calendarFocused: Bool

    private var isDark: Bool { colorScheme == .dark }

    private var selectedInk: Color {
        isDark ? Color(white: 0.77) : Color(white: 0.32)
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let history = ActivityHistory(sessions: sessions, now: timeline.date)
            let selection = selectedDate.flatMap { history.displayedDate($0) } ?? history.today
            let week = history.week(containing: selection)

            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, 14)
                weekSummary(history: history, week: week)
                    .padding(.bottom, 25)
                activityCalendar(history: history, selection: selection)
                    .padding(.bottom, 20)
                dayDetail(history: history, week: week, selection: selection)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: 920)
            .padding(.horizontal, 40)
            .padding(.top, 25)
            .padding(.bottom, 19)
            .frame(minWidth: 680, maxWidth: .infinity, minHeight: 470, maxHeight: .infinity, alignment: .top)
        }
        .sheet(item: $editingDay) { day in
            DaySessionsEditor(day: day, removeSessions: removeSessions)
        }
    }

    private var header: some View {
        HStack {
            Text("Activity")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                selectedDate = nil
            } label: {
                Label("Today", systemImage: "calendar")
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 6)
            }
            .controlSize(.small)
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .help("Show today")

            Menu {
                Button("Import CSV…", action: importCSV)
                Button("Export CSV…", action: exportCSV)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 23, height: 23)
            }
            .menuIndicator(.hidden)
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Focus history files")
            .accessibilityLabel("Focus history files")
        }
        .frame(height: 29)
    }

    private func weekSummary(history: ActivityHistory, week: [ActivityDay]) -> some View {
        let totals = week.reduce(DailyTotals()) { $0.adding($1.totals) }
        let activeDays = week.count { $0.totals.sessions > 0 }
        let first = week[0].date
        let last = week[6].date
        let period = (first...last).contains(history.today)
            ? "This week"
            : history.rangeLabel(from: first, to: last, showYear: first < history.yearStart)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                duration(totals, size: 67)
                    .accessibilityLabel("Focus time")
                    .accessibilityValue(totals.accessibleTime)
                Text("Focus time · \(period)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(period)
            }

            Spacer(minLength: 30)

            metric(totals.sessions.formatted(), label: "Sessions")
                .frame(width: 86, alignment: .leading)
            metric(activeDays.formatted(), label: "Active days")
                .frame(width: 77, alignment: .leading)
        }
    }

    private func metric(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value)
                .font(.system(size: 28, weight: .regular))
                .monospacedDigit()
                .tracking(-0.9)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    private func duration(_ totals: DailyTotals, size: CGFloat) -> some View {
        let minutes = totals.seconds / 60
        let hours = minutes / 60
        let remainder = minutes % 60
        return HStack(alignment: .firstTextBaseline, spacing: size * 0.15) {
            if hours > 0 {
                durationUnit(hours, symbol: "h", size: size)
            }
            if hours == 0 || remainder > 0 {
                durationUnit(remainder, symbol: "m", size: size)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.67)
        .accessibilityElement(children: .ignore)
    }

    private func durationUnit(_ value: Int, symbol: String, size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.035) {
            Text(value.formatted())
                .font(.system(size: size, weight: .light))
                .monospacedDigit()
                .tracking(-size * 0.055)
            Text(symbol)
                .font(.system(size: size * 0.43, weight: .regular))
                .foregroundStyle(.secondary)
        }
    }

    private func activityCalendar(history: ActivityHistory, selection: Date) -> some View {
        let well = RoundedRectangle(cornerRadius: 18)
        return VStack(spacing: 11) {
            HStack {
                Text(history.rangeLabel(from: history.firstDate, to: history.today, showYear: true))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                legend
            }

            GeometryReader { geometry in
                let gap: CGFloat = 3
                let labelWidth: CGFloat = 22
                let count = CGFloat(ActivityHistory.columnCount)
                let width = max(2, (geometry.size.width - labelWidth - (count - 1) * gap) / count)
                let side = min(width, 13)

                HStack(alignment: .top, spacing: 0) {
                    weekdayLabels(history: history, side: side, gap: gap)
                        .frame(width: labelWidth, alignment: .leading)

                    VStack(alignment: .leading, spacing: 7) {
                        monthLabels(history: history, width: width, gap: gap)
                        HStack(alignment: .top, spacing: gap) {
                            ForEach(0..<ActivityHistory.columnCount, id: \.self) { column in
                                VStack(spacing: gap) {
                                    ForEach(0..<7, id: \.self) { row in
                                        let date = history.date(at: column * 7 + row)
                                        dayCell(date: date, history: history, selection: selection, side: side)
                                            .frame(width: width)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: 129)
            .focusable()
            .focusEffectDisabled()
            .focused($calendarFocused)
            .accessibilityLabel("Activity calendar")
            .accessibilityHint("Use the arrow keys to move between dates")
            .onMoveCommand { direction in
                moveSelection(direction, history: history, origin: selection)
            }
        }
        .padding(.horizontal, 19)
        .padding(.top, 15)
        .padding(.bottom, 10)
        .background {
            well.fill(isDark ? .black.opacity(0.16) : .white.opacity(0.47))
        }
        .overlay {
            well.strokeBorder(Color.primary.opacity(isDark ? 0.10 : 0.07), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private func weekdayLabels(history: ActivityHistory, side: CGFloat, gap: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: gap) {
            ForEach(0..<7, id: \.self) { row in
                Text(row.isMultiple(of: 2) && row < 6 ? history.weekdayInitials[row] : " ")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(height: side)
            }
        }
        .padding(.top, 19)
        .accessibilityHidden(true)
    }

    private func monthLabels(history: ActivityHistory, width: CGFloat, gap: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(history.monthLabels) { mark in
                Text(mark.title)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: CGFloat(mark.column) * (width + gap))
            }
        }
        .frame(height: 12, alignment: .top)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func dayCell(
        date: Date,
        history: ActivityHistory,
        selection: Date,
        side: CGFloat
    ) -> some View {
        if date > history.today {
            Color.clear.frame(width: side, height: side)
                .accessibilityHidden(true)
        } else {
            let totals = history.totals(on: date)
            let isSelected = selection == date
            let shape = RoundedRectangle(cornerRadius: 2.5)
            Button {
                calendarFocused = true
                selectedDate = date
            } label: {
                shape.fill(isSelected ? selectedInk : intensityColor(totals.intensity))
                    .overlay {
                        if isSelected {
                            shape.inset(by: 1.65)
                                .strokeBorder(Color(nsColor: .windowBackgroundColor).opacity(0.9), lineWidth: 0.8)
                        }
                    }
                    .frame(width: side, height: side)
                    .overlay {
                        if isSelected && calendarFocused {
                            shape.strokeBorder(Color.primary.opacity(0.86), lineWidth: 1)
                                .padding(-1.2)
                                .allowsHitTesting(false)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help("\(date.formatted(date: .complete, time: .omitted)) · \(totals.summary)")
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            .accessibilityValue(totals.summary)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private var legend: some View {
        HStack(spacing: 4) {
            ForEach(0..<5, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(intensityColor(level))
                    .frame(width: 11, height: 6)
            }
        }
        .help("Daily focus time, from less to more")
        .accessibilityHidden(true)
    }

    private func dayDetail(history: ActivityHistory, week: [ActivityDay], selection: Date) -> some View {
        let totals = history.totals(on: selection)
        let showsGoal = selection == history.today && dailyGoalSessions > 0
        let target = "\(dailyGoalSessions.formatted()) \(dailyGoalSessions == 1 ? "session" : "sessions")"
        return HStack(alignment: .bottom, spacing: 30) {
            VStack(alignment: .leading, spacing: 4) {
                Text(selection.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    duration(totals, size: 31)
                        .accessibilityLabel("Focus time")
                        .accessibilityValue(totals.accessibleTime)
                    Text(showsGoal ? "\(totals.sessions.formatted()) / \(target)" : totals.sessionLabel)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(showsGoal ? "\(totals.sessions.formatted()) of \(target)" : totals.sessionLabel)
                    if showsGoal, totals.sessions >= dailyGoalSessions {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Daily goal complete")
                    }
                    if totals.sessions > 0 {
                        Button {
                            let sessionsForDay = sessions.filter {
                                Calendar.current.isDate($0.finishedAt, inSameDayAs: selection)
                            }
                            editingDay = .init(date: selection, sessions: sessionsForDay)
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 12))
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Edit sessions for this day")
                        .accessibilityLabel("Edit sessions for this day")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            weekChart(week, history: history, selection: selection)
                .frame(width: 269)
        }
        .padding(.horizontal, 2)
    }

    private func weekChart(_ week: [ActivityDay], history: ActivityHistory, selection: Date) -> some View {
        let ceiling = max(1_500, week.map(\.totals.seconds).max() ?? 0)
        return VStack(spacing: 5) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(week) { day in
                    let ratio = Double(day.totals.seconds) / Double(ceiling)
                    let emphasized = day.date == selection
                    Capsule()
                        .fill(emphasized ? selectedInk : Color.primary.opacity(day.totals.seconds > 0 ? 0.40 : 0.11))
                        .frame(width: day.totals.seconds > 0 ? 8 : 4, height: max(2.5, 38 * ratio))
                        .opacity(day.date > history.today ? 0.4 : 1)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 39, alignment: .bottom)
            Rectangle()
                .fill(Color.primary.opacity(0.10))
                .frame(height: 1)
            HStack(spacing: 0) {
                ForEach(week) { day in
                    Text(history.weekdayInitials[day.weekday])
                        .font(.system(size: 9.5, weight: day.date == selection ? .semibold : .regular))
                        .foregroundStyle(day.date == selection ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func intensityColor(_ level: Int) -> Color {
        let opacities = [0.07, 0.17, 0.30, 0.46, 0.64]
        return .primary.opacity(opacities[level])
    }

    private func moveSelection(_ direction: MoveCommandDirection, history: ActivityHistory, origin: Date) {
        let offset: Int
        switch direction {
        case .left: offset = -7
        case .right: offset = 7
        case .up: offset = -1
        case .down: offset = 1
        @unknown default: return
        }
        let next = history.offset(origin, by: offset)
        if let date = history.displayedDate(next) {
            selectedDate = date
        }
    }
}

private struct DailyTotals {
    var seconds = 0
    var sessions = 0

    var intensity: Int {
        switch seconds {
        case ...0: 0
        case ..<1_800: 1
        case ..<3_600: 2
        case ..<7_200: 3
        default: 4
        }
    }

    var timeLabel: String {
        let minutes = seconds / 60
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(remainder)m" }
        if remainder == 0 { return "\(hours)h" }
        return "\(hours)h \(remainder)m"
    }

    var summary: String {
        "\(timeLabel) · \(sessionLabel)"
    }

    var sessionLabel: String {
        "\(sessions.formatted()) \(sessions == 1 ? "session" : "sessions")"
    }

    var accessibleTime: String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide, maximumUnitCount: 2))
    }

    func adding(_ other: Self) -> Self {
        Self(seconds: seconds + other.seconds, sessions: sessions + other.sessions)
    }
}

private struct ActivityDay: Identifiable {
    let date: Date
    let weekday: Int
    let totals: DailyTotals
    var id: Date { date }
}

private struct MonthLabel: Identifiable {
    let column: Int
    let title: String
    var id: Int { column }
}

private struct ActivityHistory {
    static let columnCount = 52
    private let calendar: Calendar
    private let dailyTotals: [Date: DailyTotals]
    let weekdayInitials: [String]
    let firstDate: Date
    let today: Date
    var yearStart: Date { calendar.dateInterval(of: .year, for: today)?.start ?? today }

    init(sessions: [FocusSession], now: Date) {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        self.calendar = calendar
        today = calendar.startOfDay(for: now)
        let weekday = (calendar.component(.weekday, from: today) - calendar.firstWeekday + 7) % 7
        let start = calendar.date(byAdding: .day, value: -(Self.columnCount - 1) * 7 - weekday, to: today)
        firstDate = calendar.startOfDay(for: start ?? today)

        let names = calendar.veryShortStandaloneWeekdaySymbols
        weekdayInitials = Array(names.dropFirst()) + names.prefix(1)

        var totals: [Date: DailyTotals] = [:]
        for session in sessions {
            let date = calendar.startOfDay(for: session.finishedAt)
            totals[date, default: DailyTotals()].seconds += session.durationSeconds
            totals[date, default: DailyTotals()].sessions += 1
        }
        dailyTotals = totals
    }

    var monthLabels: [MonthLabel] {
        var marks: [MonthLabel] = []
        var previousMonth: Int?
        for column in 0..<Self.columnCount {
            // Label each month in the first column that contains its first displayed day.
            let latest = min(date(at: column * 7 + 6), today)
            let month = calendar.component(.month, from: latest)
            if month != previousMonth, column < Self.columnCount - 1 {
                if let previous = marks.last, column - previous.column < 3 {
                    marks.removeLast()
                }
                marks.append(MonthLabel(column: column, title: latest.formatted(.dateTime.month(.abbreviated))))
                previousMonth = month
            }
        }
        return marks
    }

    func date(at index: Int) -> Date {
        offset(firstDate, by: index)
    }

    func offset(_ date: Date, by days: Int) -> Date {
        let shifted = calendar.date(byAdding: .day, value: days, to: date) ?? date
        return calendar.startOfDay(for: shifted)
    }

    func displayedDate(_ date: Date) -> Date? {
        let day = calendar.startOfDay(for: date)
        return (firstDate...today).contains(day) ? day : nil
    }

    func week(containing date: Date) -> [ActivityDay] {
        let weekday = (calendar.component(.weekday, from: date) - calendar.firstWeekday + 7) % 7
        let first = offset(date, by: -weekday)
        return (0..<7).map { index in
            let day = offset(first, by: index)
            return ActivityDay(date: day, weekday: index, totals: day <= today ? totals(on: day) : DailyTotals())
        }
    }

    func totals(on date: Date) -> DailyTotals {
        dailyTotals[date] ?? DailyTotals()
    }

    func rangeLabel(from start: Date, to end: Date, showYear: Bool = false) -> String {
        let formatter = DateIntervalFormatter()
        formatter.calendar = calendar
        formatter.dateTemplate = showYear ? "yMMMd" : "MMMd"
        return formatter.string(from: start, to: end)
    }
}
