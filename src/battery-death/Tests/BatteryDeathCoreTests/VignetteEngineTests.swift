import XCTest
@testable import BatteryDeathCore

final class VignetteEngineTests: XCTestCase {
    func testSeverityIsZeroAboveThresholdAndMonotonicDownToOnePercent() {
        XCTAssertEqual(VignetteMath.severity(forPercentage: 11, threshold: 10), 0.0, accuracy: 0.0001)
        XCTAssertEqual(VignetteMath.severity(forPercentage: 50, threshold: 10), 0.0, accuracy: 0.0001)

        let atThreshold = VignetteMath.severity(forPercentage: 10, threshold: 10)
        XCTAssertEqual(atThreshold, VignetteMath.initialSeverityAtThreshold, accuracy: 0.0001)

        var previous = atThreshold
        for pct in stride(from: 9, through: 1, by: -1) {
            let current = VignetteMath.severity(forPercentage: pct, threshold: 10)
            XCTAssertGreaterThan(current, previous, "Severity should strictly increase at \(pct)%")
            previous = current
        }

        XCTAssertEqual(VignetteMath.severity(forPercentage: 1, threshold: 10), 1.0, accuracy: 0.0001)
        XCTAssertEqual(VignetteMath.severity(forPercentage: 0, threshold: 10), 1.0, accuracy: 0.0001)
    }

    func testHeartbeatBPMIncreasesWithSeverity() {
        let mild = VignetteMath.heartbeatBPM(forSeverity: 0.18)
        let critical = VignetteMath.heartbeatBPM(forSeverity: 1.0)
        XCTAssertGreaterThan(mild, 45.0)
        XCTAssertGreaterThan(critical, 110.0)
        XCTAssertGreaterThan(critical, mild + 45.0)
    }

    func testHeartbeatWaveformHasDoublePeakAndQuietRest() {
        let lubPeak = VignetteMath.heartbeatWaveform(phase: 0.12)
        let valley = VignetteMath.heartbeatWaveform(phase: 0.20)
        let dubPeak = VignetteMath.heartbeatWaveform(phase: 0.27)
        let rest = VignetteMath.heartbeatWaveform(phase: 0.75)

        XCTAssertGreaterThan(lubPeak, 0.9)
        XCTAssertGreaterThan(dubPeak, 0.5)
        XCTAssertLessThan(valley, dubPeak)
        XCTAssertLessThan(rest, 0.02)
    }

    func testDormantWhenAboveThresholdRequiresNoAnimationTicks() {
        let status = BatteryStatus(percentage: 42, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: status, settings: .default)

        XCTAssertFalse(engine.currentFrame.isVisible)
        XCTAssertEqual(engine.currentFrame.mode, .dormant)
        XCTAssertFalse(engine.needsAnimationTick)
    }

    func testDyingActivatesAndIntensifiesAsBatteryDrops() {
        let start = BatteryStatus(percentage: 10, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: start, settings: .default)

        XCTAssertTrue(engine.currentFrame.isVisible)
        XCTAssertTrue(engine.needsAnimationTick)
        let atTen = engine.currentFrame.redIntensity

        engine.updateBatteryStatus(
            BatteryStatus(percentage: 2, isCharging: false, isPluggedIn: false, powerSource: .battery)
        )
        // Advance smoothing so severity settles at 2%.
        for _ in 0..<90 {
            engine.tick(dt: 1.0 / 30.0)
        }

        XCTAssertGreaterThan(engine.currentFrame.redIntensity, atTen)
        if case .dying(let pct, _) = engine.currentFrame.mode {
            XCTAssertEqual(pct, 2)
        } else {
            XCTFail("Expected dying mode at 2%")
        }
    }

    func testPluggingInTriggersHealGlowThenSettlesHidden() {
        let low = BatteryStatus(percentage: 4, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: low, settings: .default)
        XCTAssertTrue(engine.currentFrame.isVisible)

        let plugged = BatteryStatus(percentage: 4, isCharging: true, isPluggedIn: true, powerSource: .acPower)
        engine.updateBatteryStatus(plugged)

        var sawGreenHealGlow = false
        for _ in 0..<80 {
            let frame = engine.tick(dt: 1.0 / 30.0)
            if frame.healIntensity > 0.1 {
                sawGreenHealGlow = true
            }
        }

        XCTAssertTrue(sawGreenHealGlow, "Expected soft green heal glow when plugging in with healGlowEnabled = true")
        XCTAssertFalse(engine.currentFrame.isVisible)
        XCTAssertEqual(engine.currentFrame.mode, .dormant)
        XCTAssertFalse(engine.needsAnimationTick)
    }

    func testPluggingInWithoutHealGlowFadesRedWithoutGreen() {
        var settings = VignetteSettings.default
        settings.healGlowEnabled = false
        let low = BatteryStatus(percentage: 4, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: low, settings: settings)

        engine.updateBatteryStatus(
            BatteryStatus(percentage: 4, isCharging: true, isPluggedIn: true, powerSource: .acPower)
        )

        var maxGreen = 0.0
        for _ in 0..<50 {
            let frame = engine.tick(dt: 1.0 / 30.0)
            maxGreen = max(maxGreen, frame.healIntensity)
        }

        XCTAssertEqual(maxGreen, 0.0, accuracy: 0.0001)
        XCTAssertFalse(engine.currentFrame.isVisible)
    }

    func testEndingPreviewRestoresRealLowBatteryVignette() {
        let low = BatteryStatus(percentage: 6, isCharging: false, isPluggedIn: false, powerSource: .battery)
        let engine = VignetteEngine(batteryStatus: low, settings: .default)

        engine.setPreview(percentage: 1)
        if case .preview(let pct, _) = engine.currentFrame.mode {
            XCTAssertEqual(pct, 1)
        } else {
            XCTFail("Expected preview mode")
        }

        engine.endPreview()
        for _ in 0..<60 {
            engine.tick(dt: 1.0 / 30.0)
        }

        XCTAssertTrue(engine.currentFrame.isVisible)
        if case .dying(let pct, _) = engine.currentFrame.mode {
            XCTAssertEqual(pct, 6)
        } else {
            XCTFail("Real low-battery dying mode should resume after ending preview")
        }
    }

    func testGradientStopsAreOrderedWithClearCenter() {
        let frame = VignetteRenderFrame(
            redIntensity: 0.75,
            redSpread: 0.65,
            healIntensity: 0.35,
            healSpread: 0.45,
            mode: .dying(percentage: 3, severity: 0.76)
        )

        let redStops = frame.redGradientStops()
        XCTAssertGreaterThanOrEqual(redStops.count, 5)
        XCTAssertEqual(redStops.first?.location ?? -1, 0.0, accuracy: 0.0001)
        XCTAssertEqual(redStops.first?.alpha ?? -1, 0.0, accuracy: 0.0001)
        XCTAssertEqual(redStops.last?.location ?? -1, 1.0, accuracy: 0.0001)
        XCTAssertEqual(redStops.last?.alpha ?? -1, 0.75, accuracy: 0.0001)

        for i in 1..<redStops.count {
            XCTAssertGreaterThanOrEqual(redStops[i].location, redStops[i - 1].location)
            XCTAssertGreaterThanOrEqual(redStops[i].alpha, redStops[i - 1].alpha)
        }

        let healStops = frame.healGradientStops()
        XCTAssertGreaterThanOrEqual(healStops.count, 4)
        XCTAssertEqual(healStops.first?.alpha ?? -1, 0.0, accuracy: 0.0001)
        XCTAssertEqual(healStops.last?.alpha ?? -1, 0.35, accuracy: 0.0001)
    }
}
