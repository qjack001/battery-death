import Foundation

/// High-level lifecycle state of the vignette overlay.
public enum VignetteMode: Equatable, Sendable {
    /// Battery is healthy or plugged in and no transition is active.
    case dormant
    /// Battery is low and unplugged; overlay cannot be dismissed until plugged in.
    case dying(percentage: Int, severity: Double)
    /// Charger was just connected (or simulated in preview); fading out / healing.
    case healing(progress: Double)
    /// Live preview driven from the menu bar popover slider.
    case preview(percentage: Int, severity: Double)
}

/// An RGBA color stop in sRGB space for a radial vignette gradient.
public struct GradientColorStop: Equatable, Sendable {
    /// Normalized radial location in `0.0...1.0`.
    public let location: Double
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(location: Double, red: Double, green: Double, blue: Double, alpha: Double) {
        self.location = min(1.0, max(0.0, location))
        self.red = min(1.0, max(0.0, red))
        self.green = min(1.0, max(0.0, green))
        self.blue = min(1.0, max(0.0, blue))
        self.alpha = min(1.0, max(0.0, alpha))
    }
}

/// Per-frame visual parameters rendered onto each display's overlay layer.
public struct VignetteRenderFrame: Equatable, Sendable {
    /// Overall red vignette strength at the screen corners (`0.0...1.0`).
    public let redIntensity: Double
    /// How far inward the red vignette creeps (`0.0...1.0`).
    public let redSpread: Double
    /// Soft green "healed" edge glow intensity when plugging in (`0.0...1.0`).
    public let healIntensity: Double
    /// How far inward the heal glow reaches (`0.0...1.0`).
    public let healSpread: Double
    /// Current heartbeat waveform value (`0.0...1.0`), useful for UI indicators.
    public let pulseLevel: Double
    /// Current effective heartbeat rate in BPM (0 when inactive or heartbeat disabled).
    public let heartbeatBPM: Double
    /// Current state machine mode.
    public let mode: VignetteMode

    public init(
        redIntensity: Double = 0,
        redSpread: Double = 0,
        healIntensity: Double = 0,
        healSpread: Double = 0,
        pulseLevel: Double = 0,
        heartbeatBPM: Double = 0,
        mode: VignetteMode = .dormant
    ) {
        self.redIntensity = min(1.0, max(0.0, redIntensity))
        self.redSpread = min(1.0, max(0.0, redSpread))
        self.healIntensity = min(1.0, max(0.0, healIntensity))
        self.healSpread = min(1.0, max(0.0, healSpread))
        self.pulseLevel = min(1.0, max(0.0, pulseLevel))
        self.heartbeatBPM = max(0.0, heartbeatBPM)
        self.mode = mode
    }

    public static let hidden = VignetteRenderFrame()

    /// True when either the red vignette or the heal glow has visible opacity.
    public var isVisible: Bool {
        redIntensity > 0.002 || healIntensity > 0.002
    }

    /// Computes smooth radial gradient stops for the red "dying" vignette.
    ///
    /// Designed for a radial `CAGradientLayer` whose `startPoint` is `(0.5, 0.5)` and
    /// `endPoint` is `(1.2071, 1.2071)` so `location = 0.7071` aligns with the edge midpoints
    /// and `location = 1.0` aligns with the four corners of any aspect-ratio display.
    public func redGradientStops() -> [GradientColorStop] {
        guard redIntensity > 0.002 else { return [] }

        // Inner clear radius shrinks from 0.56 (mild) down to 0.24 (critical 1%),
        // keeping the center of the screen readable while framing the edges dramatically.
        let clearRadius = clamp(0.56 - 0.32 * redSpread, min: 0.22, max: 0.62)
        let span = 1.0 - clearRadius

        let t1 = clearRadius + span * 0.22
        let t2 = clearRadius + span * 0.48
        let t3 = clearRadius + span * 0.74
        let t4 = clearRadius + span * 0.90

        // Blend from vivid warning crimson near the inner edge to deep blood-red in the corners.
        let a = redIntensity
        return [
            GradientColorStop(location: 0.0, red: 0.78, green: 0.05, blue: 0.08, alpha: 0.0),
            GradientColorStop(location: clearRadius, red: 0.78, green: 0.05, blue: 0.08, alpha: 0.0),
            GradientColorStop(location: t1, red: 0.80, green: 0.05, blue: 0.08, alpha: a * 0.08),
            GradientColorStop(location: t2, red: 0.74, green: 0.04, blue: 0.07, alpha: a * 0.28),
            GradientColorStop(location: t3, red: 0.62, green: 0.02, blue: 0.05, alpha: a * 0.62),
            GradientColorStop(location: t4, red: 0.50, green: 0.01, blue: 0.04, alpha: a * 0.86),
            GradientColorStop(location: 1.0, red: 0.38, green: 0.01, blue: 0.03, alpha: a),
        ]
    }

