import Foundation
import Testing
@testable import BatteryDeathCore

@Suite("VignetteSettings")
struct VignetteSettingsTests {
    @Test func defaultValues() {
        let settings = VignetteSettings.default
        #expect(settings.thresholdPercentage == 10)
        #expect(settings.heartbeatEnabled)
        #expect(!settings.launchAtLogin)
    }

    @Test func clampsOutOfRangeValues() {
        var settings = VignetteSettings(thresholdPercentage: 0)
        #expect(settings.thresholdPercentage == VignetteSettings.minThresholdPercentage)

        settings.thresholdPercentage = 99
        #expect(settings.thresholdPercentage == VignetteSettings.maxThresholdPercentage)
    }

    @Test func userDefaultsRoundTrip() throws {
        let suiteName = "co.goodbyte.battery-death.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsSettingsStore(defaults: defaults, key: "settings")
        #expect(store.load() == .default)

        let custom = VignetteSettings(
            thresholdPercentage: 15,
            heartbeatEnabled: false,
            launchAtLogin: true
        )
        store.save(custom)
        #expect(store.load() == custom)
    }
}
