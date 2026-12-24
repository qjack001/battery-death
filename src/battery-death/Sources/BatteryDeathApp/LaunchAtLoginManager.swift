import Foundation
import ServiceManagement

/// Manages macOS Launch at Login via `SMAppService.mainApp`.
@MainActor
final class LaunchAtLoginManager {
    enum LaunchError: LocalizedError {
        case requiresAppBundle

        var errorDescription: String? {
            switch self {
            case .requiresAppBundle:
                return "Build and run Battery Death.app to enable Launch at login."
            }
        }
    }

    /// True when running from a packaged `.app` bundle where `SMAppService` can register.
    var isSupported: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    /// Reads the live macOS Login Item registration state.
    var isEnabled: Bool {
        guard isSupported else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    /// Registers or unregisters the app as a Login Item.
    func setEnabled(_ enabled: Bool) throws {
        guard isSupported else {
            throw LaunchError.requiresAppBundle
        }
        if enabled {
            if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            }
        } else {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        }
    }
}
