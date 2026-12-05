import AppKit
import CalLookaheadCore

/// Renders a crisp Retina template NSImage for the macOS menu bar,
/// matching Itsycal's signature rounded badge with knocked-out day/date text.
enum MenuBarIconRenderer {
    static func renderIcon(
        for date: Date,
        format: MenuBarFormat,
        style: MenuBarStyle
    ) -> NSImage {
        let text = format.format(date: date)

        switch style {
        case .solidPill:
            return renderPill(text: text, solid: true)
        case .outlinedPill:
            return renderPill(text: text, solid: false)
        case .plainText:
            return renderPlainText(text: text)
        }
    }

    private static func renderPill(text: String, solid: Bool) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let textSize = attrStr.size()

        let pillHeight: CGFloat = 16.5
        let horizontalPadding: CGFloat = text.count <= 2 ? 5.0 : 5.5
        let minWidth: CGFloat = 21.0
        let pillWidth = ceil(max(minWidth, textSize.width + horizontalPadding * 2.0))
        let canvasHeight: CGFloat = 22.0
        let size = NSSize(width: pillWidth, height: canvasHeight)

        let image = NSImage(size: size, flipped: false) { _ in
            let pillY = floor((canvasHeight - pillHeight) * 0.5)
            let pillRect = NSRect(x: 0.5, y: pillY, width: pillWidth - 1.0, height: pillHeight)
            let path = NSBezierPath(roundedRect: pillRect, xRadius: 3.5, yRadius: 3.5)

            if solid {
                NSColor.black.setFill()
                path.fill()

                // Knock out the text cleanly so macOS template rendering lets the menu bar shine through.
                NSGraphicsContext.current?.cgContext.saveGState()
                NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut)
                let textX = floor((pillWidth - textSize.width) * 0.5)
                let textY = pillY + floor((pillHeight - textSize.height) * 0.5) + 0.5
                attrStr.draw(at: NSPoint(x: textX, y: textY))
                NSGraphicsContext.current?.cgContext.restoreGState()
            } else {
                NSColor.black.setStroke()
                path.lineWidth = 1.25
                path.stroke()

                let textX = floor((pillWidth - textSize.width) * 0.5)
                let textY = pillY + floor((pillHeight - textSize.height) * 0.5) + 0.5
                attrStr.draw(at: NSPoint(x: textX, y: textY))
            }
            return true
        }

        image.isTemplate = true
        return image
    }

    private static func renderPlainText(text: String) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13.0, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let textSize = attrStr.size()

        let canvasWidth = ceil(textSize.width + 4.0)
        let canvasHeight: CGFloat = 22.0
        let size = NSSize(width: canvasWidth, height: canvasHeight)

        let image = NSImage(size: size, flipped: false) { _ in
            let textX = floor((canvasWidth - textSize.width) * 0.5)
            let textY = floor((canvasHeight - textSize.height) * 0.5) + 0.5
            attrStr.draw(at: NSPoint(x: textX, y: textY))
            return true
        }

        image.isTemplate = true
        return image
    }
}
