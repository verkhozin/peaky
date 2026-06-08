import SwiftUI
import AppKit
import CoreImage
import Vision
import AVFoundation

/// Live camera feed with face landmarks drawn on top. Hosted inside the
/// status-bar popover so the user can see what the system is tracking.
struct LivePreviewView: NSViewRepresentable {
    func makeNSView(context: Context) -> LivePreviewBackingView {
        LivePreviewBackingView()
    }

    func updateNSView(_ view: LivePreviewBackingView, context: Context) {}
}

final class LivePreviewBackingView: NSView {
    private let imageLayer = CALayer()
    private let landmarksLayer = CAShapeLayer()
    private let ciContext = CIContext(options: nil)
    private var imageSize: CGSize = .zero
    private var receivedFrame = false
    private var previewToken: UUID?

    private let statusLabel = NSTextField(labelWithString: "")
    private let openSettingsButton = NSButton(
        title: "Open Privacy Settings",
        target: nil,
        action: nil
    )

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.cornerRadius = 10
        layer?.masksToBounds = true

        imageLayer.contentsGravity = .resizeAspect
        layer?.addSublayer(imageLayer)

        landmarksLayer.fillColor = NSColor.systemGreen.withAlphaComponent(0.95).cgColor
        landmarksLayer.strokeColor = NSColor.systemGreen.withAlphaComponent(0.85).cgColor
        landmarksLayer.lineWidth = 1.5
        landmarksLayer.lineJoin = .round
        layer?.addSublayer(landmarksLayer)

        statusLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        statusLabel.textColor = .white
        statusLabel.alignment = .center
        statusLabel.isBordered = false
        statusLabel.drawsBackground = false
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 3
        addSubview(statusLabel)

        openSettingsButton.translatesAutoresizingMaskIntoConstraints = false
        openSettingsButton.bezelStyle = .rounded
        openSettingsButton.target = self
        openSettingsButton.action = #selector(openPrivacySettings)
        openSettingsButton.isHidden = true
        addSubview(openSettingsButton)

        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -14),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
            openSettingsButton.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 10),
            openSettingsButton.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])

        refreshStatus()

        // Subscribe with a unique token so multiple LivePreview instances
        // (popover + onboarding window) can both receive frames.
        previewToken = GazeProvider.shared.visionSource?.subscribePreview {
            [weak self] frame in
            self?.handleFrame(frame)
        }
    }

    @objc private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    private func refreshStatus() {
        let auth = AVCaptureDevice.authorizationStatus(for: .video)
        switch auth {
        case .authorized:
            statusLabel.stringValue = receivedFrame ? "" : "Starting camera…"
            openSettingsButton.isHidden = true
        case .notDetermined:
            statusLabel.stringValue = "Allow camera access when macOS asks."
            openSettingsButton.isHidden = true
        case .denied, .restricted:
            statusLabel.stringValue = "Camera access denied.\nAllow it in Privacy & Security."
            openSettingsButton.isHidden = false
        @unknown default:
            statusLabel.stringValue = "Camera unavailable."
            openSettingsButton.isHidden = true
        }
        statusLabel.isHidden = receivedFrame
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    deinit {
        if let token = previewToken {
            GazeProvider.shared.visionSource?.unsubscribePreview(token)
        }
    }

    override func layout() {
        super.layout()
        imageLayer.frame = bounds
        landmarksLayer.frame = bounds
    }

    /// Called from the camera dispatch queue. We do the heavy CIContext
    /// work off-main, then jump to main only to update the layer + path.
    private func handleFrame(_ frame: PreviewFrame) {
        let ci = CIImage(cvPixelBuffer: frame.pixelBuffer)
        let extent = ci.extent
        let cg = ciContext.createCGImage(ci, from: extent)

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let cg {
                self.imageLayer.contents = cg
                self.imageSize = extent.size
                if !self.receivedFrame {
                    self.receivedFrame = true
                    self.statusLabel.isHidden = true
                    self.openSettingsButton.isHidden = true
                    NSLog("LivePreview: first frame received (%.0fx%.0f)",
                          extent.width, extent.height)
                }
            }
            self.updateLandmarks(face: frame.face)
        }
    }

    private func updateLandmarks(face: VNFaceObservation?) {
        guard let face, let landmarks = face.landmarks else {
            landmarksLayer.path = nil
            return
        }
        let displayRect = displayedImageRect()
        let path = CGMutablePath()
        addRegion(landmarks.leftEye, face: face, in: displayRect, into: path)
        addRegion(landmarks.rightEye, face: face, in: displayRect, into: path)
        addPupil(landmarks.leftPupil, face: face, in: displayRect, into: path)
        addPupil(landmarks.rightPupil, face: face, in: displayRect, into: path)
        landmarksLayer.path = path
    }

    private func displayedImageRect() -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let imgAR = imageSize.width / imageSize.height
        let viewAR = bounds.width / bounds.height
        if imgAR > viewAR {
            let h = bounds.width / imgAR
            return CGRect(x: 0, y: (bounds.height - h) / 2, width: bounds.width, height: h)
        } else {
            let w = bounds.height * imgAR
            return CGRect(x: (bounds.width - w) / 2, y: 0, width: w, height: bounds.height)
        }
    }

    private func addRegion(
        _ region: VNFaceLandmarkRegion2D?,
        face: VNFaceObservation,
        in displayRect: CGRect,
        into path: CGMutablePath
    ) {
        guard let region else { return }
        let pts = region.normalizedPoints.map {
            project($0, face: face, displayRect: displayRect)
        }
        guard let first = pts.first else { return }
        path.move(to: first)
        for p in pts.dropFirst() { path.addLine(to: p) }
        path.closeSubpath()
    }

    private func addPupil(
        _ region: VNFaceLandmarkRegion2D?,
        face: VNFaceObservation,
        in displayRect: CGRect,
        into path: CGMutablePath
    ) {
        guard let pt = region?.normalizedPoints.first else { return }
        let center = project(pt, face: face, displayRect: displayRect)
        let r: CGFloat = 3
        path.addEllipse(in: CGRect(
            x: center.x - r,
            y: center.y - r,
            width: r * 2,
            height: r * 2
        ))
    }

    private func project(
        _ pt: CGPoint,
        face: VNFaceObservation,
        displayRect: CGRect
    ) -> CGPoint {
        let imgX = face.boundingBox.minX + pt.x * face.boundingBox.width
        let imgY = face.boundingBox.minY + pt.y * face.boundingBox.height
        return CGPoint(
            x: displayRect.minX + imgX * displayRect.width,
            y: displayRect.minY + imgY * displayRect.height
        )
    }
}
