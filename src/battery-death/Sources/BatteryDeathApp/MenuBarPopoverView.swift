import AppKit
import BatteryDeathCore
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController
    @State private var thresholdText: String
    @State private var isQuitHovering: Bool = false
    @FocusState private var isThresholdFocused: Bool

    @MainActor
    init(controller: AppController) {
        _controller = ObservedObject(wrappedValue: controller)
        _thresholdText = State(initialValue: "\(controller.settings.thresholdPercentage)")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Divider()
                .padding(.horizontal, 12)

            settingsSection
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

            Divider()
                .padding(.horizontal, 12)

            quitSection
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
        }
        .frame(width: 280)
        .onAppear {
            thresholdText = "\(controller.settings.thresholdPercentage)"
            Task { @MainActor in
                isThresholdFocused = false
            }
        }
        .onDisappear {
            commitThresholdText()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                Text("Battery Death")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                statusPill
            }

            headerSubtitle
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

    @ViewBuilder
    private var headerSubtitle: some View {
        if controller.isRealDyingActive {
            Label("Plug in to clear", systemImage: "powerplug.fill")
                .font(.caption)
                .foregroundStyle(.red)
        } else {
            Text(dormantSubtitleText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Settings")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                Text("Trigger at or below")
                    .font(.callout)
                Spacer()
                thresholdField
                Stepper(
                    "",
                    value: thresholdStepperBinding,
                    in: VignetteSettings.minThresholdPercentage...VignetteSettings.maxThresholdPercentage
                )
                .labelsHidden()
                .controlSize(.small)
            }

            HStack {
                Text("Heartbeat pulse")
                    .font(.callout)
                Spacer()
                Toggle("", isOn: heartbeatBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Launch at login")
                        .font(.callout)
                        .foregroundStyle(controller.launchAtLoginSupported ? .primary : .secondary)
                    Spacer()
                    Toggle("", isOn: launchAtLoginBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .disabled(!controller.launchAtLoginSupported)
                }

                if let error = controller.launchAtLoginError {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !controller.launchAtLoginSupported {
                    Text("Run from Battery Death.app to enable Launch at login.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var thresholdField: some View {
        HStack(spacing: 1) {
            TextField("", text: thresholdTextBinding)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .font(.callout.monospacedDigit())
                .frame(width: 30)
                .focused($isThresholdFocused)
                .onSubmit {
                    commitThresholdText()
                }
            Text("%")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(
                    isThresholdFocused ? Color.accentColor : Color(nsColor: .separatorColor),
                    lineWidth: isThresholdFocused ? 1.5 : 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            isThresholdFocused = true
        }
    }

    // MARK: - Footer (Native Menu Row)

    private var quitSection: some View {
        Button {
            NSApplication.shared.terminate(nil)
        } label: {
            Text("Quit Battery Death")
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowButtonStyle(isHovering: isQuitHovering))
        .onHover { hovering in
            isQuitHovering = hovering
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

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { controller.settings.launchAtLogin },
            set: { controller.setLaunchAtLogin($0) }
        )
    }

    // MARK: - Display Helpers

    private var dormantSubtitleText: String {
        let status = controller.batteryStatus
        guard status.hasBattery else {
            return "Plugged in"
        }
        if status.isPluggedIn {
            if status.percentage >= 100 || !status.isCharging {
                return "Plugged in"
            }
            return "Charging"
        }
        return "\(status.percentage)% remaining"
    }

    private var statusBadgeText: String {
        controller.isRealDyingActive ? "Dying" : "Dormant"
    }

    private var statusAccentColor: Color {
        if controller.isRealDyingActive {
            return .red
        }
        if controller.batteryStatus.isPluggedIn {
            return .green
        }
        return .secondary
    }
}

private struct MenuRowButtonStyle: ButtonStyle {
    let isHovering: Bool

    func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = isHovering || configuration.isPressed
        configuration.label
            .foregroundStyle(isHighlighted ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(
                        isHighlighted
                            ? Color.accentColor.opacity(configuration.isPressed ? 0.85 : 1.0)
                            : Color.clear
                    )
            )
    }
}
