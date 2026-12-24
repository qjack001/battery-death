import Foundation
import XCTest
@testable import BatteryDeathCore

final class VignetteSettingsTests: XCTestCase {
    func testDefaultValues() {
        let settings = VignetteSettings.default
        XCTAssertEqual(settings.thresholdPercentage, 10)
        XCTAssertEqual(settings.maxIntensity, 0.85, accuracy: 0.0001)
        XCTAssertTrue(settings.heartbeatEnabled)
        XCTAssertTrue(settings.healGlowEnabled)
        XCTAssertFalse(settings.launchAtLogin)
    }

    func testClampsOutOfRangeValues() {
        var settings = VignetteSettings(thresholdPercentage: 0, maxIntensity: 2.5)
        XCTAssertEqual(settings.thresholdPercentage, VignetteSettings.minThresholdPercentage)
        XCTAssertEqual(settings.maxIntensity, VignetteSettings.maxMaxIntensity, accuracy: 0.0001)

        settings.thresholdPercentage = 99
        settings.maxIntensity = -0.5
        XCTAssertEqual(settings.thresholdPercentage, VignetteSettings.maxThresholdPercentage)
        XCTAssertEqual(settings.maxIntensity, VignetteSettings.minMaxIntensity, accuracy: 0.0001)

        settings.maxIntensity = .nan
        XCTAssertEqual(settings.maxIntensity, 0.85, accuracy: 0.0001)
    }

    func testUserDefaultsRoundTrip() {
        let suiteName = "co.goodbyte.battery-death.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsSettingsStore(defaults: defaults, key: "settings")
        XCTAssertEqual(store.load(), .default)

        let custom = VignetteSettings(
            thresholdPercentage: 15,
            maxIntensity: 0.72,
            heartbeatEnabled: false,
            healGlowEnabled: false,
            launchAtLogin: true
        )
        store.save(custom)
        XCTAssertEqual(store.load(), custom)
    }
}
