import Foundation

/// The active power delivery source reported by the system.
public enum PowerSource: String, Equatable, Codable, Sendable {
    case battery
    case acPower
    case ups
    case unknown
}

/// Snapshot of the Mac's internal battery and power state.
public struct BatteryStatus: Equatable, Codable, Sendable {
    /// Current battery charge percentage, clamped to `0...100`.
    public let percentage: Int
    /// Whether the battery is actively charging.
    public let isCharging: Bool
    /// Whether the Mac is connected to AC power (true even if macOS holds charge at a limit).
    public let isPluggedIn: Bool
    /// The reported power source type.
    public let powerSource: PowerSource
    /// False on desktop Macs without an internal battery.
    public let hasBattery: Bool
    /// Estimated minutes remaining until empty, when reported and valid.
    public let timeRemainingMinutes: Int?

    public init(
        percentage: Int,
        isCharging: Bool,
        isPluggedIn: Bool,
        powerSource: PowerSource,
        hasBattery: Bool = true,
        timeRemainingMinutes: Int? = nil
    ) {
        self.percentage = min(100, max(0, percentage))
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.powerSource = powerSource
        self.hasBattery = hasBattery
        if let mins = timeRemainingMinutes, mins > 0 {
            self.timeRemainingMinutes = mins
        } else {
            self.timeRemainingMinutes = nil
        }
    }

    /// Fallback status when no internal battery is present (e.g. Mac Studio / Mac mini).
    public static let unavailable = BatteryStatus(
        percentage: 100,
        isCharging: false,
        isPluggedIn: true,
        powerSource: .acPower,
        hasBattery: false,
        timeRemainingMinutes: nil
    )

    /// True when the system is running on internal battery power and not plugged in.
    public var isDischargingOnBattery: Bool {
        hasBattery && !isPluggedIn && !isCharging
    }
}

/// Platform-independent representation of a raw IOKit power source dictionary entry.
public struct RawPowerSourceRecord: Equatable, Sendable {
    public let type: String?
    public let isPresent: Bool
    public let currentCapacity: Int?
    public let maxCapacity: Int?
    public let isCharging: Bool
    public let powerSourceState: String?
    public let timeToEmptyMinutes: Int?

    public init(
        type: String?,
        isPresent: Bool = true,
        currentCapacity: Int?,
        maxCapacity: Int?,
        isCharging: Bool = false,
        powerSourceState: String?,
        timeToEmptyMinutes: Int? = nil
    ) {
        self.type = type
        self.isPresent = isPresent
        self.currentCapacity = currentCapacity
        self.maxCapacity = maxCapacity
        self.isCharging = isCharging
        self.powerSourceState = powerSourceState
        self.timeToEmptyMinutes = timeToEmptyMinutes
    }
}

/// Converts raw IOKit power source records into a normalized `BatteryStatus`.
public enum BatteryStatusParser {
    public static let internalBatteryType = "InternalBattery"
    public static let acPowerState = "AC Power"
    public static let batteryPowerState = "Battery Power"
    public static let upsPowerState = "UPS Power"

    public static func parse(records: [RawPowerSourceRecord]) -> BatteryStatus {
        // Prefer an explicit InternalBattery record so external peripherals or UPS
        // units do not override MacBook battery readings.
        guard let record = selectInternalBattery(from: records) else {
            return .unavailable
        }

        let percentage: Int
        if let current = record.currentCapacity, let maxCap = record.maxCapacity, maxCap > 0 {
            let ratio = Double(current) / Double(maxCap)
            percentage = min(100, max(0, Int((ratio * 100.0).rounded())))
        } else if let current = record.currentCapacity {
            percentage = min(100, max(0, current))
        } else {
            return .unavailable
        }

        let source = parsePowerSource(record.powerSourceState)
        let isPluggedIn = (source == .acPower) || record.isCharging

        return BatteryStatus(
            percentage: percentage,
            isCharging: record.isCharging,
            isPluggedIn: isPluggedIn,
            powerSource: source,
            hasBattery: true,
            timeRemainingMinutes: record.timeToEmptyMinutes
        )
    }

    private static func selectInternalBattery(from records: [RawPowerSourceRecord]) -> RawPowerSourceRecord? {
        if let internalBattery = records.first(where: {
            $0.isPresent && $0.type == internalBatteryType
        }) {
            return internalBattery
        }
        // Fallback: if a record omits `type` but carries battery capacity and power state.
        return records.first(where: {
            $0.isPresent && $0.type == nil && $0.currentCapacity != nil && $0.maxCapacity != nil
        })
    }

    private static func parsePowerSource(_ state: String?) -> PowerSource {
        switch state {
        case acPowerState:
            return .acPower
        case batteryPowerState:
            return .battery
        case upsPowerState:
            return .ups
        default:
            return .unknown
        }
    }
}
