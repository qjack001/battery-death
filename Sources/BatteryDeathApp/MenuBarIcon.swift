import AppKit
import CoreGraphics

/// Renders the custom "Sad Mac" X-eyed battery icon for the macOS menu bar.
enum MenuBarIcon {
    private static let iconSize = NSSize(width: 26, height: 16)

    /// Returns a crisp vector `NSImage` for the menu bar status item.
    ///
    /// - Parameter isDying: When `true`, renders a solid macOS system-red battery with the
    ///   Sad Mac face punched out in transparent negative space (`isTemplate = false`);
    ///   when `false`, renders a monochrome outline template image that adapts to light/dark menu bars.
    static func makeImage(isDying: Bool) -> NSImage {
        let image = NSImage(size: iconSize, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else {
                return false
            }

            // Isolate `.clear` blending inside a transparency layer so negative-space
            // cutouts punch cleanly through the red icon without affecting the menu bar behind it.
            if isDying {
                context.beginTransparencyLayer(auxiliaryInfo: nil)
            }

            let color: NSColor = isDying ? .systemRed : .black
            color.setStroke()
            color.setFill()

            context.setLineCap(.round)
            context.setLineJoin(.round)

            // Battery body (filled to the exact outer silhouette of the stroked outline when dying)
            let bodyRect = CGRect(x: 1.5, y: 2.0, width: 21.0, height: 12.0)
            let bodyPath = CGPath(
                roundedRect: bodyRect,
                cornerWidth: 2.6,
                cornerHeight: 2.6,
                transform: nil
            )
            context.setLineWidth(1.35)
            context.addPath(bodyPath)
            if isDying {
                context.drawPath(using: .fillStroke)
            } else {
                context.strokePath()
            }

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

            // Punch the Sad Mac face out in negative space when filled red
            if isDying {
                context.setBlendMode(.clear)
            }

            let faceStrokeWidth: CGFloat = isDying ? 1.35 : 1.25
            let noseStrokeWidth: CGFloat = isDying ? 1.25 : 1.15

            // Sad Mac X-eyes
            context.setLineWidth(faceStrokeWidth)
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
            context.setLineWidth(noseStrokeWidth)
            context.move(to: CGPoint(x: 10.65, y: 7.1))
            context.addQuadCurve(
                to: CGPoint(x: 13.35, y: 7.1),
                control: CGPoint(x: 12.0, y: 8.65)
            )
            context.strokePath()

            // Sad Mac frown
            context.setLineWidth(faceStrokeWidth)
            context.move(to: CGPoint(x: 9.35, y: 11.15))
            context.addQuadCurve(
                to: CGPoint(x: 14.65, y: 11.15),
                control: CGPoint(x: 12.0, y: 8.65)
            )
            context.strokePath()

            if isDying {
                context.endTransparencyLayer()
            }

            return true
        }

        image.isTemplate = !isDying
        image.accessibilityDescription = "Battery Death"
        return image
    }
}
