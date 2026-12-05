import CoreGraphics
import Foundation

/// Computes the exact orthogonal stepped polygon vertices and rounded CGPaths
/// for Itsycal's signature month outline, including shared single-line borders
/// between consecutive months in a continuous multi-month grid.
public enum MonthOutlineGeometry {
    /// Returns the clockwise orthogonal polygon vertices for a standalone `span`
    /// in top-down coordinates.
    public static func polygonVertices(
        for span: MonthSpan,
        cellWidth: CGFloat,
        cellHeight: CGFloat,
        inset: CGFloat = 1.0
    ) -> [CGPoint] {
        let left = inset
        let right = 7.0 * cellWidth - inset

        let top = CGFloat(span.startRow) * cellHeight + inset
        let r0Bottom = CGFloat(span.startRow + 1) * cellHeight + inset

        let r1Top = CGFloat(span.endRow) * cellHeight - inset
        let bottom = CGFloat(span.endRow + 1) * cellHeight - inset

        let startX = CGFloat(span.startCol) * cellWidth + inset
        let endX = CGFloat(span.endCol + 1) * cellWidth - inset

        var pts: [CGPoint] = []

        // 1. Top edge of startRow (from day 1 to end of week)
        pts.append(CGPoint(x: startX, y: top))
        pts.append(CGPoint(x: right, y: top))

        // 2. Right edge down to endRow
        if span.endCol == 6 {
            pts.append(CGPoint(x: right, y: bottom))
        } else {
            pts.append(CGPoint(x: right, y: r1Top))
            pts.append(CGPoint(x: endX, y: r1Top))
            pts.append(CGPoint(x: endX, y: bottom))
        }

        // 3. Bottom edge of endRow across to column 0
        pts.append(CGPoint(x: left, y: bottom))

        // 4. Left edge up to startRow
        if span.startCol > 0 {
            pts.append(CGPoint(x: left, y: r0Bottom))
            pts.append(CGPoint(x: startX, y: r0Bottom))
        }

        return pts
    }

    /// Builds a closed CGPath with smooth circular arcs at both convex (outer)
    /// and concave (inner step) corners, matching Itsycal's standalone month border.
    public static func roundedOutlinePath(
        for span: MonthSpan,
        cellWidth: CGFloat,
        cellHeight: CGFloat,
        inset: CGFloat = 1.0,
        cornerRadius: CGFloat = 6.0
    ) -> CGPath {
        let vertices = polygonVertices(
            for: span,
            cellWidth: cellWidth,
            cellHeight: cellHeight,
            inset: inset
        )
        return roundedClosedOrthogonalPath(vertices: vertices, cornerRadius: cornerRadius)
    }

    // MARK: - Shared Single-Line Continuous Grid Outlines

    /// Paths for a continuous multi-month grid where consecutive months share
    /// a single crisp boundary line with clean T-junctions on the outer left/right rails.
    public struct SharedMultiMonthPaths {
        /// Base grid path covering the outer silhouette of all visible months plus
        /// single shared dividers between every pair of consecutive months.
        public let basePath: CGPath
        /// Optional prominent closed stepped outline for the highlighted month (e.g. the
        /// real-world current month), drawn directly over matching coordinates in `basePath`.
        /// Empty when the current month is not among the visible months.
        public let highlightedPath: CGPath
    }

