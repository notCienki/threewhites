import Foundation

/// Frame indices of one repetition. `turn` is the bottom (squat, bench) or the lockout (deadlift).
/// For the deadlift `pauseStart == pauseEnd == turn`.
public struct RepPhases: Equatable, Codable, Sendable {
    public let start: Int
    public let turn: Int
    public let pauseStart: Int
    public let pauseEnd: Int
    public let end: Int

    public init(start: Int, turn: Int, pauseStart: Int, pauseEnd: Int, end: Int) {
        self.start = start
        self.turn = turn
        self.pauseStart = pauseStart
        self.pauseEnd = pauseEnd
        self.end = end
    }
}

public enum RepSegmenter {
    static let minRange = 0.15
    static let pauseTolerance = 0.008
    static let movingSpeed = 0.02
    static let stillSpeed = 0.04
    static let topTolerance = 0.01
    static let minRepSpacingSeconds = 0.8
    static let searchSeconds = 6.0
    static let rackTolerance = 0.03
    static let lockoutRise = 0.02
    static let pressingSpeed = 0.1
    static let renewedPressSeconds = 1.0
    static let liftOffHeight = 0.05
    static let floorPercentile = 0.1
    static let minShareOfLongestPull = 0.6

    public static func reps(in signal: BarSignal, lift: Lift) -> [RepPhases] {
        switch lift {
        case .squat, .bench: descendFirstReps(in: signal, excludeRackDips: lift == .bench)
        case .deadlift: liftFirstReps(in: signal)
        }
    }

    // MARK: Squat and bench: down, (pause), up.

    private static func descendFirstReps(in s: BarSignal, excludeRackDips: Bool) -> [RepPhases] {
        let h = s.height
        let filled = h.map { $0 ?? (h.compactMap { $0 }.max() ?? 0) }
        let bottoms = peaks(filled.map { -$0 }, minProminence: minRange, minDistance: Int(minRepSpacingSeconds * s.fps))
        let reach = Int(searchSeconds * s.fps)
        return bottoms.enumerated().compactMap { order, bottom in
            let lower = order > 0 ? bottoms[order - 1] : max(0, bottom - reach)
            let upper = order + 1 < bottoms.count ? bottoms[order + 1] : min(h.count - 1, bottom + reach)
            guard let topBefore = argmax(h, lower...bottom), let topAfter = argmax(h, bottom...upper),
                  let bottomHeight = h[bottom], let finalTop = h[topAfter],
                  !h[topBefore...topAfter].contains(where: { $0 == nil }) else { return nil }
            // The recording starts with the bar in the rack, so a dip back to that height is a rerack, not a rep.
            if excludeRackDips, abs(bottomHeight) < rackTolerance { return nil }

            var pauseStart = bottom
            while pauseStart > topBefore, (h[pauseStart - 1] ?? .infinity) - bottomHeight < pauseTolerance { pauseStart -= 1 }
            var pauseEnd = bottom
            while pauseEnd < topAfter, (h[pauseEnd + 1] ?? .infinity) - bottomHeight < pauseTolerance { pauseEnd += 1 }
            var start = pauseStart
            while start > topBefore, (s.velocity[start - 1] ?? 0) < -movingSpeed { start -= 1 }
            var end = pauseEnd
            while end < topAfter, (h[end] ?? 0) < finalTop - topTolerance { end += 1 }
            if let lockout = lockout(after: pauseEnd, before: end, in: s) { end = lockout }

            guard (h[end] ?? 0) - bottomHeight >= minRange else { return nil }
            return RepPhases(start: start, turn: bottom, pauseStart: pauseStart, pauseEnd: pauseEnd, end: end)
        }
    }

    /// The press ends where the bar first stops rising for good: it never gets much higher, or it is not
    /// pressed fast again within a second. Settling and slow drift afterwards are not part of the rep.
    private static func lockout(after pauseEnd: Int, before limit: Int, in s: BarSignal) -> Int? {
        guard pauseEnd < limit else { return nil }
        var highestAfter = [Double](repeating: -.infinity, count: limit - pauseEnd + 1)
        for index in stride(from: limit, through: pauseEnd, by: -1) {
            let next = index < limit ? highestAfter[index - pauseEnd + 1] : -.infinity
            highestAfter[index - pauseEnd] = max(next, s.height[index] ?? -.infinity)
        }
        let reach = Int(renewedPressSeconds * s.fps)
        return (pauseEnd + 1...limit).first { index in
            guard let h = s.height[index], (s.velocity[index] ?? .infinity) <= stillSpeed else { return false }
            let pressedAgain = s.velocity[index...min(s.velocity.count - 1, index + reach)].contains { ($0 ?? 0) > pressingSpeed }
            return highestAfter[index - pauseEnd] - h < lockoutRise || !pressedAgain
        }
    }

