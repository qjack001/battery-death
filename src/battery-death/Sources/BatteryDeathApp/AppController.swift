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
    @Published private(set) var currentBPM: Double = 0
    @Published private(set) var currentRedIntensity: Double = 0
    @Published private(set) var currentPulseLevel: Double = 0
    @Published private(set) var isPreviewActive: Bool = false
    @Published private(set) var previewPercentage: Double = 5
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
    private var isPopoverOpen: Bool = false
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
        self.previewPercentage = Double(max(1, min(5, loadedSettings.thresholdPercentage)))
        self.engine = VignetteEngine(batteryStatus: initialBattery, settings: loadedSettings)

        let initialFrame = engine.currentFrame
        syncPublishedFrame(initialFrame, force: true)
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
        isPopoverOpen = open
        if open {
            if launchAtLoginManager.isSupported {
                let actual = launchAtLoginManager.isEnabled
                if settings.launchAtLogin != actual {
                    settings.launchAtLogin = actual
                }
            }
            launchAtLoginError = nil
            syncPublishedFrame(engine.currentFrame, force: true)
        } else if isPreviewActive {
            endPreview()
        }
    }

    // MARK: - Preview Controls

    func setPreviewActive(_ active: Bool) {
        if active {
            let clamped = max(1, min(settings.thresholdPercentage, Int(previewPercentage.rounded())))
            previewPercentage = Double(clamped)
            isPreviewActive = true
            let frame = engine.setPreview(percentage: clamped)
            applyFrame(frame, forcePublish: true)
        } else {
            endPreview()
        }
    }

    func setPreviewPercentage(_ value: Double) {
        let clamped = max(1, min(settings.thresholdPercentage, Int(value.rounded())))
        previewPercentage = Double(clamped)
        isPreviewActive = true
        let frame = engine.setPreview(percentage: clamped)
        applyFrame(frame, forcePublish: true)
    }

    func simulatePlugIn() {
        guard isPreviewActive || engine.currentFrame.redIntensity > 0.002 else { return }
        isPreviewActive = false
        let frame = engine.simulatePlugInFromPreview()
        applyFrame(frame, forcePublish: true)
    }

    func endPreview() {
        guard isPreviewActive else { return }
        isPreviewActive = false
        let frame = engine.endPreview()
        applyFrame(frame, forcePublish: true)
    }

    // MARK: - Settings Updates

    func setThresholdPercentage(_ value: Int) {
        var updated = settings
        updated.thresholdPercentage = value
        applySettingsUpdate(updated)

        // Keep preview slider within the active threshold range.
        if previewPercentage > Double(updated.thresholdPercentage) {
            previewPercentage = Double(updated.thresholdPercentage)
            if isPreviewActive {
                let frame = engine.setPreview(percentage: updated.thresholdPercentage)
                applyFrame(frame, forcePublish: true)
            }
        }
    }

    func setMaxIntensity(_ value: Double) {
        var updated = settings
        updated.maxIntensity = value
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

    /// True when the real battery (not preview) is actively triggering the dying vignette.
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
        applyFrame(frame, forcePublish: changed)
        if changed {
            onMenuBarNeedsUpdate?()
        }
    }

    private func applySettingsUpdate(_ newSettings: VignetteSettings) {
        settings = newSettings
        settingsStore.save(newSettings)
        let frame = engine.updateSettings(newSettings)
        applyFrame(frame, forcePublish: true)
        onMenuBarNeedsUpdate?()
    }

    private func applyFrame(_ frame: VignetteRenderFrame, forcePublish: Bool) {
        let modeChanged = frame.mode != currentMode
        overlayManager.render(frame: frame)
        syncPublishedFrame(frame, force: forcePublish || modeChanged || isPopoverOpen)
        syncAnimationTimer()
        if modeChanged {
            onMenuBarNeedsUpdate?()
        }
    }

    private func syncPublishedFrame(_ frame: VignetteRenderFrame, force: Bool) {
        guard force || isPopoverOpen else { return }
        if currentMode != frame.mode {
            currentMode = frame.mode
        }
        currentBPM = frame.heartbeatBPM
        currentRedIntensity = frame.redIntensity
        currentPulseLevel = frame.pulseLevel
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

        // 30 Hz keeps heartbeat pulses silky-smooth while minimizing wakeups on a low battery.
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
        applyFrame(frame, forcePublish: false)
    }
}
