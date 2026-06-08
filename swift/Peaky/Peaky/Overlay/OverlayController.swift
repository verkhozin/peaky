import AppKit
import CoreImage
import Combine
import QuartzCore

final class OverlayController {
    private let window: NSWindow
    private let view: HighlightView
    private let screenFrame: CGRect
    // All three mask layers live inside one container. The fade animates the
    // container's composite opacity once, instead of animating each layer (and,
    // crucially, instead of animating the NSVisualEffectView's own alpha, which
    // makes the system re-render the behind-window blur every frame and looks
    // stepped). Here the blur is rendered once at full strength and the already-
    // composited result is faded — smooth on any hardware.
    private let privacyMaskContainer: NSView
    private let privacyEffectView: NSVisualEffectView
    private let privacyBlackoutView: NSView
    private let privacyDimView: NSView
    private let privacyWarning: PrivacyWarningView
    private var privacyActive: Bool = false
    private var warningVisible: Bool = false
    private var privacySettingsCancellable: AnyCancellable?

    init() {
        let screen = NSScreen.main ?? NSScreen.screens.first!
        screenFrame = screen.frame

        window = NSWindow(
            contentRect: screenFrame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        window.ignoresMouseEvents = true
        window.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]
        window.hasShadow = false

        let viewBounds = NSRect(origin: .zero, size: screenFrame.size)
        view = HighlightView(frame: viewBounds)

        // Container for the whole mask. Its composite opacity is what fades;
        // it starts hidden and at zero opacity.
        privacyMaskContainer = NSView(frame: viewBounds)
        privacyMaskContainer.wantsLayer = true
        privacyMaskContainer.layer?.opacity = 0
        privacyMaskContainer.isHidden = true
        privacyMaskContainer.autoresizingMask = [.width, .height]

        let maskBounds = NSRect(origin: .zero, size: screenFrame.size)

        // Real screen-content blur for the privacy mode. .behindWindow
        // tells AppKit to blur whatever pixels are visible underneath our
        // overlay window — the desktop and other apps.
        privacyEffectView = NSVisualEffectView(frame: maskBounds)
        privacyEffectView.material = .fullScreenUI
        privacyEffectView.blendingMode = .behindWindow
        privacyEffectView.state = .active
        privacyEffectView.isHidden = true
        privacyEffectView.autoresizingMask = [.width, .height]
        privacyMaskContainer.addSubview(privacyEffectView)

        // Solid blackout layer used when the user picks the Blackout style.
        // Sits in the same z-position as the blur view; only one of the two
        // is visible at a time.
        privacyBlackoutView = NSView(frame: maskBounds)
        privacyBlackoutView.wantsLayer = true
        privacyBlackoutView.layer?.backgroundColor = NSColor.black.cgColor
        privacyBlackoutView.isHidden = true
        privacyBlackoutView.autoresizingMask = [.width, .height]
        privacyMaskContainer.addSubview(privacyBlackoutView)

        // Dim layer that scales with intensity. Sits on top of the blur (or
        // replaces it for blackout) so the user can dial how opaque the
        // privacy mask feels.
        privacyDimView = NSView(frame: maskBounds)
        privacyDimView.wantsLayer = true
        privacyDimView.layer?.backgroundColor = NSColor.black.cgColor
        privacyDimView.isHidden = true
        privacyDimView.autoresizingMask = [.width, .height]
        privacyMaskContainer.addSubview(privacyDimView)

        view.addSubview(privacyMaskContainer)

        // Warning text — its own quick entrance, layered above the mask.
        privacyWarning = PrivacyWarningView(frame: viewBounds)
        privacyWarning.isHidden = true
        privacyWarning.autoresizingMask = [.width, .height]
        view.addSubview(privacyWarning)

        window.contentView = view

        // Re-apply the privacy mask whenever any setting changes, so dragging
        // the intensity slider or flipping the style updates the screen live.
        privacySettingsCancellable = AppSettings.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.applyPrivacyAppearance()
            }
    }

    func show() {
        window.orderFrontRegardless()
    }

    func highlight(cgRect: CGRect) {
        let screenRect = ScreenCoords.fromCG(cgRect)
        let viewRect = CGRect(
            x: screenRect.origin.x - screenFrame.origin.x,
            y: screenRect.origin.y - screenFrame.origin.y,
            width: screenRect.width,
            height: screenRect.height
        )
        view.target = viewRect
    }

    func clear() {
        view.target = nil
    }

    func showDebugGaze(_ screenPoint: CGPoint?) {
        if let p = screenPoint {
            view.gazePoint = CGPoint(
                x: p.x - screenFrame.origin.x,
                y: p.y - screenFrame.origin.y
            )
        } else {
            view.gazePoint = nil
        }
        view.needsDisplay = true
    }

    func showCalibrationTarget(_ screenPoint: CGPoint?, progress: CGFloat = 0, collecting: Bool = false) {
        if let p = screenPoint {
            view.calibrationTarget = CGPoint(
                x: p.x - screenFrame.origin.x,
                y: p.y - screenFrame.origin.y
            )
        } else {
            view.calibrationTarget = nil
        }
        view.calibrationProgress = progress
        view.calibrationCollecting = collecting
        view.needsDisplay = true
    }

    func setPresenceAbsent(_ absent: Bool) {
        view.setPresenceAbsent(absent)
    }

    func setPrivacy(active: Bool) {
        guard active != privacyActive else { return }
        privacyActive = active
        view.privacyActive = active

        if active {
            // Configure which mask layer participates and its intensity, then
            // fade the container in so the screen frosts over gently instead of
            // snapping to a hard blur.
            applyPrivacyAppearance()
            fadeMask(toVisible: true)
        } else {
            fadeMask(toVisible: false)
            if warningVisible {
                privacyWarning.playOut()
                warningVisible = false
            }
        }
        view.needsDisplay = true
    }

    /// Apply the current Privacy Peek settings to the mask layers. Called both
    /// on activation and whenever the user tweaks the controls in the settings
    /// pane. Owns *which* layer is shown and its intensity; the fade in/out is
    /// driven separately by `setPrivacy` on the container.
    private func applyPrivacyAppearance() {
        let settings = AppSettings.shared
        let style = settings.privacyMaskStyle
        let intensity = settings.privacyMaskIntensity

        guard privacyActive else {
            if warningVisible {
                privacyWarning.playOut()
                warningVisible = false
            }
            return
        }

        switch style {
        case .blur:
            privacyEffectView.isHidden = false
            privacyDimView.isHidden = false
            privacyBlackoutView.isHidden = true
            // Subtle dim on top of the blur so intensity has a visible effect
            // even with a fixed-radius system blur.
            privacyDimView.layer?.backgroundColor = NSColor.black
                .withAlphaComponent(0.05 + 0.40 * intensity).cgColor
        case .blackout:
            privacyEffectView.isHidden = true
            privacyDimView.isHidden = true
            privacyBlackoutView.isHidden = false
            privacyBlackoutView.layer?.backgroundColor = NSColor.black
                .withAlphaComponent(0.55 + 0.45 * intensity).cgColor
        }

        if settings.privacyShowWarning {
            if !warningVisible {
                privacyWarning.playIn()
                warningVisible = true
            }
        } else if warningVisible {
            privacyWarning.playOut()
            warningVisible = false
        }
    }

    /// Fade the mask container in or out by animating its composite opacity —
    /// one Core Animation on the already-rendered blur, which the render server
    /// interpolates smoothly. Duration is user-configurable; 0 means instant.
    private func fadeMask(toVisible: Bool) {
        guard let maskLayer = privacyMaskContainer.layer else { return }
        let duration = CFTimeInterval(max(0, AppSettings.shared.privacyMaskFadeDuration))
        let target: Float = toVisible ? 1 : 0

        if toVisible { privacyMaskContainer.isHidden = false }

        // Instant path — no animation requested.
        if duration < 0.01 {
            maskLayer.removeAnimation(forKey: "maskFade")
            maskLayer.opacity = target
            if !toVisible { privacyMaskContainer.isHidden = true }
            return
        }

        let from = maskLayer.presentation()?.opacity ?? maskLayer.opacity

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self else { return }
            // Only hide if this was a fade-out and privacy is still off — a
            // rapid re-activation mid-fade must not be hidden by a stale block.
            if !toVisible && !self.privacyActive {
                self.privacyMaskContainer.isHidden = true
            }
        }
        maskLayer.opacity = target          // model value the animation settles on
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = from
        anim.toValue = target
        anim.duration = duration
        anim.timingFunction = CAMediaTimingFunction(name: toVisible ? .easeOut : .easeIn)
        maskLayer.add(anim, forKey: "maskFade")
        CATransaction.commit()
    }
}

