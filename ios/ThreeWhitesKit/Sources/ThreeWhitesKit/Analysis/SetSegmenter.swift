import Foundation

public enum SetSegmenter {
    static let maxRestSeconds = 8.0
    static let rackedSeconds = 3.0
    static let rackTolerance = 0.03

    /// Groups consecutive reps into sets: a new set starts after a long pause or after the bar rested at its starting height.
    public static func sets(_ reps: [RepPhases], in signal: BarSignal) -> [[RepPhases]] {
        var sets: [[RepPhases]] = []
        for rep in reps {
            if let previous = sets.last?.last, !isSplit(between: previous, and: rep, in: signal) {
                sets[sets.count - 1].append(rep)
            } else {
                sets.append([rep])
            }
        }
        return sets
    }

    private static func isSplit(between previous: RepPhases, and next: RepPhases, in s: BarSignal) -> Bool {
        if Double(next.start - previous.end) / s.fps > maxRestSeconds { return true }
        let rackedFrames = s.height[previous.end..<next.start].filter { abs($0 ?? .infinity) < rackTolerance }.count
        return Double(rackedFrames) / s.fps > rackedSeconds
    }
}
