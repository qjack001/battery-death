import AppKit
import BatteryDeathCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var controller: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let controller = AppController()
        self.controller = controller
        controller.onMenuBarNeedsUpdate = { [weak self] in
            self?.updateStatusItemAppearance()
        }

        setupStatusItem(controller: controller)
        controller.start()
        updateStatusItemAppearance()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
    }

    // MARK: - Status Item & Popover

    private func setupStatusItem(controller: AppController) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.toolTip = "Battery Death"
        }
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(controller: controller)
        )
        self.popover = popover
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let popover, let button = statusItem?.button else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            controller?.setPopoverOpen(true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        controller?.setPopoverOpen(false)
    }

    private func updateStatusItemAppearance() {
        guard let button = statusItem?.button, let controller else { return }

        let status = controller.batteryStatus
        let isDying = controller.isRealDyingActive
        let symbolName = menuBarSymbolName(for: status)

        let baseImage = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: "Battery Death"
        )

        if isDying {
            let config = NSImage.SymbolConfiguration(paletteColors: [.systemRed])
            let colored = baseImage?.withSymbolConfiguration(config)
            colored?.isTemplate = false
            button.image = colored
            button.attributedTitle = NSAttributedString(
                string: " \(status.percentage)%",
                attributes: [
                    .foregroundColor: NSColor.systemRed,
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                ]
            )
            button.toolTip = "Battery Death — \(status.percentage)% (Plug in to clear vignette)"
        } else {
            baseImage?.isTemplate = true
            button.image = baseImage
            button.attributedTitle = NSAttributedString(string: "")
            button.title = ""
            if status.hasBattery {
                button.toolTip = "Battery Death — \(status.percentage)%"
            } else {
                button.toolTip = "Battery Death"
            }
        }
    }

    private func menuBarSymbolName(for status: BatteryStatus) -> String {
        guard status.hasBattery else { return "powerplug" }
        if status.isPluggedIn { return "battery.100.bolt" }
        switch status.percentage {
        case 85...100: return "battery.100"
        case 60..<85: return "battery.75"
        case 35..<60: return "battery.50"
        case 15..<35: return "battery.25"
        default: return "battery.0"
        }
    }
}
