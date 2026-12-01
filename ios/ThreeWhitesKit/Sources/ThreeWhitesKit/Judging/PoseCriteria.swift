import CoreGraphics
import Foundation

/// IPF criteria judged from the lifter's body pose; reliable only from the side.
public enum PoseCriteria {
    static let sideViewShoulderRatio = 0.35
    static let borderlineDepth = 0.015
    static let lockedKneeAngle = 165.0
    static let borderlineKneeAngle = 155.0
    static let lockedElbowAngle = 165.0
    static let supportStallSeconds = 0.25
    static let hitchKneeDrop = 10.0
    static let stillSpeed = 0.04
    static let nearbySeconds = 0.1
    static let medianWindowSeconds = 0.2

    public static func isSideView(_ pose: PoseFrame) -> Bool {
        let shoulders = [pose.joints[.leftShoulder], pose.joints[.rightShoulder]].compactMap { $0 }
        guard let shoulder = shoulders.first, let torso = torsoLength(pose, from: shoulder) else { return false }
        guard shoulders.count == 2 else { return true }
        return abs(shoulders[0].x - shoulders[1].x) < sideViewShoulderRatio * torso
    }

    /// Shoulder to hip, or half of shoulder to knee when the plate hides the hip.
    private static func torsoLength(_ pose: PoseFrame, from shoulder: CGPoint) -> Double? {
        if let hip = pose.joints[.leftHip] ?? pose.joints[.rightHip] {
            return hypot(shoulder.x - hip.x, shoulder.y - hip.y)
        }
        guard let knee = pose.joints[.leftKnee] ?? pose.joints[.rightKnee] else { return nil }
        return hypot(shoulder.x - knee.x, shoulder.y - knee.y) / 2
    }

    static let topHoldSeconds = 0.5
    static let topTolerance = 0.005

    /// Where the bar tops out after the rep: lockout is judged there, not on the way up.
    static func lockoutFrame(_ rep: RepPhases, in signal: BarSignal) -> Int {
        let window = rep.end...min(signal.height.count - 1, rep.end + Int(topHoldSeconds * signal.fps))
        guard let top = window.compactMap({ signal.height[$0] }).max() else { return rep.end }
        return window.first { (signal.height[$0] ?? -.infinity) >= top - topTolerance } ?? rep.end
    }

    public static func evaluate(lift: Lift, rep: RepPhases, signal: BarSignal, poses: [PoseFrame],
                                bar: @escaping (Int) -> CGPoint?) -> [CriterionResult] {
        let judge = Judge(rep: rep, signal: signal, poses: poses, bar: bar)
        switch lift {
        case .squat:
            return [judge.squatDepth(), judge.kneesLocked(.squatKneesLocked, at: [rep.start, judge.lockout])]
        case .bench:
            return [judge.elbowsBelowShoulders(), judge.benchLockout()]
        case .deadlift:
            return [judge.kneesLocked(.deadliftKneesLocked, at: [judge.lockout]), judge.shouldersBack(), judge.thighSupport()]
        }
    }

    private struct Judge {
        let rep: RepPhases
        let signal: BarSignal
        let poses: [PoseFrame]
        let bar: (Int) -> CGPoint?

        var lockout: Int { PoseCriteria.lockoutFrame(rep, in: signal) }

        func squatDepth() -> CriterionResult {
            judged(.squatDepth, at: rep.turn, onLegs: true) { p in
                guard let hip = p.point(.hip), let knee = p.point(.knee) else { return nil }
                let margin = (hip.y - knee.y) * signal.metersPerPixel
                if margin < 0 {
                    let cm = KitFormat.centimeters(-margin)
                    return .failed(reason: String(localized: "Za płytko o \(cm) cm", bundle: KitStrings.bundle))
                }
                return .passed(note: margin < borderlineDepth ? String(localized: "Głębokość na granicy", bundle: KitStrings.bundle) : nil)
            }
        }

