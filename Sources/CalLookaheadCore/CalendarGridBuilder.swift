import Foundation

public enum MonthRole: Int, Equatable, Sendable {
    /// Leading/trailing overflow days outside the 3 visible months.
    case outside = -1
    /// The primary labeled month shown in the header and wrapped by the prominent Itsycal outline.
    case labeled = 0
    /// First additional lookahead month (+1).
    case lookahead1 = 1
    /// Second additional lookahead month (+2).
    case lookahead2 = 2
}

public struct CalendarDayCell: Identifiable, Hashable, Sendable {
    public let id: String
    public let date: Date
    public let yearMonth: YearMonth
    public let day: Int
    public let row: Int
    public let column: Int
    public let isWeekend: Bool
    public let isToday: Bool
    public let role: MonthRole

    public init(
        date: Date,
        yearMonth: YearMonth,
        day: Int,
        row: Int,
        column: Int,
        isWeekend: Bool,
        isToday: Bool,
        role: MonthRole
    ) {
        self.id = "\(yearMonth.year)-\(yearMonth.month)-\(day)-r\(row)-c\(column)"
        self.date = date
        self.yearMonth = yearMonth
        self.day = day
        self.row = row
        self.column = column
        self.isWeekend = isWeekend
        self.isToday = isToday
        self.role = role
    }
}

/// Positional bounds of a single month inside a 7-column calendar grid.
public struct MonthSpan: Equatable, Sendable {
    public let yearMonth: YearMonth
    public let role: MonthRole
    public let startRow: Int
    public let startCol: Int
    public let endRow: Int
    public let endCol: Int

    public init(
        yearMonth: YearMonth,
        role: MonthRole,
        startRow: Int,
        startCol: Int,
        endRow: Int,
        endCol: Int
    ) {
        self.yearMonth = yearMonth
        self.role = role
        self.startRow = startRow
        self.startCol = startCol
        self.endRow = endRow
        self.endCol = endCol
    }
}

public struct CalendarWeekRow: Identifiable, Equatable, Sendable {
    public let id: Int
    public let rowIndex: Int
    public let weekOfYear: Int
    public let days: [CalendarDayCell]
    /// Optional month label anchored in the left gutter for this week row.
    public let gutterMonthLabel: String?
    public let gutterMonthRole: MonthRole?

    public init(
        rowIndex: Int,
        weekOfYear: Int,
        days: [CalendarDayCell],
        gutterMonthLabel: String?,
        gutterMonthRole: MonthRole?
    ) {
        self.id = rowIndex
        self.rowIndex = rowIndex
        self.weekOfYear = weekOfYear
        self.days = days
        self.gutterMonthLabel = gutterMonthLabel
        self.gutterMonthRole = gutterMonthRole
    }
}

public struct ContinuousCalendarGrid: Equatable, Sendable {
    public let labeledMonth: YearMonth
    public let months: [YearMonth]
    public let rows: [CalendarWeekRow]
    public let spans: [MonthSpan]

    public var labeledSpan: MonthSpan? {
        spans.first(where: { $0.role == .labeled })
    }
}

public struct SingleMonthGrid: Identifiable, Equatable, Sendable {
    public var id: YearMonth { yearMonth }
    public let yearMonth: YearMonth
    public let role: MonthRole
    public let rows: [CalendarWeekRow]
    public let span: MonthSpan
}

public struct CalendarGridBuilder {
    public let calendar: Calendar
    public let firstWeekday: FirstWeekday

    public init(firstWeekday: FirstWeekday = .monday, baseCalendar: Calendar = .gregorianLocal) {
        var cal = baseCalendar
        cal.firstWeekday = firstWeekday.rawValue
        self.calendar = cal
        self.firstWeekday = firstWeekday
    }

