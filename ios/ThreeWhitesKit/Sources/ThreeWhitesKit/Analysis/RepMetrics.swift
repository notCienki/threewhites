import Foundation

public struct StickingPoint: Equatable, Codable, Sendable {
    public let heightAboveTurnMeters: Double
    public let fractionOfRange: Double
    public let minVelocity: Double
    /// Video frame of the slowest moment; nil for reps analysed before it was recorded.
    public let frameIndex: Int?

    public init(heightAboveTurnMeters: Double, fractionOfRange: Double, minVelocity: Double, frameIndex: Int? = nil) {
        self.heightAboveTurnMeters = heightAboveTurnMeters
        self.fractionOfRange = fractionOfRange
        self.minVelocity = minVelocity
        self.frameIndex = frameIndex
    }
}

public struct RepMetrics: Equatable, Codable, Sendable {
    public let rangeMeters: Double
    public let eccentricSeconds: Double
    public let pauseSeconds: Double
    public let concentricSeconds: Double
    public let meanVelocity: Double
    public let peakVelocity: Double
    public let stickingPoint: StickingPoint?
    /// Furthest the bar strays sideways from where the press started, until it tops out.
    public let horizontalDriftMeters: Double

    public init(rangeMeters: Double, eccentricSeconds: Double, pauseSeconds: Double, concentricSeconds: Double, meanVelocity: Double, peakVelocity: Double, stickingPoint: StickingPoint?, horizontalDriftMeters: Double = 0) {
        self.rangeMeters = rangeMeters
        self.eccentricSeconds = eccentricSeconds
        self.pauseSeconds = pauseSeconds
        self.concentricSeconds = concentricSeconds
        self.meanVelocity = meanVelocity
        self.peakVelocity = peakVelocity
        self.stickingPoint = stickingPoint
        self.horizontalDriftMeters = horizontalDriftMeters
    }

    static let stickingSmoothingSeconds = 0.15
    static let stickingDropRatio = 0.5
    static let reaccelerationSpeed = 0.05
    static let stickingSearchFraction = 0.8

    public static func measure(_ rep: RepPhases, in s: BarSignal, lift: Lift) -> RepMetrics {
        let concentricStart = lift == .deadlift ? rep.start : rep.pauseEnd
        let base = height(s, lift == .deadlift ? rep.start : rep.turn)
        let top = height(s, rep.end)
        let range = top - base
        let concentricSeconds = Double(rep.end - concentricStart) / s.fps
        let concentricVelocity = (concentricStart...rep.end).map { s.velocity[$0] ?? 0 }
        let isDeadlift = lift == .deadlift
        return RepMetrics(
            rangeMeters: range,
            eccentricSeconds: isDeadlift ? 0 : Double(rep.pauseStart - rep.start) / s.fps,
            pauseSeconds: isDeadlift ? 0 : Double(rep.pauseEnd - rep.pauseStart + 1) / s.fps,
            concentricSeconds: concentricSeconds,
            meanVelocity: concentricSeconds > 0 ? (top - height(s, concentricStart)) / concentricSeconds : 0,
            peakVelocity: concentricVelocity.max() ?? 0,
            stickingPoint: stickingPoint(s, from: concentricStart, to: rep.end, base: base, range: range),
            horizontalDriftMeters: horizontalDrift(s, rep: rep, lift: lift)
        )
    }

    static let pathSpreadLevels = 10

    /// Sideways bar position at ten equal heights of each rep's press, compared with the reps' average path.
    public static func pathSpread(_ reps: [RepPhases], in s: BarSignal, lift: Lift) -> Double {
        guard reps.count > 1 else { return 0 }
        let paths = reps.compactMap { pressPath($0, in: s, lift: lift) }
        guard paths.count > 1 else { return 0 }
        var total = 0.0
        for level in 0..<pathSpreadLevels {
            let values = paths.map { $0[level] }
            let mean = values.reduce(0, +) / Double(values.count)
            total += values.map { abs($0 - mean) }.reduce(0, +)
        }
        return total / Double(pathSpreadLevels * paths.count)
    }

