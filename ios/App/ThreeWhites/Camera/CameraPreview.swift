import AVFoundation
import SwiftUI

/// The live preview; it keeps itself level and reports the angle recordings should use.
struct CameraPreview: UIViewRepresentable {
    let model: CameraModel
    let onTap: (_ devicePoint: CGPoint, _ viewPoint: CGPoint, _ lock: Bool) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = model.engine.session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onTap = onTap
        if let device = model.engine.captureDevice {
            view.observeRotation(device: device) { preview, capture in
                Task { @MainActor in
                    model.captureRotationAngle = capture
                    model.iconRotation = 90 - capture
                    _ = preview
                }
            }
        }
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        view.onTap = onTap
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var onTap: ((CGPoint, CGPoint, Bool) -> Void)?
        private var coordinator: AVCaptureDevice.RotationCoordinator?
        private var observations: [NSKeyValueObservation] = []

        override init(frame: CGRect) {
            super.init(frame: frame)
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
            addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held)))
        }

        required init?(coder: NSCoder) { nil }

        func observeRotation(device: AVCaptureDevice, changed: @escaping @Sendable (CGFloat, CGFloat) -> Void) {
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
            self.coordinator = coordinator
            let report = { [weak self] in
                guard let self, let coordinator = self.coordinator else { return }
                let preview = coordinator.videoRotationAngleForHorizonLevelPreview
                if let connection = self.previewLayer.connection, connection.isVideoRotationAngleSupported(preview) {
                    connection.videoRotationAngle = preview
                }
                changed(preview, coordinator.videoRotationAngleForHorizonLevelCapture)
            }
            report()
            observations = [
                coordinator.observe(\.videoRotationAngleForHorizonLevelPreview) { _, _ in DispatchQueue.main.async(execute: report) },
                coordinator.observe(\.videoRotationAngleForHorizonLevelCapture) { _, _ in DispatchQueue.main.async(execute: report) }
            ]
        }

        @objc private func tapped(_ gesture: UITapGestureRecognizer) {
            report(gesture.location(in: self), lock: false)
        }

        @objc private func held(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began else { return }
            report(gesture.location(in: self), lock: true)
        }

        private func report(_ point: CGPoint, lock: Bool) {
            onTap?(previewLayer.captureDevicePointConverted(fromLayerPoint: point), point, lock)
        }
    }
}
