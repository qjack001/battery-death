import Foundation

/// User-configurable settings for the battery death vignette.
public struct VignetteSettings: Equatable, Codable, Sendable {
    public static let minThresholdPercentage = 2
    public static let maxThresholdPercentage = 50
    public static let minMaxIntensity = 0.25
    public static let maxMaxIntensity = 1.0

    /// Battery percentage at or below which the red vignette activates when unplugged.
    public var thresholdPercentage: Int {
        didSet {
            thresholdPercentage = Self.clampThreshold(thresholdPercentage)
        }
    }

    /// Peak intensity multiplier reached at 1% battery (`0.25...1.0`).
    public var maxIntensity: Double {
        didSet {
            maxIntensity = Self.clampIntensity(maxIntensity)
        }
    }

    /// Enables the lub-dub heartbeat pulse that accelerates as battery approaches 1%.
    public var heartbeatEnabled: Bool

    /// Enables a brief soft green "healed" glow before fading out when power is connected.
    public var healGlowEnabled: Bool

    /// Desired Launch at Login preference (synchronized with `SMAppService` on macOS).
    public var launchAtLogin: Bool

    public init(
        thresholdPercentage: Int = 10,
        maxIntensity: Double = 0.85,
        heartbeatEnabled: Bool = true,
        healGlowEnabled: Bool = true,
        launchAtLogin: Bool = false
    ) {
        self.thresholdPercentage = Self.clampThreshold(thresholdPercentage)
        self.maxIntensity = Self.clampIntensity(maxIntensity)
        self.heartbeatEnabled = heartbeatEnabled
        self.healGlowEnabled = healGlowEnabled
        self.launchAtLogin = launchAtLogin
    }

    public static let `default` = VignetteSettings()

    public static func clampThreshold(_ value: Int) -> Int {
        min(maxThresholdPercentage, max(minThresholdPercentage, value))
    }

    public static func clampIntensity(_ value: Double) -> Double {
        guard value.isFinite else { return 0.85 }
        return min(maxMaxIntensity, max(minMaxIntensity, value))
    }
}

/// Persistence abstraction for loading and saving `VignetteSettings`.
public protocol SettingsStoring {
    func load() -> VignetteSettings
    func save(_ settings: VignetteSettings)
}

/// `UserDefaults`-backed persistence for `VignetteSettings`.
public final class UserDefaultsSettingsStore: SettingsStoring {
    private let defaults: UserDefaults
    private let key: String

    public init(
        defaults: UserDefaults = .standard,
        key: String = "co.goodbyte.battery-death.settings"
    ) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> VignetteSettings {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(VignetteSettings.self, from: data) else {
            return .default
        }
        return VignetteSettings(
            thresholdPercentage: decoded.thresholdPercentage,
            maxIntensity: decoded.maxIntensity,
            heartbeatEnabled: decoded.heartbeatEnabled,
            healGlowEnabled: decoded.healGlowEnabled,
            launchAtLogin: decoded.launchAtLogin
        )
    }

    public func save(_ settings: VignetteSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
