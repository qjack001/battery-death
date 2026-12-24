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

    private static let menuBarSymbolName = "battery.25"

    private func updateStatusItemAppearance() {
        guard let button = statusItem?.button, let controller else { return }

        let status = controller.batteryStatus
        let isDying = controller.isRealDyingActive

        let baseImage = NSImage(
            systemSymbolName: Self.menuBarSymbolName,
            accessibilityDescription: "Battery Death"
        )

        button.title = ""

        if isDying {
            let config = NSImage.SymbolConfiguration(paletteColors: [.systemRed])
            let colored = baseImage?.withSymbolConfiguration(config)
            colored?.isTemplate = false
            button.image = colored
            button.toolTip = "Battery Death — \(status.percentage)% (Plug in to clear vignette)"
        } else {
            baseImage?.isTemplate = true
            button.image = baseImage
            if status.hasBattery {
                button.toolTip = "Battery Death — \(status.percentage)%"
            } else {
                button.toolTip = "Battery Death"
            }
        }
    }
}
