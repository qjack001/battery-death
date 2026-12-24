import AppKit
import BatteryDeathCore

/// Manages one click-through `VignetteOverlayWindow` per connected macOS display.
@MainActor
final class VignetteOverlayManager {
    private var windowsByDisplayID: [CGDirectDisplayID: VignetteOverlayWindow] = [:]
    private var lastFrame: VignetteRenderFrame = .hidden
    private var isObservingSystemEvents = false

    func startObserving() {
        guard !isObservingSystemEvents else { return }
        isObservingSystemEvents = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleActiveSpaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleSystemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        reconcileScreens()
    }

    func stopObserving() {
        guard isObservingSystemEvents else { return }
        isObservingSystemEvents = false
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        tearDownAllWindows()
    }

    /// Updates all display overlays to match `frame`.
    /// Orders windows out completely when hidden so WindowServer does zero compositing.
    func render(frame: VignetteRenderFrame) {
        lastFrame = frame
        if frame.isVisible && windowsByDisplayID.isEmpty {
            reconcileScreens()
            return
        }
        applyCurrentFrame()
    }

    /// Re-synchronizes overlay windows with `NSScreen.screens` (hot-plug, arrangement, resolution).
    func reconcileScreens() {
        let screens = NSScreen.screens
        var activeIDs = Set<CGDirectDisplayID>()

        for screen in screens {
            guard let id = displayID(for: screen) else { continue }
            activeIDs.insert(id)

            if let existing = windowsByDisplayID[id] {
                if existing.frame != screen.frame {
                    existing.setFrame(screen.frame, display: false)
                }
            } else {
                let window = VignetteOverlayWindow(frame: screen.frame)
                windowsByDisplayID[id] = window
            }
        }

        // Remove windows belonging to disconnected displays.
        for (id, window) in windowsByDisplayID where !activeIDs.contains(id) {
            window.orderOut(nil)
            window.close()
            windowsByDisplayID.removeValue(forKey: id)
        }

        applyCurrentFrame()
    }

    private func applyCurrentFrame() {
        if !lastFrame.isVisible {
            for window in windowsByDisplayID.values where window.isVisible {
                window.apply(frame: .hidden)
                window.orderOut(nil)
            }
            return
        }

        for window in windowsByDisplayID.values {
            window.apply(frame: lastFrame)
            if !window.isVisible {
                window.orderFrontRegardless()
            }
        }
    }

    private func tearDownAllWindows() {
        for window in windowsByDisplayID.values {
            window.orderOut(nil)
            window.close()
        }
        windowsByDisplayID.removeAll()
    }

    private func reassertWindowOrderIfVisible() {
        guard lastFrame.isVisible else { return }
        for window in windowsByDisplayID.values {
            window.orderFrontRegardless()
        }
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return CGDirectDisplayID(number.uint32Value)
    }

    @objc private func handleScreenParametersChanged(_ notification: Notification) {
        reconcileScreens()
    }

    @objc private func handleActiveSpaceChanged(_ notification: Notification) {
        // Re-assert overlay order when switching into or out of a native full-screen Space.
        reassertWindowOrderIfVisible()
    }

    @objc private func handleSystemDidWake(_ notification: Notification) {
        reconcileScreens()
        reassertWindowOrderIfVisible()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}
