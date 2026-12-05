import AppKit
import Combine
import Foundation
import CalLookaheadCore

@MainActor
final class CalendarViewModel: ObservableObject {
    @Published private(set) var today: Date
    @Published var labeledMonth: YearMonth {
        didSet {
            if oldValue != labeledMonth {
                recomputeGrids()
            }
        }
    }
    @Published var selectedDate: Date {
        didSet {
            if !calendar.isDate(oldValue, inSameDayAs: selectedDate) || oldValue != selectedDate {
                lookaheadFooterText = builder.lookaheadSummary(from: today, to: selectedDate)
            }
        }
    }
    @Published private(set) var currentRealMonth: YearMonth
    @Published private(set) var continuousGrid: ContinuousCalendarGrid
    @Published private(set) var stackedGrids: [SingleMonthGrid]
    @Published private(set) var lookaheadFooterText: String

    let settings: AppSettings

    private var calendar: Calendar
    private var builder: CalendarGridBuilder
    private var cancellables: Set<AnyCancellable> = []

    // Tracks instant single-click + double-click detection without SwiftUI's 250ms double-tap delay.
    private var lastTapDate: Date?
    private var lastTapTimestamp: CFAbsoluteTime = 0

    init(settings: AppSettings = AppSettings(), now: Date = Date()) {
        self.settings = settings
        let cal = Calendar.gregorianLocal
        let dayStart = cal.startOfDay(for: now)
        let currentMonth = YearMonth(date: dayStart, calendar: cal)
        let initialBuilder = CalendarGridBuilder(firstWeekday: settings.firstWeekday, baseCalendar: cal)

        self.calendar = cal
        self.builder = initialBuilder
        self.today = dayStart
        self.currentRealMonth = currentMonth
        self.labeledMonth = currentMonth
        self.selectedDate = dayStart
        self.continuousGrid = initialBuilder.buildContinuousGrid(labeledMonth: currentMonth, additionalMonths: 2, today: dayStart)
        self.stackedGrids = initialBuilder.buildStackedGrids(labeledMonth: currentMonth, additionalMonths: 2, today: dayStart)
        self.lookaheadFooterText = initialBuilder.lookaheadSummary(from: dayStart, to: dayStart)

        // Rebuild cached grids whenever firstWeekday changes.
        settings.$firstWeekday
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] newFirstWeekday in
                guard let self else { return }
                self.builder = CalendarGridBuilder(firstWeekday: newFirstWeekday, baseCalendar: self.calendar)
                self.recomputeGrids()
            }
            .store(in: &cancellables)

        // Forward visual settings mutations so SwiftUI re-renders immediately.
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    var isShowingCurrentMonth: Bool {
        labeledMonth == currentRealMonth
    }

    func previousMonth() {
        labeledMonth = labeledMonth.addingMonths(-1)
    }

    func nextMonth() {
        labeledMonth = labeledMonth.addingMonths(1)
    }

    func jumpToToday() {
        refreshTodayIfNeeded()
        if labeledMonth != currentRealMonth {
            labeledMonth = currentRealMonth
        }
        if !calendar.isDate(selectedDate, inSameDayAs: today) {
            selectedDate = today
        }
    }

    func selectDate(_ date: Date) {
        let dayStart = calendar.startOfDay(for: date)
        if selectedDate != dayStart {
            selectedDate = dayStart
        }
    }

    /// Selects immediately on the first click (0ms delay), and promotes the clicked month
    /// if a second click hits the same day within the system double-click interval.
    func handleTap(on date: Date) {
        let now = CFAbsoluteTimeGetCurrent()
        let dayStart = calendar.startOfDay(for: date)
        let isDoubleClick = lastTapDate.map { calendar.isDate($0, inSameDayAs: dayStart) } == true
            && (now - lastTapTimestamp) <= NSEvent.doubleClickInterval

        if isDoubleClick {
            lastTapDate = nil
            lastTapTimestamp = 0
            focusMonth(of: dayStart)
        } else {
            lastTapDate = dayStart
            lastTapTimestamp = now
            selectDate(dayStart)
        }
    }

    /// Promotes the clicked cell's month to be the labeled month (e.g. double-click).
    func focusMonth(of date: Date) {
        let dayStart = calendar.startOfDay(for: date)
        if selectedDate != dayStart {
            selectedDate = dayStart
        }
        let targetYM = YearMonth(date: dayStart, calendar: calendar)
        if labeledMonth != targetYM {
            labeledMonth = targetYM
        }
    }

    func moveSelection(days delta: Int) {
        guard let next = calendar.date(byAdding: .day, value: delta, to: selectedDate) else { return }
        let normalized = calendar.startOfDay(for: next)
        selectedDate = normalized

        // Keep the selected date visible within the 3-month window.
        let targetYM = YearMonth(date: normalized, calendar: calendar)
        let maxVisibleYM = labeledMonth.addingMonths(2)
        if targetYM < labeledMonth {
            labeledMonth = targetYM
        } else if targetYM > maxVisibleYM {
            labeledMonth = targetYM.addingMonths(-2)
        }
    }

    @discardableResult
    func refreshTodayIfNeeded(now: Date = Date()) -> Bool {
        let freshCal = Calendar.gregorianLocal
        let newToday = freshCal.startOfDay(for: now)
        guard !freshCal.isDate(newToday, inSameDayAs: today) else {
            return false
        }
        let wasViewingOldToday = calendar.isDate(selectedDate, inSameDayAs: today)
        let wasOnOldMonth = (labeledMonth == currentRealMonth)

        calendar = freshCal
        builder = CalendarGridBuilder(firstWeekday: settings.firstWeekday, baseCalendar: freshCal)
        today = newToday
        currentRealMonth = YearMonth(date: newToday, calendar: freshCal)

        if wasViewingOldToday {
            selectedDate = newToday
        }
        if wasOnOldMonth {
            labeledMonth = currentRealMonth
        }
        recomputeGrids()
        return true
    }

    /// Always re-normalizes dates and rebuilds cached grids when the system timezone or locale changes,
    /// even if the calendar day didn't change.
    func handleTimeZoneOrLocaleChange(now: Date = Date()) {
        let freshCal = Calendar.gregorianLocal
        let oldSelectedComps = calendar.dateComponents([.year, .month, .day], from: selectedDate)
        let wasViewingOldToday = calendar.isDate(selectedDate, inSameDayAs: today)
        let wasOnOldMonth = (labeledMonth == currentRealMonth)

        calendar = freshCal
        builder = CalendarGridBuilder(firstWeekday: settings.firstWeekday, baseCalendar: freshCal)

        let newToday = freshCal.startOfDay(for: now)
        today = newToday
        currentRealMonth = YearMonth(date: newToday, calendar: freshCal)

        if wasViewingOldToday {
            selectedDate = newToday
        } else if let reanchored = freshCal.date(from: oldSelectedComps) {
            selectedDate = freshCal.startOfDay(for: reanchored)
        } else {
            selectedDate = newToday
        }

        if wasOnOldMonth {
            labeledMonth = currentRealMonth
        }
        recomputeGrids()
    }

    func isSelected(_ date: Date) -> Bool {
        date == selectedDate || calendar.isDate(date, inSameDayAs: selectedDate)
    }

    private func recomputeGrids() {
        continuousGrid = builder.buildContinuousGrid(
            labeledMonth: labeledMonth,
            additionalMonths: 2,
            today: today
        )
        stackedGrids = builder.buildStackedGrids(
            labeledMonth: labeledMonth,
            additionalMonths: 2,
            today: today
        )
        lookaheadFooterText = builder.lookaheadSummary(from: today, to: selectedDate)
    }
}