/// Privacy warning text. The whole phrase appears as one block with a quick,
/// restrained entrance — a gentle fade paired with a small scale settle — the
/// way a system alert materializes. No per-character theatrics.
final class PrivacyWarningView: NSView {
    private let message = "👁  someone's peeking"
    private let font = NSFont.systemFont(ofSize: 64, weight: .bold)
    private let textLayer = CATextLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false
        configureTextLayer()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        textLayer.contentsScale = window?.backingScaleFactor ?? 2
    }

    override func layout() {
        super.layout()
        layoutTextLayer()
    }

    private func configureTextLayer() {
        textLayer.string = message
        textLayer.font = font
        textLayer.fontSize = font.pointSize
        textLayer.foregroundColor = NSColor.white.cgColor
        textLayer.alignmentMode = .center
        textLayer.contentsScale = 2
        textLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        textLayer.opacity = 0
        layer?.addSublayer(textLayer)
        layoutTextLayer()
    }

    private func layoutTextLayer() {
        let size = (message as NSString).size(withAttributes: [.font: font])
        textLayer.bounds = CGRect(
            x: 0, y: 0,
            width: ceil(size.width) + 8,
            height: ceil(size.height) + 8
        )
        textLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    /// Fade in with a small scale settle — quick and calm.
    func playIn() {
        isHidden = false
        layoutTextLayer()
        textLayer.removeAnimation(forKey: "out")

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.94
        scale.toValue = 1.0

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0
        opacity.toValue = 1

        let group = CAAnimationGroup()
        group.animations = [scale, opacity]
        group.duration = 0.3
        group.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)
        group.fillMode = .backwards

        textLayer.opacity = 1
        textLayer.transform = CATransform3DIdentity
        textLayer.add(group, forKey: "in")
    }

    /// Fade out with a hair of scale-down so it dissolves rather than blinking off.
    func playOut() {
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.isHidden = true
        }

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = textLayer.presentation()?.opacity ?? 1
        opacity.toValue = 0

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1.0
        scale.toValue = 0.98

        let group = CAAnimationGroup()
        group.animations = [opacity, scale]
        group.duration = 0.2
        group.timingFunction = CAMediaTimingFunction(name: .easeIn)
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        textLayer.opacity = 0
        textLayer.add(group, forKey: "out")
        CATransaction.commit()
    }
}

