import CoreGraphics
import Foundation

/// Snaps a ring placed by the user's tap onto the plate's rim: the outermost clear circular edge under the finger,
/// within a range around the expected size. A free search over all sizes is unreliable in a busy gym, where large circles
/// gather edges from racks and people and small ones lock onto the hub or bolt holes. Lettered plates have a strong
/// inner ring too, so among nearly as strong circles around the same centre the largest one is the rim.
public enum PlateFitter {
    static let sampleCount = 64
    static let minRadius = 14.0
    static let smallestOfGuess = 0.6
    static let largestOfGuess = 1.6
    static let rimStrengthShare = 0.75
    static let sameCentre = 0.25
    static let tapInsideFraction = 0.8
    static let minEdgeStrength = 12.0
    static let minVisibleFraction = 0.5

    public static func seed(in frame: GrayFrame, tap: CGPoint, radiusGuess: Double) -> PlateSeed? {
        let edges = EdgeMap(frame)
        let radii = max(minRadius, radiusGuess * smallestOfGuess)...max(minRadius, radiusGuess * largestOfGuess)
        let reach = tapInsideFraction * radii.upperBound
        let step = max(2, radiusGuess / 20)
        var circles: [Circle] = []
        for dy in stride(from: -reach, through: reach, by: step) {
            for dx in stride(from: -reach, through: reach, by: step) {
                let center = CGPoint(x: tap.x + dx, y: tap.y + dy)
                let tapDistance = hypot(dx, dy)
                for radius in stride(from: radii.lowerBound, through: radii.upperBound, by: step) where tapDistance < tapInsideFraction * radius {
                    if let circle = edges.circle(center: center, radius: radius) { circles.append(circle) }
                }
            }
        }
        guard let strongest = circles.max(by: { $0.strength < $1.strength }) else { return nil }
        let coarse = circles.filter {
            $0.strength >= rimStrengthShare * strongest.strength
                && hypot($0.center.x - strongest.center.x, $0.center.y - strongest.center.y) <= sameCentre * strongest.radius
        }.max { $0.radius < $1.radius } ?? strongest
        var best = coarse
        for dy in stride(from: -step, through: step, by: 1) {
            for dx in stride(from: -step, through: step, by: 1) {
                let center = CGPoint(x: coarse.center.x + dx, y: coarse.center.y + dy)
                for radius in stride(from: max(radii.lowerBound, coarse.radius - step), through: min(radii.upperBound, coarse.radius + step), by: 0.5) {
                    best = best.better(edges.circle(center: center, radius: radius))
                }
            }
        }
        guard best.strength >= minEdgeStrength else { return nil }
        return PlateSeed(frameIndex: frame.index, center: best.center, radius: best.radius)
    }

    struct Circle {
        let center: CGPoint
        let radius: Double
        let strength: Double

        func better(_ other: Circle?) -> Circle {
            guard let other, other.strength > strength else { return self }
            return other
        }
    }

    /// Sobel gradients scaled to grey levels per pixel.
    struct EdgeMap {
        let width: Int
        let height: Int
        private let gx: [Double]
        private let gy: [Double]
        private static let directions = (0..<sampleCount).map { k -> (cos: Double, sin: Double) in
            let angle = 2 * Double.pi * Double(k) / Double(sampleCount)
            return (cos(angle), sin(angle))
        }

        init(_ frame: GrayFrame) {
            let w = frame.width, h = frame.height
            width = w
            height = h
            var gx = [Double](repeating: 0, count: w * h)
            var gy = gx
            frame.pixels.withUnsafeBufferPointer { p in
                for y in 1..<max(1, h - 1) {
                    for x in 1..<max(1, w - 1) {
                        func v(_ dx: Int, _ dy: Int) -> Double { Double(p[(y + dy) * w + x + dx]) }
                        gx[y * w + x] = (v(1, -1) + 2 * v(1, 0) + v(1, 1) - v(-1, -1) - 2 * v(-1, 0) - v(-1, 1)) / 8
                        gy[y * w + x] = (v(-1, 1) + 2 * v(0, 1) + v(1, 1) - v(-1, -1) - 2 * v(0, -1) - v(1, -1)) / 8
                    }
                }
            }
            self.gx = gx
            self.gy = gy
        }

        /// Mean edge strength across the rim, counting only the part of the circle inside the frame.
        func circle(center: CGPoint, radius: Double) -> Circle? {
            var total = 0.0
            var visible = 0
            for direction in Self.directions {
                let x = Int((center.x + radius * direction.cos).rounded())
                let y = Int((center.y + radius * direction.sin).rounded())
                guard x > 0, y > 0, x < width - 1, y < height - 1 else { continue }
                let index = y * width + x
                total += abs(gx[index] * direction.cos + gy[index] * direction.sin)
                visible += 1
            }
            guard Double(visible) >= minVisibleFraction * Double(sampleCount) else { return nil }
            return Circle(center: center, radius: radius, strength: total / Double(visible))
        }
    }
}
