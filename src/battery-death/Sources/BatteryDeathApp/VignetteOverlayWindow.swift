import AppKit
import BatteryDeathCore
import QuartzCore

/// GPU-composited radial vignette view backed by `CAGradientLayer` sublayers.
///
/// Using pure `CAGradientLayer` rendering avoids full-screen CPU bitmap redraws on
/// Retina / 5K / 6K displays so the overlay consumes minimal energy while the battery is low.
final class VignetteOverlayView: NSView {
    /// Diagonal radius so `location = 0.7071` hits the four edge midpoints and `1.0` hits the corners.
    private static let cornerEndPoint = CGPoint(x: 1.2071, y: 1.2071)

    private let redVignetteLayer: CAGradientLayer
    private let healVignetteLayer: CAGradientLayer

    override init(frame frameRect: NSRect) {
        self.redVignetteLayer = Self.makeRadialLayer()
        self.healVignetteLayer = Self.makeRadialLayer()
        super.init(frame: frameRect)

        wantsLayer = true
        layerContentsRedrawPolicy = .never

        let rootLayer = CALayer()
        rootLayer.backgroundColor = CGColor.clear
        rootLayer.addSublayer(redVignetteLayer)
        rootLayer.addSublayer(healVignetteLayer)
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

        let redStops = frame.redGradientStops()
        if redStops.isEmpty {
            redVignetteLayer.isHidden = true
        } else {
            redVignetteLayer.isHidden = false
            redVignetteLayer.colors = redStops.map {
                CGColor(
                    srgbRed: CGFloat($0.red),
                    green: CGFloat($0.green),
                    blue: CGFloat($0.blue),
                    alpha: CGFloat($0.alpha)
                )
            }
            redVignetteLayer.locations = redStops.map { NSNumber(value: $0.location) }
        }

        let healStops = frame.healGradientStops()
        if healStops.isEmpty {
            healVignetteLayer.isHidden = true
        } else {
            healVignetteLayer.isHidden = false
            healVignetteLayer.colors = healStops.map {
                CGColor(
                    srgbRed: CGFloat($0.red),
                    green: CGFloat($0.green),
                    blue: CGFloat($0.blue),
                    alpha: CGFloat($0.alpha)
                )
            }
            healVignetteLayer.locations = healStops.map { NSNumber(value: $0.location) }
        }

        CATransaction.commit()
    }

    private func updateLayerFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        redVignetteLayer.frame = bounds
        healVignetteLayer.frame = bounds
        CATransaction.commit()
    }

    private static func makeRadialLayer() -> CAGradientLayer {
        let gradient = CAGradientLayer()
        gradient.type = .radial
        gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        gradient.endPoint = cornerEndPoint
        gradient.isHidden = true
        gradient.drawsAsynchronously = true
        return gradient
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
