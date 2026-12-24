import XCTest
@testable import BatteryDeathCore

final class BatteryStatusTests: XCTestCase {
    func testParsesInternalBatteryDischarging() {
        let records = [
            RawPowerSourceRecord(
                type: "InternalBattery",
                isPresent: true,
                currentCapacity: 8,
                maxCapacity: 100,
                isCharging: false,
                powerSourceState: "Battery Power",
                timeToEmptyMinutes: 37
            ),
        ]

        let status = BatteryStatusParser.parse(records: records)
        XCTAssertTrue(status.hasBattery)
        XCTAssertEqual(status.percentage, 8)
        XCTAssertFalse(status.isCharging)
        XCTAssertFalse(status.isPluggedIn)
        XCTAssertTrue(status.isDischargingOnBattery)
        XCTAssertEqual(status.powerSource, .battery)
        XCTAssertEqual(status.timeRemainingMinutes, 37)
    }

    func testIgnoresNonInternalAccessoryBatteries() {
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
        XCTAssertEqual(status.percentage, 62)
        XCTAssertTrue(status.hasBattery)
    }

    func testPluggedInNotChargingCountsAsPluggedIn() {
        // E.g. macOS Optimized Battery Charging or initial USB-C PD negotiation.
        let records = [
            RawPowerSourceRecord(
                type: "InternalBattery",
                isPresent: true,
                currentCapacity: 5,
                maxCapacity: 100,
                isCharging: false,
                powerSourceState: "AC Power",
                timeToEmptyMinutes: -1
            ),
        ]

        let status = BatteryStatusParser.parse(records: records)
        XCTAssertTrue(status.isPluggedIn)
        XCTAssertFalse(status.isCharging)
        XCTAssertFalse(status.isDischargingOnBattery)
        XCTAssertNil(status.timeRemainingMinutes)
    }

    func testEmptyRecordsReturnsUnavailableDesktopStatus() {
        let status = BatteryStatusParser.parse(records: [])
        XCTAssertFalse(status.hasBattery)
        XCTAssertTrue(status.isPluggedIn)
        XCTAssertFalse(status.isDischargingOnBattery)
    }

    func testScalesNon100MaxCapacitySafely() {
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
        XCTAssertEqual(status.percentage, 8)
    }
}
