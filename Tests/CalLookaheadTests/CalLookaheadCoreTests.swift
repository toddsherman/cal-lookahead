import XCTest
@testable import CalLookaheadCore

final class CalLookaheadCoreTests: XCTestCase {
    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.locale = Locale(identifier: "en_US_POSIX")
        return cal
    }

    private func makeDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func testYearMonthArithmeticAndRollover() {
        let dec2026 = YearMonth(year: 2026, month: 12)
        XCTAssertEqual(dec2026.addingMonths(1), YearMonth(year: 2027, month: 1))
        XCTAssertEqual(dec2026.addingMonths(2), YearMonth(year: 2027, month: 2))
        XCTAssertEqual(dec2026.addingMonths(-12), YearMonth(year: 2025, month: 12))
        XCTAssertEqual(YearMonth(year: 2026, month: 1).addingMonths(-1), YearMonth(year: 2025, month: 12))
        XCTAssertEqual(dec2026.shortTitle(locale: Locale(identifier: "en_US_POSIX")), "Dec 2026")
    }

    func testContinuousThreeMonthGridDec2026ToFeb2027() {
        let builder = CalendarGridBuilder(firstWeekday: .sunday, baseCalendar: utcCalendar)
        let today = makeDate(2026, 12, 5) // Saturday Dec 5, 2026
        let grid = builder.buildContinuousGrid(
            labeledMonth: YearMonth(year: 2026, month: 12),
            additionalMonths: 2,
            today: today
        )

        XCTAssertEqual(grid.months, [
            YearMonth(year: 2026, month: 12),
            YearMonth(year: 2027, month: 1),
            YearMonth(year: 2027, month: 2)
        ])
        XCTAssertEqual(grid.spans.count, 3)

        // Dec 1, 2026 is Tuesday (col 2 in Sunday-first grid)
        let decSpan = grid.spans[0]
        XCTAssertEqual(decSpan.role, .labeled)
        XCTAssertEqual(decSpan.startRow, 0)
        XCTAssertEqual(decSpan.startCol, 2)
        // Dec 31, 2026 is Thursday (col 4)
        XCTAssertEqual(decSpan.endCol, 4)

        // Jan 1, 2027 is Friday (col 5 on the exact same row as Dec 31!)
        let janSpan = grid.spans[1]
        XCTAssertEqual(janSpan.role, .lookahead1)
        XCTAssertEqual(janSpan.startRow, decSpan.endRow)
        XCTAssertEqual(janSpan.startCol, 5)
        // Jan 31, 2027 is Sunday (col 0)
        XCTAssertEqual(janSpan.endCol, 0)

        // Feb 1, 2027 is Monday (col 1 on the exact same row as Jan 31!)
        let febSpan = grid.spans[2]
        XCTAssertEqual(febSpan.role, .lookahead2)
        XCTAssertEqual(febSpan.startRow, janSpan.endRow)
        XCTAssertEqual(febSpan.startCol, 1)
        // Feb 28, 2027 is Sunday (col 0)
        XCTAssertEqual(febSpan.endCol, 0)

        // Verify Today is flagged exactly once (Sat Dec 5, col 6, weekend)
        let todayCells = grid.rows.flatMap(\.days).filter(\.isToday)
        XCTAssertEqual(todayCells.count, 1)
        XCTAssertEqual(todayCells[0].day, 5)
        XCTAssertEqual(todayCells[0].column, 6)
        XCTAssertTrue(todayCells[0].isWeekend)

        // Verify every column 0 and 6 is a weekend and 1...5 are weekdays
        for row in grid.rows {
            XCTAssertEqual(row.days.count, 7)
            for cell in row.days {
                let expectedWeekend = (cell.column == 0 || cell.column == 6)
                XCTAssertEqual(cell.isWeekend, expectedWeekend)
            }
        }

        // Verify all 3 months got distinct non-colliding gutter labels
        let gutterLabels = grid.rows.compactMap(\.gutterMonthLabel)
        XCTAssertEqual(gutterLabels, ["Dec", "Jan", "Feb"])
    }

    func testMondayFirstWeekdayWeekendColumns() {
        let builder = CalendarGridBuilder(firstWeekday: .monday, baseCalendar: utcCalendar)
        let today = makeDate(2026, 12, 5) // Saturday
        let grid = builder.buildContinuousGrid(
            labeledMonth: YearMonth(year: 2026, month: 12),
            additionalMonths: 2,
            today: today
        )

        for row in grid.rows {
            for cell in row.days {
                let expectedWeekend = (cell.column == 5 || cell.column == 6)
                XCTAssertEqual(cell.isWeekend, expectedWeekend)
            }
        }
    }

    func testOutlinePolygonAllStartEndCombinationsAreOrthogonal() {
        let cellW: CGFloat = 28
        let cellH: CGFloat = 23

        for startCol in 0...6 {
            for endCol in 0...6 {
                let span = MonthSpan(
                    yearMonth: YearMonth(year: 2026, month: 12),
                    role: .labeled,
                    startRow: 0,
                    startCol: startCol,
                    endRow: 4,
                    endCol: endCol
                )
                let verts = MonthOutlineGeometry.polygonVertices(
                    for: span,
                    cellWidth: cellW,
                    cellHeight: cellH,
                    inset: 1.0
                )

                // Rectangle if startCol == 0 && endCol == 6 -> 4 vertices
                // One step -> 6 vertices; Two steps -> 8 vertices
                let expectedCount = 4 + (startCol > 0 ? 2 : 0) + (endCol < 6 ? 2 : 0)
                XCTAssertEqual(verts.count, expectedCount, "startCol=\(startCol) endCol=\(endCol)")

                // Every edge must be strictly horizontal or vertical and non-zero length
                for i in 0..<verts.count {
                    let a = verts[i]
                    let b = verts[(i + 1) % verts.count]
                    let dx = abs(a.x - b.x)
                    let dy = abs(a.y - b.y)
                    let isHoriz = dy < 0.001 && dx > 1.0
                    let isVert = dx < 0.001 && dy > 1.0
                    XCTAssertTrue(isHoriz || isVert, "Non-orthogonal edge \(a) -> \(b)")
                }

                // Rounded CGPath should not be empty
                let path = MonthOutlineGeometry.roundedOutlinePath(for: span, cellWidth: cellW, cellHeight: cellH)
                XCTAssertFalse(path.isEmpty)
            }
        }
    }

    func testSharedContinuousPathsForAllTwelveStartingMonths() {
        let builder = CalendarGridBuilder(firstWeekday: .monday, baseCalendar: utcCalendar)
        for month in 1...12 {
            let ym = YearMonth(year: 2026, month: month)
            let grid = builder.buildContinuousGrid(labeledMonth: ym, additionalMonths: 2, today: makeDate(2026, month, 10))
            for highlightIdx in [nil, 0, 1, 2] as [Int?] {
                let shared = MonthOutlineGeometry.sharedContinuousPaths(
                    spans: grid.spans,
                    highlightedSpanIndex: highlightIdx,
                    cellWidth: 30,
                    cellHeight: 25,
                    edgeInset: 0.75,
                    cornerRadius: 6.0
                )
                XCTAssertFalse(shared.basePath.isEmpty, "basePath empty for month \(month)")
                XCTAssertEqual(shared.basePath.boundingBoxOfPath.width, 30 * 7 - 1.5, accuracy: 0.5)
                if highlightIdx == nil {
                    XCTAssertTrue(shared.highlightedPath.isEmpty, "highlightedPath should be empty when nil")
                } else {
                    XCTAssertFalse(shared.highlightedPath.isEmpty, "highlightedPath empty for idx \(highlightIdx!)")
                    XCTAssertEqual(shared.highlightedPath.boundingBoxOfPath.width, 30 * 7 - 1.5, accuracy: 0.5)
                }
            }
        }
    }

    func testDSTSpringForwardAndFallBackTransitions() {
        var laCal = Calendar(identifier: .gregorian)
        laCal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        laCal.locale = Locale(identifier: "en_US_POSIX")
        let builder = CalendarGridBuilder(firstWeekday: .monday, baseCalendar: laCal)

        // Spring forward in March 2026 (Mar 8, 2026 -> 23-hour day)
        let marToday = laCal.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 12))!
        let marGrid = builder.buildContinuousGrid(labeledMonth: YearMonth(year: 2026, month: 3), additionalMonths: 2, today: marToday)
        let marDays = marGrid.rows.flatMap(\.days).filter { $0.yearMonth == YearMonth(year: 2026, month: 3) }
        XCTAssertEqual(marDays.map(\.day), Array(1...31))

        let mar15 = laCal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 12))!
        XCTAssertEqual(builder.lookaheadSummary(from: marToday, to: mar15), "Sun, Mar 15 · +14d (2w)")

        // Fall back in November 2026 (Nov 1, 2026 -> 25-hour day)
        let novToday = laCal.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12))!
        let novGrid = builder.buildContinuousGrid(labeledMonth: YearMonth(year: 2026, month: 10), additionalMonths: 2, today: novToday)
        let novDays = novGrid.rows.flatMap(\.days).filter { $0.yearMonth == YearMonth(year: 2026, month: 11) }
        XCTAssertEqual(novDays.map(\.day), Array(1...30))

        let nov8 = laCal.date(from: DateComponents(year: 2026, month: 11, day: 8, hour: 12))!
        XCTAssertEqual(builder.lookaheadSummary(from: novToday, to: nov8), "Sun, Nov 8 · +14d (2w)")
    }

    func testLeapYearFebruary2028() {
        let builder = CalendarGridBuilder(firstWeekday: .monday, baseCalendar: utcCalendar)
        let today = makeDate(2028, 2, 29)
        let grid = builder.buildContinuousGrid(labeledMonth: YearMonth(year: 2028, month: 2), additionalMonths: 2, today: today)
        let febDays = grid.rows.flatMap(\.days).filter { $0.yearMonth == YearMonth(year: 2028, month: 2) }
        XCTAssertEqual(febDays.count, 29)
        XCTAssertEqual(febDays.map(\.day), Array(1...29))
        XCTAssertEqual(febDays.filter(\.isToday).map(\.day), [29])
    }

    func testLookaheadSummaryFormatting() {
        let builder = CalendarGridBuilder(firstWeekday: .sunday, baseCalendar: utcCalendar)
        let today = makeDate(2026, 12, 5)
        XCTAssertEqual(builder.lookaheadSummary(from: today, to: today), "Today · Sat, Dec 5")
        XCTAssertEqual(builder.lookaheadSummary(from: today, to: makeDate(2026, 12, 10)), "Thu, Dec 10 · +5d")
        XCTAssertEqual(builder.lookaheadSummary(from: today, to: makeDate(2026, 12, 19)), "Sat, Dec 19 · +14d (2w)")
        XCTAssertEqual(builder.lookaheadSummary(from: today, to: makeDate(2027, 1, 14)), "Thu, Jan 14 · +40d (5w 5d)")
        XCTAssertEqual(builder.lookaheadSummary(from: today, to: makeDate(2026, 11, 25)), "Wed, Nov 25 · -10d (1w 3d)")
    }
}