        /// The worst look wins: a fault, then a look that could not be judged, then a borderline one.
        /// Legs Vision only guessed (behind the plate) may show a lockout but never fail it.
        func kneesLocked(_ criterion: IPFCriterion, at frames: [Int]) -> CriterionResult {
            let legs: [BodyPart] = [.hip, .knee, .ankle]
            let checks = frames.map { frame in
                let seen = judgedMedian(criterion, at: frame, measure: { pose in
                    legs.contains(where: pose.isGuessed) ? nil : pose.angle(.hip, .knee, .ankle)
                }, kneeOutcome)
                guard case .notAssessed = seen.outcome else { return seen }
                let guessed = judgedMedian(criterion, at: frame, measure: { $0.angle(.hip, .knee, .ankle) }, kneeOutcome)
                if case .failed = guessed.outcome {
                    return CriterionResult(criterion, .notAssessed(reason: String(localized: "Nogi zasłonięte przez talerz", bundle: KitStrings.bundle)))
                }
                return guessed
            }
            return checks.max { severity($0.outcome) < severity($1.outcome) } ?? CriterionResult(criterion, .passed(note: nil))
        }

        private func kneeOutcome(_ angle: Double) -> CriterionOutcome {
            if angle >= lockedKneeAngle { return .passed(note: nil) }
            if angle >= borderlineKneeAngle {
                return .passed(note: String(localized: "Wyprost kolan na granicy", bundle: KitStrings.bundle))
            }
            return .failed(reason: String(localized: "Kolana nie zablokowane", bundle: KitStrings.bundle))
        }

        private func severity(_ outcome: CriterionOutcome) -> Int {
            switch outcome {
            case .failed: 3
            case .notAssessed: 2
            case .passed(let note): note == nil ? 0 : 1
            }
        }

        func elbowsBelowShoulders() -> CriterionResult {
            judged(.benchElbowsBelowShoulders, at: rep.turn) { p in
                guard let elbow = p.point(.elbow), let shoulder = p.point(.shoulder) else { return nil }
                return elbow.y >= shoulder.y
                    ? .passed(note: nil)
                    : .failed(reason: String(localized: "Łokcie powyżej barków", bundle: KitStrings.bundle))
            }
        }

        func benchLockout() -> CriterionResult {
            judged(.benchLockout, at: lockout) { p in
                guard let angle = p.angle(.shoulder, .elbow, .wrist) else { return nil }
                return angle >= lockedElbowAngle
                    ? .passed(note: nil)
                    : .failed(reason: String(localized: "Brak wyprostu łokci", bundle: KitStrings.bundle))
            }
        }

        func shouldersBack() -> CriterionResult {
            judged(.deadliftShouldersBack, at: lockout) { p in
                guard let shoulder = p.point(.shoulder), let facing = p.facing, let barPoint = bar(lockout) else { return nil }
                return (shoulder.x - barPoint.x) * facing > 0
                    ? .failed(reason: String(localized: "Barki przed gryfem", bundle: KitStrings.bundle))
                    : .passed(note: nil)
            }
        }

        /// Resting the bar on the thighs shows as a stall between knee and hip height while the knees bend again
        /// to wedge under it; a stall with the legs still extending is a legal slow grind.
        func thighSupport() -> CriterionResult {
            guard let stall = stall() else { return CriterionResult(.deadliftNoThighSupport, .passed(note: nil)) }
            let middle = (stall.lowerBound + stall.upperBound) / 2
            let tolerance = max(3, Int(0.1 * signal.fps))
            return judged(.deadliftNoThighSupport, at: middle, onLegs: true) { p in
                guard let hip = p.point(.hip), let knee = p.point(.knee), let barPoint = bar(middle) else { return nil }
                guard barPoint.y > min(hip.y, knee.y), barPoint.y < max(hip.y, knee.y) else { return .passed(note: nil) }
                let angles = poses.filter { ($0.frameIndex >= stall.lowerBound - tolerance) && $0.frameIndex <= stall.upperBound }
                    .sorted { $0.frameIndex < $1.frameIndex }
                    .compactMap { $0.angle(.hip, .knee, .ankle) }
                guard angles.count >= 2, let first = angles.first, let lowest = angles.min() else { return nil }
                return first - lowest >= hitchKneeDrop
                    ? .failed(reason: String(localized: "Gryf podparty na udach", bundle: KitStrings.bundle))
                    : .passed(note: nil)
            }
        }

        private func stall() -> ClosedRange<Int>? {
            let base = signal.height[rep.start] ?? 0
            let range = (signal.height[rep.end] ?? 0) - base
            let minimum = max(1, Int(supportStallSeconds * signal.fps))
            var run = 0
            var longest: ClosedRange<Int>?
            for index in rep.start...rep.end {
                let h = (signal.height[index] ?? 0) - base
                let midway = h > 0.1 * range && h < 0.9 * range
                run = midway && abs(signal.velocity[index] ?? .infinity) < stillSpeed ? run + 1 : 0
                if run >= minimum, run > longest?.count ?? 0 { longest = (index - run + 1)...index }
            }
            return longest
        }

