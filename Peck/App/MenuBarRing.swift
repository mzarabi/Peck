import AppKit

/// The menu bar icon: a ring of today's progress. A template, so it follows the menu bar's color.
enum MenuBarRing {
    /// Past this many tasks today, the pieces get too small to tell apart.
    static let maxSegments = 8

    /// One piece per task today, lighting up clockwise as they're finished, around the number
    /// left if asked for. Once none are left, one full ring with a tick.
    static func image(open: Int, doneToday: Int, showsNumber: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let total = open + doneToday
            if open > 0, total > 1, total <= maxSegments {
                let slice = 360 / CGFloat(total)
                let gap: CGFloat = total > 5 ? 16 : 24
                for index in 0..<total {
                    let start = 90 - CGFloat(index) * slice - gap / 2
                    drawArc(in: rect, from: start, to: start - slice + gap, lit: index < doneToday)
                }
            } else {
                // One smooth ring: for all done, none or one task, or too many to split.
                drawArc(in: rect, from: 90, to: -270, lit: false)
                if doneToday > 0 {
                    drawArc(in: rect, from: 90, to: 90 - 360 * CGFloat(doneToday) / CGFloat(total), lit: true)
                }
            }
            NSColor.black.set()
            if open > 0 {
                if showsNumber { draw("\(min(open, 99))", size: open > 9 ? 8.5 : 10, centeredIn: rect) }
            } else if doneToday > 0 {
                drawTick()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Angles in degrees, drawn clockwise.
    nonisolated private static func drawArc(in rect: NSRect, from: CGFloat, to: CGFloat, lit: Bool) {
        let arc = NSBezierPath()
        arc.appendArc(withCenter: NSPoint(x: rect.midX, y: rect.midY), radius: 7.9, startAngle: from, endAngle: to, clockwise: true)
        arc.lineWidth = 2
        NSColor.black.withAlphaComponent(lit ? 1 : 0.4).set()
        arc.stroke()
    }

    nonisolated private static func drawTick() {
        let tick = NSBezierPath()
        tick.move(to: NSPoint(x: 5.8, y: 9))
        tick.line(to: NSPoint(x: 8, y: 6.8))
        tick.line(to: NSPoint(x: 12.2, y: 11.2))
        tick.lineWidth = 2
        tick.lineCapStyle = .round
        tick.lineJoinStyle = .round
        tick.stroke()
    }

    nonisolated private static func draw(_ text: String, size: CGFloat, centeredIn rect: NSRect) {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .bold)]
        let bounds = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: rect.midX - bounds.width / 2, y: rect.midY - bounds.height / 2), withAttributes: attributes)
    }
}
