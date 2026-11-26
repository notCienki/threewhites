import AVFoundation
import Vision
import ThreeWhitesCore
import ThreeWhitesKit

/// Owns the capture session. Everything touching AVFoundation runs on `queue`; results go back through callbacks.
final class CaptureEngine: NSObject, @unchecked Sendable {
    struct Lenses: Equatable, Sendable {
        /// Zoom factors for 0.5×, 1× and 2× on this phone (nil when the lens is missing).
        var ultraWide: CGFloat?
        var wide: CGFloat = 1
        var tele: CGFloat?

        func factor(for lens: CaptureSettings.Lens) -> CGFloat {
            switch lens {
            case .ultraWide: ultraWide ?? wide
            case .wide: wide
            case .tele: tele ?? wide
            }
        }

        func lens(for factor: CGFloat) -> CaptureSettings.Lens {
            if let ultraWide, abs(factor - ultraWide) < 0.01 { return .ultraWide }
            if let tele, abs(factor - tele) < 0.01 { return .tele }
            return .wide
        }
    }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "pl.threewhites.capture", qos: .userInitiated)
    private let assistantQueue = DispatchQueue(label: "pl.threewhites.assistant", qos: .utility)
    private let movieOutput = AVCaptureMovieFileOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private var lastAssistantFrame = Date.distantPast
    private var finished: (@Sendable (URL, Bool) -> Void)?
    /// Whether the screen still wants the camera; checked on the queue so a late start cannot outlive a close.
    private var wantsRunning = false

    var onPose: (@Sendable (PoseFrame?, CGSize) -> Void)?

    static var isAvailable: Bool { backCamera() != nil }

    func configure(_ settings: CaptureSettings, completion: @escaping @Sendable (Lenses) -> Void) {
        queue.async { [self] in
            guard let device = device ?? Self.backCamera() else { return }
            session.beginConfiguration()
            session.sessionPreset = .inputPriority
            if self.device == nil {
                configureAudioSession()
                self.device = device
                if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) { session.addInput(input) }
                if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                   let mic = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: mic),
                   session.canAddInput(input) { session.addInput(input) }
                if session.canAddOutput(movieOutput) { session.addOutput(movieOutput) }
                videoOutput.alwaysDiscardsLateVideoFrames = true
                videoOutput.setSampleBufferDelegate(self, queue: assistantQueue)
                if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
            }
            apply(settings, to: device)
            movieOutput.connection(with: .video)?.preferredVideoStabilizationMode = .off
            session.commitConfiguration()
            completion(Self.lenses(of: device))
        }
    }

    func start() {
        queue.async { [self] in
            wantsRunning = true
            if !session.isRunning { session.startRunning() }
        }
    }

    /// Keeps assistant frames upright as the phone turns.
    func setAssistantRotation(_ angle: CGFloat) {
        queue.async { [self] in
            guard let connection = videoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(angle) else { return }
            connection.videoRotationAngle = angle
        }
    }

    var captureDevice: AVCaptureDevice? { queue.sync { device } }

    func stop() {
        queue.async { [self] in
            wantsRunning = false
            if session.isRunning { session.stopRunning() }
        }
    }

    func zoom(to factor: CGFloat) {
        queue.async { [self] in
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            device.ramp(toVideoZoomFactor: min(max(factor, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor),
                        withRate: 8)
            device.unlockForConfiguration()
        }
    }

    func focus(at point: CGPoint, lock: Bool) {
        queue.async { [self] in
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                device.focusMode = lock ? .autoFocus : .continuousAutoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
                device.exposureMode = lock ? .autoExpose : .continuousAutoExposure
            }
            device.setExposureTargetBias(0)
            device.unlockForConfiguration()
        }
    }

    func setExposureBias(_ bias: Float) {
        queue.async { [self] in
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            device.setExposureTargetBias(min(max(bias, device.minExposureTargetBias), device.maxExposureTargetBias))
            device.unlockForConfiguration()
        }
    }

    func setTorch(_ on: Bool) {
        queue.async { [self] in
            guard let device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        }
    }

    func startRecording(to url: URL, rotationAngle: CGFloat, finished: @escaping @Sendable (URL, Bool) -> Void) {
        queue.async { [self] in
            guard !movieOutput.isRecording, let connection = movieOutput.connection(with: .video) else { return }
            if connection.isVideoRotationAngleSupported(rotationAngle) { connection.videoRotationAngle = rotationAngle }
            self.finished = finished
            movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        queue.async { [self] in movieOutput.stopRecording() }
    }

    /// Recording sound must not stop the lifter's music.
    private func configureAudioSession() {
        session.automaticallyConfiguresApplicationAudioSession = false
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try? audio.setActive(true)
    }

    /// The triple or dual virtual camera when present, so zoom switches lenses smoothly like the Camera app.
    private static func backCamera() -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
            mediaType: .video, position: .back
        ).devices.first
    }

    private static func lenses(of device: AVCaptureDevice) -> Lenses {
        let switches = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
        let types = device.constituentDevices.map(\.deviceType)
        let hasUltraWide = types.contains(.builtInUltraWideCamera)
        let hasTele = types.contains(.builtInTelephotoCamera)
        let wide = hasUltraWide ? (switches.first ?? 2) : 1
        return Lenses(ultraWide: hasUltraWide ? 1 : nil, wide: wide,
                      tele: hasTele ? (switches.last ?? wide * 2) : (device.maxAvailableVideoZoomFactor >= wide * 2 ? wide * 2 : nil))
    }

    private func apply(_ settings: CaptureSettings, to device: AVCaptureDevice) {
        let height: Int32 = settings.resolution == .uhd4K ? 2160 : 1080
        let fps = Double(settings.fps)
        let width: Int32 = settings.resolution == .uhd4K ? 3840 : 1920
        let matching = device.formats.filter { format in
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return size.width == width && size.height == height && format.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= fps }
        }
        let format = matching.first { !$0.isVideoBinned } ?? matching.first
        guard (try? device.lockForConfiguration()) != nil else { return }
        if let format {
            device.activeFormat = format
            let duration = CMTime(value: 1, timescale: CMTimeScale(fps))
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
        }
        device.unlockForConfiguration()
    }
}