    /// Computes smooth radial gradient stops for the brief emerald "healed" glow upon plugging in.
    public func healGradientStops() -> [GradientColorStop] {
        guard healIntensity > 0.002 else { return [] }

        let clearRadius = clamp(0.60 - 0.20 * healSpread, min: 0.34, max: 0.66)
        let span = 1.0 - clearRadius
        let t1 = clearRadius + span * 0.35
        let t2 = clearRadius + span * 0.72

        let a = healIntensity
        return [
            GradientColorStop(location: 0.0, red: 0.14, green: 0.82, blue: 0.48, alpha: 0.0),
            GradientColorStop(location: clearRadius, red: 0.14, green: 0.82, blue: 0.48, alpha: 0.0),
            GradientColorStop(location: t1, red: 0.12, green: 0.78, blue: 0.44, alpha: a * 0.22),
            GradientColorStop(location: t2, red: 0.08, green: 0.66, blue: 0.36, alpha: a * 0.62),
            GradientColorStop(location: 1.0, red: 0.05, green: 0.52, blue: 0.28, alpha: a),
        ]
    }
}

/// Pure mathematical functions driving severity scaling and heartbeat dynamics.
public enum VignetteMath {
    /// Minimum initial severity when battery first reaches the configured threshold so the
    /// vignette is immediately noticeable rather than invisible at `percentage == threshold`.
    public static let initialSeverityAtThreshold = 0.18

    /// Maps a battery percentage (`0...100`) and threshold (`2...50`) to a normalized severity
    /// in `0.0...1.0`.
    ///
    /// - Returns: `0.0` when `percentage > threshold`, `0.18` at `percentage == threshold`,
    ///   escalating smoothly along a perceptual power curve to `1.0` at `percentage <= 1`.
    public static func severity(forPercentage percentage: Int, threshold: Int) -> Double {
        let clampedThreshold = VignetteSettings.clampThreshold(threshold)
        guard percentage <= clampedThreshold else { return 0.0 }

        let clampedPercentage = max(1, percentage)
        let span = max(1, clampedThreshold - 1)
        let linearProgress = clamp(
            Double(clampedThreshold - clampedPercentage) / Double(span),
            min: 0.0,
            max: 1.0
        )

        // Ease-in curve: calm warning near threshold, steep urgency below 5%.
        let curved = pow(linearProgress, 1.35)
        return clamp(
            initialSeverityAtThreshold + (1.0 - initialSeverityAtThreshold) * curved,
            min: 0.0,
            max: 1.0
        )
    }

    /// Computes heartbeat tempo (beats per minute) for a given severity (`0.0...1.0`).
    ///
    /// Ranges from ~52 BPM at mild severity to ~118 BPM at critical 1% battery.
    public static func heartbeatBPM(forSeverity severity: Double) -> Double {
        let s = clamp(severity, min: 0.0, max: 1.0)
        return 48.0 + 70.0 * pow(s, 1.15)
    }

    /// Evaluates a realistic double-peak ("lub-dub") heartbeat waveform for a normalized
    /// cycle phase in `[0, 1)`.
    ///
    /// Returns a value in `0.0...1.0`.
    public static func heartbeatWaveform(phase: Double) -> Double {
        let p = phase - floor(phase)
        let lub = gaussian(x: p, center: 0.12, sigma: 0.042)
        let dub = 0.62 * gaussian(x: p, center: 0.27, sigma: 0.052)
        return clamp(lub + dub, min: 0.0, max: 1.0)
    }

