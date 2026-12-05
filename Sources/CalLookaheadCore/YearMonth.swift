import Foundation

/// A Gregorian year-and-month value (1...12) independent of time zones.
public struct YearMonth: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int

    public init(year: Int, month: Int) {
        let totalMonths = year * 12 + (month - 1)
        let normalizedYear = Int(floor(Double(totalMonths) / 12.0))
        let normalizedMonth = totalMonths - normalizedYear * 12 + 1
        self.year = normalizedYear
        self.month = normalizedMonth
    }

    public init(date: Date, calendar: Calendar = .gregorianLocal) {
        let comps = calendar.dateComponents([.year, .month], from: date)
        self.init(year: comps.year ?? 2026, month: comps.month ?? 1)
    }

    public static func < (lhs: YearMonth, rhs: YearMonth) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        return lhs.month < rhs.month
    }

    public func addingMonths(_ offset: Int) -> YearMonth {
        YearMonth(year: year, month: month + offset)
    }

    public func firstDate(in calendar: Calendar = .gregorianLocal) -> Date {
        let comps = DateComponents(year: year, month: month, day: 1)
        return calendar.date(from: comps) ?? Date()
    }

    public func numberOfDays(in calendar: Calendar = .gregorianLocal) -> Int {
        let start = firstDate(in: calendar)
        return calendar.range(of: .day, in: .month, for: start)?.count ?? 30
    }

    public func lastDate(in calendar: Calendar = .gregorianLocal) -> Date {
        let comps = DateComponents(year: year, month: month, day: numberOfDays(in: calendar))
        return calendar.date(from: comps) ?? firstDate(in: calendar)
    }

    /// Itsycal-style header label, e.g. "Dec 2026".
    public func shortTitle(locale: Locale = .current) -> String {
        "\(shortMonthName(locale: locale)) \(year)"
    }

    /// Short 3-letter month abbreviation, e.g. "Dec".
    public func shortMonthName(locale: Locale = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = locale
        let symbols = cal.shortMonthSymbols
        let index = max(0, min(symbols.count - 1, month - 1))
        return symbols[index]
    }
}

public extension Calendar {
    static var gregorianLocal: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        cal.locale = .current
        return cal
    }
}
