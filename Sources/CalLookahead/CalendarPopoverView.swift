import AppKit
import SwiftUI
import CalLookaheadCore

/// Shape wrapper around `MonthOutlineGeometry.roundedOutlinePath`.
struct SteppedMonthOutlineShape: Shape {
    let span: MonthSpan
    let cellWidth: CGFloat
    let cellHeight: CGFloat
    let inset: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let cgPath = MonthOutlineGeometry.roundedOutlinePath(
            for: span,
            cellWidth: cellWidth,
            cellHeight: cellHeight,
            inset: inset,
            cornerRadius: cornerRadius
        )
        return Path(cgPath)
    }
}

/// Shape wrapper around `MonthOutlineGeometry.sharedContinuousPaths`.
struct SharedContinuousOutlineShape: Shape {
    let spans: [MonthSpan]
    let highlightedSpanIndex: Int?
    let cellWidth: CGFloat
    let cellHeight: CGFloat
    let edgeInset: CGFloat
    let cornerRadius: CGFloat
    let isHighlightedLayer: Bool

    func path(in rect: CGRect) -> Path {
        let shared = MonthOutlineGeometry.sharedContinuousPaths(
            spans: spans,
            highlightedSpanIndex: highlightedSpanIndex,
            cellWidth: cellWidth,
            cellHeight: cellHeight,
            edgeInset: edgeInset,
            cornerRadius: cornerRadius
        )
        return Path(isHighlightedLayer ? shared.highlightedPath : shared.basePath)
    }
}

/// Main popover content matching Itsycal's clean, compact native aesthetic,
/// showing the labeled month plus 2 additional lookahead months.
struct CalendarPopoverView: View {
    @ObservedObject var viewModel: CalendarViewModel
    let onOpenGearMenu: (NSView) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let cellWidth: CGFloat = 30
    private let cellHeight: CGFloat = 25
    private let weekdayHeaderHeight: CGFloat = 19
    private let gutterWidth: CGFloat = 30
    private let weekNumberWidth: CGFloat = 22
    private let horizontalPadding: CGFloat = 14

