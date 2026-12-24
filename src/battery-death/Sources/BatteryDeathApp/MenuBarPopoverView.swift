import AppKit
import BatteryDeathCore
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController
    @State private var isQuitHovering: Bool = false

    @MainActor
    init(controller: AppController) {
        _controller = ObservedObject(wrappedValue: controller)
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
        .frame(width: 236)
        .background(
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    dismissThresholdFocus()
                }
        )
        .onAppear {
            Task { @MainActor in
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
        }
        .onDisappear {
            dismissThresholdFocus()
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
        if controller.isDying {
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
                HStack(spacing: 5) {
                    ThresholdNumberField(
                        value: controller.settings.thresholdPercentage,
                        minValue: VignetteSettings.minThresholdPercentage,
                        maxValue: VignetteSettings.maxThresholdPercentage,
                        onCommit: { newValue in
                            controller.setThresholdPercentage(newValue)
                        }
                    )
                    .frame(width: 46, height: 22)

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

    private func stepThreshold(by delta: Int) {
        let next = VignetteSettings.clampThreshold(controller.settings.thresholdPercentage + delta)
        controller.setThresholdPercentage(next)
    }

    private func dismissThresholdFocus() {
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
        controller.isDying ? "Dying" : "Dormant"
    }

    private var statusAccentColor: Color {
        if controller.isDying {
            return .red
        }
        if controller.batteryStatus.isPluggedIn {
            return .green
        }
        return .secondary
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
