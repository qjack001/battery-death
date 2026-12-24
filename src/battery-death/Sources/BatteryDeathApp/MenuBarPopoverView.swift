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

/// Native macOS `NSTextField` that selects the entire number on initial click,
/// supports Up/Down arrow stepping while focused, and commits cleanly on Return or blur.
private struct ThresholdNumberField: NSViewRepresentable {
    let value: Int
    let minValue: Int
    let maxValue: Int
    let onCommit: @MainActor (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> SelectAllTextField {
        let field = SelectAllTextField()
        field.bezelStyle = .roundedBezel
        field.alignment = .right
        field.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        field.usesSingleLineMode = false
        field.maximumNumberOfLines = 1
        field.lineBreakMode = .byClipping
        field.cell?.wraps = false
        field.cell?.isScrollable = false
        field.isEditable = true
        field.isSelectable = true
        field.delegate = context.coordinator
        field.stringValue = "\(value)"
        field.setContentHuggingPriority(.required, for: .vertical)
        field.setContentCompressionResistancePriority(.required, for: .vertical)
        return field
    }

    func updateNSView(_ nsView: SelectAllTextField, context: Context) {
        context.coordinator.parent = self
        // Avoid clobbering in-progress edits while the user is actively typing.
        if nsView.currentEditor() == nil {
            let formatted = "\(value)"
            if nsView.stringValue != formatted {
                nsView.stringValue = formatted
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ThresholdNumberField

        init(parent: ThresholdNumberField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            MainActor.assumeIsolated {
                guard let field = obj.object as? NSTextField else { return }
                let filtered = String(field.stringValue.filter(\.isNumber).prefix(3))
                if field.stringValue != filtered {
                    field.stringValue = filtered
                }
                if let parsed = Int(filtered),
                   parsed >= parent.minValue,
                   parsed <= parent.maxValue {
                    parent.onCommit(parsed)
                }
            }
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            MainActor.assumeIsolated {
                guard let field = obj.object as? NSTextField else { return }
                commit(field: field)
            }
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            MainActor.assumeIsolated {
                guard let field = control as? NSTextField else { return false }

                switch commandSelector {
                case #selector(NSResponder.insertNewline(_:)):
                    commit(field: field)
                    field.window?.makeFirstResponder(nil)
                    return true

                case #selector(NSResponder.cancelOperation(_:)):
                    field.stringValue = "\(parent.value)"
                    field.window?.makeFirstResponder(nil)
                    return true

                case #selector(NSResponder.moveUp(_:)):
                    step(field: field, textView: textView, delta: 1)
                    return true

                case #selector(NSResponder.moveDown(_:)):
                    step(field: field, textView: textView, delta: -1)
                    return true

                default:
                    return false
                }
            }
        }

        @MainActor
        private func commit(field: NSTextField) {
            if let parsed = Int(field.stringValue) {
                let clamped = min(parent.maxValue, max(parent.minValue, parsed))
                parent.onCommit(clamped)
                field.stringValue = "\(clamped)"
            } else {
                field.stringValue = "\(parent.value)"
            }
        }

        @MainActor
        private func step(field: NSTextField, textView: NSTextView, delta: Int) {
            let base = Int(field.stringValue) ?? parent.value
            let next = min(parent.maxValue, max(parent.minValue, base + delta))
            parent.onCommit(next)
            field.stringValue = "\(next)"
            textView.selectAll(nil)
        }
    }
}

private final class SelectAllTextField: NSTextField {
    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became {
            Task { @MainActor [weak self] in
                guard let self,
                      let editor = self.currentEditor(),
                      self.window?.firstResponder === editor else {
                    return
                }
                editor.selectAll(nil)
            }
        }
        return became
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