    /// Computes shared-seam paths for a continuous sequence of consecutive months.
    /// Pass `highlightedSpanIndex` for the month that should receive the prominent dark outline,
    /// or `nil` when none of the visible months should be highlighted (e.g. when looking ahead).
    public static func sharedContinuousPaths(
        spans: [MonthSpan],
        highlightedSpanIndex: Int?,
        cellWidth: CGFloat,
        cellHeight: CGFloat,
        edgeInset: CGFloat = 0.75,
        cornerRadius: CGFloat = 6.0
    ) -> SharedMultiMonthPaths {
        guard let first = spans.first, let last = spans.last else {
            return SharedMultiMonthPaths(basePath: CGMutablePath(), highlightedPath: CGMutablePath())
        }

        let left = edgeInset
        let right = 7.0 * cellWidth - edgeInset
        let topY = CGFloat(first.startRow) * cellHeight + edgeInset
        let bottomY = CGFloat(last.endRow + 1) * cellHeight - edgeInset

        func seamYLeft(after span: MonthSpan) -> CGFloat {
            CGFloat(span.endRow + 1) * cellHeight
        }

        func seamYRight(after span: MonthSpan) -> CGFloat {
            span.endCol == 6
                ? CGFloat(span.endRow + 1) * cellHeight
                : CGFloat(span.endRow) * cellHeight
        }

        // 1. Base path: full outer silhouette of all visible months combined + all internal shared seams.
        let base = CGMutablePath()

        var outerVerts: [(point: CGPoint, rounded: Bool)] = []
        if first.startCol == 0 {
            outerVerts.append((CGPoint(x: left, y: topY), true))
        } else {
            let startX = CGFloat(first.startCol) * cellWidth
            outerVerts.append((CGPoint(x: startX, y: topY), true))
        }
        outerVerts.append((CGPoint(x: right, y: topY), true))

        if last.endCol == 6 {
            outerVerts.append((CGPoint(x: right, y: bottomY), true))
        } else {
            let endX = CGFloat(last.endCol + 1) * cellWidth
            let lastStepY = CGFloat(last.endRow) * cellHeight
            outerVerts.append((CGPoint(x: right, y: lastStepY), true))
            outerVerts.append((CGPoint(x: endX, y: lastStepY), true))
            outerVerts.append((CGPoint(x: endX, y: bottomY), true))
        }

        outerVerts.append((CGPoint(x: left, y: bottomY), true))

        if first.startCol > 0 {
            let startX = CGFloat(first.startCol) * cellWidth
            let r0Bottom = CGFloat(first.startRow + 1) * cellHeight
            outerVerts.append((CGPoint(x: left, y: r0Bottom), true))
            outerVerts.append((CGPoint(x: startX, y: r0Bottom), true))
        }

        base.addPath(buildClosedOrthogonalPath(vertices: outerVerts, cornerRadius: cornerRadius))

        // Add each internal shared divider polyline once
        if spans.count >= 2 {
            for idx in 0..<(spans.count - 1) {
                let upper = spans[idx]
                let yL = seamYLeft(after: upper)
                let yR = seamYRight(after: upper)
                let seamPts: [CGPoint]
                if upper.endCol == 6 {
                    seamPts = [
                        CGPoint(x: left, y: yL),
                        CGPoint(x: right, y: yR)
                    ]
                } else {
                    let stepX = CGFloat(upper.endCol + 1) * cellWidth
                    seamPts = [
                        CGPoint(x: left, y: yL),
                        CGPoint(x: stepX, y: yL),
                        CGPoint(x: stepX, y: yR),
                        CGPoint(x: right, y: yR)
                    ]
                }
                base.addPath(buildOpenRoundedPolyline(points: seamPts, cornerRadius: cornerRadius))
            }
        }

        // 2. Highlighted month path (only if the highlighted month is inside `spans`).
        let highlighted: CGPath
        if let hi = highlightedSpanIndex, spans.indices.contains(hi) {
            let span = spans[hi]
            let isFirst = (hi == 0)
            let isLast = (hi == spans.count - 1)

            let spanTopY = isFirst ? topY : CGFloat(span.startRow) * cellHeight
            let spanBottomY = isLast ? bottomY : CGFloat(span.endRow + 1) * cellHeight

            // Top boundary left/right wall junction points
            let topLeftY = span.startCol == 0 ? spanTopY : CGFloat(span.startRow + 1) * cellHeight
            let topRightY = spanTopY

            // Bottom boundary left/right wall junction points
            let botLeftY = spanBottomY
            let botRightY = span.endCol == 6 ? spanBottomY : CGFloat(span.endRow) * cellHeight

            var verts: [(point: CGPoint, rounded: Bool)] = []

            // Start at bottom-left wall junction
            verts.append((CGPoint(x: left, y: botLeftY), isLast))

            // Up left rail to top-left wall junction
            if span.startCol == 0 {
                verts.append((CGPoint(x: left, y: topLeftY), isFirst))
            } else {
                let startX = CGFloat(span.startCol) * cellWidth
                verts.append((CGPoint(x: left, y: topLeftY), isFirst))
                verts.append((CGPoint(x: startX, y: topLeftY), true))
                verts.append((CGPoint(x: startX, y: topRightY), true))
            }

            // Across top to top-right wall junction
            verts.append((CGPoint(x: right, y: topRightY), isFirst))

            // Down right rail to bottom-right wall junction
            verts.append((CGPoint(x: right, y: botRightY), isLast))

            // Back across bottom seam to bottom-left wall junction
            if span.endCol < 6 {
                let endX = CGFloat(span.endCol + 1) * cellWidth
                verts.append((CGPoint(x: endX, y: botRightY), true))
                verts.append((CGPoint(x: endX, y: botLeftY), true))
            }

            highlighted = buildClosedOrthogonalPath(vertices: verts, cornerRadius: cornerRadius)
        } else {
            highlighted = CGMutablePath()
        }

        return SharedMultiMonthPaths(basePath: base, highlightedPath: highlighted)
    }