    /// Evaluates a smooth heal glow envelope over normalized healing progress `0.0...1.0`.
    /// Rises swiftly over the first 28% and gently dissolves to 0.0 by 1.0.
    public static func healGlowEnvelope(progress: Double) -> Double {
        let t = clamp(progress, min: 0.0, max: 1.0)
        let peakAt = 0.26
        if t <= peakAt {
            let u = t / peakAt
            return smoothstep(u)
        } else {
            let u = (t - peakAt) / (1.0 - peakAt)
            return pow(1.0 - smoothstep(u), 1.35)
        }
    }

    private static func gaussian(x: Double, center: Double, sigma: Double) -> Double {
        let delta = (x - center) / sigma
        return exp(-0.5 * delta * delta)
    }

    private static func smoothstep(_ t: Double) -> Double {
        let x = clamp(t, min: 0.0, max: 1.0)
        return x * x * (3.0 - 2.0 * x)
    }
}

/// Stateful controller that turns battery status, settings, preview overrides, and frame
/// timestamps into smooth `VignetteRenderFrame` outputs.
public final class VignetteEngine {
    /// Duration of the plug-in fade when the green heal glow is enabled.
    public static let healGlowDuration: TimeInterval = 1.65
    /// Duration of the plug-in fade when the green heal glow is disabled.
    public static let plainFadeDuration: TimeInterval = 0.85

    public private(set) var batteryStatus: BatteryStatus
    public private(set) var settings: VignetteSettings
    public private(set) var previewPercentage: Int?
    public private(set) var currentFrame: VignetteRenderFrame = .hidden

    private var smoothedSeverity: Double = 0.0
    private var heartbeatPhase: Double = 0.0

    // Healing / fade-out transition state
    private var isHealing: Bool = false
    private var healingElapsed: TimeInterval = 0.0
    private var healingDuration: TimeInterval = VignetteEngine.healGlowDuration
    private var healingStartRedIntensity: Double = 0.0
    private var healingStartRedSpread: Double = 0.0
    private var healingUseGreenGlow: Bool = true
    private var healingStartedFromPreview: Bool = false

    public init(
        batteryStatus: BatteryStatus = .unavailable,
        settings: VignetteSettings = .default
    ) {
        self.batteryStatus = batteryStatus
        self.settings = settings
        let initialTarget = computeLiveTargetSeverity()
        self.smoothedSeverity = initialTarget
        self.currentFrame = evaluateFrame(dt: 0)
    }

    /// True while the overlay needs periodic animation ticks (pulsing, smoothing, or healing).
    /// When `false`, the host app can stop its animation timer to consume 0% CPU.
    public var needsAnimationTick: Bool {
        if isHealing {
            return true
        }
        let target = computeActiveTargetSeverity()
        if abs(target - smoothedSeverity) > 0.001 {
            return true
        }
        if smoothedSeverity > 0.002 && settings.heartbeatEnabled {
            return true
        }
        return false
    }

    /// Updates live battery status from the OS power monitor.
    @discardableResult
    public func updateBatteryStatus(_ newStatus: BatteryStatus) -> VignetteRenderFrame {
        let previousLiveSeverity = computeLiveTargetSeverity()
        let wasPluggedIn = batteryStatus.isPluggedIn
        batteryStatus = newStatus

        // If preview is not overriding the screen, check for a real unplugged -> plugged-in transition.
        if previewPercentage == nil {
            let becamePluggedIn = !wasPluggedIn && newStatus.isPluggedIn
            let wasShowingRed = previousLiveSeverity > 0.002 || currentFrame.redIntensity > 0.002
            if becamePluggedIn && wasShowingRed {
                beginHealing(fromPreview: false)
            } else if newStatus.isDischargingOnBattery && computeLiveTargetSeverity() > 0 {
                // Unplugged again while still low: cancel any heal glow and resume dying immediately.
                cancelHealing()
            }
        }

        currentFrame = evaluateFrame(dt: 0)
        return currentFrame
    }

