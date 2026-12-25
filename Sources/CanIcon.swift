import AppKit

/// The winged can in the menu bar. Its outline never changes, only what is inside:
/// full with a bolt when awake, empty when asleep, a ! on a problem.
enum CanIcon: CaseIterable {
    case awake, asleep, problem

    static let size = NSSize(width: 22, height: 18)

    func image(description: String) -> NSImage {
        let image = NSImage(size: Self.size, flipped: false) { _ in
            NSColor.black.set()
            self.draw()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    private func draw() {
        Self.wings.fill()
        Self.drawLid()
        if self == .awake {
            Self.can().fill()
            NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
            Self.bolt.fill()
            return
        }
        let wall = Self.can(inset: 0.65)
        wall.lineWidth = 1.3
        wall.stroke()
        if self == .problem {
            Self.line((11, 10.8), (11, 6.9), width: 1.6)
            NSBezierPath(ovalIn: NSRect(x: 10.05, y: 3.2, width: 1.9, height: 1.9)).fill()
        }
    }

    // MARK: Shapes, in a 22 x 18 canvas, centred on x = 11

    private static func can(inset: CGFloat = 0) -> NSBezierPath {
        let side = 3.9 - inset, neck = 2.7 - inset * 0.75, bottom = 0.5 + inset, top = 15.3 - inset
        let path = NSBezierPath()
        path.lineJoinStyle = .round
        path.move(to: point(-neck, bottom))
        path.line(to: point(neck, bottom))
        path.line(to: point(side, bottom + 1.9))
        path.line(to: point(side, top - 3))
        path.curve(to: point(neck, top), controlPoint1: point(side, top - 1.6), controlPoint2: point(neck, top - 1.5))
        path.line(to: point(-neck, top))
        path.curve(to: point(-side, top - 3), controlPoint1: point(-neck, top - 1.5),
                   controlPoint2: point(-side, top - 1.6))
        path.line(to: point(-side, bottom + 1.9))
        path.close()
        return path
    }

    private static let bolt: NSBezierPath = {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 12.05, y: 12))
        for (x, y) in [(8.65, 6.7), (10.75, 6.7), (9.95, 2.8), (13.35, 8.2), (11.25, 8.2)] {
            path.line(to: NSPoint(x: x, y: y))
        }
        path.close()
        return path
    }()

    /// Also drawn on the app icon, see Icon/main.swift.
    static let wings: NSBezierPath = {
        let path = NSBezierPath()
        for side in [1, -1] as [CGFloat] {
            func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { point(side * x, y) }
            path.move(to: at(5, 10.2))
            path.curve(to: at(10.9, 15.6), controlPoint1: at(6.6, 13.6), controlPoint2: at(8.6, 15.2))
            path.curve(to: at(9.6, 11.6), controlPoint1: at(11.1, 13.8), controlPoint2: at(10.6, 12.4))
            path.line(to: at(10.1, 11.5))
            path.curve(to: at(8.2, 8.4), controlPoint1: at(9.9, 10), controlPoint2: at(9.2, 9))
            path.line(to: at(8.6, 8.2))
            path.curve(to: at(5, 5.6), controlPoint1: at(8, 6.6), controlPoint2: at(6.6, 5.8))
            path.close()
        }
        return path
    }()

    private static func drawLid() {
        NSBezierPath(roundedRect: NSRect(x: 7.6, y: 14.9, width: 6.8, height: 1.5), xRadius: 0.7, yRadius: 0.7).fill()
        line((10.7, 16.4), (12.6, 17.4), width: 1)
    }

    private static func line(_ start: (CGFloat, CGFloat), _ end: (CGFloat, CGFloat), width: CGFloat) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: start.0, y: start.1))
        path.line(to: NSPoint(x: end.0, y: end.1))
        path.lineWidth = width
        path.lineCapStyle = .round
        path.stroke()
    }

    private static func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: 11 + x, y: y) }
}
