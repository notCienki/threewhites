import AVFoundation
import CoreMotion
import Observation
import ThreeWhitesCore
import ThreeWhitesKit
import UIKit

/// Camera screen state: lenses, focus, recording and the setup assistant's hint.
@MainActor
@Observable
final class CameraModel {
    enum Status: Equatable { case starting, ready, unavailable, denied }

    private(set) var status: Status = .starting
    private(set) var lenses = CaptureEngine.Lenses()
    private(set) var zoom: CGFloat = 1
    private(set) var isRecording = false
    private(set) var recordingStarted: Date?
    private(set) var hint: SetupHint?
    private(set) var recordingFailed = false
    var exposureBias: Float = 0 {
        didSet { if exposureBias != oldValue { engine.setExposureBias(exposureBias) } }
    }
    /// How far the phone is turned from portrait, for rotating icons (degrees).
    var iconRotation: Double = 0
    var captureRotationAngle: CGFloat = 90 {
        didSet { engine.setAssistantRotation(captureRotationAngle) }
    }

    let engine = CaptureEngine()
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var assistant = SetupAssistant()
    @ObservationIgnored private var roll = 0.0
    @ObservationIgnored private var shake = 0.0

    func start(_ settings: CaptureSettings) async {
        guard CaptureEngine.isAvailable else { status = .unavailable; return }
        guard await AVCaptureDevice.requestAccess(for: .video) else { status = .denied; return }
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        guard !Task.isCancelled else { return }
        engine.onPose = { [weak self] pose, size in
            Task { @MainActor in self?.update(pose: pose, size: size) }
        }
        let lenses = await withCheckedContinuation { continuation in
            engine.configure(settings) { continuation.resume(returning: $0) }
        }
        guard !Task.isCancelled else { return }
        self.lenses = lenses
        zoom = lenses.factor(for: settings.lens)
        engine.zoom(to: zoom)
        engine.setTorch(settings.torch)
        engine.start()
        startMotion()
        status = .ready
    }

    func stop() {
        engine.stop()
        motion.stopDeviceMotionUpdates()
    }

    /// Resolution or frame rate changed: the format is set again and the zoom restored.
    func reconfigure(_ settings: CaptureSettings) {
        let zoom = zoom
        engine.configure(settings) { [engine] _ in engine.zoom(to: zoom) }
    }

    /// While the result covers the camera, the camera and its assistant rest.
    func pause() {
        engine.stop()
        motion.stopDeviceMotionUpdates()
    }

    func resume() {
        guard status == .ready else { return }
        engine.start()
        startMotion()
    }

    func select(zoom factor: CGFloat) {
        zoom = factor
        engine.zoom(to: factor)
    }

    func startRecording(to url: URL, finished: @escaping @MainActor (URL, Bool) -> Void) {
        guard !isRecording else { return }
        isRecording = true
        recordingStarted = .now
        hint = nil
        recordingFailed = false
        engine.startRecording(to: url, rotationAngle: captureRotationAngle) { [weak self] url, success in
            Task { @MainActor in
                self?.isRecording = false
                self?.recordingStarted = nil
                if !success {
                    try? FileManager.default.removeItem(at: url)
                    self?.recordingFailed = true
                }
                finished(url, success)
            }
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        engine.stopRecording()
        isRecording = false
        recordingStarted = nil
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            MainActor.assumeIsolated { self?.read(data) }
        }
    }

    private func read(_ data: CMDeviceMotion) {
        let angle = atan2(data.gravity.x, -data.gravity.y) * 180 / .pi
        roll = angle - (angle / 90).rounded() * 90
        let a = data.userAcceleration
        shake = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
    }

    private func update(pose: PoseFrame?, size: CGSize) {
        guard !isRecording else { return }
        let next = assistant.hint(rollDegrees: roll, motionMagnitude: shake, pose: pose, frameSize: size)
        if next == .ready, hint != .ready, hint != nil {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        hint = next
    }
}
