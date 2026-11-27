import CoreGraphics
import Accelerate
import Foundation

/// A rectangular block of grey values.
struct GrayPatch {
    let width: Int
    let height: Int
    var values: [Float]

    init(width: Int, height: Int, values: [Float]) {
        self.width = width
        self.height = height
        self.values = values
    }

    /// Copies `width × height` pixels starting at (`x`, `y`) from a frame; nil when the block leaves the frame.
    init?(frame: GrayFrame, x: Int, y: Int, width: Int, height: Int) {
        guard x >= 0, y >= 0, width > 0, height > 0, x + width <= frame.width, y + height <= frame.height else { return nil }
        var values = [Float](repeating: 0, count: width * height)
        frame.pixels.withUnsafeBufferPointer { source in
            for row in 0..<height {
                let start = (y + row) * frame.width + x
                vDSP_vfltu8(source.baseAddress! + start, 1, &values[row * width], 1, vDSP_Length(width))
            }
        }
        self.init(width: width, height: height, values: values)
    }

    func downsampled(by factor: Int) -> GrayPatch {
        let w = width / factor, h = height / factor
        var result = [Float](repeating: 0, count: w * h)
        for row in 0..<h {
            for column in 0..<w {
                var sum: Float = 0
                for dy in 0..<factor {
                    let base = (row * factor + dy) * width + column * factor
                    for dx in 0..<factor { sum += values[base + dx] }
                }
                result[row * w + column] = sum / Float(factor * factor)
            }
        }
        return GrayPatch(width: w, height: h, values: result)
    }

    func blended(with other: GrayPatch, weight: Float) -> GrayPatch {
        var result = values
        vDSP_vintb(values, 1, other.values, 1, [weight], &result, 1, vDSP_Length(values.count))
        return GrayPatch(width: width, height: height, values: result)
    }

    /// Weights that count every pixel.
    var everyPixel: GrayPatch { GrayPatch(width: width, height: height, values: [Float](repeating: 1, count: values.count)) }

    /// The patch as it looks averaged over every rotation about `center`, with weights that keep only the disk of `radius`.
    /// A plate turning on the bar keeps this appearance, while its lettering does not.
    func radiallyAveraged(center: CGPoint, radius: Double) -> (template: GrayPatch, weights: GrayPatch) {
        let bins = Int((hypot(Double(width), Double(height)) / 2).rounded(.up)) + 2
        var sums = [Double](repeating: 0, count: bins), counts = [Double](repeating: 0, count: bins)
        var distances = [Double](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let distance = min(Double(bins - 2), hypot(Double(x) + 0.5 - center.x, Double(y) + 0.5 - center.y))
                distances[y * width + x] = distance
                let lower = Int(distance), share = distance - Double(lower)
                let value = Double(values[y * width + x])
                sums[lower] += value * (1 - share)
                counts[lower] += 1 - share
                sums[lower + 1] += value * share
                counts[lower + 1] += share
            }
        }
        let profile = zip(sums, counts).map { $1 > 0 ? Float($0 / $1) : 0 }
        func averaged(at distance: Double) -> Float {
            let lower = Int(distance), share = Float(distance - Double(lower))
            return profile[lower] * (1 - share) + profile[lower + 1] * share
        }
        return (GrayPatch(width: width, height: height, values: distances.map(averaged)),
                GrayPatch(width: width, height: height, values: distances.map { $0 <= radius ? 1 : 0 }))
    }
}

/// Normalised cross-correlation of a template over every placement inside a search window.
enum TemplateMatcher {
    struct ScoreMap {
        let width: Int
        let height: Int
        let scores: [Float]

        var best: (x: Int, y: Int, score: Float) {
            var index: vDSP_Length = 0
            var value: Float = 0
            vDSP_maxvi(scores, 1, &value, &index, vDSP_Length(scores.count))
            return (Int(index) % width, Int(index) / width, value)
        }

