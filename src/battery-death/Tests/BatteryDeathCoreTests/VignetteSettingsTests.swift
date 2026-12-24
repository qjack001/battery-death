import Foundation
import XCTest
@testable import BatteryDeathCore

final class VignetteSettingsTests: XCTestCase {
    func testDefaultValues() {
        let settings = VignetteSettings.default
        XCTAssertEqual(settings.thresholdPercentage, 10)
        XCTAssertTrue(settings.heartbeatEnabled)
        XCTAssertTrue(settings.healGlowEnabled)
        XCTAssertFalse(settings.launchAtLogin)
    }

    func testClampsOutOfRangeValues() {
        var settings = VignetteSettings(thresholdPercentage: 0)
        XCTAssertEqual(settings.thresholdPercentage, VignetteSettings.minThresholdPercentage)

        settings.thresholdPercentage = 99
        XCTAssertEqual(settings.thresholdPercentage, VignetteSettings.maxThresholdPercentage)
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
            heartbeatEnabled: false,
            healGlowEnabled: false,
            launchAtLogin: true
        )
        store.save(custom)
        XCTAssertEqual(store.load(), custom)
    }
}
