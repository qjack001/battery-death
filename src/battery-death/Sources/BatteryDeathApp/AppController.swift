import AppKit
import BatteryDeathCore
import Combine
import Foundation
import QuartzCore

/// Coordinates battery monitoring, the vignette state machine, multi-display rendering,
/// user settings, Launch at Login, and the menu bar UI.
@MainActor
final class AppController: ObservableObject {
    @Published private(set) var batteryStatus: BatteryStatus
    @Published private(set) var settings: VignetteSettings
    @Published private(set) var currentMode: VignetteMode = .dormant
    @Published private(set) var launchAtLoginSupported: Bool
    @Published private(set) var launchAtLoginError: String?

    /// Invoked whenever menu bar icon state may have changed (battery level, power state, or dying mode).
    var onMenuBarNeedsUpdate: (() -> Void)?

    private let settingsStore: SettingsStoring
    private let batteryMonitor: BatteryMonitor
    private let overlayManager: VignetteOverlayManager
    private let launchAtLoginManager: LaunchAtLoginManager
    private let engine: VignetteEngine

    private var animationTimer: Timer?
    private var lastTickTime: CFTimeInterval?
    private var wakeObserver: NSObjectProtocol?

    init(
        settingsStore: SettingsStoring = UserDefaultsSettingsStore(),
        batteryMonitor: BatteryMonitor? = nil,
        overlayManager: VignetteOverlayManager? = nil,
        launchAtLoginManager: LaunchAtLoginManager? = nil
    ) {
        let resolvedMonitor = batteryMonitor ?? BatteryMonitor()
        let resolvedOverlay = overlayManager ?? VignetteOverlayManager()
        let resolvedLoginManager = launchAtLoginManager ?? LaunchAtLoginManager()

        self.settingsStore = settingsStore
        self.batteryMonitor = resolvedMonitor
        self.overlayManager = resolvedOverlay
        self.launchAtLoginManager = resolvedLoginManager

        var loadedSettings = settingsStore.load()
        self.launchAtLoginSupported = resolvedLoginManager.isSupported
        if resolvedLoginManager.isSupported {
            loadedSettings.launchAtLogin = resolvedLoginManager.isEnabled
        }

        let initialBattery = BatteryMonitor.readCurrentStatus()
        self.batteryStatus = initialBattery
        self.settings = loadedSettings
        self.engine = VignetteEngine(batteryStatus: initialBattery, settings: loadedSettings)
        self.currentMode = engine.currentFrame.mode
    }

    func start() {
        overlayManager.startObserving()
        overlayManager.render(frame: engine.currentFrame)

        batteryMonitor.start { [weak self] status in
            self?.handleBatteryUpdate(status)
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.batteryMonitor.refresh()
            }
        }

        syncAnimationTimer()
        onMenuBarNeedsUpdate?()
    }

    func stop() {
        stopAnimationTimer()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        batteryMonitor.stop()
        overlayManager.stopObserving()
    }

    // MARK: - Popover Lifecycle

    func setPopoverOpen(_ open: Bool) {
        guard open else { return }
        if launchAtLoginManager.isSupported {
            let actual = launchAtLoginManager.isEnabled
            if settings.launchAtLogin != actual {
                settings.launchAtLogin = actual
            }
        }
        launchAtLoginError = nil
    }

    // MARK: - Settings Updates

    func setThresholdPercentage(_ value: Int) {
        var updated = settings
        updated.thresholdPercentage = value
        applySettingsUpdate(updated)
    }

    func setHeartbeatEnabled(_ enabled: Bool) {
        var updated = settings
        updated.heartbeatEnabled = enabled
        applySettingsUpdate(updated)
    }

    func setHealGlowEnabled(_ enabled: Bool) {
        var updated = settings
        updated.healGlowEnabled = enabled
        applySettingsUpdate(updated)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            try launchAtLoginManager.setEnabled(enabled)
            var updated = settings
            updated.launchAtLogin = launchAtLoginManager.isEnabled
            applySettingsUpdate(updated)
        } catch {
            launchAtLoginError = error.localizedDescription
            // Revert toggle to actual OS state.
            var updated = settings
            updated.launchAtLogin = launchAtLoginManager.isEnabled
            settings = updated
        }
    }

    // MARK: - Derived Menu Bar State

    /// True when the battery is actively triggering the dying vignette.
    var isRealDyingActive: Bool {
        if case .dying = engine.currentFrame.mode {
            return true
        }
        return batteryStatus.isDischargingOnBattery
            && batteryStatus.percentage <= settings.thresholdPercentage
    }

    // MARK: - Internal Engine & Timer Management

    private func handleBatteryUpdate(_ status: BatteryStatus) {
        let changed = status != batteryStatus
        batteryStatus = status

        let frame = engine.updateBatteryStatus(status)
        applyFrame(frame)
        if changed {
            onMenuBarNeedsUpdate?()
        }
    }

    private func applySettingsUpdate(_ newSettings: VignetteSettings) {
        settings = newSettings
        settingsStore.save(newSettings)
        let frame = engine.updateSettings(newSettings)
        applyFrame(frame)
        onMenuBarNeedsUpdate?()
    }

    private func applyFrame(_ frame: VignetteRenderFrame) {
        let modeChanged = frame.mode != currentMode
        overlayManager.render(frame: frame)
        if modeChanged {
            currentMode = frame.mode
            onMenuBarNeedsUpdate?()
        }
        syncAnimationTimer()
    }

    private func syncAnimationTimer() {
        if engine.needsAnimationTick {
            startAnimationTimerIfNeeded()
        } else {
            stopAnimationTimer()
        }
    }

    private func startAnimationTimerIfNeeded() {
        guard animationTimer == nil else { return }
        lastTickTime = CACurrentMediaTime()

        // 30 Hz keeps pulses silky-smooth while minimizing wakeups on a low battery.
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickAnimation()
            }
        }
        timer.tolerance = 0.005
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    private func stopAnimationTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
        lastTickTime = nil
    }

    private func tickAnimation() {
        let now = CACurrentMediaTime()
        let dt = lastTickTime.map { now - $0 } ?? (1.0 / 30.0)
        lastTickTime = now

        let frame = engine.tick(dt: dt)
        applyFrame(frame)
    }
}