    var body: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, horizontalPadding)
                .padding(.top, 12)
                .padding(.bottom, 8)

            if viewModel.settings.layoutStyle == .continuous {
                continuousBody
                    .padding(.horizontal, horizontalPadding)
                    .padding(.bottom, 10)
            } else {
                stackedBody
                    .padding(.horizontal, horizontalPadding)
                    .padding(.bottom, 10)
            }

            Rectangle()
                .fill(CalendarTheme.dividerColor(colorScheme))
                .frame(height: 1)

            footerBar
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 8)
        }
        .frame(width: popoverWidth)
        .background(CalendarTheme.popoverBackground(colorScheme))
    }

    private var popoverWidth: CGFloat {
        let leftGutter = viewModel.settings.layoutStyle == .continuous ? gutterWidth : 0
        let wkWidth = viewModel.settings.showWeekNumbers ? weekNumberWidth : 0
        return horizontalPadding * 2 + leftGutter + wkWidth + cellWidth * 7
    }

    // MARK: - Header (Itsycal: "Dec 2026        ◀  ●  ▶")

    private var headerBar: some View {
        HStack(spacing: 0) {
            Button {
                viewModel.jumpToToday()
            } label: {
                Text(viewModel.labeledMonth.shortTitle())
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(CalendarTheme.primaryText(colorScheme))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Click to jump to current month")

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                ItsyNavButton(
                    systemImage: "arrowtriangle.left.fill",
                    symbolSize: 8.5,
                    tooltip: "Previous Month ([)",
                    action: { viewModel.previousMonth() }
                )

                ItsyNavButton(
                    systemImage: "circle.fill",
                    symbolSize: 7.5,
                    isHighlighted: !viewModel.isShowingCurrentMonth,
                    tooltip: "Jump to Today (Space)",
                    action: { viewModel.jumpToToday() }
                )

                ItsyNavButton(
                    systemImage: "arrowtriangle.right.fill",
                    symbolSize: 8.5,
                    tooltip: "Next Month (])",
                    action: { viewModel.nextMonth() }
                )
            }
        }
    }

    // MARK: - Continuous 3-Month Flow (Default Itsycal Lookahead)

    private var continuousBody: some View {
        let grid = viewModel.continuousGrid
        let gridHeight = CGFloat(grid.rows.count) * cellHeight
        let gridWidth = cellWidth * 7
        let weekendCols = viewModel.settings.firstWeekday.weekendColumns
        let leftOffset = gutterWidth + (viewModel.settings.showWeekNumbers ? weekNumberWidth : 0)
        let currentRealMonth = viewModel.currentRealMonth
        let currentMonthIdx = grid.spans.firstIndex(where: { $0.yearMonth == currentRealMonth })

        return VStack(spacing: 5) {
            // Weekday column header row
            HStack(spacing: 0) {
                Color.clear.frame(width: leftOffset, height: weekdayHeaderHeight)

                weekdayHeaderRow(weekendCols: weekendCols)
                    .frame(width: gridWidth, height: weekdayHeaderHeight)
            }

            // Main continuous 3-month grid with left month gutter
            HStack(alignment: .top, spacing: 0) {
                // Left month abbreviation gutter ("Dec", "Jan", "Feb")
                VStack(spacing: 0) {
                    ForEach(grid.rows) { row in
                        let rowMonthIsCurrent: Bool = {
                            guard let role = row.gutterMonthRole,
                                  let span = grid.spans.first(where: { $0.role == role }) else {
                                return false
                            }
                            return span.yearMonth == currentRealMonth
                        }()
                        ZStack(alignment: .leading) {
                            if let label = row.gutterMonthLabel {
                                Text(label)
                                    .font(.system(size: 10, weight: rowMonthIsCurrent ? .bold : .semibold))
                                    .foregroundStyle(CalendarTheme.gutterLabelColor(isCurrentMonth: rowMonthIsCurrent, scheme: colorScheme))
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: gutterWidth, height: cellHeight, alignment: .leading)
                    }
                }

                // Optional ISO week numbers column
                if viewModel.settings.showWeekNumbers {
                    VStack(spacing: 0) {
                        ForEach(grid.rows) { row in
                            Text("\(row.weekOfYear)")
                                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(CalendarTheme.weekNumberColor(colorScheme))
                                .frame(width: weekNumberWidth, height: cellHeight)
                        }
                    }
                }

                // 7-column calendar cells + weekend shading + stepped month outlines
                ZStack(alignment: .topLeading) {
                    // 1. Subtle weekend column shading bands (inset cleanly inside the outer border)
                    if viewModel.settings.highlightWeekends {
                        weekendColumnBands(weekendCols: weekendCols, height: gridHeight, verticalInset: 1.5)
                    }

                    // 2. Stepped rounded month outlines:
                    //    - Consecutive months share a single crisp seam with unbroken outer rails.
                    //    - ONLY the actual current real-world month gets the prominent dark outline;
                    //      navigating to future/past months shows clean lighter outlines instead.
                    if viewModel.settings.outlineLookaheadMonths {
                        SharedContinuousOutlineShape(
                            spans: grid.spans,
                            highlightedSpanIndex: currentMonthIdx,
                            cellWidth: cellWidth,
                            cellHeight: cellHeight,
                            edgeInset: 0.75,
                            cornerRadius: 6.0,
                            isHighlightedLayer: false
                        )
                        .stroke(
                            CalendarTheme.lookaheadMonthOutline(colorScheme),
                            style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round)
                        )
                        if currentMonthIdx != nil {
                            SharedContinuousOutlineShape(
                                spans: grid.spans,
                                highlightedSpanIndex: currentMonthIdx,
                                cellWidth: cellWidth,
                                cellHeight: cellHeight,
                                edgeInset: 0.75,
                                cornerRadius: 6.0,
                                isHighlightedLayer: true
                            )
                            .stroke(
                                CalendarTheme.labeledMonthOutline(colorScheme),
                                style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)
                            )
                        }
                    } else if let currentIdx = currentMonthIdx {
                        SteppedMonthOutlineShape(
                            span: grid.spans[currentIdx],
                            cellWidth: cellWidth,
                            cellHeight: cellHeight,
                            inset: 0.75,
                            cornerRadius: 6.0
                        )
                        .stroke(
                            CalendarTheme.labeledMonthOutline(colorScheme),
                            style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)
                        )
                    }

                    // 3. Interactive day cells with isolated per-cell hover state
                    VStack(spacing: 0) {
                        ForEach(grid.rows) { row in
                            HStack(spacing: 0) {
                                ForEach(row.days) { cell in
                                    DayCellView(
                                        cell: cell,
                                        width: cellWidth,
                                        height: cellHeight,
                                        isSelected: viewModel.isSelected(cell.date),
                                        isInCurrentMonth: cell.yearMonth == currentRealMonth,
                                        highlightWeekends: viewModel.settings.highlightWeekends,
                                        onTap: { viewModel.handleTap(on: cell.date) }
                                    )
                                }
                            }
                        }
                    }
                }
                .frame(width: gridWidth, height: gridHeight)
            }
        }
    }

    // MARK: - Stacked 3-Month Layout (Optional Toggle)

    private var stackedBody: some View {
        let grids = viewModel.stackedGrids
        let weekendCols = viewModel.settings.firstWeekday.weekendColumns
        let gridWidth = cellWidth * 7
        let wkOffset = viewModel.settings.showWeekNumbers ? weekNumberWidth : 0
        let currentRealMonth = viewModel.currentRealMonth

        return VStack(spacing: 8) {
            // Shared weekday header row at top
            HStack(spacing: 0) {
                if wkOffset > 0 {
                    Color.clear.frame(width: wkOffset, height: weekdayHeaderHeight)
                }
                weekdayHeaderRow(weekendCols: weekendCols)
                    .frame(width: gridWidth, height: weekdayHeaderHeight)
            }

            ForEach(grids) { monthGrid in
                let isCurrentMonth = (monthGrid.yearMonth == currentRealMonth)
                let stackedRowHeight = cellHeight - 1
                let monthHeight = CGFloat(monthGrid.rows.count) * stackedRowHeight
                VStack(alignment: .leading, spacing: 3) {
                    if monthGrid.role != .labeled {
                        Text(monthGrid.yearMonth.shortTitle())
                            .font(.system(size: 11, weight: isCurrentMonth ? .bold : .semibold))
                            .foregroundStyle(CalendarTheme.gutterLabelColor(isCurrentMonth: isCurrentMonth, scheme: colorScheme))
                            .padding(.leading, wkOffset + 2)
                    }

                    HStack(alignment: .top, spacing: 0) {
                        if viewModel.settings.showWeekNumbers {
                            VStack(spacing: 0) {
                                ForEach(monthGrid.rows) { row in
                                    Text("\(row.weekOfYear)")
                                        .font(.system(size: 9, weight: .medium).monospacedDigit())
                                        .foregroundStyle(CalendarTheme.weekNumberColor(colorScheme))
                                        .frame(width: weekNumberWidth, height: stackedRowHeight)
                                }
                            }
                        }

                        ZStack(alignment: .topLeading) {
                            if viewModel.settings.highlightWeekends {
                                weekendColumnBands(weekendCols: weekendCols, height: monthHeight, verticalInset: 1.5)
                            }

                            if isCurrentMonth || viewModel.settings.outlineLookaheadMonths {
                                SteppedMonthOutlineShape(
                                    span: monthGrid.span,
                                    cellWidth: cellWidth,
                                    cellHeight: stackedRowHeight,
                                    inset: 0.75,
                                    cornerRadius: 5.5
                                )
                                .stroke(
                                    isCurrentMonth
                                        ? CalendarTheme.labeledMonthOutline(colorScheme)
                                        : CalendarTheme.lookaheadMonthOutline(colorScheme),
                                    style: StrokeStyle(
                                        lineWidth: isCurrentMonth ? 1.5 : 1.0,
                                        lineJoin: .round
                                    )
                                )
                            }

                            VStack(spacing: 0) {
                                ForEach(monthGrid.rows) { row in
                                    HStack(spacing: 0) {
                                        ForEach(row.days) { cell in
                                            DayCellView(
                                                cell: cell,
                                                width: cellWidth,
                                                height: stackedRowHeight,
                                                isSelected: viewModel.isSelected(cell.date),
                                                isInCurrentMonth: cell.yearMonth == currentRealMonth,
                                                highlightWeekends: viewModel.settings.highlightWeekends,
                                                onTap: { viewModel.handleTap(on: cell.date) }
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .frame(width: gridWidth, height: monthHeight)
                    }
                }
            }
        }
    }

    // MARK: - Subcomponents

    private func weekdayHeaderRow(weekendCols: Set<Int>) -> some View {
        let symbols = viewModel.settings.firstWeekday.singleLetterSymbols
        return ZStack(alignment: .topLeading) {
            if viewModel.settings.highlightWeekends {
                weekendColumnBands(weekendCols: weekendCols, height: weekdayHeaderHeight, cornerRadius: 4.5, verticalInset: 0)
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { col in
                    let isWeekend = weekendCols.contains(col)
                    Text(symbols[col])
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(
                            (isWeekend && viewModel.settings.highlightWeekends)
                                ? CalendarTheme.weekendHeaderText(colorScheme)
                                : CalendarTheme.primaryText(colorScheme)
                        )
                        .frame(width: cellWidth, height: weekdayHeaderHeight)
                }
            }
        }
    }

    private func weekendColumnBands(
        weekendCols: Set<Int>,
        height: CGFloat,
        cornerRadius: CGFloat = 5,
        verticalInset: CGFloat = 0
    ) -> some View {
        // Merge contiguous weekend columns (e.g. Sat+Sun on cols 5...6 for Monday-first) into one sleek band.
        let sortedCols = weekendCols.sorted()
        var ranges: [ClosedRange<Int>] = []
        for col in sortedCols {
            if let last = ranges.last, last.upperBound + 1 == col {
                ranges[ranges.count - 1] = last.lowerBound...col
            } else {
                ranges.append(col...col)
            }
        }

        let bandHeight = max(0, height - verticalInset * 2)
        return ZStack(alignment: .topLeading) {
            ForEach(ranges, id: \.lowerBound) { range in
                let x = CGFloat(range.lowerBound) * cellWidth + 1.5
                let width = CGFloat(range.count) * cellWidth - 3.0
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(CalendarTheme.weekendColumnFill(colorScheme))
                    .frame(width: width, height: bandHeight)
                    .offset(x: x, y: verticalInset)
            }
        }
        .frame(width: cellWidth * 7, height: height, alignment: .topLeading)
    }

    // MARK: - Footer Bar (Lookahead Readout + Pin + Gear)

    private var footerBar: some View {
        HStack(spacing: 4) {
            Button {
                viewModel.jumpToToday()
            } label: {
                Text(viewModel.lookaheadFooterText)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(CalendarTheme.footerText(colorScheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .buttonStyle(.plain)
            .help("Click to reset selection to Today")

            Spacer(minLength: 4)

            // Pin button (matching Itsycal)
            ItsyFooterIconButton(
                systemImage: viewModel.settings.isPinned ? "pin.fill" : "pin",
                isActive: viewModel.settings.isPinned,
                tooltip: viewModel.settings.isPinned ? "Unpin Calendar" : "Pin Calendar Open",
                action: {
                    viewModel.settings.isPinned.toggle()
                }
            )

            // Gear button styled identically to Pin, backed by an NSView anchor for native NSMenu
            GearMenuButton(onOpenMenu: onOpenGearMenu)
        }
    }
}

// MARK: - Isolated Day Cell (Local Hover State -> Zero Grid Rebuilds on Mouse Move)

private struct DayCellView: View {
    let cell: CalendarDayCell
    let width: CGFloat
    let height: CGFloat
    let isSelected: Bool
    let isInCurrentMonth: Bool
    let highlightWeekends: Bool
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    // Use strokeBorder + 3.25pt vertical / 3.5pt horizontal inset so there is always a crisp
    // >= 1.75pt (3.5px @2x) clear gap between the cell outline and any month border (inner edge 1.5pt).
    private let cellInsetH: CGFloat = 3.5
    private let cellInsetV: CGFloat = 3.25

    var body: some View {
        ZStack {
            if isHovered && !cell.isToday && !isSelected {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(CalendarTheme.hoverFill(colorScheme))
                    .padding(.horizontal, cellInsetH)
                    .padding(.vertical, cellInsetV)
            }

            if isSelected && !cell.isToday {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(CalendarTheme.selectedFill(colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .strokeBorder(CalendarTheme.selectedBorder(colorScheme), lineWidth: 1.0)
                    )
                    .padding(.horizontal, cellInsetH)
                    .padding(.vertical, cellInsetV)
            }

            if cell.isToday {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(CalendarTheme.todayFill(colorScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .strokeBorder(CalendarTheme.todayBorder(colorScheme), lineWidth: 1.5)
                    )
                    .padding(.horizontal, cellInsetH)
                    .padding(.vertical, cellInsetV)
            }

            Text("\(cell.day)")
                .font(
                    .system(
                        size: 12,
                        weight: cell.isToday ? .semibold : (isInCurrentMonth ? .medium : .regular)
                    )
                    .monospacedDigit()
                )
                .foregroundStyle(
                    CalendarTheme.dayTextColor(
                        role: cell.role == .outside ? .outside : (isInCurrentMonth ? .labeled : .lookahead1),
                        isWeekend: cell.isWeekend && highlightWeekends,
                        isToday: cell.isToday,
                        scheme: colorScheme
                    )
                )
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onTap)
    }
}

// MARK: - Compact Itsycal Buttons

private struct ItsyNavButton: View {
    let systemImage: String
    let symbolSize: CGFloat
    var isHighlighted: Bool = false
    let tooltip: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: symbolSize, weight: .semibold))
                .foregroundStyle(
                    isHighlighted
                        ? CalendarTheme.todayBorder(colorScheme)
                        : (isHovered
                            ? CalendarTheme.navControlHoverColor(colorScheme)
                            : CalendarTheme.navControlColor(colorScheme))
                )
                .frame(width: 20, height: 20)
                .background(
                    Circle()
                        .fill(isHovered ? CalendarTheme.hoverFill(colorScheme) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

private struct ItsyFooterIconButton: View {
    let systemImage: String
    let isActive: Bool
    let tooltip: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(
                    isActive
                        ? CalendarTheme.primaryText(colorScheme)
                        : (isHovered
                            ? CalendarTheme.navControlHoverColor(colorScheme)
                            : CalendarTheme.navControlColor(colorScheme))
                )
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(
                            isActive
                                ? CalendarTheme.activeButtonPill(colorScheme)
                                : (isHovered ? CalendarTheme.hoverFill(colorScheme) : Color.clear)
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

/// Gear button with matching SwiftUI hover pill, anchored via a lightweight NSView for native NSMenu positioning.
private struct GearMenuButton: View {
    let onOpenMenu: (NSView) -> Void
    @State private var anchorView: NSView?

    var body: some View {
        ItsyFooterIconButton(
            systemImage: "gearshape",
            isActive: false,
            tooltip: "Preferences & Options",
            action: {
                if let anchorView {
                    onOpenMenu(anchorView)
                }
            }
        )
        .background(MenuAnchorRepresentable(anchorView: $anchorView))
    }
}

private struct MenuAnchorRepresentable: NSViewRepresentable {
    @Binding var anchorView: NSView?

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            anchorView = view
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if anchorView !== nsView {
            DispatchQueue.main.async {
                anchorView = nsView
            }
        }
    }
}
