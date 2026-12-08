import AppKit

/// Menu bar glyph: two keycaps with sync arrows. The key in front is filled and shows
/// the active layout ("US", "IT", …) punched out of it; the key behind is a blank outline.
/// With a single keyboard connected there is nothing to switch between: just the front key.
/// Geometry matches the "Menu bar icon" artboard (26 × 18 pt, y pointing down).
enum MenuBarIcon {
    private static let size = NSSize(width: 26, height: 18)
    private static let frontRect = NSRect(x: 11.5, y: 4.5, width: 13, height: 13)
    private static let backRect = NSRect(x: 1.5, y: 1.5, width: 11, height: 11)
    private static let singleSize = NSSize(width: 16, height: 18)
    private static let singleRect = NSRect(x: 1.5, y: 2.5, width: 13, height: 13)
    private static let gap: CGFloat = 1.4

    static func image(label: String, single: Bool = false) -> NSImage {
        single
            ? image(size: singleSize, front: singleRect, label: label, back: nil)
            : image(size: size, front: frontRect, label: label, back: backRect)
    }

    /// One frame of the swap: progress 0 shows `from` in front, 1 shows `to` in front.
    static func swapFrame(from: String, to: String, progress: CGFloat) -> NSImage {
        let t = max(0, min(1, progress))
        let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
        let leaving = lerp(frontRect, backRect, eased)  // old front key heading to the back
        let arriving = lerp(backRect, frontRect, eased) // back key coming forward
        return eased < 0.5
            ? image(size: size, front: leaving, label: from, back: arriving)
            : image(size: size, front: arriving, label: to, back: leaving)
    }

    private static func image(size: NSSize, front: NSRect, label: String, back: NSRect?) -> NSImage {
        let image = NSImage(size: size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current else { return false }
            NSColor.black.set()

            if let back {
                let backKey = roundedRect(back)
                backKey.lineWidth = 1.3
                backKey.stroke()
                arrows().stroke()

                // A clear gap around the front key separates it from what's behind.
                context.compositingOperation = .clear
                roundedRect(front.insetBy(dx: -gap, dy: -gap), extraRadius: gap).fill()
                context.compositingOperation = .sourceOver
            }
            roundedRect(front).fill()

            // The label is punched out of the filled key.
            let text = fittedLabel(label, in: front)
            let font = text.attribute(.font, at: 0, effectiveRange: nil) as! NSFont
            let origin = NSPoint(x: front.midX - text.size().width / 2,
                                 y: front.midY + font.capHeight / 2 - font.ascender)
            context.compositingOperation = .destinationOut
            text.draw(at: origin)
            context.compositingOperation = .sourceOver
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "AutoKeySwitch: \(label)"
        return image
    }

    private static func arrows() -> NSBezierPath {
        let path = NSBezierPath()
        // top right, from the back key towards the front key
        path.move(to: NSPoint(x: 14.2, y: 1.6))
        path.curve(to: NSPoint(x: 22.6, y: 2.6), controlPoint1: NSPoint(x: 17.5, y: 0.4), controlPoint2: NSPoint(x: 21, y: 0.9))
        path.move(to: NSPoint(x: 22.31, y: 0.54))
        path.line(to: NSPoint(x: 22.6, y: 2.6))
        path.line(to: NSPoint(x: 20.57, y: 2.18))
        // bottom left, back again
        path.move(to: NSPoint(x: 9.6, y: 16.8))
        path.curve(to: NSPoint(x: 2.9, y: 14.4), controlPoint1: NSPoint(x: 6.4, y: 17.6), controlPoint2: NSPoint(x: 3.6, y: 16.6))
        path.move(to: NSPoint(x: 2.08, y: 16.44))
        path.line(to: NSPoint(x: 2.9, y: 14.4))
        path.line(to: NSPoint(x: 4.75, y: 15.6))
        path.lineWidth = 1.2
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        return path
    }

    private static func roundedRect(_ rect: NSRect, extraRadius: CGFloat = 0) -> NSBezierPath {
        let radius = (rect.width - 2 * extraRadius) * 0.215 + extraRadius
        return NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    }

    /// The label at its normal size, shrunk only as much as needed to fit inside the key.
    private static func fittedLabel(_ label: String, in key: NSRect) -> NSAttributedString {
        let maxWidth = key.width - 2.6
        var size = 7.6 * key.width / frontRect.width
        func make() -> NSAttributedString {
            NSAttributedString(string: label, attributes: [.font: labelFont(size: size), .foregroundColor: NSColor.black])
        }
        let width = make().size().width
        if width > maxWidth { size *= maxWidth / width }
        return make()
    }

    private static func labelFont(size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .heavy)
        guard let rounded = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: rounded, size: size) ?? base
    }

    private static func lerp(_ a: NSRect, _ b: NSRect, _ t: CGFloat) -> NSRect {
        NSRect(x: a.minX + (b.minX - a.minX) * t,
               y: a.minY + (b.minY - a.minY) * t,
               width: a.width + (b.width - a.width) * t,
               height: a.height + (b.height - a.height) * t)
    }
}
