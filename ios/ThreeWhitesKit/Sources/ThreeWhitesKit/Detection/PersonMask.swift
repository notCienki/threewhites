import CoreGraphics
import CoreVideo
import Foundation
import Vision

/// Where people are in a frame, so that round shapes on the lifter (a head, a belt buckle) are not taken for plates.
struct PersonMask {
    let width: Int
    let height: Int
    let values: [UInt8]

    init(width: Int, height: Int, values: [UInt8]) {
        self.width = width
        self.height = height
        self.values = values
    }

    init?(image: CGImage) throws {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let buffer = request.results?.first?.pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        var values = [UInt8](repeating: 0, count: width * height)
        for row in 0..<height {
            for column in 0..<width { values[row * width + column] = bytes[row * stride + column] }
        }
        self.init(width: width, height: height, values: values)
    }

    /// Fraction of the candidate's bounding square covered by a person.
    func coverage(center: CGPoint, radius: Double, frameWidth: Int, frameHeight: Int) -> Double {
        let sx = Double(width) / Double(frameWidth), sy = Double(height) / Double(frameHeight)
        let x0 = max(0, Int((center.x - radius) * sx)), x1 = min(width, Int((center.x + radius) * sx))
        let y0 = max(0, Int((center.y - radius) * sy)), y1 = min(height, Int((center.y + radius) * sy))
        guard x1 > x0, y1 > y0 else { return 0 }
        var covered = 0
        for row in y0..<y1 {
            for column in x0..<x1 where values[row * width + column] > 127 { covered += 1 }
        }
        return Double(covered) / Double((x1 - x0) * (y1 - y0))
    }
}
