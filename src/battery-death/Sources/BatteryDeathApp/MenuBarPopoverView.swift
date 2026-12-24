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
        .background(
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    dismissThresholdFocus()
                }
        )
        .onAppear {
            thresholdText = "\(controller.settings.thresholdPercentage)"
            Task { @MainActor in
                isThresholdFocused = false
                NSApp.keyWindow?.makeFirstResponder(nil)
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
                HStack(spacing: 4) {
                    TextField("", text: thresholdTextBinding)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .font(.callout.monospacedDigit())
                        .frame(width: 44)
                        .focused($isThresholdFocused)
                        .onSubmit {
                            dismissThresholdFocus()
                        }

                    Text("%")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    ThresholdStepper(
                        canIncrement: controller.settings.thresholdPercentage < VignetteSettings.maxThresholdPercentage,
                        canDecrement: controller.settings.thresholdPercentage > VignetteSettings.minThresholdPercentage,
                        onIncrement: {
                            dismissThresholdFocus()
                            stepThreshold(by: 1)
                        },
                        onDecrement: {
                            dismissThresholdFocus()
                            stepThreshold(by: -1)
                        }
                    )
                }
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

    // MARK: - Footer (Control Center Menu Row)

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

    private func stepThreshold(by delta: Int) {
        let next = VignetteSettings.clampThreshold(controller.settings.thresholdPercentage + delta)
        controller.setThresholdPercentage(next)
        thresholdText = "\(controller.settings.thresholdPercentage)"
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

    private func dismissThresholdFocus() {
        commitThresholdText()
        isThresholdFocused = false
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    private var heartbeatBinding: Binding<Bool> {
        Binding(
            get: { controller.settings.heartbeatEnabled },
            set: {
                dismissThresholdFocus()
                controller.setHeartbeatEnabled($0)
            }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { controller.settings.launchAtLogin },
            set: {
                dismissThresholdFocus()
                controller.setLaunchAtLogin($0)
            }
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

/// Regular-height macOS-proportioned stepper whose up/down arrows visually dim
/// and disable individually at the min and max bounds.
private struct ThresholdStepper: View {
    let canIncrement: Bool
    let canDecrement: Bool
    let onIncrement: () -> Void
    let onDecrement: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            StepperArrowButton(
                systemName: "chevron.up",
                isEnabled: canIncrement,
                action: onIncrement
            )

            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(height: 0.5)

            StepperArrowButton(
                systemName: "chevron.down",
                isEnabled: canDecrement,
                action: onDecrement
            )
        }
        .frame(width: 18, height: 22)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(Color(nsColor: .separatorColor), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

private struct StepperArrowButton: View {
    let systemName: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(isEnabled ? Color.primary : Color.primary.opacity(0.28))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(StepperHalfButtonStyle(isEnabled: isEnabled))
        .disabled(!isEnabled)
    }
}

private struct StepperHalfButtonStyle: ButtonStyle {
    let isEnabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                isEnabled && configuration.isPressed
                    ? Color.primary.opacity(0.16)
                    : Color.clear
            )
    }
}

/// Neutral translucent grey menu-row hover highlight matching macOS Control Center popovers.
private struct MenuRowButtonStyle: ButtonStyle {
    let isHovering: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        configuration.isPressed
                            ? Color.primary.opacity(0.20)
                            : (isHovering ? Color.primary.opacity(0.13) : Color.clear)
                    )
            )
    }
}
