import AppKit
import BatteryDeathCore
import QuartzCore

/// Nine-slice GPU-composited rounded-rectangle vignette layer group backed by
/// four axial edge `CAGradientLayer`s and four radial corner `CAGradientLayer`s.
///
/// The center tile is omitted (fully clear). Each corner tile is a `cornerSize × cornerSize`
/// square whose radial gradient starts at its inner corner and reaches `1 / √2` along both
/// seams shared with adjacent edge strips and `1.0` at the outer display corner, guaranteeing
/// seamless C1 continuity with zero overlap or double-compositing.
@MainActor
private struct RoundedVignetteLayerGroup {
    /// Corner tile size as a fraction of the display's shorter dimension.
    /// Kept strictly below `0.5` so all four straight edges stay visible and the inner clear
    /// opening forms a balanced rounded rectangle matching the screen's aspect ratio.
    private static let cornerSizeFraction: CGFloat = 0.36

    /// Radial semi-axes (`√2`) in corner-tile unit space so `location = 1 / √2` hits the
    /// straight screen edges and `location = 1.0` hits the literal outer screen corner.
    private static let cornerDiagonalRadius: CGFloat = CGFloat(2.0.squareRoot())

    let containerLayer: CALayer

    private let topEdge: CAGradientLayer
    private let bottomEdge: CAGradientLayer
    private let leftEdge: CAGradientLayer
    private let rightEdge: CAGradientLayer

    private let topLeftCorner: CAGradientLayer
    private let topRightCorner: CAGradientLayer
    private let bottomLeftCorner: CAGradientLayer
    private let bottomRightCorner: CAGradientLayer

    private let edgeLayers: [CAGradientLayer]
    private let cornerLayers: [CAGradientLayer]

    init() {
        let container = CALayer()
        container.backgroundColor = CGColor.clear
        container.isHidden = true
        self.containerLayer = container

        // macOS CALayer unit coordinates have (0, 0) at bottom-left and (1, 1) at top-right.
        let top = Self.makeAxialLayer(startPoint: CGPoint(x: 0.5, y: 0.0), endPoint: CGPoint(x: 0.5, y: 1.0))
        let bottom = Self.makeAxialLayer(startPoint: CGPoint(x: 0.5, y: 1.0), endPoint: CGPoint(x: 0.5, y: 0.0))
        let left = Self.makeAxialLayer(startPoint: CGPoint(x: 1.0, y: 0.5), endPoint: CGPoint(x: 0.0, y: 0.5))
        let right = Self.makeAxialLayer(startPoint: CGPoint(x: 0.0, y: 0.5), endPoint: CGPoint(x: 1.0, y: 0.5))

        let topLeft = Self.makeRadialCornerLayer(innerCorner: CGPoint(x: 1.0, y: 0.0))
        let topRight = Self.makeRadialCornerLayer(innerCorner: CGPoint(x: 0.0, y: 0.0))
        let bottomLeft = Self.makeRadialCornerLayer(innerCorner: CGPoint(x: 1.0, y: 1.0))
        let bottomRight = Self.makeRadialCornerLayer(innerCorner: CGPoint(x: 0.0, y: 1.0))

        self.topEdge = top
        self.bottomEdge = bottom
        self.leftEdge = left
        self.rightEdge = right
        self.topLeftCorner = topLeft
        self.topRightCorner = topRight
        self.bottomLeftCorner = bottomLeft
        self.bottomRightCorner = bottomRight

        self.edgeLayers = [top, bottom, left, right]
        self.cornerLayers = [topLeft, topRight, bottomLeft, bottomRight]

        for layer in edgeLayers + cornerLayers {
            container.addSublayer(layer)
        }
    }

    func updateFrames(for bounds: CGRect) {
        containerLayer.frame = bounds

        let width = bounds.width
        let height = bounds.height
        let minDimension = min(width, height)
        guard minDimension > 0 else {
            for layer in edgeLayers + cornerLayers {
                layer.frame = .zero
            }
            return
        }

        // Align tile split boundaries to integer points so adjacent tiles never suffer
        // subpixel anti-aliasing seams on 1x or 2x Retina backing stores.
        let cornerSize: CGFloat
        if minDimension >= 2 {
            cornerSize = max(1, min(floor(minDimension * 0.5), floor(minDimension * Self.cornerSizeFraction)))
        } else {
            cornerSize = minDimension * 0.5
        }

        let midWidth = max(0, width - 2 * cornerSize)
        let midHeight = max(0, height - 2 * cornerSize)
        let rightX = width - cornerSize
        let topY = height - cornerSize

        bottomLeftCorner.frame = CGRect(x: 0, y: 0, width: cornerSize, height: cornerSize)
        bottomEdge.frame = CGRect(x: cornerSize, y: 0, width: midWidth, height: cornerSize)
        bottomRightCorner.frame = CGRect(x: rightX, y: 0, width: cornerSize, height: cornerSize)

        leftEdge.frame = CGRect(x: 0, y: cornerSize, width: cornerSize, height: midHeight)
        rightEdge.frame = CGRect(x: rightX, y: cornerSize, width: cornerSize, height: midHeight)

        topLeftCorner.frame = CGRect(x: 0, y: topY, width: cornerSize, height: cornerSize)
        topEdge.frame = CGRect(x: cornerSize, y: topY, width: midWidth, height: cornerSize)
        topRightCorner.frame = CGRect(x: rightX, y: topY, width: cornerSize, height: cornerSize)
    }

