import Foundation

/// Savitzky–Golay filtering by local least-squares polynomial fits; windows are shifted inwards at the edges.
enum SavitzkyGolay {
    static func smooth(_ x: [Double], window: Int, order: Int) -> [Double] {
        fits(x, window: window, order: order).map { $0[0] }
    }

    static func derivative(_ x: [Double], window: Int, order: Int, dt: Double) -> [Double] {
        fits(x, window: window, order: order).map { $0.count > 1 ? $0[1] / dt : 0 }
    }

    /// Polynomial coefficients (in powers of the offset from each sample) fitted around every sample.
    private static func fits(_ x: [Double], window: Int, order: Int) -> [[Double]] {
        let n = x.count
        guard n > 0 else { return [] }
        let size = min(window, n)
        let degree = min(order, size - 1)
        return (0..<n).map { i in
            let start = min(max(0, i - size / 2), n - size)
            let offsets = (start..<start + size).map { Double($0 - i) }
            return leastSquares(offsets: offsets, values: Array(x[start..<start + size]), degree: degree)
        }
    }

    private static func leastSquares(offsets: [Double], values: [Double], degree: Int) -> [Double] {
        let terms = degree + 1
        var matrix = [[Double]](repeating: [Double](repeating: 0, count: terms + 1), count: terms)
        for (t, value) in zip(offsets, values) {
            let powers = (0..<terms).map { pow(t, Double($0)) }
            for row in 0..<terms {
                for column in 0..<terms {
                    matrix[row][column] += powers[row] * powers[column]
                }
                matrix[row][terms] += powers[row] * value
            }
        }
        return solve(matrix)
    }

    private static func solve(_ augmented: [[Double]]) -> [Double] {
        var m = augmented
        let size = m.count
        for column in 0..<size {
            let pivot = (column..<size).max { abs(m[$0][column]) < abs(m[$1][column]) } ?? column
            m.swapAt(column, pivot)
            let divisor = m[column][column]
            guard divisor != 0 else { continue }
            for k in column...size { m[column][k] /= divisor }
            for row in 0..<size where row != column {
                let factor = m[row][column]
                for k in column...size { m[row][k] -= factor * m[column][k] }
            }
        }
        return m.map { $0[size] }
    }
}
