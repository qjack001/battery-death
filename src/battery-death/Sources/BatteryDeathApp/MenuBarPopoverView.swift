import AppKit
import BatteryDeathCore
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            Divider()

            previewSection

            Divider()

            settingsSection

            Divider()

            footerSection
        }
        .padding(16)
        .frame(width: 312)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(statusAccentColor.opacity(0.16))
                    .frame(width: 40, height: 40)

                Image(systemName: batterySymbolName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(statusAccentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(batteryHeadline)
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    statusPill
                }

                Text(batterySubheadline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(statusAccentColor)
                .frame(width: 7, height: 7)
                .scaleEffect(1.0 + 0.35 * controller.currentPulseLevel)

            Text(statusBadgeText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(statusAccentColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(statusAccentColor.opacity(0.14), in: Capsule())
    }

    // MARK: - Live Preview

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Live Preview", systemImage: "eye")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Toggle("", isOn: previewToggleBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Simulated Battery")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(controller.previewPercentage.rounded()))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(controller.isPreviewActive ? .red : .secondary)
                }

                Slider(
                    value: previewSliderBinding,
                    in: 1...Double(max(2, controller.settings.thresholdPercentage)),
                    step: 1
                )
                .tint(.red)

                HStack {
                    Text("1% (Critical)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if controller.isPreviewActive && controller.currentBPM > 0 {
                        Text("\(Int(controller.currentBPM.rounded())) BPM")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.red)
                        Spacer()
                    }
                    Text("\(controller.settings.thresholdPercentage)% (Start)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if controller.isPreviewActive {
                HStack(spacing: 8) {
                    Button {
                        controller.simulatePlugIn()
                    } label: {
                        Label("Simulate Plug-In", systemImage: "bolt.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.small)

                    Button("Stop") {
                        controller.endPreview()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Settings")
                .font(.subheadline.weight(.semibold))

            HStack {
                Text("Trigger at or below")
                    .font(.callout)
                Spacer()
                Stepper(
                    value: thresholdBinding,
                    in: VignetteSettings.minThresholdPercentage...VignetteSettings.maxThresholdPercentage
                ) {
                    Text("\(controller.settings.thresholdPercentage)%")
                        .font(.callout.monospacedDigit().weight(.medium))
                        .frame(minWidth: 36, alignment: .trailing)
                }
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Max Intensity (at 1%)")
                        .font(.callout)
                    Spacer()
                    Text("\(Int((controller.settings.maxIntensity * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: maxIntensityBinding,
                    in: VignetteSettings.minMaxIntensity...VignetteSettings.maxMaxIntensity
                )
                .tint(.red)
            }

            Toggle("Heartbeat pulse", isOn: heartbeatBinding)
                .font(.callout)

            Toggle("Plug-in heal glow", isOn: healGlowBinding)
                .font(.callout)

            VStack(alignment: .leading, spacing: 4) {
                Toggle("Launch at Login", isOn: launchAtLoginBinding)
                    .font(.callout)
                    .disabled(!controller.launchAtLoginSupported)

                if let error = controller.launchAtLoginError {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !controller.launchAtLoginSupported {
                    Text("Run from Battery Death.app to enable Launch at Login.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack {
            if controller.isRealDyingActive {
                Label("Plug in charger to clear", systemImage: "powerplug.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Text("Battery Death")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Bindings

    private var previewToggleBinding: Binding<Bool> {
        Binding(
            get: { controller.isPreviewActive },
            set: { controller.setPreviewActive($0) }
        )
    }

    private var previewSliderBinding: Binding<Double> {
        Binding(
            get: { controller.previewPercentage },
            set: { controller.setPreviewPercentage($0) }
        )
    }

    private var thresholdBinding: Binding<Int> {
        Binding(
            get: { controller.settings.thresholdPercentage },
            set: { controller.setThresholdPercentage($0) }
        )
    }

    private var maxIntensityBinding: Binding<Double> {
        Binding(
            get: { controller.settings.maxIntensity },
            set: { controller.setMaxIntensity($0) }
        )
    }

    private var heartbeatBinding: Binding<Bool> {
        Binding(
            get: { controller.settings.heartbeatEnabled },
            set: { controller.setHeartbeatEnabled($0) }
        )
    }

    private var healGlowBinding: Binding<Bool> {
        Binding(
            get: { controller.settings.healGlowEnabled },
            set: { controller.setHealGlowEnabled($0) }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { controller.settings.launchAtLogin },
            set: { controller.setLaunchAtLogin($0) }
        )
    }

    // MARK: - Display Helpers

    private var batteryHeadline: String {
        guard controller.batteryStatus.hasBattery else {
            return "AC Power"
        }
        return "\(controller.batteryStatus.percentage)% Battery"
    }

    private var batterySubheadline: String {
        let status = controller.batteryStatus
        guard status.hasBattery else {
            return "No internal battery detected — use preview to test"
        }
        if status.isCharging {
            return "Charging"
        }
        if status.isPluggedIn {
            return "Plugged in (not charging)"
        }
        if let mins = status.timeRemainingMinutes {
            let hours = mins / 60
            let rem = mins % 60
            if hours > 0 {
                return "On battery • \(hours)h \(rem)m remaining"
            }
            return "On battery • \(rem)m remaining"
        }
        return "On battery"
    }

    private var batterySymbolName: String {
        let status = controller.batteryStatus
        guard status.hasBattery else { return "powerplug.fill" }
        if status.isPluggedIn { return "battery.100.bolt" }
        switch status.percentage {
        case 85...100: return "battery.100"
        case 60..<85: return "battery.75"
        case 35..<60: return "battery.50"
        case 15..<35: return "battery.25"
        default: return "battery.0"
        }
    }

    private var statusBadgeText: String {
        switch controller.currentMode {
        case .dormant:
            return "Dormant"
        case .dying:
            return "Dying"
        case .healing:
            return "Healing"
        case .preview:
            return "Preview"
        }
    }

    private var statusAccentColor: Color {
        switch controller.currentMode {
        case .dormant:
            return controller.batteryStatus.isPluggedIn ? .green : .secondary
        case .dying:
            return .red
        case .healing:
            return .green
        case .preview:
            return .orange
        }
    }
}