    /// The bar's sideways offset from the bottom at each tenth of the press height; nil if part of it is missing.
    private static func pressPath(_ rep: RepPhases, in s: BarSignal, lift: Lift) -> [Double]? {
        let bottom = lift == .deadlift ? rep.start : rep.turn
        let top = PoseCriteria.lockoutFrame(rep, in: s)
        guard let originX = s.horizontal[bottom], let low = s.height[bottom], let high = s.height[top], high > low else { return nil }
        let press = (lift == .deadlift ? rep.start : rep.pauseEnd)...top
        var path: [Double] = []
        for level in 1...pathSpreadLevels {
            let target = low + (high - low) * Double(level) / Double(pathSpreadLevels)
            let index = press.first { (s.height[$0] ?? -.infinity) >= target - 1e-9 } ?? top
            guard let x = s.horizontal[index] else { return nil }
            path.append(x - originX)
        }
        return path
    }

    /// Measured from the bar's position at the bottom (deadlift: on the floor) until it tops out.
    private static func horizontalDrift(_ s: BarSignal, rep: RepPhases, lift: Lift) -> Double {
        guard let origin = s.horizontal[lift == .deadlift ? rep.start : rep.turn] else { return 0 }
        let top = PoseCriteria.lockoutFrame(rep, in: s)
        return (rep.start...top).compactMap { s.horizontal[$0] }.map { abs($0 - origin) }.max() ?? 0
    }

    /// A clear slowdown after the first velocity peak, followed by re-acceleration, below 80 % of the range.
    private static func stickingPoint(_ s: BarSignal, from start: Int, to end: Int, base: Double, range: Double) -> StickingPoint? {
        let length = end - start
        guard range > 0, Double(length) > 0.3 * s.fps else { return nil }
        let window = Int(stickingSmoothingSeconds * s.fps) | 1
        let velocity = SavitzkyGolay.smooth((start...end).map { s.velocity[$0] ?? 0 }, window: window, order: 1)
        let peakSearch = max(2, Int(0.4 * Double(length)))
        guard let peak = velocity.prefix(peakSearch).indices.max(by: { velocity[$0] < velocity[$1] }) else { return nil }
        let searchEnd = (start...end).first { height(s, $0) >= base + stickingSearchFraction * range }
            .map { $0 - start } ?? Int(stickingSearchFraction * Double(length))
        guard searchEnd > peak + 2,
              let slowest = (peak..<searchEnd).min(by: { velocity[$0] < velocity[$1] }) else { return nil }
        let reaccelerates = (velocity[slowest...].max() ?? 0) - velocity[slowest] > reaccelerationSpeed
        guard reaccelerates, velocity[slowest] < stickingDropRatio * velocity[peak] else { return nil }
        let heightAbove = height(s, start + slowest) - base
        return StickingPoint(heightAboveTurnMeters: heightAbove, fractionOfRange: heightAbove / range,
                             minVelocity: velocity[slowest], frameIndex: start + slowest)
    }

    private static func height(_ s: BarSignal, _ index: Int) -> Double {
        s.height[index] ?? 0
    }
}

public struct SetMetrics: Equatable, Codable, Sendable {
    public let reps: [RepMetrics]
    public let velocityLossPercent: Double
    /// How far the reps' bar paths are from their average path (mean sideways distance).
    public let pathSpreadMeters: Double

    public init(reps: [RepMetrics], pathSpreadMeters: Double = 0) {
        self.reps = reps
        self.pathSpreadMeters = pathSpreadMeters
        let best = reps.map(\.meanVelocity).max() ?? 0
        let last = reps.last?.meanVelocity ?? 0
        velocityLossPercent = reps.count > 1 && best > 0 ? (best - last) / best * 100 : 0
    }
}
