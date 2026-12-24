import AppKit
import SwiftUI

/// Native macOS `NSTextField` that selects the entire number on initial focus,
/// supports Up/Down arrow stepping while focused, and commits cleanly on Return or blur.
struct ThresholdNumberField: NSViewRepresentable {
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

final class SelectAllTextField: NSTextField {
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
struct ThresholdStepper: View {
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