    /// Applies updated user preferences.
    @discardableResult
    public func updateSettings(_ newSettings: VignetteSettings) -> VignetteRenderFrame {
        settings = newSettings
        currentFrame = evaluateFrame(dt: 0)
        return currentFrame
    }

    /// Starts or updates live preview at a simulated battery percentage (`1...100`).
    /// Does not modify real battery status; calling `endPreview()` always restores live state.
    @discardableResult
    public func setPreview(percentage: Int?) -> VignetteRenderFrame {
        if let percentage {
            cancelHealing()
            previewPercentage = min(100, max(1, percentage))
        } else {
            previewPercentage = nil
        }
        currentFrame = evaluateFrame(dt: 0)
        return currentFrame
    }

    /// Ends preview mode and restores the real battery state immediately.
    @discardableResult
    public func endPreview() -> VignetteRenderFrame {
        setPreview(percentage: nil)
    }

    /// Simulates plugging in the charger during preview so the user can test the fade-out / heal glow.
    @discardableResult
    public func simulatePlugInFromPreview() -> VignetteRenderFrame {
        guard previewPercentage != nil || currentFrame.redIntensity > 0.002 else {
            return currentFrame
        }
        previewPercentage = nil
        beginHealing(fromPreview: true)
        currentFrame = evaluateFrame(dt: 0)
        return currentFrame
    }

    /// Advances animations by `dt` seconds and returns the new `VignetteRenderFrame`.
    @discardableResult
    public func tick(dt: TimeInterval) -> VignetteRenderFrame {
        let safeDt = clamp(dt, min: 0.0, max: 0.1)
        currentFrame = evaluateFrame(dt: safeDt)
        return currentFrame
    }

    // MARK: - Internal State Machine

    private func computeLiveTargetSeverity() -> Double {
        guard batteryStatus.isDischargingOnBattery else { return 0.0 }
        return VignetteMath.severity(
            forPercentage: batteryStatus.percentage,
            threshold: settings.thresholdPercentage
        )
    }

    private func computeActiveTargetSeverity() -> Double {
        if let preview = previewPercentage {
            return VignetteMath.severity(
                forPercentage: preview,
                threshold: settings.thresholdPercentage
            )
        }
        return computeLiveTargetSeverity()
    }

    private func beginHealing(fromPreview: Bool) {
        let startingRed = max(currentFrame.redIntensity, smoothedSeverity * settings.maxIntensity)
        guard startingRed > 0.002 else { return }

        isHealing = true
        healingElapsed = 0.0
        healingUseGreenGlow = settings.healGlowEnabled
        healingDuration = settings.healGlowEnabled ? Self.healGlowDuration : Self.plainFadeDuration
        healingStartRedIntensity = startingRed
        healingStartRedSpread = max(currentFrame.redSpread, 0.25)
        healingStartedFromPreview = fromPreview
        smoothedSeverity = 0.0
    }

    private func cancelHealing() {
        isHealing = false
        healingElapsed = 0.0
        healingStartedFromPreview = false
    }