    func apply(cornerStops: [GradientColorStop]) {
        guard !cornerStops.isEmpty else {
            containerLayer.isHidden = true
            return
        }
        containerLayer.isHidden = false

        let cornerColors = Self.makeCGColors(from: cornerStops)
        let cornerLocations = Self.makeLocations(from: cornerStops)
        for layer in cornerLayers {
            layer.colors = cornerColors
            layer.locations = cornerLocations
        }

        let edgeStops = VignetteRenderFrame.edgeGradientStops(from: cornerStops)
        let edgeColors = Self.makeCGColors(from: edgeStops)
        let edgeLocations = Self.makeLocations(from: edgeStops)
        for layer in edgeLayers {
            layer.colors = edgeColors
            layer.locations = edgeLocations
        }
    }

    private static func makeCGColors(from stops: [GradientColorStop]) -> [CGColor] {
        stops.map {
            CGColor(
                srgbRed: CGFloat($0.red),
                green: CGFloat($0.green),
                blue: CGFloat($0.blue),
                alpha: CGFloat($0.alpha)
            )
        }
    }

    private static func makeLocations(from stops: [GradientColorStop]) -> [NSNumber] {
        stops.map { NSNumber(value: $0.location) }
    }

    private static func makeAxialLayer(startPoint: CGPoint, endPoint: CGPoint) -> CAGradientLayer {
        let gradient = CAGradientLayer()
        gradient.type = .axial
        gradient.startPoint = startPoint
        gradient.endPoint = endPoint
        gradient.drawsAsynchronously = true
        gradient.edgeAntialiasingMask = []
        return gradient
    }

    private static func makeRadialCornerLayer(innerCorner: CGPoint) -> CAGradientLayer {
        let gradient = CAGradientLayer()
        gradient.type = .radial
        gradient.startPoint = innerCorner
        // Positive semi-axes from `startPoint` ensure symmetric circular distance contours
        // across all four corner orientations.
        gradient.endPoint = CGPoint(
            x: innerCorner.x + cornerDiagonalRadius,
            y: innerCorner.y + cornerDiagonalRadius
        )
        gradient.drawsAsynchronously = true
        gradient.edgeAntialiasingMask = []
        return gradient
    }
}

/// GPU-composited rounded-rectangle vignette view backed by `CAGradientLayer` sublayers.
///
/// Using pure `CAGradientLayer` rendering avoids full-screen CPU bitmap redraws on
/// Retina / 5K / 6K displays so the overlay consumes minimal energy while the battery is low.
final class VignetteOverlayView: NSView {
    private let redVignette = RoundedVignetteLayerGroup()
    private let healVignette = RoundedVignetteLayerGroup()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        wantsLayer = true
        layerContentsRedrawPolicy = .never

        let rootLayer = CALayer()
        rootLayer.backgroundColor = CGColor.clear
        rootLayer.addSublayer(redVignette.containerLayer)
        rootLayer.addSublayer(healVignette.containerLayer)
        layer = rootLayer

        updateLayerFrames()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool {
        false
    }

    /// Belt-and-suspenders click-through so mouse events always pass to underlying apps.
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func layout() {
        super.layout()
        updateLayerFrames()
    }

    /// Applies the current `VignetteRenderFrame` without implicit Core Animation lag.
    func apply(frame: VignetteRenderFrame) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        redVignette.apply(cornerStops: frame.redGradientStops())
        healVignette.apply(cornerStops: frame.healGradientStops())
        CATransaction.commit()
    }

    private func updateLayerFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        redVignette.updateFrames(for: bounds)
        healVignette.updateFrames(for: bounds)
        CATransaction.commit()
    }
}

/// Borderless, click-through, non-activating overlay panel covering a single display,
/// floating above regular windows, the menu bar, the Dock, and full-screen Spaces.
final class VignetteOverlayWindow: NSPanel {
    private let overlayView: VignetteOverlayView

    init(frame: NSRect) {
        let contentFrame = NSRect(origin: .zero, size: frame.size)
        self.overlayView = VignetteOverlayView(frame: contentFrame)

        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none

        // Float above regular windows, Dock, menu bar, and native full-screen Spaces,
        // while staying beneath NSPopover and system menus so settings remain legible.
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle,
        ]

        overlayView.autoresizingMask = [.width, .height]
        contentView = overlayView
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }

    func apply(frame: VignetteRenderFrame) {
        overlayView.apply(frame: frame)
    }
}
