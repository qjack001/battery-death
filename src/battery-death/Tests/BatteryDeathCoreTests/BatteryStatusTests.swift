import Testing
@testable import BatteryDeathCore

@Suite("BatteryStatus")
struct BatteryStatusTests {
    @Test func parsesInternalBatteryDischarging() {
        let records = [
            RawPowerSourceRecord(
                type: "InternalBattery",
                isPresent: true,
                currentCapacity: 8,
                maxCapacity: 100,
                isCharging: false,
                powerSourceState: "Battery Power"
            ),
        ]

        let status = BatteryStatusParser.parse(records: records)
        #expect(status.hasBattery)
        #expect(status.percentage == 8)
        #expect(!status.isCharging)
        #expect(!status.isPluggedIn)
        #expect(status.isDischargingOnBattery)
        #expect(status.powerSource == .battery)
    }

    @Test func ignoresNonInternalAccessoryBatteries() {
        let records = [
            RawPowerSourceRecord(
                type: "Accessory",
                isPresent: true,
                currentCapacity: 3,
                maxCapacity: 100,
                isCharging: false,
                powerSourceState: "Battery Power"
            ),
            RawPowerSourceRecord(
                type: "InternalBattery",
                isPresent: true,
                currentCapacity: 62,
                maxCapacity: 100,
                isCharging: false,
                powerSourceState: "Battery Power"
            ),
        ]

        let status = BatteryStatusParser.parse(records: records)
        #expect(status.percentage == 62)
        #expect(status.hasBattery)
    }

    @Test func pluggedInNotChargingCountsAsPluggedIn() {
        // E.g. macOS Optimized Battery Charging or initial USB-C PD negotiation.
        let records = [
            RawPowerSourceRecord(
                type: "InternalBattery",
                isPresent: true,
                currentCapacity: 5,
                maxCapacity: 100,
                isCharging: false,
                powerSourceState: "AC Power"
            ),
        ]

        let status = BatteryStatusParser.parse(records: records)
        #expect(status.isPluggedIn)
        #expect(!status.isCharging)
        #expect(!status.isDischargingOnBattery)
    }

    @Test func emptyRecordsReturnsUnavailableDesktopStatus() {
        let status = BatteryStatusParser.parse(records: [])
        #expect(!status.hasBattery)
        #expect(status.isPluggedIn)
        #expect(!status.isDischargingOnBattery)
    }

    @Test func scalesNon100MaxCapacitySafely() {
        let records = [
            RawPowerSourceRecord(
                type: "InternalBattery",
                isPresent: true,
                currentCapacity: 400,
                maxCapacity: 5000,
                isCharging: false,
                powerSourceState: "Battery Power"
            ),
        ]

        let status = BatteryStatusParser.parse(records: records)
        #expect(status.percentage == 8)
    }
}
