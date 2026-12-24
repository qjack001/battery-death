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
}
