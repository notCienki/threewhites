import CoreGraphics
import Foundation
import Vision

public struct PlateCandidate: Equatable, Sendable {
    public let frameIndex: Int
    public let center: CGPoint
    public let radius: Double
    public let ellipseFit: Double

    public init(frameIndex: Int, center: CGPoint, radius: Double, ellipseFit: Double) {
        self.frameIndex = frameIndex
        self.center = center
        self.radius = radius
        self.ellipseFit = ellipseFit
    }
}

public protocol PlateCandidateFinding: Sendable {
    func candidates(in frame: GrayFrame, color: CGImage?) throws -> [PlateCandidate]
}

/// Finds round shapes in a frame: closed contours shaped like an ellipse, large enough to be a plate
/// and not lying on a person.
public struct ContourCandidateFinder: PlateCandidateFinding {
    static let minEllipseFit = 0.8
    static let minHeightOfWidth = 0.05
    static let maxRadiusOfShortSide = 0.35
    static let maxPersonCoverage = 0.5
    static let aspectRange = 0.3...1.3

    public init() {}

    public func candidates(in frame: GrayFrame, color: CGImage?) throws -> [PlateCandidate] {
        guard let image = frame.cgImage else { return [] }
        var shapes: [PlateCandidate] = []
        for darkOnLight in [false, true] {
            let request = VNDetectContoursRequest()
            request.detectsDarkOnLight = darkOnLight
            request.maximumImageDimension = max(frame.width, frame.height)
            try VNImageRequestHandler(cgImage: image).perform([request])
            for observation in request.results ?? [] {
                shapes += observation.topLevelContours.flatMap(Self.flattened).compactMap { shape(of: $0, in: frame) }
            }
        }
        let mask = color.flatMap { try? PersonMask(image: $0) }
        let free = shapes.filter {
            (mask?.coverage(center: $0.center, radius: $0.radius, frameWidth: frame.width, frameHeight: frame.height) ?? 0)
                <= Self.maxPersonCoverage
        }
        return Self.outermost(free)
    }

    private static func flattened(_ contour: VNContour) -> [VNContour] {
        [contour] + contour.childContours.flatMap(flattened)
    }

    private func shape(of contour: VNContour, in frame: GrayFrame) -> PlateCandidate? {
        let points = contour.normalizedPoints.map {
            CGPoint(x: Double($0.x) * Double(frame.width), y: (1 - Double($0.y)) * Double(frame.height))
        }
        guard points.count >= 8,
              let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return nil }
        let width = maxX - minX, height = maxY - minY
        guard height >= Self.minHeightOfWidth * Double(frame.width),
              height / 2 <= Self.maxRadiusOfShortSide * Double(min(frame.width, frame.height)),
              Self.aspectRange.contains(width / height) else { return nil }
        let ellipseArea = Double.pi * width * height / 4
        let area = Self.polygonArea(points)
        let fit = min(area, ellipseArea) / max(area, ellipseArea)
        guard fit >= Self.minEllipseFit else { return nil }
        return PlateCandidate(frameIndex: frame.index, center: CGPoint(x: (minX + maxX) / 2, y: (minY + maxY) / 2),
                              radius: height / 2, ellipseFit: fit)
    }

    static func polygonArea(_ points: [CGPoint]) -> Double {
        guard let last = points.last else { return 0 }
        var previous = last
        var twice = 0.0
        for point in points {
            twice += previous.x * point.y - point.x * previous.y
            previous = point
        }
        return abs(twice) / 2
    }

    /// Rings of the same plate (rim, label, hub) collapse into the outermost one.
    static func outermost(_ shapes: [PlateCandidate]) -> [PlateCandidate] {
        var kept: [PlateCandidate] = []
        for shape in shapes.sorted(by: { $0.radius > $1.radius })
        where kept.allSatisfy({ hypot($0.center.x - shape.center.x, $0.center.y - shape.center.y) > 0.5 * $0.radius }) {
            kept.append(shape)
        }
        return kept
    }
}

extension GrayFrame {
    var cgImage: CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