    // MARK: - Path Builders

    public static func roundedClosedOrthogonalPath(
        vertices: [CGPoint],
        cornerRadius: CGFloat
    ) -> CGPath {
        buildClosedOrthogonalPath(
            vertices: vertices.map { ($0, true) },
            cornerRadius: cornerRadius
        )
    }

    private static func buildClosedOrthogonalPath(
        vertices: [(point: CGPoint, rounded: Bool)],
        cornerRadius: CGFloat
    ) -> CGPath {
        let path = CGMutablePath()
        let count = vertices.count
        guard count >= 4 else { return path }

        let p0 = vertices[0].point
        let p1 = vertices[1].point
        let startMid = CGPoint(x: (p0.x + p1.x) * 0.5, y: (p0.y + p1.y) * 0.5)
        path.move(to: startMid)

        for i in 1...count {
            let entry = vertices[i % count]
            let corner = entry.point
            let prev = vertices[(i - 1 + count) % count].point
            let next = vertices[(i + 1) % count].point

            if entry.rounded {
                let lenPrev = hypot(corner.x - prev.x, corner.y - prev.y)
                let lenNext = hypot(next.x - corner.x, next.y - corner.y)
                let effectiveRadius = min(cornerRadius, lenPrev * 0.45, lenNext * 0.45)
                path.addArc(tangent1End: corner, tangent2End: next, radius: effectiveRadius)
            } else {
                path.addLine(to: corner)
            }
        }

        path.closeSubpath()
        return path
    }

    private static func buildOpenRoundedPolyline(
        points: [CGPoint],
        cornerRadius: CGFloat
    ) -> CGPath {
        let path = CGMutablePath()
        guard points.count >= 2 else { return path }

        path.move(to: points[0])
        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }

        for i in 1..<(points.count - 1) {
            let prev = points[i - 1]
            let corner = points[i]
            let next = points[i + 1]
            let lenPrev = hypot(corner.x - prev.x, corner.y - prev.y)
            let lenNext = hypot(next.x - corner.x, next.y - corner.y)
            let effectiveRadius = min(cornerRadius, lenPrev * 0.45, lenNext * 0.45)
            path.addArc(tangent1End: corner, tangent2End: next, radius: effectiveRadius)
        }
        path.addLine(to: points[points.count - 1])
        return path
    }
}
