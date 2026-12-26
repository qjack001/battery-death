import Testing
@testable import BatteryDeathCore

@Suite("VignetteEngine")
struct VignetteEngineTests {
    @Test func severityIsZeroAboveThresholdAndMonotonicDownToOnePercent() {
        #expect(abs(VignetteMath.severity(forPercentage: 11, threshold: 10) - 0.0) < 0.0001)
        #expect(abs(VignetteMath.severity(forPercentage: 50, threshold: 10) - 0.0) < 0.0001)

        let atThreshold = VignetteMath.severity(forPercentage: 10, threshold: 10)
        #expect(abs(atThreshold - VignetteMath.initialSeverityAtThreshold) < 0.0001)

        var previous = atThreshold
        for pct in stride(from: 9, through: 1, by: -1) {
            let current = VignetteMath.severity(forPercentage: pct, threshold: 10)
            #expect(current > previous, "Severity should strictly increase at \(pct)%")
            previous = current
        }

        #expect(abs(VignetteMath.severity(forPercentage: 1, threshold: 10) - 1.0) < 0.0001)
        #expect(abs(VignetteMath.severity(forPercentage: 0, threshold: 10) - 1.0) < 0.0001)
    }

    @Test func pulseBPMRampsFrom20To60() {
        let slowest = VignetteMath.heartbeatBPM(forSeverity: VignetteMath.initialSeverityAtThreshold)
        let mid = VignetteMath.heartbeatBPM(forSeverity: 0.59)
        let fastest = VignetteMath.heartbeatBPM(forSeverity: 1.0)

        #expect(abs(slowest - 20.0) < 0.0001)
        #expect(mid > slowest)
        #expect(mid < fastest)
        #expect(abs(fastest - 60.0) < 0.0001)
    }

    @Test func heartbeatWaveformHasDoublePeakAndQuietRest() {
        let lubPeak = VignetteMath.heartbeatWaveform(phase: 0.15)
        let valley = VignetteMath.heartbeatWaveform(phase: 0.24)
        let dubPeak = VignetteMath.heartbeatWaveform(phase: 0.33)
        let rest = VignetteMath.heartbeatWaveform(phase: 0.78)

        #expect(lubPeak > 0.9)
        #expect(dubPeak > 0.5)
        #expect(valley < dubPeak)
        #expect(rest < 0.02)
    }

    @Test func fixedMaxIntensityIs90Percent() {
        #expect(abs(VignetteEngine.maxIntensity - 0.90) < 0.0001)
        var settings = VignetteSettings.default
        settings.heartbeatEnabled = false
        let critical = BatteryStatus(percentage: 1, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: critical, settings: settings)

        #expect(abs(engine.currentFrame.redIntensity - 0.90) < 0.0001)
    }

    @Test func dormantWhenAboveThresholdRequiresNoAnimationTicks() {
        let status = BatteryStatus(percentage: 42, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: status, settings: .default)

        #expect(!engine.currentFrame.isVisible)
        #expect(engine.currentFrame.mode == .dormant)
        #expect(!engine.needsAnimationTick)
    }

    @Test func dyingActivatesAndIntensifiesAsBatteryDrops() {
        let start = BatteryStatus(percentage: 10, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: start, settings: .default)

        #expect(engine.currentFrame.isVisible)
        #expect(engine.needsAnimationTick)
        let atTen = engine.currentFrame.redIntensity

        engine.updateBatteryStatus(
            BatteryStatus(percentage: 2, isCharging: false, isPluggedIn: false, powerSource: .battery)
        )
        // Advance smoothing so severity settles at 2%.
        for _ in 0..<90 {
            engine.tick(dt: 1.0 / 30.0)
        }

        #expect(engine.currentFrame.redIntensity > atTen)
        #expect(engine.currentFrame.mode == .dying)
    }

    @Test func pluggingInTriggersHealGlowThenSettlesHidden() {
        let low = BatteryStatus(percentage: 4, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: low, settings: .default)
        #expect(engine.currentFrame.isVisible)

        let plugged = BatteryStatus(percentage: 4, isCharging: true, isPluggedIn: true, powerSource: .acPower)
        engine.updateBatteryStatus(plugged)

        var sawGreenHealGlow = false
        for _ in 0..<80 {
            let frame = engine.tick(dt: 1.0 / 30.0)
            if frame.healIntensity > 0.1 {
                sawGreenHealGlow = true
            }
        }

        #expect(sawGreenHealGlow, "Expected soft green heal glow when plugging in")
        #expect(!engine.currentFrame.isVisible)
        #expect(engine.currentFrame.mode == .dormant)
        #expect(!engine.needsAnimationTick)
    }

