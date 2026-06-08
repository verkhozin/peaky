<p align="center">
  <img src="docs/peaky.png" alt="Peaky" width="128" />
</p>

<h1 align="center">Peaky</h1>

<p align="center">A native macOS app that watches the front camera and reacts to where you're actually looking — highlight the window under your gaze, pause media when you look away, mask the screen when someone peeks over your shoulder. On-device, no mouse fallback, no SDK, no model.</p>

A borderless transparent `NSWindow` floats at screen-saver level across every desktop and Space. The front camera streams into Vision's face-landmark detector at the system's natural frame rate; a per-user 9-point affine calibration turns raw eye-corner offsets into screen coordinates. Look at a window for a beat and a soft spotlight blooms around its frame. Glance away and media pauses. Step away and the screen quietly wilts. A second face appearing behind you frosts the whole display. Everything is configurable from a full SwiftUI settings app, and everything runs locally — the camera feed never leaves the Mac.

## Features

Eye tracking is a single master switch (off by default — the camera only powers on when you turn it on). On top of it ride five gaze-driven behaviours, each independently toggled and tuned:

- **Window Highlight** — outlines the window under your gaze. Pick the style (crisp *outline* or soft *glow*), the colour (eight presets or any custom colour via the system picker), the strength, and the dwell time. "Skip background windows" restricts the highlight to the focused app so a stray glance at a window behind doesn't light it up.
- **Look-away Pause** — auto-pauses any media app the moment your eyes close or your face leaves the frame, and resumes when you're back. Separate pause and resume delays absorb natural blinks.
- **Privacy Peek** — masks the screen when a second face appears behind you. Choose *blur* (real Gaussian blur of the desktop) or *blackout*, dial the intensity and fade, set how patient detection and clearing are, and optionally show a "someone's peeking" notice over the mask.
- **Presence Wilt** — slowly cools and dims the screen when you step away for real, and blooms it back the instant you return. Absence delay, wilt depth, and wilt duration are all tunable.
- **Cursor Warp** — on a configurable hotkey (`F13` / `F14` / `F15` / `⌘\` / `⌘⌥G`), warps the pointer into the window under your gaze, landing on the spot you last clicked in that window.

Plus three supporting panes:

- **Calibration** — a guided 9-point grid with a pre-flight briefing and live progress, scored 0–100% with a ring gauge and a quality tier (Excellent / Good / Fair / Poor) so you know when to redo it.
- **Live Preview** — the raw camera feed with eye contours and pupil dots drawn on top, so you can see exactly what Vision is detecting.
- **Heatmap** — a live, persistent density map of where your gaze landed all day, with sample/coverage stats and a one-click reset.

## Details that make it feel alive

- **Dwell-to-commit, not raw tracking** — the overlay only switches to a new window once gaze has stayed on it long enough to clear `dwellTime`. Blinks, saccades, and short hops to a neighbouring window are absorbed: the candidate timer keeps counting, but the committed window doesn't change unless you really meant it
- **Spotlight reveal with two timelines** — alpha settles in ~0.55s so the outline is visible early; the gaussian halo keeps spreading outward for ~1.20s after the body is already opaque. One animation, two durations, no seam between "appearing" and "drifting open"
- **Never falls back to the mouse** — `GazeSource.currentGaze()` returns `nil` when there's no real signal, and every consumer (overlay, heatmap, look-away, presence, warp) treats that as "do nothing." No phantom highlights on the cursor's last position
- **Per-field absence timers** — look-away pause, presence wilt, and privacy peek each run their own leave/return delays, so a glance away pauses music without wilting the screen, and a long absence wilts the screen without re-triggering pause when you come back
- **Affine calibration with a quality score** — `Calibrator` collects 9 grid samples and runs a least-squares fit through `simd_double3x3` to recover a 6-DoF affine `(off → screen)` transform, then reports an accuracy score the UI turns into a gauge and tier. Falls back to a fixed-gain heuristic when no calibration has run yet. The session forces the camera on, then restores your previous tracking state when it ends or is cancelled
- **Per-window click memory** — `WarpManager` watches global mouse-down events and remembers, per `(bundleID, title)`, where in each window you last clicked as a relative position. On the warp hotkey it moves the cursor to that spot inside the window under your gaze (or the window centre if there's no record yet), persisted across launches
- **Heatmap that survives reboots** — `HeatmapRecorder` bins gaze samples into a 32-px grid, throttles to ~10 Hz, and flushes the cell counts to disk every 10s so the accumulated map survives across launches; the Heatmap pane renders it bounded to the actual data extent so a sparse session doesn't collapse into a corner
- **Privacy mask styles** — when a second face is detected for the detection delay, the overlay either frosts the desktop with a real `NSVisualEffectView` blur of `behindWindow` content or drops a solid blackout layer, with an intensity dial that interpolates the dim on top so the slider has visible effect even against a fixed-radius system blur, an adjustable fade, and an optional centred warning so the person behind you knows you noticed
- **Eye-openness, not just presence** — look-away and presence read a per-frame eye-aspect-ratio (`closedThreshold` 0.20) off the Vision landmarks, so closed eyes count as "away" even when the face is still in frame
- **Real media-key events for pause/play** — `postMediaKey` posts an `NX_KEYTYPE_PLAY` system-defined event via `CGEvent.post(tap:)`, the same one the F-row buttons send, so Music / Spotify / browser-hosted YouTube / VLC all respond identically
- **Hot-swappable camera** — the picker enumerates built-in, external, Continuity (iPhone), and Desk View devices and swaps the live `AVCaptureSession` input without a restart; a status dot shows whether frames are actually flowing
- **No Dock churn** — the highlight window joins all spaces, stays stationary across switches, ignores cycle, and survives full-screen transitions as auxiliary chrome, so it tracks the foreground app without ever stealing focus or showing in ⌘-Tab

## What's inside

About 6,900 lines of Swift across `App / Gaze / Overlay / Windows / Monitors / Recording / System / UI`. The overlay window is a borderless transparent `NSWindow` at `.screenSaver` level, hosting a custom `HighlightView` that draws a CoreImage-blurred stroke clipped to the target rect. The gaze pipeline lives in `Gaze/`: `CameraCapture` runs an `AVCaptureSession` on the user-picked device, `FaceTracker` feeds frames into Vision's face-landmark detector and broadcasts a `PreviewFrame` for the live preview, `VisionGazeSource` smooths the raw eye-corner offset and applies the calibration transform. `WindowFinder` uses `CGWindowListCopyWindowInfo` for visible-window geometry and z-order hit-testing — no Accessibility prompt required. A single 30 Hz `Timer` in `AppDelegate.tick()` drives the entire pipeline: privacy → look-away → presence → highlight, in that order, with each stage able to short-circuit the rest. `AppSettings` is the single `ObservableObject` source of truth, persisted to `UserDefaults`; both the full settings window and the menu-bar popover bind directly to it, and every monitor reads it on each tick so flipping a switch takes effect on the next frame.

The largest piece is the UI: a 1180×808 dark, glass-card SwiftUI settings window (`SettingsView`) with a sidebar — Home, the five feature panes, Calibration, Live Preview, and Heatmap — each carrying its own live preview mock so you can see what a setting does before applying it. The menu-bar icon opens a compact popover (`ControlPanelView`) with quick toggles, the live camera preview, and a calibrate button.

## Requirements

- macOS 13+ (Continuity and external-camera enumeration use macOS 14+ APIs when available)
- Xcode 15+
- A front-facing camera

## Build & run

```bash
open swift/Peaky/Peaky.xcodeproj
```

Set your signing team in *Signing & Capabilities* on first run, then ⌘R. Grant Camera access when prompted. Eye tracking ships **off** — turn it on from the settings window or the menu-bar popover, then run the 9-point calibration once before the highlight will track properly. After that the app lives in the menu bar; the status item opens a popover with live toggles and a camera preview, and the full settings app is always one click away.

## Permissions

- **Camera** — required, prompts on first launch via `NSCameraUsageDescription`
- `CGWindowListCopyWindowInfo` returns visible window geometry without prompting — no Accessibility entitlement needed
- The app is **not** sandboxed (`com.apple.security.app-sandbox` is `false`) so it can post global media keys and warp the cursor system-wide

## Privacy

Everything is on-device. The camera feed is processed frame-by-frame by Apple's Vision framework and never recorded, uploaded, or sent anywhere — there is no network code, no cloud, no third-party SDK. The only things written to disk are local preferences (`UserDefaults`), the gaze heatmap, and per-window warp targets, all under Application Support. The only outputs that leave the app are system media-key events and the on-screen overlay.

## Status

A graphics-and-input exploration that ended up doing real work. The eye-tracking pipeline is Vision-only and runs on-device with no cloud calls or third-party SDK; calibration quality is fine for "which window am I looking at" but not pixel-precise gaze fixation. The look-away, presence, and privacy monitors are wired to real face/landmark signals and trigger real system actions (media keys, screen mask). What this is *not*: a research-grade eye tracker or anything you should ship to non-technical users without more hardening. It's a working demo of how far you can push macOS native graphics + Vision face landmarks without writing a single line of CoreML or shipping a model.

## License

MIT — see [LICENSE](LICENSE).