        /// No hip was found while the bar, and with it the plate, sits between the shoulders and the knees.
        private func isHipBehindPlate(_ pose: PoseFrame, at frame: Int) -> Bool {
            guard pose.point(.hip) == nil, let barPoint = bar(frame),
                  let shoulder = pose.point(.shoulder), let knee = pose.point(.knee) else { return false }
            return barPoint.y > shoulder.y && barPoint.y < knee.y
        }

        /// Side-on poses close to `frame`, nearest first.
        private func sidePoses(near frame: Int, within seconds: Double) -> [PoseFrame] {
            let tolerance = max(3, Int(seconds * signal.fps))
            return poses.filter { abs($0.frameIndex - frame) <= tolerance && isSideView($0) }
                .sorted { abs($0.frameIndex - frame) < abs($1.frameIndex - frame) }
        }

        /// Runs `assess` on the nearest pose that can answer it, reporting what made the criterion impossible to judge.
        /// A criterion judged `onLegs` fails only on legs Vision actually saw, not on legs it guessed behind the plate.
        private func judged(_ criterion: IPFCriterion, at frame: Int, onLegs: Bool = false,
                            _ assess: (PoseFrame) -> CriterionOutcome?) -> CriterionResult {
            let candidates = sidePoses(near: frame, within: nearbySeconds)
            var failedOnGuess = false
            for pose in candidates {
                guard let outcome = assess(pose) else { continue }
                if case .failed = outcome, onLegs, [BodyPart.hip, .knee, .ankle].contains(where: pose.isGuessed) {
                    failedOnGuess = true
                    continue
                }
                return CriterionResult(criterion, outcome)
            }
            let reason = failedOnGuess
                ? String(localized: "Nogi zasłonięte przez talerz", bundle: KitStrings.bundle)
                : unjudgedReason(at: frame, sidePoses: candidates)
            return CriterionResult(criterion, .notAssessed(reason: reason))
        }

        /// Judges the median of `measure` over the poses around `frame`, so a single noisy frame cannot decide.
        private func judgedMedian(_ criterion: IPFCriterion, at frame: Int, measure: (PoseFrame) -> Double?,
                                  _ classify: (Double) -> CriterionOutcome) -> CriterionResult {
            let candidates = sidePoses(near: frame, within: medianWindowSeconds)
            let values = candidates.compactMap(measure).sorted()
            guard !values.isEmpty else {
                return CriterionResult(criterion, .notAssessed(reason: unjudgedReason(at: frame, sidePoses: candidates)))
            }
            return CriterionResult(criterion, classify(values[values.count / 2]))
        }

        private func unjudgedReason(at frame: Int, sidePoses: [PoseFrame]) -> String {
            let tolerance = max(3, Int(nearbySeconds * signal.fps))
            if sidePoses.isEmpty, poses.contains(where: { abs($0.frameIndex - frame) <= tolerance }) {
                return String(localized: "Kamera nie z boku", bundle: KitStrings.bundle)
            }
            if let nearest = sidePoses.first, isHipBehindPlate(nearest, at: frame) {
                return String(localized: "Biodro zasłonięte przez talerz", bundle: KitStrings.bundle)
            }
            return String(localized: "Nie widać sylwetki", bundle: KitStrings.bundle)
        }
    }
}

private extension PoseFrame {
    /// Inner angle in degrees at `vertex`.
    func angle(_ a: BodyPart, _ vertex: BodyPart, _ b: BodyPart) -> Double? {
        guard let p = point(a), let v = point(vertex), let q = point(b) else { return nil }
        let first = atan2(p.y - v.y, p.x - v.x)
        let second = atan2(q.y - v.y, q.x - v.x)
        var degrees = abs(first - second) * 180 / .pi
        if degrees > 180 { degrees = 360 - degrees }
        return degrees
    }

    /// +1 when the lifter faces towards larger x, -1 otherwise.
    var facing: Double? {
        guard let nose = joints[.nose], let ear = joints[.leftEar] ?? joints[.rightEar] else { return nil }
        return nose.x >= ear.x ? 1 : -1
    }
}