final class HighlightView: NSView {
    var target: CGRect? {
        didSet {
            guard target != oldValue else { return }
            if let t = target {
                displayedRect = t
                // Restart from zero so every new target plays the full
                // spotlight reveal, even when switching between windows.
                alphaVisibility = 0
                blurVisibility = 0
                beginAnimation(toVisible: true)
            } else {
                beginAnimation(toVisible: false)
            }
        }
    }

    // Debug dot showing where the program thinks the user is looking.
    // Drawn unconditionally so it stays visible even when no window is highlighted.
    var gazePoint: CGPoint?

    // Calibration UI: shown when running the 9-point calibration.
    var calibrationTarget: CGPoint?
    var calibrationProgress: CGFloat = 0
    var calibrationCollecting: Bool = false

    // Privacy mode: shoulder-surfer detected — frosted screen + warning.
    var privacyActive: Bool = false

    // Presence wilt/bloom — animated by an internal timer.
    private var presenceFadeCurrent: CGFloat = 0
    private var presenceFadeFrom: CGFloat = 0
    private var presenceFadeTo: CGFloat = 0
    private var presenceAnimStart: CFTimeInterval = 0
    private var presenceAnimDuration: CFTimeInterval = 1.5
    private var presenceAnimBlooming: Bool = false
    private var presenceTimer: Timer?