        /// Peak position refined with a parabola through the neighbouring scores.
        func refined(_ x: Int, _ y: Int) -> (x: Double, y: Double) {
            func offset(_ a: Float, _ b: Float, _ c: Float) -> Double {
                let denominator = Double(a - 2 * b + c)
                return denominator == 0 ? 0 : 0.5 * Double(a - c) / denominator
            }
            let s = { (dx: Int, dy: Int) in scores[(y + dy) * width + x + dx] }
            let fx = x > 0 && x < width - 1 ? offset(s(-1, 0), s(0, 0), s(1, 0)) : 0
            let fy = y > 0 && y < height - 1 ? offset(s(0, -1), s(0, 0), s(0, 1)) : 0
            return (Double(x) + fx, Double(y) + fy)
        }
    }

    /// Normalised cross-correlation counting each template pixel by its weight (0 leaves it out).
    static func scoreMap(template: GrayPatch, weights: GrayPatch, in window: GrayPatch) -> ScoreMap? {
        let outW = window.width - template.width + 1
        let outH = window.height - template.height + 1
        guard outW > 0, outH > 0, weights.width == template.width, weights.height == template.height else { return nil }
        let count = template.values.count
        var weightSum: Float = 0
        vDSP_sve(weights.values, 1, &weightSum, vDSP_Length(count))
        guard weightSum > 0 else { return nil }
        var weighted = [Float](repeating: 0, count: count)
        vDSP_vmul(template.values, 1, weights.values, 1, &weighted, 1, vDSP_Length(count))
        var weightedSum: Float = 0
        vDSP_sve(weighted, 1, &weightedSum, vDSP_Length(count))
        var centered = [Float](repeating: 0, count: count)
        vDSP_vsadd(template.values, 1, [-weightedSum / weightSum], &centered, 1, vDSP_Length(count))
        vDSP_vmul(centered, 1, weights.values, 1, &centered, 1, vDSP_Length(count))
        var deviation = [Float](repeating: 0, count: count)
        vDSP_vsadd(template.values, 1, [-weightedSum / weightSum], &deviation, 1, vDSP_Length(count))
        var templateEnergy: Float = 0
        vDSP_dotpr(centered, 1, deviation, 1, &templateEnergy, vDSP_Length(count))
        guard templateEnergy > 1e-6 else { return nil }

        var squaredWindow = [Float](repeating: 0, count: window.values.count)
        vDSP_vsq(window.values, 1, &squaredWindow, 1, vDSP_Length(window.values.count))
        let numerator = correlate(window.values, width: window.width, with: centered, template, outW, outH)
        let sums = correlate(window.values, width: window.width, with: weights.values, template, outW, outH)
        let squares = correlate(squaredWindow, width: window.width, with: weights.values, template, outW, outH)
        var scores = [Float](repeating: 0, count: outW * outH)
        for index in scores.indices {
            let variance = squares[index] - sums[index] * sums[index] / weightSum
            let denominator = sqrt(max(variance, 0) * templateEnergy)
            scores[index] = denominator > 1e-6 ? numerator[index] / denominator : 0
        }
        return ScoreMap(width: outW, height: outH, scores: scores)
    }

    /// Plain correlation of `kernel` (shaped like `shape`) over every placement in the image.
    private static func correlate(_ image: [Float], width: Int, with kernel: [Float], _ shape: GrayPatch,
                                  _ outW: Int, _ outH: Int) -> [Float] {
        var result = [Float](repeating: 0, count: outW * outH)
        var row = [Float](repeating: 0, count: outW)
        image.withUnsafeBufferPointer { w in
            kernel.withUnsafeBufferPointer { k in
                for outY in 0..<outH {
                    for line in 0..<shape.height {
                        vDSP_conv(w.baseAddress! + (outY + line) * width, 1, k.baseAddress! + line * shape.width, 1,
                                  &row, 1, vDSP_Length(outW), vDSP_Length(shape.width))
                        result.withUnsafeMutableBufferPointer { out in
                            vDSP_vadd(out.baseAddress! + outY * outW, 1, row, 1, out.baseAddress! + outY * outW, 1, vDSP_Length(outW))
                        }
                    }
                }
            }
        }
        return result
    }
}
