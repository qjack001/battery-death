import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var controller: AppController?
    private var lastRenderedIsDying: Bool?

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
            button.title = ""
            button.toolTip = "Battery Death"
        }
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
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
            controller?.refreshLaunchAtLoginStatus()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            if let window = popover.contentViewController?.view.window {
                window.makeKey()
                window.makeFirstResponder(nil)
                Task { @MainActor in
                    window.makeFirstResponder(nil)
                }
            }
        }
    }

    private func updateStatusItemAppearance() {
        guard let button = statusItem?.button, let controller else { return }

        let status = controller.batteryStatus
        let isDying = controller.isDying

        if lastRenderedIsDying != isDying {
            button.image = MenuBarIcon.makeImage(isDying: isDying)
            lastRenderedIsDying = isDying
        }

        if isDying {
            button.toolTip = "Battery Death — \(status.percentage)% (Plug in to clear vignette)"
        } else if status.hasBattery {
            button.toolTip = "Battery Death — \(status.percentage)%"
        } else {
            button.toolTip = "Battery Death"
        }
    }
}