    private func evaluateFrame(dt: TimeInterval) -> VignetteRenderFrame {
        // 1. Active healing / plug-in fade-out transition
        if isHealing {
            healingElapsed += dt
            let progress = clamp(healingElapsed / healingDuration, min: 0.0, max: 1.0)

            // Red drains away smoothly in the first half when heal glow is enabled,
            // or over the full duration when plain fade is chosen.
            let redFadeProgress = healingUseGreenGlow
                ? clamp(progress / 0.42, min: 0.0, max: 1.0)
                : progress
            let redFactor = pow(1.0 - redFadeProgress, 1.8)
            let redIntensity = healingStartRedIntensity * redFactor
            let redSpread = healingStartRedSpread * (0.4 + 0.6 * redFactor)

            let healIntensity: Double
            let healSpread: Double
            if healingUseGreenGlow {
                let envelope = VignetteMath.healGlowEnvelope(progress: progress)
                // Gentle emerald edge wash, capped so it feels refreshing rather than glaring.
                healIntensity = 0.42 * envelope
                healSpread = 0.35 + 0.25 * envelope
            } else {
                healIntensity = 0.0
                healSpread = 0.0
            }

            if progress >= 1.0 {
                let wasPreviewHeal = healingStartedFromPreview
                cancelHealing()
                // If real battery is actually low and unplugged after a preview heal test,
                // smoothly transition back into real dying mode on subsequent frames.
                if wasPreviewHeal && computeLiveTargetSeverity() > 0 {
                    return evaluateActiveDyingOrDormant(dt: 0)
                }
                return .hidden
            }

            return VignetteRenderFrame(
                redIntensity: redIntensity,
                redSpread: redSpread,
                healIntensity: healIntensity,
                healSpread: healSpread,
                pulseLevel: 0.0,
                heartbeatBPM: 0.0,
                mode: .healing(progress: progress)
            )
        }

        // 2. Active dying, preview, or dormant
        return evaluateActiveDyingOrDormant(dt: dt)
    }

    private func evaluateActiveDyingOrDormant(dt: TimeInterval) -> VignetteRenderFrame {
        let targetSeverity = computeActiveTargetSeverity()

        // Smooth transitions between severity levels (fast enough for responsive preview
        // dragging, smooth enough for gradual battery drain).
        if dt > 0 {
            let smoothingRate = previewPercentage != nil ? 16.0 : 4.5
            let alpha = 1.0 - exp(-smoothingRate * dt)
            smoothedSeverity += (targetSeverity - smoothedSeverity) * alpha
            if abs(targetSeverity - smoothedSeverity) < 0.0005 {
                smoothedSeverity = targetSeverity
            }
        } else if previewPercentage != nil {
            // Snap immediately on direct preview slider updates when dt == 0.
            smoothedSeverity = targetSeverity
        }

        guard smoothedSeverity > 0.002 else {
            smoothedSeverity = 0.0
            heartbeatPhase = 0.0
            return .hidden
        }

        let bpm: Double
        let pulseLevel: Double
        if settings.heartbeatEnabled {
            bpm = VignetteMath.heartbeatBPM(forSeverity: smoothedSeverity)
            if dt > 0 {
                heartbeatPhase = (heartbeatPhase + dt * (bpm / 60.0))
                    .truncatingRemainder(dividingBy: 1.0)
            }
            pulseLevel = VignetteMath.heartbeatWaveform(phase: heartbeatPhase)
        } else {
            bpm = 0.0
            pulseLevel = 0.0
        }

        // Base opacity scales cleanly with severity and user's maxIntensity ceiling.
        // Heartbeat adds an organic boost that gets more dramatic near 1–2%.
        let baseIntensity = (0.24 + 0.76 * smoothedSeverity) * settings.maxIntensity
        let pulseAmplitude = (0.08 + 0.20 * smoothedSeverity) * settings.maxIntensity
        let redIntensity = clamp(baseIntensity + pulseAmplitude * pulseLevel, min: 0.0, max: 1.0)

        // Spread pulls the vignette inward as battery drops, breathing slightly with each beat.
        let baseSpread = 0.16 + 0.74 * smoothedSeverity
        let pulseSpreadBoost = (0.04 + 0.10 * smoothedSeverity) * pulseLevel
        let redSpread = clamp(baseSpread + pulseSpreadBoost, min: 0.0, max: 1.0)

        let mode: VignetteMode
        if let preview = previewPercentage {
            mode = .preview(percentage: preview, severity: smoothedSeverity)
        } else {
            mode = .dying(percentage: batteryStatus.percentage, severity: smoothedSeverity)
        }

        return VignetteRenderFrame(
            redIntensity: redIntensity,
            redSpread: redSpread,
            healIntensity: 0.0,
            healSpread: 0.0,
            pulseLevel: pulseLevel,
            heartbeatBPM: bpm,
            mode: mode
        )
    }
}

@inline(__always)
private func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
    Swift.min(upper, Swift.max(lower, value))
}
