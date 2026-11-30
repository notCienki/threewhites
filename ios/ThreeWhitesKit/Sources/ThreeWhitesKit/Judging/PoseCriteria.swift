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
            judged(.squatDepth, at: rep.turn) { p in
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
        func kneesLocked(_ criterion: IPFCriterion, at frames: [Int]) -> CriterionResult {
            let checks = frames.map { frame in
                judged(criterion, at: frame) { p in
                    guard let angle = p.angle(.hip, .knee, .ankle) else { return nil }
                    if angle >= lockedKneeAngle { return .passed(note: nil) }
                    if angle >= borderlineKneeAngle {
                        return .passed(note: String(localized: "Wyprost kolan na granicy", bundle: KitStrings.bundle))
                    }
                    return .failed(reason: String(localized: "Kolana nie zablokowane", bundle: KitStrings.bundle))
                }
            }
            return checks.max { severity($0.outcome) < severity($1.outcome) } ?? CriterionResult(criterion, .passed(note: nil))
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
            return judged(.deadliftNoThighSupport, at: middle) { p in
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

        /// Runs `assess` on the pose nearest to `frame`, reporting what made the criterion impossible to judge.
        private func judged(_ criterion: IPFCriterion, at frame: Int,
                            _ assess: (PoseFrame) -> CriterionOutcome?) -> CriterionResult {
            let tolerance = max(3, Int(0.1 * signal.fps))
            guard let pose = poses.filter({ abs($0.frameIndex - frame) <= tolerance })
                .min(by: { abs($0.frameIndex - frame) < abs($1.frameIndex - frame) }) else {
                return CriterionResult(criterion, .notAssessed(reason: String(localized: "Nie widać sylwetki", bundle: KitStrings.bundle)))
            }
            guard isSideView(pose) else {
                return CriterionResult(criterion, .notAssessed(reason: String(localized: "Kamera nie z boku", bundle: KitStrings.bundle)))
            }
            guard let outcome = assess(pose) else {
                let reason = isHipBehindPlate(pose, at: frame)
                    ? String(localized: "Biodro zasłonięte przez talerz", bundle: KitStrings.bundle)
                    : String(localized: "Nie widać sylwetki", bundle: KitStrings.bundle)
                return CriterionResult(criterion, .notAssessed(reason: reason))
            }
            return CriterionResult(criterion, outcome)
        }
    }
}

private enum Limb {
    case shoulder, elbow, wrist, hip, knee, ankle

    var joints: (left: Joint, right: Joint) {
        switch self {
        case .shoulder: (.leftShoulder, .rightShoulder)
        case .elbow: (.leftElbow, .rightElbow)
        case .wrist: (.leftWrist, .rightWrist)
        case .hip: (.leftHip, .rightHip)
        case .knee: (.leftKnee, .rightKnee)
        case .ankle: (.leftAnkle, .rightAnkle)
        }
    }
}

private extension PoseFrame {
    /// The body side facing the camera: the one with more detected joints.
    var nearLeft: Bool {
        let limbs: [Limb] = [.shoulder, .elbow, .wrist, .hip, .knee, .ankle]
        let left = limbs.filter { joints[$0.joints.left] != nil }.count
        let right = limbs.filter { joints[$0.joints.right] != nil }.count
        return left >= right
    }

    func point(_ limb: Limb) -> CGPoint? {
        let preferred = nearLeft ? limb.joints.left : limb.joints.right
        let other = nearLeft ? limb.joints.right : limb.joints.left
        return joints[preferred] ?? joints[other]
    }

    /// Inner angle in degrees at `vertex`.
    func angle(_ a: Limb, _ vertex: Limb, _ b: Limb) -> Double? {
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
