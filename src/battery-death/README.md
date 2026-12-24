# Battery Death

A lightweight native macOS menu bar app that replaces easily-dismissed low-battery notifications with an undismissable, video-game-style red vignette around the edges of every screen.

As your MacBook drains below your configured threshold (10% by default), the crimson edge vignette intensifies up to 90% opacity and pulses at a calm breath-like pace starting at 20 BPM and ramping up to 60 BPM as you approach 1%. It stays up across all displays and full-screen Spaces until you plug your Mac in—at which point it smoothly cross-fades into a brief soft green "healed" glow and clears away.

## Features

- **Undismissable until plugged in**: Listens directly to macOS `IOKit.ps` power-source events so the vignette responds immediately when battery drops or power is connected (including AC connected / Optimized Battery Charging states).
- **Intensifying red radial vignette + calm pulse**: Smooth GPU-composited `CAGradientLayer` radial vignette that starts gently at your threshold (`10%` default), deepens up to `90%` intensity at `1%`, and pulses from `20 BPM` up to `60 BPM`.
- **Smooth plug-in recovery**: Cross-fades the red vignette into a brief, subtle emerald "healed" glow before disappearing cleanly.
- **Multi-monitor & full-screen Space aware**: Spans every connected display, updates automatically on display connect/disconnect/wake, floats over full-screen Spaces, Dock, and menu bar, and is 100% click-through (`ignoresMouseEvents = true`, non-activating `NSPanel`).
- **Minimal menu bar app**: Single static menu bar icon (turns red while the vignette is active) opening a compact popover to view battery status, type or step your trigger percentage (`2%`–`50%`), toggle pulse, and enable **Launch at Login** (`SMAppService`).
- **Low-energy by design**: Renders exclusively on the GPU via `CAGradientLayer` (no CPU full-screen redraws) and shuts off the animation timer and orders overlay windows out whenever the vignette is dormant.

## Requirements

- macOS 13.0 (Ventura) or newer
- Xcode Command Line Tools (`xcode-select --install`) with Swift 5.9+ (full Xcode required for `swift test`)

## Build & Install

```sh
cd src/battery-death

# Run core engine unit tests
make test

# Build and launch directly from SwiftPM (note: Launch at Login requires the .app bundle)
make run

# Build a standalone macOS app bundle at dist/Battery Death.app
make app

# Build and install into /Applications/Battery Death.app
make install
```

Once installed, open **Battery Death** from `/Applications` (or Spotlight). It runs in the menu bar (`LSUIElement = true`) with no Dock icon.

## Architecture

- **`Sources/BatteryDeathCore/`** — Platform-independent pure Swift library:
  - `BatteryStatus.swift` — `BatteryStatus` model and `BatteryStatusParser` for IOKit power source records.
  - `VignetteSettings.swift` — Clamped settings model and `UserDefaultsSettingsStore`.
  - `VignetteEngine.swift` — Perceptual severity curve, 20–60 BPM pulse waveform & scaling, healing/fade state machine, and radial gradient stop math.
- **`Sources/BatteryDeathApp/`** — Native macOS AppKit + SwiftUI menu bar app:
  - `BatteryMonitor.swift` — Real-time `IOPSNotificationCreateRunLoopSource` monitor with a 30s fallback safety poll.
  - `VignetteOverlayWindow.swift` — Borderless, non-activating, click-through `NSPanel` backed by GPU `CAGradientLayer`s.
  - `VignetteOverlayManager.swift` — Multi-display coordinator handling `NSScreen` changes, Space switches, and wake events.
  - `AppController.swift` — Coordinates state, settings persistence, `SMAppService` Launch at Login, and the on-demand 30 Hz animation timer.
  - `MenuBarIcon.swift` & `AppDelegate.swift` — Custom Sad Mac X-eyed battery vector icon (turns red while dying) and menu bar popover host.
  - `MenuBarPopoverView.swift` & `ThresholdControls.swift` — Compact macOS popover UI, select-all numeric threshold input, and min/max-dimming stepper.
- **`Tests/BatteryDeathCoreTests/`** — Unit tests for battery parsing, settings clamping/persistence, severity/BPM math, plug-in healing transitions, and gradient stops.