    // MARK: Deadlift: up from the floor, lockout, down.

    private static func liftFirstReps(in s: BarSignal) -> [RepPhases] {
        let h = s.height
        let filled = h.map { $0 ?? (h.compactMap { $0 }.min() ?? 0) }
        let tops = peaks(filled, minProminence: minRange, minDistance: Int(minRepSpacingSeconds * s.fps))
        let reach = Int(searchSeconds * s.fps)
        let settle = max(1, Int(0.1 * s.fps))
        let pulls = tops.enumerated().compactMap { order, top -> (rep: RepPhases, range: Double)? in
            let lower = order > 0 ? tops[order - 1] : max(0, top - reach)
            guard let floor = argmin(h, lower...top), let lowest = h[floor], let topHeight = h[top],
                  !h[floor...top].contains(where: { $0 == nil }) else { return nil }
            // Where the bar rests, not its lowest point: a dropped bar squashes the plates and bounces below it.
            let resting = h[lower...top].compactMap { $0 }.sorted()
            let floorHeight = max(lowest, resting[Int(floorPercentile * Double(resting.count - 1))])
            guard topHeight - floorHeight >= minRange else { return nil }
            // The pull starts at lift-off: back from the top through the whole climb, not from the rest on the floor,
            // whose jitter would otherwise count as a slow start. A stall at the knees is well above lift-off height.
            var start = top
            while start > floor,
                  (h[start - 1] ?? floorHeight) - floorHeight > liftOffHeight || (s.velocity[start - 1] ?? 0) > movingSpeed {
                start -= 1
            }
            var lockout = start
            while lockout < top {
                let window = s.velocity[lockout..<min(h.count, lockout + settle)]
                if (h[lockout] ?? 0) >= topHeight - 2 * topTolerance, window.allSatisfy({ abs($0 ?? .infinity) < stillSpeed }) { break }
                lockout += 1
            }
            return (RepPhases(start: start, turn: lockout, pauseStart: lockout, pauseEnd: lockout, end: lockout), topHeight - floorHeight)
        }
        // Every deadlift goes from the floor to lockout; a much shorter rise is the bar picked up or bounced, not a rep.
        let longest = pulls.map(\.range).max() ?? 0
        return pulls.filter { $0.range >= minShareOfLongestPull * longest }.map(\.rep)
    }

    // MARK: Helpers

    /// Indices of local maxima whose topographic prominence is at least `minProminence`,
    /// keeping the higher one when two are closer than `minDistance`.
    static func peaks(_ x: [Double], minProminence: Double, minDistance: Int) -> [Int] {
        guard x.count > 2 else { return [] }
        var candidates: [Int] = []
        var index = 1
        while index < x.count - 1 {
            if x[index] > x[index - 1] {
                var plateauEnd = index
                while plateauEnd + 1 < x.count, x[plateauEnd + 1] == x[index] { plateauEnd += 1 }
                if plateauEnd + 1 < x.count, x[plateauEnd + 1] < x[index] {
                    candidates.append(index)
                }
                index = plateauEnd + 1
            } else {
                index += 1
            }
        }
        let prominent = candidates.filter { prominence(of: $0, in: x) >= minProminence }
        var kept: [Int] = []
        for peak in prominent.sorted(by: { x[$0] > x[$1] }) where kept.allSatisfy({ abs($0 - peak) >= minDistance }) {
            kept.append(peak)
        }
        return kept.sorted()
    }

    private static func prominence(of peak: Int, in x: [Double]) -> Double {
        var leftMin = x[peak]
        var i = peak - 1
        while i >= 0, x[i] <= x[peak] { leftMin = min(leftMin, x[i]); i -= 1 }
        var rightMin = x[peak]
        i = peak + 1
        while i < x.count, x[i] <= x[peak] { rightMin = min(rightMin, x[i]); i += 1 }
        return x[peak] - max(leftMin, rightMin)
    }

    static func argmax(_ values: [Double?], _ range: ClosedRange<Int>) -> Int? {
        known(values, range).max { $0.value < $1.value }?.index
    }

    static func argmin(_ values: [Double?], _ range: ClosedRange<Int>) -> Int? {
        known(values, range).min { $0.value < $1.value }?.index
    }

    private static func known(_ values: [Double?], _ range: ClosedRange<Int>) -> [(index: Int, value: Double)] {
        range.compactMap { index in values[index].map { (index, $0) } }
    }
}
