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

    static func scoreMap(template: GrayPatch, in window: GrayPatch) -> ScoreMap? {
        let outW = window.width - template.width + 1
        let outH = window.height - template.height + 1
        guard outW > 0, outH > 0 else { return nil }
        let n = Float(template.width * template.height)
        var mean: Float = 0
        vDSP_meanv(template.values, 1, &mean, vDSP_Length(template.values.count))
        var centered = [Float](repeating: 0, count: template.values.count)
        vDSP_vsadd(template.values, 1, [-mean], &centered, 1, vDSP_Length(centered.count))
        var templateNorm: Float = 0
        vDSP_svesq(centered, 1, &templateNorm, vDSP_Length(centered.count))
        templateNorm = sqrt(templateNorm)

        var numerator = [Float](repeating: 0, count: outW * outH)
        var rowResult = [Float](repeating: 0, count: outW)
        for outY in 0..<outH {
            for row in 0..<template.height {
                window.values.withUnsafeBufferPointer { w in
                    centered.withUnsafeBufferPointer { t in
                        vDSP_conv(w.baseAddress! + (outY + row) * window.width, 1,
                                  t.baseAddress! + row * template.width, 1,
                                  &rowResult, 1, vDSP_Length(outW), vDSP_Length(template.width))
                    }
                }
                numerator.withUnsafeMutableBufferPointer { out in
                    vDSP_vadd(out.baseAddress! + outY * outW, 1, rowResult, 1, out.baseAddress! + outY * outW, 1, vDSP_Length(outW))
                }
            }
        }

        let (sums, squares) = integralImages(window)
        let stride = window.width + 1
        func boxSum(_ table: [Double], _ x: Int, _ y: Int) -> Double {
            let x2 = x + template.width, y2 = y + template.height
            return table[y2 * stride + x2] - table[y * stride + x2] - table[y2 * stride + x] + table[y * stride + x]
        }
        var scores = [Float](repeating: 0, count: outW * outH)
        for y in 0..<outH {
            for x in 0..<outW {
                let sum = boxSum(sums, x, y)
                let variance = boxSum(squares, x, y) - sum * sum / Double(n)
                let denominator = sqrt(max(variance, 0)) * Double(templateNorm)
                scores[y * outW + x] = denominator > 1e-6 ? Float(Double(numerator[y * outW + x]) / denominator) : 0
            }
        }
        return ScoreMap(width: outW, height: outH, scores: scores)
    }

    private static func integralImages(_ patch: GrayPatch) -> (sums: [Double], squares: [Double]) {
        let stride = patch.width + 1
        var sums = [Double](repeating: 0, count: stride * (patch.height + 1))
        var squares = sums
        for y in 0..<patch.height {
            var rowSum = 0.0, rowSquares = 0.0
            for x in 0..<patch.width {
                let v = Double(patch.values[y * patch.width + x])
                rowSum += v
                rowSquares += v * v
                sums[(y + 1) * stride + x + 1] = sums[y * stride + x + 1] + rowSum
                squares[(y + 1) * stride + x + 1] = squares[y * stride + x + 1] + rowSquares
            }
        }
        return (sums, squares)
    }
}
