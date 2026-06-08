import AppKit
import QuartzCore
import simd

struct AffineGazeTransform {
    // screen.x = a*off.x + b*off.y + c
    // screen.y = d*off.x + e*off.y + f
    let a: CGFloat
    let b: CGFloat
    let c: CGFloat
    let d: CGFloat
    let e: CGFloat
    let f: CGFloat

    func apply(_ offset: CGPoint) -> CGPoint {
        CGPoint(
            x: a * offset.x + b * offset.y + c,
            y: d * offset.x + e * offset.y + f
        )
    }

    /// Least-squares fit through 2D pairs. Needs at least 3 non-collinear
    /// samples; 9 from a calibration grid is well-conditioned.
    static func fit(_ pairs: [(off: CGPoint, screen: CGPoint)]) -> AffineGazeTransform? {
        guard pairs.count >= 3 else { return nil }

        var xtx = simd_double3x3(0)
        var xtyX = simd_double3(0, 0, 0)
        var xtyY = simd_double3(0, 0, 0)

        for pair in pairs {
            let row = simd_double3(Double(pair.off.x), Double(pair.off.y), 1)
            xtx += outerProduct(row, row)
            xtyX += row * Double(pair.screen.x)
            xtyY += row * Double(pair.screen.y)
        }

        let determinant = xtx.determinant
        guard abs(determinant) > 1e-9 else { return nil }
        let inv = xtx.inverse
        let bx = inv * xtyX
        let by = inv * xtyY

        return AffineGazeTransform(
            a: CGFloat(bx[0]), b: CGFloat(bx[1]), c: CGFloat(bx[2]),
            d: CGFloat(by[0]), e: CGFloat(by[1]), f: CGFloat(by[2])
        )
    }

    private static func outerProduct(_ a: simd_double3, _ b: simd_double3) -> simd_double3x3 {
        simd_double3x3(columns: (
            simd_double3(a[0] * b[0], a[1] * b[0], a[2] * b[0]),
            simd_double3(a[0] * b[1], a[1] * b[1], a[2] * b[1]),
            simd_double3(a[0] * b[2], a[1] * b[2], a[2] * b[2])
        ))
    }
}

final class Calibrator {
    enum Phase {
        case idle
        case settling   // dot just appeared, give the user a moment to fixate
        case collecting // accumulating offset samples
        case done
    }

    private(set) var phase: Phase = .idle
    private(set) var currentStepIndex: Int = 0
    private(set) var transform: AffineGazeTransform?
    /// Quality score in 0..1, higher is better. nil if fit failed.
    private(set) var quality: Double?

    let targets: [CGPoint]
    private let screenSize: CGSize

    private var phaseStart: CFTimeInterval = 0
    private var samples: [CGPoint] = []
    private var collected: [(off: CGPoint, screen: CGPoint)] = []

    private let settleDuration: CFTimeInterval = 0.7
    private let collectDuration: CFTimeInterval = 1.2

    init(screen: CGRect) {
        let inset: CGFloat = 0.10
        let usable = screen.insetBy(dx: screen.width * inset, dy: screen.height * inset)
        var pts: [CGPoint] = []
        for row in 0..<3 {
            for col in 0..<3 {
                let xt = CGFloat(col) / 2.0
                let yt = CGFloat(row) / 2.0
                pts.append(CGPoint(
                    x: usable.minX + usable.width * xt,
                    y: usable.maxY - usable.height * yt
                ))
            }
        }
        self.targets = pts
        self.screenSize = screen.size
    }

    func start() {
        phase = .settling
        currentStepIndex = 0
        phaseStart = CACurrentMediaTime()
        samples = []
        collected = []
        transform = nil
        NSLog("Calibrator started — %d targets", targets.count)
    }

    var currentTarget: CGPoint? {
        guard phase != .idle, phase != .done, currentStepIndex < targets.count else {
            return nil
        }
        return targets[currentStepIndex]
    }

    /// 0..1 progress within the current phase; useful for visual feedback.
    var phaseProgress: CGFloat {
        let now = CACurrentMediaTime()
        let elapsed = now - phaseStart
        switch phase {
        case .settling:
            return CGFloat(min(elapsed / settleDuration, 1.0))
        case .collecting:
            return CGFloat(min(elapsed / collectDuration, 1.0))
        default:
            return 0
        }
    }

    /// Add an offset sample if currently collecting.
    func ingest(offset: CGPoint) {
        guard phase == .collecting else { return }
        samples.append(offset)
    }

    /// Drive the state machine. Returns true on the tick that completes
    /// calibration and produces a transform.
    @discardableResult
    func tick() -> Bool {
        guard phase == .settling || phase == .collecting else { return false }
        let now = CACurrentMediaTime()
        let elapsed = now - phaseStart

        switch phase {
        case .settling:
            if elapsed >= settleDuration {
                phase = .collecting
                phaseStart = now
                samples = []
            }
            return false

        case .collecting:
            if elapsed >= collectDuration {
                if !samples.isEmpty {
                    let n = CGFloat(samples.count)
                    let sum = samples.reduce(CGPoint.zero) {
                        CGPoint(x: $0.x + $1.x, y: $0.y + $1.y)
                    }
                    let avg = CGPoint(x: sum.x / n, y: sum.y / n)
                    collected.append((off: avg, screen: targets[currentStepIndex]))
                    NSLog("Calibrator step %d: %d samples, avg offset=(%.3f, %.3f) → screen=(%.0f, %.0f)",
                          currentStepIndex, samples.count, avg.x, avg.y,
                          targets[currentStepIndex].x, targets[currentStepIndex].y)
                } else {
                    NSLog("Calibrator step %d: no samples (face not detected)", currentStepIndex)
                }

                currentStepIndex += 1
                if currentStepIndex >= targets.count {
                    transform = AffineGazeTransform.fit(collected)
                    quality = computeQuality(transform: transform, pairs: collected)
                    phase = .done
                    if let t = transform {
                        NSLog("Calibrator complete: quality=%.0f%% a=%.2f b=%.2f c=%.1f d=%.2f e=%.2f f=%.1f",
                              (quality ?? 0) * 100, t.a, t.b, t.c, t.d, t.e, t.f)
                    } else {
                        NSLog("Calibrator complete but fit failed (degenerate samples)")
                    }
                    return true
                } else {
                    phase = .settling
                    phaseStart = now
                }
            }
            return false

        default:
            return false
        }
    }

    /// Quality is `1 - (avg residual / screen diagonal)` — i.e. how close
    /// the predicted points land to the targets, normalised against the
    /// monitor size. 1.0 means perfect; below ~0.6 means recalibrate.
    private func computeQuality(
        transform: AffineGazeTransform?,
        pairs: [(off: CGPoint, screen: CGPoint)]
    ) -> Double? {
        guard let t = transform, !pairs.isEmpty else { return nil }
        let diagonal = sqrt(screenSize.width * screenSize.width + screenSize.height * screenSize.height)
        guard diagonal > 0 else { return nil }
        var sum: CGFloat = 0
        for pair in pairs {
            let predicted = t.apply(pair.off)
            let dx = predicted.x - pair.screen.x
            let dy = predicted.y - pair.screen.y
            sum += sqrt(dx * dx + dy * dy)
        }
        let avg = sum / CGFloat(pairs.count)
        let normalised = min(max(1 - Double(avg / diagonal), 0), 1)
        return normalised
    }
}
