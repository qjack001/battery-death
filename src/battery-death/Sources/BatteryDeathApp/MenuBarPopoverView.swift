import AppKit
import BatteryDeathCore
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController
    @State private var thresholdText: String

    @MainActor
    init(controller: AppController) {
        _controller = ObservedObject(wrappedValue: controller)
        _thresholdText = State(initialValue: "\(controller.settings.thresholdPercentage)")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            Divider()

            settingsSection

            Divider()

            footerSection
        }
        .padding(16)
        .frame(width: 296)
        .onAppear {
            thresholdText = "\(controller.settings.thresholdPercentage)"
        }
        .onDisappear {
            commitThresholdText()
        }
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
        Text(statusBadgeText)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(statusAccentColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(statusAccentColor.opacity(0.14), in: Capsule())
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("Trigger at or below")
                    .font(.callout)
                Spacer()
                TextField("", text: thresholdTextBinding)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .font(.callout.monospacedDigit())
                    .frame(width: 44)
                    .onSubmit {
                        commitThresholdText()
                    }
                Text("%")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Stepper(
                    "",
                    value: thresholdStepperBinding,
                    in: VignetteSettings.minThresholdPercentage...VignetteSettings.maxThresholdPercentage
                )
                .labelsHidden()
                .controlSize(.small)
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

    // MARK: - Bindings & Helpers

    private var thresholdTextBinding: Binding<String> {
        Binding(
            get: { thresholdText },
            set: { newValue in
                let filtered = String(newValue.filter(\.isNumber).prefix(3))
                thresholdText = filtered
                if let parsed = Int(filtered),
                   parsed >= VignetteSettings.minThresholdPercentage,
                   parsed <= VignetteSettings.maxThresholdPercentage {
                    controller.setThresholdPercentage(parsed)
                }
            }
        )
    }

    private var thresholdStepperBinding: Binding<Int> {
        Binding(
            get: { controller.settings.thresholdPercentage },
            set: { newValue in
                controller.setThresholdPercentage(newValue)
                thresholdText = "\(controller.settings.thresholdPercentage)"
            }
        )
    }

    private func commitThresholdText() {
        if let parsed = Int(thresholdText) {
            let clamped = VignetteSettings.clampThreshold(parsed)
            controller.setThresholdPercentage(clamped)
            thresholdText = "\(clamped)"
        } else {
            thresholdText = "\(controller.settings.thresholdPercentage)"
        }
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
            return "No internal battery detected"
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
        }
    }
}
