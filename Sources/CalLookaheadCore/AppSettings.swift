import Foundation

public enum FirstWeekday: Int, CaseIterable, Codable, Sendable {
    case sunday = 1
    case monday = 2

    public var title: String {
        switch self {
        case .sunday: return "Sunday"
        case .monday: return "Monday"
        }
    }

    /// Single-letter weekday symbols ordered from column 0 to column 6.
    public var singleLetterSymbols: [String] {
        switch self {
        case .sunday: return ["S", "M", "T", "W", "T", "F", "S"]
        case .monday: return ["M", "T", "W", "T", "F", "S", "S"]
        }
    }

    /// Column indices (0...6) that represent Saturday and Sunday.
    public var weekendColumns: Set<Int> {
        switch self {
        case .sunday: return [0, 6]
        case .monday: return [5, 6]
        }
    }
}

public enum MenuBarFormat: String, CaseIterable, Codable, Sendable {
    case dayMonthDate      // Sat Dec 5
    case dayCommaMonthDate // Sat, Dec 5
    case dayDate           // Sat 5
    case dateOnly          // 5

    public var title: String {
        switch self {
        case .dayMonthDate: return "Sat Dec 5"
        case .dayCommaMonthDate: return "Sat, Dec 5"
        case .dayDate: return "Sat 5"
        case .dateOnly: return "5 (Date Only)"
        }
    }

    public func format(date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        MenuBarFormatterCache.shared.string(from: date, format: self, locale: locale, timeZone: timeZone)
    }

    fileprivate var dateFormatPattern: String {
        switch self {
        case .dayMonthDate: return "EEE MMM d"
        case .dayCommaMonthDate: return "EEE, MMM d"
        case .dayDate: return "EEE d"
        case .dateOnly: return "d"
        }
    }
}

private final class MenuBarFormatterCache: @unchecked Sendable {
    static let shared = MenuBarFormatterCache()
    private let lock = NSLock()
    private var formatters: [String: DateFormatter] = [:]

    func string(from date: Date, format: MenuBarFormat, locale: Locale, timeZone: TimeZone) -> String {
        let key = "\(format.rawValue)|\(locale.identifier)|\(timeZone.identifier)"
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
            f.dateFormat = format.dateFormatPattern
            formatters[key] = f
            formatter = f
        }
        return formatter.string(from: date)
    }
}

public enum MenuBarStyle: String, CaseIterable, Codable, Sendable {
    case solidPill
    case outlinedPill
    case plainText

    public var title: String {
        switch self {
        case .solidPill: return "Solid Badge (Itsycal)"
        case .outlinedPill: return "Outlined Badge"
        case .plainText: return "Plain Text"
        }
    }
}

public enum CalendarLayoutStyle: String, CaseIterable, Codable, Sendable {
    case continuous
    case stacked

    public var title: String {
        switch self {
        case .continuous: return "Continuous 3-Month Flow"
        case .stacked: return "Stacked 3 Months"
        }
    }
}

/// Observable preference container persisted in UserDefaults.
public final class AppSettings: ObservableObject {
    private enum Key {
        static let firstWeekday = "calLookahead.firstWeekday"
        static let menuBarFormat = "calLookahead.menuBarFormat"
        static let menuBarStyle = "calLookahead.menuBarStyle"
        static let layoutStyle = "calLookahead.layoutStyle"
        static let highlightWeekends = "calLookahead.highlightWeekends"
        static let outlineLookaheadMonths = "calLookahead.outlineLookaheadMonths"
        static let showWeekNumbers = "calLookahead.showWeekNumbers"
        static let isPinned = "calLookahead.isPinned"
    }

    private let defaults: UserDefaults

    @Published public var firstWeekday: FirstWeekday {
        didSet { defaults.set(firstWeekday.rawValue, forKey: Key.firstWeekday) }
    }

    @Published public var menuBarFormat: MenuBarFormat {
        didSet { defaults.set(menuBarFormat.rawValue, forKey: Key.menuBarFormat) }
    }

    @Published public var menuBarStyle: MenuBarStyle {
        didSet { defaults.set(menuBarStyle.rawValue, forKey: Key.menuBarStyle) }
    }

    @Published public var layoutStyle: CalendarLayoutStyle {
        didSet { defaults.set(layoutStyle.rawValue, forKey: Key.layoutStyle) }
    }

    @Published public var highlightWeekends: Bool {
        didSet { defaults.set(highlightWeekends, forKey: Key.highlightWeekends) }
    }

    @Published public var outlineLookaheadMonths: Bool {
        didSet { defaults.set(outlineLookaheadMonths, forKey: Key.outlineLookaheadMonths) }
    }

    @Published public var showWeekNumbers: Bool {
        didSet { defaults.set(showWeekNumbers, forKey: Key.showWeekNumbers) }
    }

    @Published public var isPinned: Bool {
        didSet { defaults.set(isPinned, forKey: Key.isPinned) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let rawWeekday = defaults.integer(forKey: Key.firstWeekday)
        self.firstWeekday = FirstWeekday(rawValue: rawWeekday) ?? .monday

        let rawFormat = defaults.string(forKey: Key.menuBarFormat) ?? ""
        self.menuBarFormat = MenuBarFormat(rawValue: rawFormat) ?? .dayMonthDate

        let rawStyle = defaults.string(forKey: Key.menuBarStyle) ?? ""
        self.menuBarStyle = MenuBarStyle(rawValue: rawStyle) ?? .solidPill

        let rawLayout = defaults.string(forKey: Key.layoutStyle) ?? ""
        self.layoutStyle = CalendarLayoutStyle(rawValue: rawLayout) ?? .continuous

        if defaults.object(forKey: Key.highlightWeekends) == nil {
            self.highlightWeekends = true
        } else {
            self.highlightWeekends = defaults.bool(forKey: Key.highlightWeekends)
        }

        if defaults.object(forKey: Key.outlineLookaheadMonths) == nil {
            self.outlineLookaheadMonths = true
        } else {
            self.outlineLookaheadMonths = defaults.bool(forKey: Key.outlineLookaheadMonths)
        }

        self.showWeekNumbers = defaults.bool(forKey: Key.showWeekNumbers)
        self.isPinned = defaults.bool(forKey: Key.isPinned)
    }
}
