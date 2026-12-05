import AppKit
import SwiftUI
import CalLookaheadCore

/// Renders high-resolution 2x PNG previews of the popover and menu bar icon
/// for visual inspection during development and verification.
@MainActor
enum PreviewRenderer {
    static func renderAll(to outputDir: String) throws {
        let dirURL = URL(fileURLWithPath: outputDir, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let sampleToday = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 14)) ?? Date()
        let sampleSelected = cal.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 12)) ?? sampleToday

        // 1. Light mode continuous (default view, today selected)
        try renderPopover(
            name: "popover_light_continuous.png",
            to: dirURL,
            scheme: .light,
            layout: .continuous,
            today: sampleToday,
            selected: sampleToday
        )

        // 2. Light mode continuous (future date selected in Jan to show lookahead readout)
        try renderPopover(
            name: "popover_light_selected.png",
            to: dirURL,
            scheme: .light,
            layout: .continuous,
            today: sampleToday,
            selected: sampleSelected
        )

        // 3. Dark mode continuous
        try renderPopover(
            name: "popover_dark_continuous.png",
            to: dirURL,
            scheme: .dark,
            layout: .continuous,
            today: sampleToday,
            selected: sampleToday
        )

        // 4. Light mode stacked
        try renderPopover(
            name: "popover_light_stacked.png",
            to: dirURL,
            scheme: .light,
            layout: .stacked,
            today: sampleToday,
            selected: sampleToday
        )

        // 5. Looking ahead to Jan-Mar 2027 while today is Dec 5, 2026 (NO black month outline!)
        try renderPopover(
            name: "popover_light_lookahead_future.png",
            to: dirURL,
            scheme: .light,
            layout: .continuous,
            today: sampleToday,
            selected: sampleSelected,
            monthOffset: 1
        )

        // 6. Looking back 1 month (Nov-Jan) so current month Dec 2026 is in the MIDDLE with black outline!
        try renderPopover(
            name: "popover_light_current_middle.png",
            to: dirURL,
            scheme: .light,
            layout: .continuous,
            today: sampleToday,
            selected: sampleToday,
            monthOffset: -1
        )

        // 7. Menu bar icon gallery (Light & Dark menu bar strips)
        try renderMenuBarGallery(to: dirURL.appendingPathComponent("menubar_gallery.png"), date: sampleToday)
    }

    private static func renderPopover(
        name: String,
        to dirURL: URL,
        scheme: ColorScheme,
        layout: CalendarLayoutStyle,
        today: Date,
        selected: Date,
        monthOffset: Int = 0
    ) throws {
        let suiteName = "calLookahead.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.layoutStyle = layout
        settings.highlightWeekends = true
        settings.outlineLookaheadMonths = true

        let vm = CalendarViewModel(settings: settings, now: today)
        if monthOffset != 0 {
            vm.labeledMonth = vm.labeledMonth.addingMonths(monthOffset)
        }
        vm.selectDate(selected)

        let chrome = PopoverChromeState()
        let card = CalendarPopoverShell(
            viewModel: vm,
            chrome: chrome,
            onOpenGearMenu: { _ in }
        )
        .shadow(color: Color.black.opacity(scheme == .dark ? 0.45 : 0.16), radius: 14, y: 6)
        .padding(24)
        .background(
            scheme == .dark
                ? Color(red: 0.11, green: 0.12, blue: 0.15)
                : Color(red: 0.78, green: 0.85, blue: 0.92)
        )
        .environment(\.colorScheme, scheme)

        let hosting = NSHostingView(rootView: card)
        hosting.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        let fitting = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: fitting)
        hosting.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2.0
        let pixelW = Int(ceil(fitting.width * scale))
        let pixelH = Int(ceil(fitting.height * scale))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }

        rep.size = fitting
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        hosting.displayIgnoringOpacity(hosting.bounds, in: NSGraphicsContext.current!)
        NSGraphicsContext.restoreGraphicsState()

        if let data = rep.representation(using: .png, properties: [:]) {
            try data.write(to: dirURL.appendingPathComponent(name))
        }
    }

    private static func renderMenuBarGallery(to url: URL, date: Date) throws {
        let formats: [(MenuBarFormat, MenuBarStyle)] = [
            (.dayMonthDate, .solidPill),
            (.dayDate, .solidPill),
            (.dayCommaMonthDate, .solidPill),
            (.dateOnly, .solidPill),
            (.dayMonthDate, .outlinedPill),
            (.dayMonthDate, .plainText)
        ]

        let width: CGFloat = 460
        let height: CGFloat = 92
        let scale: CGFloat = 2.0
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(width * scale),
            pixelsHigh: Int(height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }
        rep.size = NSSize(width: width, height: height)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

        // Top half: light menu bar
        NSColor(calibratedRed: 0.87, green: 0.91, blue: 0.96, alpha: 1.0).setFill()
        NSRect(x: 0, y: 46, width: width, height: 46).fill()

        // Bottom half: dark menu bar
        NSColor(calibratedRed: 0.14, green: 0.15, blue: 0.18, alpha: 1.0).setFill()
        NSRect(x: 0, y: 0, width: width, height: 46).fill()

        for row in 0..<2 {
            let isDark = (row == 1)
            let yBase: CGFloat = isDark ? 12 : 58
            var x: CGFloat = 14
            for (fmt, style) in formats {
                let icon = MenuBarIconRenderer.renderIcon(for: date, format: fmt, style: style)
                let tinted = tintTemplate(icon, color: isDark ? .white : NSColor(white: 0.10, alpha: 1.0))
                tinted.draw(at: NSPoint(x: x, y: yBase), from: .zero, operation: .sourceOver, fraction: 1.0)
                x += icon.size.width + 14
            }
        }

        NSGraphicsContext.restoreGraphicsState()

        if let data = rep.representation(using: .png, properties: [:]) {
            try data.write(to: url)
        }
    }

    private static func tintTemplate(_ image: NSImage, color: NSColor) -> NSImage {
        let tinted = NSImage(size: image.size)
        tinted.lockFocus()
        let rect = NSRect(origin: .zero, size: image.size)
        image.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        tinted.unlockFocus()
        return tinted
    }
}