extension CaptureEngine: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection],
                    error: Error?) {
        let success = error == nil || (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
        finished?(url, success)
        finished = nil
    }
}

extension CaptureEngine: AVCaptureVideoDataOutputSampleBufferDelegate {
    static let assistantInterval: TimeInterval = 0.2
    static let poseFrameWidth = 540.0

    /// About five frames a second go to body-pose detection for the setup assistant.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !movieOutput.isRecording, Date().timeIntervalSince(lastAssistantFrame) >= Self.assistantInterval,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer), let onPose else { return }
        lastAssistantFrame = Date()
        let width = Double(CVPixelBufferGetWidth(buffer)), height = Double(CVPixelBufferGetHeight(buffer))
        let size = CGSize(width: Self.poseFrameWidth, height: Self.poseFrameWidth * height / width)
        let request = VNDetectHumanBodyPoseRequest()
        try? VNImageRequestHandler(cvPixelBuffer: buffer).perform([request])
        let pose = request.results?.max { $0.availableJointNames.count < $1.availableJointNames.count }
            .flatMap { PoseReading.frame(from: $0, size: size) }
        onPose(pose, size)
    }
}

/// Converts a Vision observation into the analysis pose format (pixels, y down).
enum PoseReading {
    private static let names: [(VNHumanBodyPoseObservation.JointName, ThreeWhitesKit.Joint)] = [
        (.nose, .nose), (.leftEar, .leftEar), (.rightEar, .rightEar), (.leftShoulder, .leftShoulder),
        (.rightShoulder, .rightShoulder), (.leftElbow, .leftElbow), (.rightElbow, .rightElbow), (.leftWrist, .leftWrist),
        (.rightWrist, .rightWrist), (.leftHip, .leftHip), (.rightHip, .rightHip), (.leftKnee, .leftKnee),
        (.rightKnee, .rightKnee), (.leftAnkle, .leftAnkle), (.rightAnkle, .rightAnkle)
    ]

    static func frame(from observation: VNHumanBodyPoseObservation, size: CGSize) -> PoseFrame? {
        guard let points = try? observation.recognizedPoints(.all) else { return nil }
        var joints: [ThreeWhitesKit.Joint: CGPoint] = [:]
        for (name, joint) in names {
            guard let point = points[name], point.confidence >= 0.3 else { continue }
            joints[joint] = CGPoint(x: point.location.x * size.width, y: (1 - point.location.y) * size.height)
        }
        return joints.isEmpty ? nil : PoseFrame(frameIndex: 0, joints: joints)
    }
}