    /// Builds a continuous 7-column grid covering `labeledMonth` plus `additionalMonths` (default 2 = 3 months total).
    public func buildContinuousGrid(
        labeledMonth: YearMonth,
        additionalMonths: Int = 2,
        today: Date = Date()
    ) -> ContinuousCalendarGrid {
        let months = (0...additionalMonths).map { labeledMonth.addingMonths($0) }
        let firstMonthStart = months.first!.firstDate(in: calendar)
        let lastMonthEnd = months.last!.lastDate(in: calendar)

        let gridStart = startOfWeek(containing: firstMonthStart)
        let gridEnd = endOfWeek(containing: lastMonthEnd)

        let totalDays = (calendar.dateComponents([.day], from: gridStart, to: gridEnd).day ?? 0) + 1
        let rowCount = max(1, totalDays / 7)

        let todayStart = calendar.startOfDay(for: today)

        var rawRows: [[CalendarDayCell]] = []
        var weekNumbers: [Int] = []
        var spanAccumulator: [YearMonth: (role: MonthRole, startRow: Int, startCol: Int, endRow: Int, endCol: Int)] = [:]

        for row in 0..<rowCount {
            var rowCells: [CalendarDayCell] = []
            for col in 0..<7 {
                let dayOffset = row * 7 + col
                let date = calendar.date(byAdding: .day, value: dayOffset, to: gridStart) ?? gridStart
                let dayStart = calendar.startOfDay(for: date)
                let ym = YearMonth(date: dayStart, calendar: calendar)
                let dayNum = calendar.component(.day, from: dayStart)
                let weekday = calendar.component(.weekday, from: dayStart)
                let isWeekend = (weekday == 1 || weekday == 7)
                let isToday = calendar.isDate(dayStart, inSameDayAs: todayStart)

                let role: MonthRole
                if let idx = months.firstIndex(of: ym) {
                    role = MonthRole(rawValue: idx) ?? .outside
                } else {
                    role = .outside
                }

                let cell = CalendarDayCell(
                    date: dayStart,
                    yearMonth: ym,
                    day: dayNum,
                    row: row,
                    column: col,
                    isWeekend: isWeekend,
                    isToday: isToday,
                    role: role
                )
                rowCells.append(cell)

                if role != .outside {
                    if var existing = spanAccumulator[ym] {
                        existing.endRow = row
                        existing.endCol = col
                        spanAccumulator[ym] = existing
                    } else {
                        spanAccumulator[ym] = (role: role, startRow: row, startCol: col, endRow: row, endCol: col)
                    }
                }
            }
            rawRows.append(rowCells)
            // Compute ISO/locale week number from the Thursday (or middle day) of this week row.
            let midDate = rowCells[min(3, rowCells.count - 1)].date
            weekNumbers.append(calendar.component(.weekOfYear, from: midDate))
        }

        let spans: [MonthSpan] = months.compactMap { ym in
            guard let acc = spanAccumulator[ym] else { return nil }
            return MonthSpan(
                yearMonth: ym,
                role: acc.role,
                startRow: acc.startRow,
                startCol: acc.startCol,
                endRow: acc.endRow,
                endCol: acc.endCol
            )
        }

        // Assign each month's left-gutter label to its first full or dominant row without collisions.
        let monthSymbols = calendar.shortMonthSymbols
        var labelForRow: [Int: (String, MonthRole)] = [:]
        for span in spans {
            // If day 1 starts near the end of a week (col >= 4), place label on the next row (which is 100% this month).
            var targetRow = span.startCol >= 4 ? min(span.startRow + 1, span.endRow) : span.startRow
            while labelForRow[targetRow] != nil && targetRow < span.endRow {
                targetRow += 1
            }
            let symIdx = max(0, min(monthSymbols.count - 1, span.yearMonth.month - 1))
            labelForRow[targetRow] = (monthSymbols[symIdx], span.role)
        }

        let rows: [CalendarWeekRow] = (0..<rowCount).map { r in
            let label = labelForRow[r]
            return CalendarWeekRow(
                rowIndex: r,
                weekOfYear: weekNumbers[r],
                days: rawRows[r],
                gutterMonthLabel: label?.0,
                gutterMonthRole: label?.1
            )
        }

        return ContinuousCalendarGrid(
            labeledMonth: labeledMonth,
            months: months,
            rows: rows,
            spans: spans
        )
    }

    /// Builds 3 separate compact single-month grids (for the optional stacked layout).
    public func buildStackedGrids(
        labeledMonth: YearMonth,
        additionalMonths: Int = 2,
        today: Date = Date()
    ) -> [SingleMonthGrid] {
        (0...additionalMonths).map { offset in
            let ym = labeledMonth.addingMonths(offset)
            let role = MonthRole(rawValue: offset) ?? .lookahead2
            return buildSingleMonthGrid(yearMonth: ym, role: role, today: today)
        }
    }

