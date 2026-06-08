import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayController?
    private var timer: Timer?
    private let pollHz: Double = 30

    // Dwell-to-commit: only switch the highlighted window after the gaze
    // has stayed on it (or off everything) for at least the user-configured
    // dwell time. Absorbs blinks and saccades — short hops to neighbouring
    // windows are ignored if the gaze comes back before the timer elapses.
    private var candidatePid: pid_t?
    private var candidateSince: CFTimeInterval = 0
    private var committedPid: pid_t?

    private var calibrator: Calibrator?
    /// Tracking-toggle state to restore once a calibration session ends.
    /// We force the camera on for calibration; if the user had it off, we
    /// switch it back off when the session finishes or is cancelled.
    private var trackingWasEnabledBeforeCalibration: Bool?
    private var statusBar: StatusBarController?
    private var onboarding: OnboardingWindow?
    private let attention = AttentionMonitor()
    private let privacy = PrivacyMonitor()
    private let presence = PresenceMonitor()
    private var warp: WarpManager?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Build the native menu bar. main.swift runs the app with a .regular
        // activation policy (Dock icon + top menu bar), but never installs a
        // main menu, so macOS shows no Quit item and ⌘Q does nothing. Install
        // a standard application menu so the app can be quit the normal way.
        setupMainMenu()

        overlay = OverlayController()
        overlay?.show()

        warp = WarpManager()

        statusBar = StatusBarController(onRecalibrate: { [weak self] in
            self?.startCalibration()
        })

        onboarding = OnboardingWindow(
            onCalibrate: { [weak self] in self?.startCalibration() },
            onCancelCalibration: { [weak self] in self?.cancelCalibration() }
        )
        onboarding?.show()

        if ProcessInfo.processInfo.environment["GAZE_CALIBRATE"] == "1" {
            startCalibration()
        }

        // Apply the persisted master toggle synchronously so the camera
        // doesn't power on for a tick before the sink fires.
        applyTrackingState(AppSettings.shared.trackingEnabled)

        // React to the user flipping the master toggle. dropFirst skips
        // the published initial value (already handled above), so the
        // sink only runs on actual changes.
        AppSettings.shared.$trackingEnabled
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.applyTrackingState(enabled)
            }
            .store(in: &cancellables)

        // Hot-swap the camera when the user picks a different device in
        // the sidebar picker. dropFirst skips the published initial value
        // so we don't reconfigure the session at launch.
        AppSettings.shared.$selectedCameraUniqueID
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] id in
                self?.cameraSwitchSink(id: id)
            }
            .store(in: &cancellables)

        let interval = 1.0 / pollHz
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Install a minimal but standard macOS main menu. The first submenu is
    /// always treated as the application menu by AppKit regardless of its
    /// title, so its bold heading shows the app name automatically; we only
    /// have to spell out the item titles. Quit (⌘Q) maps to the system
    /// terminate: action.
    private func setupMainMenu() {
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? ProcessInfo.processInfo.processName

        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "About \(appName)",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Hide \(appName)",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthers = appMenu.addItem(
            withTitle: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(
            withTitle: "Show All",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Quit \(appName)",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu

        NSApp.mainMenu = mainMenu
    }

    private func cameraSwitchSink(id: String?) {
        GazeProvider.shared.visionSource?.switchCamera(uniqueID: id)
    }

    private func applyTrackingState(_ enabled: Bool) {
        NSLog("AppDelegate: applyTrackingState(%@)", enabled ? "true" : "false")
        let vision = GazeProvider.shared.visionSource
        if enabled {
            vision?.startCapture()
        } else {
            vision?.stopCapture()
            // Drop any in-flight highlight + dwell state so the overlay
            // doesn't latch the last window the user looked at.
            committedPid = nil
            candidatePid = nil
            overlay?.clear()
            overlay?.showDebugGaze(nil)
            overlay?.setPresenceAbsent(false)
            overlay?.setPrivacy(active: false)
        }
    }

    private func startCalibration() {
        guard calibrator == nil, let screen = NSScreen.main else { return }

        // Calibration is impossible without the camera streaming gaze
        // samples. Force the master toggle on (remembering the previous
        // state so we can restore it once we're done).
        trackingWasEnabledBeforeCalibration = AppSettings.shared.trackingEnabled
        if !AppSettings.shared.trackingEnabled {
            AppSettings.shared.trackingEnabled = true
        }

        let cal = Calibrator(screen: screen.frame)
        AppSettings.shared.calibrationActive = true
        AppSettings.shared.calibrationCurrentStep = 0

        // Slight delay before showing the first dot — gives the camera
        // session a moment to spin up and the user a beat to focus.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            cal.start()
        }
        calibrator = cal
    }

    /// Abort an in-flight calibration. Drops the calibrator so the tick
    /// loop falls back to the regular pipeline, clears the on-screen target,
    /// and restores the previous tracking state.
    private func cancelCalibration() {
        guard calibrator != nil else { return }
        NSLog("Calibration cancelled by user")
        calibrator = nil
        overlay?.showCalibrationTarget(nil)
        AppSettings.shared.calibrationActive = false
        AppSettings.shared.calibrationCurrentStep = 0
        if let prior = trackingWasEnabledBeforeCalibration, prior == false {
            AppSettings.shared.trackingEnabled = false
        }
        trackingWasEnabledBeforeCalibration = nil
    }

    private func tick() {
        if let cal = calibrator {
            runCalibrationStep(cal)
            return
        }

        // Master toggle is off — skip the entire pipeline. The capture
        // session is already stopped via applyTrackingState; this guard
        // also prevents look-away/presence/privacy from acting on stale
        // data while tracking is disabled.
        guard AppSettings.shared.trackingEnabled else {
            return
        }

        // Privacy peek check runs first — when active it suppresses all
        // other overlay visuals, so no point computing them.
        if privacy.tick() {
            overlay?.setPrivacy(active: privacy.isPeeking)
        }
        if privacy.isPeeking {
            return
        }

        // Look-away pauses media; presence handles the longer-term wilt.
        attention.tick()
        if presence.tick() {
            overlay?.setPresenceAbsent(presence.isAbsent)
        }

        // No real gaze (no face / eyes closed / camera off) → no highlight,
        // no debug dot, no heatmap sample. We never fall back to the mouse.
        guard let gazeScreen = GazeProvider.shared.currentGaze() else {
            overlay?.showDebugGaze(nil)
            if committedPid != nil {
                committedPid = nil
                candidatePid = nil
                overlay?.clear()
            }
            return
        }
        let gazeCG = ScreenCoords.toCG(gazeScreen)

        overlay?.showDebugGaze(gazeScreen)
        HeatmapRecorder.shared.record(gaze: gazeScreen)

        guard AppSettings.shared.highlightEnabled else {
            if committedPid != nil {
                committedPid = nil
                candidatePid = nil
                overlay?.clear()
            }
            return
        }

        var target = WindowFinder.topmostWindow(at: gazeCG)

        // "Skip background windows": only highlight if the window's owner
        // app is the frontmost one — otherwise pretend there's no target.
        if AppSettings.shared.onlyHighlightWhenFocused {
            let frontPid = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if let t = target, t.pid != frontPid {
                target = nil
            }
        }

        let newPid = target?.pid

        if newPid != candidatePid {
            candidatePid = newPid
            candidateSince = CACurrentMediaTime()
        }

        if newPid == committedPid {
            if let target {
                overlay?.highlight(cgRect: target.bounds)
            }
            return
        }

        let dwelled = CACurrentMediaTime() - candidateSince
            >= AppSettings.shared.dwellTime
        guard dwelled else { return }

        committedPid = newPid
        if let target {
            overlay?.highlight(cgRect: target.bounds)
        } else {
            overlay?.clear()
        }
    }

    private func runCalibrationStep(_ cal: Calibrator) {
        // While calibrating, suppress the regular highlight + debug dot.
        overlay?.clear()
        overlay?.showDebugGaze(nil)
        let vision = GazeProvider.shared.visionSource

        if let raw = vision?.currentRawOffset() {
            cal.ingest(offset: raw)
        }

        let finished = cal.tick()

        overlay?.showCalibrationTarget(
            cal.currentTarget,
            progress: cal.phaseProgress,
            collecting: cal.phase == .collecting
        )

        if AppSettings.shared.calibrationCurrentStep != cal.currentStepIndex {
            AppSettings.shared.calibrationCurrentStep = cal.currentStepIndex
        }

        if finished {
            if let transform = cal.transform {
                vision?.transform = transform
                AppSettings.shared.calibrationScore = cal.quality
                AppSettings.shared.calibrationLastDate = Date()
                NSLog("Calibration applied — switching to fitted transform")
            } else {
                AppSettings.shared.calibrationScore = nil
                NSLog("Calibration produced no transform — keeping heuristic")
            }
            calibrator = nil
            overlay?.showCalibrationTarget(nil)
            AppSettings.shared.calibrationActive = false
            AppSettings.shared.calibrationCurrentStep = 0
            if let prior = trackingWasEnabledBeforeCalibration, prior == false {
                AppSettings.shared.trackingEnabled = false
            }
            trackingWasEnabledBeforeCalibration = nil
        }
    }
}
