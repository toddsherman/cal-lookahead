import AppKit
import SwiftUI

/// Persistent borderless NSPanel that stays pre-warmed in memory so clicking the menu bar
/// opens the calendar in a single frame with zero popover creation or fade latency.
final class CalendarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 250, height: 420),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }
}

/// Itsycal-style popover speech bubble shape with a smooth top-center pointer arrow.
struct PopoverBubbleShape: Shape {
    let arrowHeight: CGFloat
    let arrowWidth: CGFloat
    let cornerRadius: CGFloat
    let arrowCenterX: CGFloat?

    func path(in rect: CGRect) -> Path {
        let topY = rect.minY + arrowHeight
        let r = cornerRadius
        let halfArrow = arrowWidth * 0.5
        let rawCenter = arrowCenterX ?? rect.midX
        let minCenter = rect.minX + r + halfArrow + 4
        let maxCenter = rect.maxX - r - halfArrow - 4
        let cx = max(minCenter, min(maxCenter, rawCenter))

        var p = Path()

        // Start on top edge just left of the arrow base
        p.move(to: CGPoint(x: cx - halfArrow - 3, y: topY))

        // Smooth Itsycal-style curved arrow up to tip and back down
        p.addCurve(
            to: CGPoint(x: cx, y: rect.minY),
            control1: CGPoint(x: cx - halfArrow * 0.45, y: topY),
            control2: CGPoint(x: cx - 3.0, y: rect.minY)
        )
        p.addCurve(
            to: CGPoint(x: cx + halfArrow + 3, y: topY),
            control1: CGPoint(x: cx + 3.0, y: rect.minY),
            control2: CGPoint(x: cx + halfArrow * 0.45, y: topY)
        )

        // Top-right corner
        p.addLine(to: CGPoint(x: rect.maxX - r, y: topY))
        p.addArc(
            center: CGPoint(x: rect.maxX - r, y: topY + r),
            radius: r,
            startAngle: .degrees(-90),
            endAngle: .degrees(0),
            clockwise: false
        )

        // Right edge & bottom-right corner
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )

        // Bottom edge & bottom-left corner
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )

        // Left edge & top-left corner
        p.addLine(to: CGPoint(x: rect.minX, y: topY + r))
        p.addArc(
            center: CGPoint(x: rect.minX + r, y: topY + r),
            radius: r,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )

        p.closeSubpath()
        return p
    }
}

/// Observable holder for dynamic arrow position when anchored near screen edges.
@MainActor
final class PopoverChromeState: ObservableObject {
    @Published var arrowCenterX: CGFloat? = nil
}

/// Wraps `CalendarPopoverView` inside the arrowed Itsycal speech bubble container.
struct CalendarPopoverShell: View {
    @ObservedObject var viewModel: CalendarViewModel
    @ObservedObject var chrome: PopoverChromeState
    let onOpenGearMenu: (NSView) -> Void

    @Environment(\.colorScheme) private var colorScheme

    static let arrowHeight: CGFloat = 9
    static let arrowWidth: CGFloat = 18
    static let cornerRadius: CGFloat = 12

    var body: some View {
        let bubble = PopoverBubbleShape(
            arrowHeight: Self.arrowHeight,
            arrowWidth: Self.arrowWidth,
            cornerRadius: Self.cornerRadius,
            arrowCenterX: chrome.arrowCenterX
        )

        CalendarPopoverView(
            viewModel: viewModel,
            onOpenGearMenu: onOpenGearMenu
        )
        .padding(.top, Self.arrowHeight)
        .background(CalendarTheme.popoverBackground(colorScheme))
        .clipShape(bubble)
        .overlay(
            bubble.stroke(
                colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.15),
                lineWidth: 1
            )
        )
        .padding(1) // prevent 1pt stroke clipping at panel bounds
    }
}
