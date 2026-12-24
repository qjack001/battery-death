import AppKit
import CoreGraphics

/// Renders the custom "Sad Mac" X-eyed battery icon for the macOS menu bar.
enum MenuBarIcon {
    private static let iconSize = NSSize(width: 26, height: 16)

    /// Returns a crisp vector `NSImage` for the menu bar status item.
    ///
    /// - Parameter isDying: When `true`, renders in macOS system red (`isTemplate = false`);
    ///   when `false`, renders as a monochrome template image that adapts to light/dark menu bars.
    static func makeImage(isDying: Bool) -> NSImage {
        let image = NSImage(size: iconSize, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else {
                return false
            }

            let color: NSColor = isDying ? .systemRed : .black
            color.setStroke()
            color.setFill()

            context.setLineCap(.round)
            context.setLineJoin(.round)

            // Battery body outline
            let bodyRect = CGRect(x: 1.5, y: 2.0, width: 21.0, height: 12.0)
            let bodyPath = CGPath(
                roundedRect: bodyRect,
                cornerWidth: 2.6,
                cornerHeight: 2.6,
                transform: nil
            )
            context.setLineWidth(1.35)
            context.addPath(bodyPath)
            context.strokePath()

            // Battery positive terminal nub on the right edge
            let nubRect = CGRect(x: 22.8, y: 5.7, width: 1.9, height: 4.6)
            let nubPath = CGPath(
                roundedRect: nubRect,
                cornerWidth: 0.95,
                cornerHeight: 0.95,
                transform: nil
            )
            context.addPath(nubPath)
            context.fillPath()

            // Sad Mac X-eyes
            context.setLineWidth(1.25)
            let eyeY: CGFloat = 6.5
            let eyeRadius: CGFloat = 1.35
            for eyeX in [CGFloat(7.0), CGFloat(17.0)] {
                context.move(to: CGPoint(x: eyeX - eyeRadius, y: eyeY - eyeRadius))
                context.addLine(to: CGPoint(x: eyeX + eyeRadius, y: eyeY + eyeRadius))
                context.move(to: CGPoint(x: eyeX - eyeRadius, y: eyeY + eyeRadius))
                context.addLine(to: CGPoint(x: eyeX + eyeRadius, y: eyeY - eyeRadius))
            }
            context.strokePath()

            // Sad Mac curved nose
            context.setLineWidth(1.15)
            context.move(to: CGPoint(x: 10.65, y: 7.1))
            context.addQuadCurve(
                to: CGPoint(x: 13.35, y: 7.1),
                control: CGPoint(x: 12.0, y: 8.65)
            )
            context.strokePath()

            // Sad Mac frown
            context.setLineWidth(1.25)
            context.move(to: CGPoint(x: 9.35, y: 11.15))
            context.addQuadCurve(
                to: CGPoint(x: 14.65, y: 11.15),
                control: CGPoint(x: 12.0, y: 8.65)
            )
            context.strokePath()

            return true
        }

        image.isTemplate = !isDying
        image.accessibilityDescription = "Battery Death"
        return image
    }
}
