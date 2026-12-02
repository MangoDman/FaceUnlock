import AVFoundation
import os

/// Owns the built-in camera. External and Continuity cameras are never used, so nobody can
/// feed the recognizer from a different device.
///
/// A camera that has just been woken can start without ever delivering a picture, so a start that
/// shows no frame is restarted, and then rebuilt, instead of being waited on.
final class CameraService: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "faceunlock.camera.session")
    private let frameQueue = DispatchQueue(label: "faceunlock.camera.frames", qos: .userInitiated)
    private var handler: ((CVPixelBuffer, TimeInterval) -> Void)?
    private struct State { var wanted = false, frames = 0, device: AVCaptureDevice? }
    private let state = OSAllocatedUnfairLock(initialState: State())
    /// How long each try gets to show a first picture.
    private static let waits: [TimeInterval] = [1.2, 1.5, 1.8]

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] note in
            EventLog.write("Camera error: \((note.userInfo?[AVCaptureSessionErrorKey] as? NSError)?.localizedDescription ?? "unknown")")
            self?.restartIfWanted(rebuild: true)
        }
        center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: nil) { _ in
            EventLog.write("Camera interrupted")
        }
        center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: nil) { [weak self] _ in
            EventLog.write("Camera interruption ended")
            self?.restartIfWanted(rebuild: false)
        }
    }

    /// The camera is still setting its exposure, so its picture isn't yet a fair one.
    var isAdjustingExposure: Bool { state.withLock { $0.device }?.isAdjustingExposure ?? false }

    static var builtInCamera: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: .video,
                                         position: .unspecified).devices.first
    }

    static func requestAccess() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }
    static var isAuthorized: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    /// `handler` runs on a background queue. Late frames are dropped, so it can be slow.
    func start(_ handler: @escaping (CVPixelBuffer, TimeInterval) -> Void) {
        frameQueue.async { self.handler = handler }
        state.withLock { $0.wanted = true }
        sessionQueue.async { self.begin(try: 0) }
    }

    /// Sets the session up without switching the camera on.
    func prepare() {
        sessionQueue.async { if self.session.inputs.isEmpty, Self.isAuthorized { self.configure() } }
    }

    /// Throws the session away and builds it again, as after a sleep. Switches nothing on.
    func reset() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
            self.teardown()
            if Self.isAuthorized { self.configure() }
        }
    }

    func stop() {
        state.withLock { $0.wanted = false }
        frameQueue.async { self.handler = nil }
        sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    /// One try at starting. If no picture has arrived when its time is up, try again, rebuilding
    /// the session from the second retry on.
    private func begin(try attempt: Int) {
        guard state.withLock({ $0.wanted }) else { return }
        state.withLock { $0.frames = 0 }
        if session.inputs.isEmpty { configure() }
        if !session.isRunning { session.startRunning() }
        let wait = Self.waits[min(attempt, Self.waits.count - 1)]
        sessionQueue.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.state.withLock({ $0.wanted && $0.frames == 0 }) else { return }
            guard attempt + 1 < Self.waits.count else {
                let busy = self.state.withLock { $0.device }?.isInUseByAnotherApplication ?? false
                EventLog.write("Camera: still no picture after \(attempt + 1) tries (in use by another app: \(busy))")
                return
            }
            EventLog.write(String(format: "Camera: no picture after %.1f s, restarting (try %d)", wait, attempt + 2))
            if self.session.isRunning { self.session.stopRunning() }
            if attempt >= 1 { self.teardown() }
            self.begin(try: attempt + 1)
        }
    }

    private func restartIfWanted(rebuild: Bool) {
        sessionQueue.async {
            guard self.state.withLock({ $0.wanted }) else { return }
            if self.session.isRunning { self.session.stopRunning() }
            if rebuild { self.teardown() }
            self.begin(try: 1)
        }
    }

    private func teardown() {
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        session.commitConfiguration()
        state.withLock { $0.device = nil }
    }

    private func configure() {
        guard let device = Self.builtInCamera, let input = try? AVCaptureDeviceInput(device: device) else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1280x720
        guard session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        state.withLock { $0.device = device }
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: frameQueue)
        session.addOutput(output)
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            // Analysis uses the true image; only the on-screen preview is mirrored.
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        state.withLock { $0.frames += 1 }
        handler?(pixels, CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds)
    }
}
