import CoreGraphics
import Foundation

public enum BodyAngle: String, CaseIterable, Sendable {
    /// Hip–knee–ankle; 180° is a straight leg.
    case knee
    /// Shoulder–hip–knee; 180° is standing tall.
    case hip
    /// Shoulder–hip line from upright; 0° is upright, 90° is horizontal.
    case torso
    /// Shoulder–elbow–wrist; 180° is a straight arm.
    case elbow
}

public struct AngleSample: Equatable, Sendable {
    public let time: Double
    public let degrees: Double
}

public enum BodyAngles {
    /// Longer than this without the body and an angle curve is broken rather than bridged.
    public static let maxGapSeconds = 0.2
    static let nearestSampleSeconds = 0.1

    public static func angles(for lift: Lift) -> [BodyAngle] {
        lift == .bench ? [.elbow] : [.knee, .hip, .torso]
    }

    public static func angle(_ angle: BodyAngle, in frame: BodyFrame, frameSize: CGSize) -> Double? {
        func pixels(_ part: BodyPart) -> CGPoint? {
            frame.parts[part].map { CGPoint(x: $0.x * frameSize.width, y: $0.y * frameSize.height) }
        }
        switch angle {
        case .knee: return inner(pixels(.hip), pixels(.knee), pixels(.ankle))
        case .hip: return inner(pixels(.shoulder), pixels(.hip), pixels(.knee))
        case .elbow: return inner(pixels(.shoulder), pixels(.elbow), pixels(.wrist))
        case .torso:
            guard let shoulder = pixels(.shoulder), let hip = pixels(.hip) else { return nil }
            return atan2(abs(shoulder.x - hip.x), hip.y - shoulder.y) * 180 / .pi
        }
    }

    /// The angle through the frames, each value the median of itself and its neighbours so one bad frame cannot spike.
    public static func series(_ angle: BodyAngle, in frames: [BodyFrame], frameSize: CGSize) -> [AngleSample] {
        let raw = frames.sorted { $0.time < $1.time }.compactMap { frame in
            Self.angle(angle, in: frame, frameSize: frameSize).map { AngleSample(time: frame.time, degrees: $0) }
        }
        return raw.indices.map { index in
            let neighbours = [index - 1, index, index + 1].filter {
                raw.indices.contains($0) && abs(raw[$0].time - raw[index].time) <= maxGapSeconds
            }
            let values = neighbours.map { raw[$0].degrees }.sorted()
            return AngleSample(time: raw[index].time, degrees: values[values.count / 2])
        }
    }

    /// Runs of samples without a gap, to draw as separate lines.
    public static func segments(_ series: [AngleSample]) -> [[AngleSample]] {
        var result: [[AngleSample]] = []
        for sample in series {
            if let last = result.last?.last, sample.time - last.time <= maxGapSeconds {
                result[result.count - 1].append(sample)
            } else {
                result.append([sample])
            }
        }
        return result
    }

    public static func value(at time: Double, in series: [AngleSample]) -> Double? {
        series.filter { abs($0.time - time) <= nearestSampleSeconds }
            .min { abs($0.time - time) < abs($1.time - time) }?.degrees
    }

    private static func inner(_ a: CGPoint?, _ vertex: CGPoint?, _ b: CGPoint?) -> Double? {
        guard let a, let vertex, let b else { return nil }
        var degrees = abs(atan2(a.y - vertex.y, a.x - vertex.x) - atan2(b.y - vertex.y, b.x - vertex.x)) * 180 / .pi
        if degrees > 180 { degrees = 360 - degrees }
        return degrees
    }
}

public enum RepMoment: String, Sendable {
    case start, bottom, sticking, lockout
}

public struct MomentAngles: Equatable, Sendable {
    public let moment: RepMoment
    public let time: Double
    public let values: [BodyAngle: Double]
}

public enum BodyMoments {
    /// The body at the moments a coach looks at: off the floor (deadlift) or at the bottom, at the sticking point,
    /// and at the top; moments when the body was not seen are left out.
    public static func moments(of rep: RepAnalysis, lift: Lift, fps: Double, frameSize: CGSize) -> [MomentAngles] {
        guard let body = rep.body else { return [] }
        let first: (RepMoment, Int) = lift == .deadlift ? (.start, rep.phases.start) : (.bottom, rep.phases.turn)
        let frames = [first, rep.metrics.stickingPoint?.frameIndex.map { (RepMoment.sticking, $0) }, (.lockout, rep.phases.end)]
            .compactMap { $0 }
        let series = BodyAngles.angles(for: lift).map { ($0, BodyAngles.series($0, in: body, frameSize: frameSize)) }
        return frames.compactMap { moment, frame in
            let time = Double(frame) / fps
            var values: [BodyAngle: Double] = [:]
            for (angle, samples) in series { values[angle] = BodyAngles.value(at: time, in: samples) }
            return values.isEmpty ? nil : MomentAngles(moment: moment, time: time, values: values)
        }
    }
}
