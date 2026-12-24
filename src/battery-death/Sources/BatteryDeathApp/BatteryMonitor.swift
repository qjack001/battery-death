import BatteryDeathCore
import Foundation
import IOKit.ps

/// Monitors macOS internal battery and AC power changes in real time using `IOKit.ps`.
@MainActor
final class BatteryMonitor {
    private var runLoopSource: CFRunLoopSource?
    private var fallbackTimer: Timer?
    private var onUpdate: ((BatteryStatus) -> Void)?

    /// Reads the current power source snapshot synchronously from IOKit.
    static func readCurrentStatus() -> BatteryStatus {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [AnyObject] else {
            return .unavailable
        }

        var records: [RawPowerSourceRecord] = []
        records.reserveCapacity(list.count)

        for item in list {
            guard let description = IOPSGetPowerSourceDescription(info, item)?
                .takeUnretainedValue() as? [String: Any] else {
                continue
            }

            let record = RawPowerSourceRecord(
                type: description[kIOPSTypeKey] as? String,
                isPresent: (description[kIOPSIsPresentKey] as? Bool) ?? true,
                currentCapacity: description[kIOPSCurrentCapacityKey] as? Int,
                maxCapacity: description[kIOPSMaxCapacityKey] as? Int,
                isCharging: (description[kIOPSIsChargingKey] as? Bool) ?? false,
                powerSourceState: description[kIOPSPowerSourceStateKey] as? String,
                timeToEmptyMinutes: description[kIOPSTimeToEmptyKey] as? Int
            )
            records.append(record)
        }

        return BatteryStatusParser.parse(records: records)
    }

    /// Starts observing IOKit power source notifications and emits an initial reading.
    func start(onUpdate: @escaping (BatteryStatus) -> Void) {
        stop()
        self.onUpdate = onUpdate

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                monitor.refresh()
            }
        }, context)?.takeRetainedValue() {
            self.runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }

        // Low-frequency safety fallback in case a power notification is missed after wake.
        let timer = Timer(timeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        timer.tolerance = 5.0
        RunLoop.main.add(timer, forMode: .common)
        self.fallbackTimer = timer

        refresh()
    }

    /// Stops observing IOKit notifications and invalidates the fallback timer.
    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        onUpdate = nil
    }

    /// Immediately re-reads battery status from IOKit and notifies the observer.
    func refresh() {
        let status = Self.readCurrentStatus()
        onUpdate?(status)
    }

    deinit {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        fallbackTimer?.invalidate()
    }
}
