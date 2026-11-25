import Foundation

/// Bar motion in metres: height above the starting position (up is positive) and vertical velocity per frame.
public struct BarSignal: Sendable {
    public let fps: Double
    public let metersPerPixel: Double
    public let height: [Double?]
    public let velocity: [Double?]
    public let horizontal: [Double?]
}

public enum TrajectoryCleaner {
    static let referenceWidth = 540.0
    static let maxJumpPixels = 5.0
    static let maxGapSeconds = 0.4
    static let smoothingSeconds = 0.07
    static let maxSpeed = 2.0

    public static func signal(from trajectory: Trajectory, plateDiameterMeters: Double = 0.45) -> BarSignal {
        let fps = trajectory.fps
        let metersPerPixel = plateDiameterMeters / (2 * trajectory.plateRadiusPx)
        var xs = trajectory.points.map { $0?.x }
        var ys = trajectory.points.map { $0?.y }

        let glitches = glitchFrames(xs, fps: fps, maxJump: maxJumpPixels * Double(trajectory.frameWidth) / referenceWidth)
        for index in glitches {
            xs[index] = nil
            ys[index] = nil
        }
        xs = filledGaps(xs, maxLength: Int(maxGapSeconds * fps))
        ys = filledGaps(ys, maxLength: Int(maxGapSeconds * fps))

        let window = Int(smoothingSeconds * fps) | 1
        let smoothY = mapRuns(ys) { SavitzkyGolay.smooth($0, window: window, order: 2) }
        guard let reference = startLevel(smoothY, fps: fps) else {
            return BarSignal(fps: fps, metersPerPixel: metersPerPixel, height: ys, velocity: ys, horizontal: xs)
        }
        var height = smoothY.map { $0.map { (reference - $0) * metersPerPixel } }
        var velocity = mapRuns(height) { SavitzkyGolay.derivative($0, window: window, order: 2, dt: 1 / fps) }
        for index in velocity.indices where abs(velocity[index] ?? 0) > maxSpeed {
            velocity[index] = nil
            height[index] = nil
        }
        let x0 = xs.compactMap { $0 }.first ?? 0
        let horizontal = xs.map { $0.map { ($0 - x0) * metersPerPixel } }
        return BarSignal(fps: fps, metersPerPixel: metersPerPixel, height: height, velocity: velocity, horizontal: horizontal)
    }

    /// Frames between a sideways jump and the jump back, when the excursion is short: the tracker sat on another object.
    static func glitchFrames(_ xs: [Double?], fps: Double, maxJump: Double) -> [Int] {
        let maxLength = Int(maxGapSeconds * fps)
        let jumps: [(index: Int, delta: Double)] = xs.indices.dropFirst().compactMap { index in
            guard let current = xs[index], let previous = xs[index - 1], abs(current - previous) > maxJump else { return nil }
            return (index, current - previous)
        }
        var frames: [Int] = []
        for jump in jumps {
            guard let back = jumps.first(where: {
                $0.index > jump.index && $0.index - jump.index <= maxLength && ($0.delta > 0) != (jump.delta > 0)
            }) else { continue }
            frames.append(contentsOf: jump.index..<back.index)
        }
        return frames
    }

    static func filledGaps(_ values: [Double?], maxLength: Int) -> [Double?] {
        var result = values
        var index = 0
        while index < values.count {
            guard values[index] == nil else { index += 1; continue }
            let start = index
            while index < values.count, values[index] == nil { index += 1 }
            guard start > 0, index < values.count, index - start <= maxLength,
                  let before = values[start - 1], let after = values[index] else { continue }
            let span = Double(index - start + 1)
            for k in start..<index {
                result[k] = before + (after - before) * Double(k - start + 1) / span
            }
        }
        return result
    }

    /// Applies `transform` to every contiguous run of non-nil values.
    static func mapRuns(_ values: [Double?], _ transform: ([Double]) -> [Double]) -> [Double?] {
        var result = values
        var index = 0
        while index < values.count {
            guard values[index] != nil else { index += 1; continue }
            let start = index
            while index < values.count, values[index] != nil { index += 1 }
            let transformed = transform(values[start..<index].compactMap { $0 })
            for (offset, value) in transformed.enumerated() { result[start + offset] = value }
        }
        return result
    }

    /// Median position over the first tracked second.
    private static func startLevel(_ ys: [Double?], fps: Double) -> Double? {
        guard let first = ys.firstIndex(where: { $0 != nil }) else { return nil }
        let sample = ys[first..<min(ys.count, first + Int(fps))].compactMap { $0 }.sorted()
        return sample[sample.count / 2]
    }
}
