import AVFoundation
import AppKit

struct CameraOption: Identifiable, Hashable {
    let id: String          // AVCaptureDevice.uniqueID
    let name: String
    let isContinuity: Bool
}

final class CameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "gaze.camera.frames", qos: .userInitiated)
    private let onFrame: (CVPixelBuffer) -> Void
    private var currentInput: AVCaptureDeviceInput?

    init(onFrame: @escaping (CVPixelBuffer) -> Void) {
        self.onFrame = onFrame
        super.init()
    }

    func start() {
        let auth = AVCaptureDevice.authorizationStatus(for: .video)
        NSLog("CameraCapture.start: auth=%d", auth.rawValue)
        switch auth {
        case .authorized:
            queue.async { [weak self] in self?.startSession() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                NSLog("CameraCapture.start: requestAccess granted=%@", granted ? "yes" : "no")
                guard granted, let self else { return }
                self.queue.async { self.startSession() }
            }
        default:
            NSLog("Peaky: camera access denied — gaze pipeline disabled")
        }
    }

    /// Releases the capture device so the system camera indicator turns off.
    /// Idempotent — safe to call when the session is already stopped.
    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
                NSLog("CameraCapture: session stopped")
            }
        }
    }

    private func startSession() {
        // First start configures inputs/outputs; subsequent starts just
        // resume the existing session so we don't add duplicate inputs.
        NSLog("CameraCapture.startSession: enter (currentInput=%@, isRunning=%@)",
              currentInput == nil ? "nil" : "set",
              session.isRunning ? "yes" : "no")
        if currentInput == nil {
            configureSession()
        }
        guard currentInput != nil, !session.isRunning else {
            NSLog("CameraCapture.startSession: skipping startRunning (input=%@, running=%@)",
                  currentInput == nil ? "nil" : "set",
                  session.isRunning ? "yes" : "no")
            return
        }
        session.startRunning()
        NSLog("CameraCapture: session started (running=%@)",
              session.isRunning ? "yes" : "no")
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .vga640x480

        let device = pickDevice()
        guard
            let device,
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else {
            NSLog("Peaky: no camera input available")
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        currentInput = input

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) {
            session.addOutput(output)
        }

        session.commitConfiguration()
        NSLog("CameraCapture: configured on '%@'", device.localizedName)
    }

    /// Hot-swap the active camera. Stops the session, swaps inputs,
    /// resumes. Called when the user picks a different camera in the UI.
    func switchTo(uniqueID: String?) {
        queue.async { [weak self] in
            guard let self else { return }
            let wasRunning = self.session.isRunning
            self.session.beginConfiguration()
            if let old = self.currentInput {
                self.session.removeInput(old)
                self.currentInput = nil
            }
            let device = self.findDevice(uniqueID: uniqueID) ?? AVCaptureDevice.default(for: .video)
            if let device,
               let input = try? AVCaptureDeviceInput(device: device),
               self.session.canAddInput(input) {
                self.session.addInput(input)
                self.currentInput = input
                NSLog("CameraCapture: switched to '%@'", device.localizedName)
            } else {
                NSLog("CameraCapture: switch failed for id=%@", uniqueID ?? "nil")
            }
            self.session.commitConfiguration()
            if wasRunning && !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    /// Enumerate every video device the system reports — built-in,
    /// external (USB / DisplayPort), Continuity (iPhone), Desk View.
    static func availableCameras() -> [CameraOption] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        if #available(macOS 14.0, *) {
            types.append(.external)
            types.append(.continuityCamera)
            types.append(.deskViewCamera)
        } else {
            types.append(.externalUnknown)
        }
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: types,
            mediaType: .video,
            position: .unspecified
        )
        return session.devices.map { device in
            let isContinuity: Bool
            if #available(macOS 14.0, *) {
                isContinuity = device.deviceType == .continuityCamera
            } else {
                isContinuity = false
            }
            return CameraOption(
                id: device.uniqueID,
                name: device.localizedName,
                isContinuity: isContinuity
            )
        }
    }

    private func pickDevice() -> AVCaptureDevice? {
        let preferredID = AppSettings.shared.selectedCameraUniqueID
        return findDevice(uniqueID: preferredID) ?? AVCaptureDevice.default(for: .video)
    }

    private func findDevice(uniqueID: String?) -> AVCaptureDevice? {
        guard let uniqueID else { return nil }
        return AVCaptureDevice(uniqueID: uniqueID)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        onFrame(pixelBuffer)
    }
}