    public func buildSingleMonthGrid(
        yearMonth: YearMonth,
        role: MonthRole,
        today: Date = Date()
    ) -> SingleMonthGrid {
        let monthStart = yearMonth.firstDate(in: calendar)
        let monthEnd = yearMonth.lastDate(in: calendar)

        let gridStart = startOfWeek(containing: monthStart)
        let gridEnd = endOfWeek(containing: monthEnd)

        let totalDays = (calendar.dateComponents([.day], from: gridStart, to: gridEnd).day ?? 0) + 1
        let rowCount = max(4, totalDays / 7)
        let todayStart = calendar.startOfDay(for: today)

        var rows: [CalendarWeekRow] = []
        var startRow = 0, startCol = 0, endRow = 0, endCol = 0
        var foundFirst = false

        for row in 0..<rowCount {
            var cells: [CalendarDayCell] = []
            for col in 0..<7 {
                let offset = row * 7 + col
                let date = calendar.date(byAdding: .day, value: offset, to: gridStart) ?? gridStart
                let dayStart = calendar.startOfDay(for: date)
                let ym = YearMonth(date: dayStart, calendar: calendar)
                let dayNum = calendar.component(.day, from: dayStart)
                let weekday = calendar.component(.weekday, from: dayStart)
                let isWeekend = (weekday == 1 || weekday == 7)
                let isToday = calendar.isDate(dayStart, inSameDayAs: todayStart)
                let cellRole: MonthRole = (ym == yearMonth) ? role : .outside

                if ym == yearMonth {
                    if !foundFirst {
                        startRow = row
                        startCol = col
                        foundFirst = true
                    }
                    endRow = row
                    endCol = col
                }

                cells.append(CalendarDayCell(
                    date: dayStart,
                    yearMonth: ym,
                    day: dayNum,
                    row: row,
                    column: col,
                    isWeekend: isWeekend,
                    isToday: isToday,
                    role: cellRole
                ))
            }
            let midDate = cells[min(3, cells.count - 1)].date
            let weekNum = calendar.component(.weekOfYear, from: midDate)
            rows.append(CalendarWeekRow(
                rowIndex: row,
                weekOfYear: weekNum,
                days: cells,
                gutterMonthLabel: nil,
                gutterMonthRole: nil
            ))
        }

        let span = MonthSpan(
            yearMonth: yearMonth,
            role: role,
            startRow: startRow,
            startCol: startCol,
            endRow: endRow,
            endCol: endCol
        )

        return SingleMonthGrid(yearMonth: yearMonth, role: role, rows: rows, span: span)
    }

    /// Human-readable lookahead delta string between `today` and `selectedDate`, e.g. "+40d (5w 5d)".
    public func lookaheadSummary(from today: Date, to target: Date) -> String {
        let start = calendar.startOfDay(for: today)
        let end = calendar.startOfDay(for: target)
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0

        let dateStr = LookaheadFormatterCache.shared.formatDate(
            end,
            locale: calendar.locale ?? .current,
            timeZone: calendar.timeZone
        )

        if days == 0 {
            return "Today · \(dateStr)"
        }

        let absDays = abs(days)
        let sign = days > 0 ? "+" : "-"
        if absDays < 7 {
            return "\(dateStr) · \(sign)\(absDays)d"
        } else {
            let weeks = absDays / 7
            let rem = absDays % 7
            if rem == 0 {
                return "\(dateStr) · \(sign)\(absDays)d (\(weeks)w)"
            } else {
                return "\(dateStr) · \(sign)\(absDays)d (\(weeks)w \(rem)d)"
            }
        }
    }

    private func startOfWeek(containing date: Date) -> Date {
        let dayStart = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: dayStart)
        let diff = (weekday - firstWeekday.rawValue + 7) % 7
        return calendar.date(byAdding: .day, value: -diff, to: dayStart) ?? dayStart
    }

    private func endOfWeek(containing date: Date) -> Date {
        let weekStart = startOfWeek(containing: date)
        return calendar.date(byAdding: .day, value: 6, to: weekStart) ?? date
    }
}

private final class LookaheadFormatterCache: @unchecked Sendable {
    static let shared = LookaheadFormatterCache()
    private let lock = NSLock()
    private var formatters: [String: DateFormatter] = [:]

    func formatDate(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        let key = "\(locale.identifier)|\(timeZone.identifier)"
        lock.lock()
        defer { lock.unlock() }
        let formatter: DateFormatter
        if let cached = formatters[key] {
            formatter = cached
        } else {
            let f = DateFormatter()
            f.calendar = Calendar(identifier: .gregorian)
            f.locale = locale
            f.timeZone = timeZone
            f.dateFormat = "EEE, MMM d"
            formatters[key] = f
            formatter = f
        }
        return formatter.string(from: date)
    }
}
