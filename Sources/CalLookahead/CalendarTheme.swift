import SwiftUI
import CalLookaheadCore

/// Carefully tuned Light & Dark Mode color palette matching Itsycal's native macOS aesthetic.
enum CalendarTheme {
    static func popoverBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(nsColor: NSColor(calibratedRed: 0.145, green: 0.145, blue: 0.155, alpha: 1.0))
            : Color.white
    }

    static func primaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.94) : Color(white: 0.10)
    }

    static func weekendHeaderText(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.62, green: 0.67, blue: 0.76)
            : Color(red: 0.43, green: 0.47, blue: 0.55)
    }

    static func weekendColumnFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.68, green: 0.74, blue: 0.88).opacity(0.065)
            : Color(red: 0.36, green: 0.42, blue: 0.54).opacity(0.065)
    }

    static func dayTextColor(role: MonthRole, isWeekend: Bool, isToday: Bool, scheme: ColorScheme) -> Color {
        if isToday {
            return scheme == .dark ? Color.white : Color(white: 0.08)
        }
        switch role {
        case .labeled:
            if isWeekend {
                return scheme == .dark
                    ? Color(red: 0.70, green: 0.74, blue: 0.82)
                    : Color(red: 0.36, green: 0.40, blue: 0.48)
            }
            return primaryText(scheme)
        case .lookahead1, .lookahead2:
            if isWeekend {
                return scheme == .dark
                    ? Color(red: 0.55, green: 0.59, blue: 0.68).opacity(0.85)
                    : Color(red: 0.45, green: 0.49, blue: 0.57).opacity(0.82)
            }
            return scheme == .dark ? Color.white.opacity(0.68) : Color(white: 0.28)
        case .outside:
            return scheme == .dark ? Color.white.opacity(0.24) : Color(white: 0.70)
        }
    }

    static func labeledMonthOutline(_ scheme: ColorScheme) -> Color {
        // Opaque crisp strokes so overlaying the current month onto shared base rails leaves zero alpha halo.
        scheme == .dark ? Color(white: 0.78) : Color(white: 0.16)
    }

    static func lookaheadMonthOutline(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.30) : Color(white: 0.76)
    }

    static func todayBorder(_ scheme: ColorScheme) -> Color {
        // Classic Itsycal crisp macOS blue
        Color(red: 0.12, green: 0.51, blue: 1.0)
    }

    static func todayFill(_ scheme: ColorScheme) -> Color {
        todayBorder(scheme).opacity(scheme == .dark ? 0.18 : 0.08)
    }

    static func selectedFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    static func selectedBorder(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.32) : Color.black.opacity(0.25)
    }

    static func hoverFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.045)
    }

    static func navControlColor(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.55) : Color(white: 0.48)
    }

    static func navControlHoverColor(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.92) : Color(white: 0.16)
    }

    static func gutterLabelColor(isCurrentMonth: Bool, scheme: ColorScheme) -> Color {
        if isCurrentMonth {
            return scheme == .dark ? Color.white.opacity(0.90) : Color(white: 0.14)
        }
        return scheme == .dark ? Color.white.opacity(0.46) : Color(white: 0.48)
    }

    static func weekNumberColor(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.30) : Color(white: 0.62)
    }

    static func dividerColor(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    static func footerText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.62) : Color(white: 0.40)
    }

    static func activeButtonPill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)
    }
}