    @Test func gradientStopsAreOrderedWithClearCenter() throws {
        let frame = VignetteRenderFrame(
            redIntensity: 0.75,
            redSpread: 0.65,
            healIntensity: 0.35,
            healSpread: 0.45,
            mode: .dying
        )

        let redStops = frame.redGradientStops()
        #expect(redStops.count >= 5)
        let firstRed = try #require(redStops.first)
        let lastRed = try #require(redStops.last)
        #expect(abs(firstRed.location - 0.0) < 0.0001)
        #expect(abs(firstRed.alpha - 0.0) < 0.0001)
        #expect(abs(lastRed.location - 1.0) < 0.0001)
        #expect(abs(lastRed.alpha - 0.75) < 0.0001)

        for i in 1..<redStops.count {
            #expect(redStops[i].location >= redStops[i - 1].location)
            #expect(redStops[i].alpha >= redStops[i - 1].alpha)
        }

        let healStops = frame.healGradientStops()
        #expect(healStops.count >= 4)
        let firstHeal = try #require(healStops.first)
        let lastHeal = try #require(healStops.last)
        #expect(abs(firstHeal.alpha - 0.0) < 0.0001)
        #expect(abs(lastHeal.alpha - 0.35) < 0.0001)
    }

    @Test func edgeGradientStopsMatchCornerSeamExactly() throws {
        let frame = VignetteRenderFrame(
            redIntensity: 0.80,
            redSpread: 0.70,
            healIntensity: 0.40,
            healSpread: 0.50,
            mode: .dying
        )

        let redCornerStops = frame.redGradientStops()
        let redSeamStop = try #require(
            redCornerStops.first(where: { abs($0.location - VignetteRenderFrame.edgeLocation) < 1e-9 })
        )
        let redEdgeStops = VignetteRenderFrame.edgeGradientStops(from: redCornerStops)
        let firstRedEdge = try #require(redEdgeStops.first)
        let lastRedEdge = try #require(redEdgeStops.last)

        #expect(abs(firstRedEdge.location - 0.0) < 1e-9)
        #expect(abs(firstRedEdge.alpha - 0.0) < 1e-9)
        #expect(abs(lastRedEdge.location - 1.0) < 1e-9)
        #expect(abs(lastRedEdge.red - redSeamStop.red) < 1e-9)
        #expect(abs(lastRedEdge.green - redSeamStop.green) < 1e-9)
        #expect(abs(lastRedEdge.blue - redSeamStop.blue) < 1e-9)
        #expect(abs(lastRedEdge.alpha - redSeamStop.alpha) < 1e-9)
        #expect(lastRedEdge.alpha > 0.5 * frame.redIntensity)

        for i in 1..<redEdgeStops.count {
            #expect(redEdgeStops[i].location >= redEdgeStops[i - 1].location)
            #expect(redEdgeStops[i].alpha >= redEdgeStops[i - 1].alpha)
        }

        let healCornerStops = frame.healGradientStops()
        let healSeamStop = try #require(
            healCornerStops.first(where: { abs($0.location - VignetteRenderFrame.edgeLocation) < 1e-9 })
        )
        let healEdgeStops = VignetteRenderFrame.edgeGradientStops(from: healCornerStops)
        let lastHealEdge = try #require(healEdgeStops.last)
        #expect(abs(lastHealEdge.location - 1.0) < 1e-9)
        #expect(abs(lastHealEdge.alpha - healSeamStop.alpha) < 1e-9)

        #expect(VignetteRenderFrame.edgeGradientStops(from: []).isEmpty)

        // Verify linear interpolation fallback when no stop sits directly at `edgeLocation`.
        let customStops = [
            GradientColorStop(location: 0.0, red: 0.0, green: 0.0, blue: 0.0, alpha: 0.0),
            GradientColorStop(location: 1.0, red: 1.0, green: 0.5, blue: 0.25, alpha: 1.0),
        ]
        let projected = VignetteRenderFrame.edgeGradientStops(from: customStops)
        #expect(projected.count == 2)
        let projectedEnd = try #require(projected.last)
        #expect(abs(projectedEnd.location - 1.0) < 1e-9)
        #expect(abs(projectedEnd.alpha - VignetteRenderFrame.edgeLocation) < 1e-6)
        #expect(abs(projectedEnd.red - VignetteRenderFrame.edgeLocation) < 1e-6)
    }
}
