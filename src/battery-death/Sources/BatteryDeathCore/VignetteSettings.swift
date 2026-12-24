import Foundation

/// User-configurable settings for the battery death vignette.
public struct VignetteSettings: Equatable, Codable, Sendable {
    public static let minThresholdPercentage = 2
    public static let maxThresholdPercentage = 50

    /// Battery percentage at or below which the red vignette activates when unplugged.
    public var thresholdPercentage: Int {
        didSet {
            thresholdPercentage = Self.clampThreshold(thresholdPercentage)
        }
    }

    /// Enables the slow pulsing modulation that speeds up as battery approaches 1%.
    public var heartbeatEnabled: Bool

    /// Enables a brief soft green "healed" glow before fading out when power is connected.
    public var healGlowEnabled: Bool

    /// Desired Launch at Login preference (synchronized with `SMAppService` on macOS).
    public var launchAtLogin: Bool

    public init(
        thresholdPercentage: Int = 10,
        heartbeatEnabled: Bool = true,
        healGlowEnabled: Bool = true,
        launchAtLogin: Bool = false
    ) {
        self.thresholdPercentage = Self.clampThreshold(thresholdPercentage)
        self.heartbeatEnabled = heartbeatEnabled
        self.healGlowEnabled = healGlowEnabled
        self.launchAtLogin = launchAtLogin
    }

    public static let `default` = VignetteSettings()

    public static func clampThreshold(_ value: Int) -> Int {
        min(maxThresholdPercentage, max(minThresholdPercentage, value))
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