    private let bloomDuration: CFTimeInterval = 0.7

    func setPresenceAbsent(_ absent: Bool) {
        let target: CGFloat = absent ? 1 : 0
        if abs(target - presenceFadeTo) < 0.001 { return }

        presenceFadeFrom = presenceFadeCurrent
        presenceFadeTo = target
        presenceAnimStart = CACurrentMediaTime()
        presenceAnimBlooming = !absent && presenceFadeFrom > 0.01
        let wiltDuration = AppSettings.shared.presenceWiltDuration
        presenceAnimDuration = absent ? wiltDuration : bloomDuration

        presenceTimer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tickPresence()
        }
        RunLoop.main.add(t, forMode: .common)
        presenceTimer = t
        tickPresence()
    }

    private func tickPresence() {
        let elapsed = CACurrentMediaTime() - presenceAnimStart
        let raw = min(max(CGFloat(elapsed / presenceAnimDuration), 0), 1)
        let eased = presenceAnimBlooming ? easeOutQuint(raw) : easeInOutCubic(raw)
        presenceFadeCurrent = presenceFadeFrom + (presenceFadeTo - presenceFadeFrom) * eased

        needsDisplay = true

        if raw >= 1 {
            presenceFadeCurrent = presenceFadeTo
            presenceTimer?.invalidate()
            presenceTimer = nil
            presenceAnimBlooming = false
            needsDisplay = true
        }
    }

    private func easeInOutCubic(_ t: CGFloat) -> CGFloat {
        if t < 0.5 { return 4 * t * t * t }
        let p = -2 * t + 2
        return 1 - (p * p * p) / 2
    }

    private let cornerRadius: CGFloat = 12
    // Single thick source line that is gaussian-blurred into the visible
    // gradient. The source is wider than the blur radius so its center
    // stays solid while only its edges fade — that gives a visible line
    // and a smooth outward falloff in one element, no seam.
    private let haloLineWidth: CGFloat = 18
    private let blurRadius: CGFloat = 12
    // Stroke centerline sits 1 px inside the window edge. The clip cuts
    // away everything further inward, so the inner edge of the highlight
    // is sharp at the window border while the outer side fades smoothly.
    private let innerOverlap: CGFloat = 1

    // Spotlight reveal: alpha settles fairly quickly so the line is
    // visible early, while blur takes much longer — the highlight
    // keeps gently spreading outward long after the body is opaque.
    private let appearAlphaDuration: CFTimeInterval = 0.55
    private let appearBlurDuration: CFTimeInterval = 1.20
    // Exit is just an opacity fade — blur is held in place.
    private let exitDuration: CFTimeInterval = 0.30

    private var alphaVisibility: CGFloat = 0
    private var blurVisibility: CGFloat = 0
    private var exitStartAlpha: CGFloat = 0
    private var fadingIn = true
    private var animationStart: CFTimeInterval = 0
    private var animTimer: Timer?
    private var displayedRect: CGRect?

    private let ciContext = CIContext(options: nil)
    private var settingsCancellable: AnyCancellable?

    override var isFlipped: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, settingsCancellable == nil {
            settingsCancellable = AppSettings.shared.objectWillChange
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    self?.needsDisplay = true
                }
        }
    }

    private func beginAnimation(toVisible: Bool) {
        fadingIn = toVisible
        if !toVisible {
            exitStartAlpha = alphaVisibility
        }
        animationStart = CACurrentMediaTime()

        animTimer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tickAnimation()
        }
        RunLoop.main.add(t, forMode: .common)
        animTimer = t
        tickAnimation()
    }

    private func tickAnimation() {
        let elapsed = CACurrentMediaTime() - animationStart

        if fadingIn {
            // Alpha and blur run on independent timelines from the same
            // start moment; blur lags well behind so the spread keeps
            // unfolding after the line is already fully visible.
            let alphaRaw = min(max(CGFloat(elapsed / appearAlphaDuration), 0), 1)
            let blurRaw = min(max(CGFloat(elapsed / appearBlurDuration), 0), 1)
            alphaVisibility = easeOutCubic(alphaRaw)
            blurVisibility = easeOutQuint(blurRaw)

            needsDisplay = true

            if alphaRaw >= 1 && blurRaw >= 1 {
                animTimer?.invalidate()
                animTimer = nil
            }
        } else {
            let raw = min(max(CGFloat(elapsed / exitDuration), 0), 1)
            alphaVisibility = exitStartAlpha * (1 - easeOutCubic(raw))
            // blurVisibility is intentionally frozen during exit — only
            // opacity animates on the way out, as requested.

            needsDisplay = true

            if raw >= 1 {
                animTimer?.invalidate()
                animTimer = nil
                displayedRect = nil
                alphaVisibility = 0
                blurVisibility = 0
                needsDisplay = true
            }
        }
    }

    private func easeOutCubic(_ t: CGFloat) -> CGFloat {
        let p = 1 - t
        return 1 - p * p * p
    }

    private func easeOutQuint(_ t: CGFloat) -> CGFloat {
        let p = 1 - t
        return 1 - p * p * p * p * p
    }

    override func draw(_ dirtyRect: NSRect) {
        let calibrating = calibrationTarget != nil

        if privacyActive {
            // The actual blur + warning text are subviews handled by
            // OverlayController; the custom drawing in this view is hidden
            // behind them so we skip it entirely.
            return
        }

        if calibrating {
            NSColor.black.withAlphaComponent(0.55).setFill()
            bounds.fill()
        } else if let rect = displayedRect, alphaVisibility > 0.001 {
            let clip = NSBezierPath(rect: bounds)
            clip.append(NSBezierPath(
                roundedRect: rect.insetBy(dx: innerOverlap, dy: innerOverlap),
                xRadius: max(cornerRadius - innerOverlap, 0),
                yRadius: max(cornerRadius - innerOverlap, 0)
            ))
            clip.windingRule = .evenOdd

            NSGraphicsContext.saveGraphicsState()
            clip.addClip()
            drawHalo(around: rect)
            NSGraphicsContext.restoreGraphicsState()
        }

        if presenceFadeCurrent > 0.001 {
            drawPresence()
        }

        if let p = calibrationTarget {
            drawCalibrationTarget(at: p)
        }

        if let p = gazePoint, AppSettings.shared.showDebugDot {
            drawDebugDot(at: p)
        }
    }

    private func drawPresence() {
        // Cool, slightly desaturated dark — meant to feel like the screen
        // has "gone cold" rather than just been dimmed.
        let baseColor = NSColor(deviceRed: 0.04, green: 0.06, blue: 0.10, alpha: 1)
        let maxAlpha = CGFloat(AppSettings.shared.presenceWiltDepth)
        let alpha = presenceFadeCurrent * maxAlpha

        if presenceAnimBlooming {
            // Bloom: the dim "shrinks" toward the corners as a circle of
            // colour expands from the centre. Same dim color, but punched
            // out by a growing oval mask.
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let progress = 1 - presenceFadeCurrent
            let maxR = sqrt(bounds.width * bounds.width + bounds.height * bounds.height) / 2
            let radius = progress * maxR * 1.15

            let outside = NSBezierPath(rect: bounds)
            outside.append(NSBezierPath(ovalIn: CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )))
            outside.windingRule = .evenOdd

            baseColor.withAlphaComponent(alpha).setFill()
            outside.fill()

            // Soft edge on the bloom circle so the colour return doesn't
            // have a hard ring.
            let circle = NSBezierPath(ovalIn: CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            let edgeGradient = NSGradient(
                colors: [
                    baseColor.withAlphaComponent(0),
                    baseColor.withAlphaComponent(alpha)
                ],
                atLocations: [0.75, 1.0],
                colorSpace: NSColorSpace.sRGB
            )
            edgeGradient?.draw(in: circle, relativeCenterPosition: .zero)
        } else {
            baseColor.withAlphaComponent(alpha).setFill()
            bounds.fill()
        }
    }

    private func drawCalibrationTarget(at point: CGPoint) {
        // Outer pulsing ring — scales with phase progress.
        let outerRadius: CGFloat = 28 + 18 * calibrationProgress
        let outer = NSBezierPath(ovalIn: CGRect(
            x: point.x - outerRadius,
            y: point.y - outerRadius,
            width: outerRadius * 2,
            height: outerRadius * 2
        ))
        let ringColor = calibrationCollecting
            ? NSColor.systemGreen.withAlphaComponent(0.55)
            : NSColor.white.withAlphaComponent(0.45)
        ringColor.setStroke()
        outer.lineWidth = 3
        outer.stroke()

        // Solid central dot — the actual fixation point.
        let inner: CGFloat = 8
        let dot = NSBezierPath(ovalIn: CGRect(
            x: point.x - inner,
            y: point.y - inner,
            width: inner * 2,
            height: inner * 2
        ))
        NSColor.white.setFill()
        dot.fill()
        NSColor.systemRed.setStroke()
        dot.lineWidth = 2
        dot.stroke()
    }

    private func drawDebugDot(at point: CGPoint) {
        let radius: CGFloat = 14

        let outerHalo = NSBezierPath(ovalIn: CGRect(
            x: point.x - radius - 6,
            y: point.y - radius - 6,
            width: (radius + 6) * 2,
            height: (radius + 6) * 2
        ))
        NSColor.black.withAlphaComponent(0.35).setFill()
        outerHalo.fill()

        let dot = NSBezierPath(ovalIn: CGRect(
            x: point.x - radius,
            y: point.y - radius,
            width: radius * 2,
            height: radius * 2
        ))
        NSColor.systemRed.setFill()
        dot.fill()

        NSColor.white.setStroke()
        dot.lineWidth = 2.5
        dot.stroke()
    }

    private func drawHalo(around rect: CGRect) {
        let currentBlur = blurRadius * blurVisibility

        // Off-screen image just big enough to fit the window plus blur falloff.
        let pad = blurRadius * 3 + haloLineWidth
        let imgRect = rect.insetBy(dx: -pad, dy: -pad)
        let imgSize = NSSize(
            width: max(imgRect.width, 1),
            height: max(imgRect.height, 1)
        )

        let source = NSImage(size: imgSize)
        source.lockFocus()
        let xform = NSAffineTransform()
        xform.translateX(by: -imgRect.origin.x, yBy: -imgRect.origin.y)
        xform.concat()

        let haloPath = NSBezierPath(
            roundedRect: rect.insetBy(dx: innerOverlap, dy: innerOverlap),
            xRadius: max(cornerRadius - innerOverlap, 0),
            yRadius: max(cornerRadius - innerOverlap, 0)
        )
        haloPath.lineWidth = haloLineWidth
        AppSettings.shared.highlightNSColor.setStroke()
        haloPath.stroke()
        source.unlockFocus()

        guard let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let inputCI = CIImage(cgImage: cg)
        let blur = CIFilter(name: "CIGaussianBlur")
        blur?.setValue(inputCI.clampedToExtent(), forKey: kCIInputImageKey)
        blur?.setValue(currentBlur, forKey: kCIInputRadiusKey)
        guard
            let outputCI = blur?.outputImage?.cropped(to: inputCI.extent),
            let outCG = ciContext.createCGImage(outputCI, from: inputCI.extent)
        else { return }
        let blurred = NSImage(cgImage: outCG, size: imgSize)

        blurred.draw(
            at: imgRect.origin,
            from: NSRect(origin: .zero, size: imgSize),
            operation: .sourceOver,
            fraction: alphaVisibility
        )
    }

}
