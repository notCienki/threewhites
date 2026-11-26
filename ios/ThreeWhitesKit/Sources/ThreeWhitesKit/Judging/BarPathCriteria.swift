import Foundation

/// IPF criteria that can be judged from the bar path alone.
public enum BarPathCriteria {
    static let failingPause = 0.20
    static let safePause = 0.50
    static let maxDrop = 0.01
    static let stillSpeed = 0.04
    static let stopSeconds = 0.1
    static let sinkZone = 0.10
    static let arrivalTolerance = 0.02
    static let lockoutZone = 0.97

    public static func evaluate(_ rep: RepPhases, in s: BarSignal, lift: Lift) -> [CriterionResult] {
        switch lift {
        case .bench:
            [pause(rep, s), sinking(rep, s), downwardPress(rep, s)]
        case .squat:
            [downwardAscent(rep, s)]
        case .deadlift:
            [downwardBeforeLockout(rep, s)]
        }
    }

    private static func pause(_ rep: RepPhases, _ s: BarSignal) -> CriterionResult {
        let seconds = Double(rep.pauseEnd - rep.pauseStart + 1) / s.fps
        let outcome: CriterionOutcome = switch seconds {
        case ..<failingPause:
            .failed(reason: String(localized: "Pauza za krótka: \(KitFormat.seconds(seconds)) s", bundle: KitStrings.bundle))
        case ..<safePause:
            .passed(note: String(localized: "Pauza na granicy", bundle: KitStrings.bundle))
        default:
            .passed(note: nil)
        }
        return CriterionResult(.benchMotionlessPause, outcome)
    }

    /// The bar stopped above the chest and then sank further before the press.
    private static func sinking(_ rep: RepPhases, _ s: BarSignal) -> CriterionResult {
        let bottom = height(s, rep.turn)
        var zoneStart = rep.pauseStart
        while zoneStart > 0, height(s, zoneStart - 1) - bottom < sinkZone { zoneStart -= 1 }
        let minStill = max(1, Int(stopSeconds * s.fps))
        let stop = (zoneStart..<rep.pauseStart).first { index in
            let window = index..<min(rep.pauseStart, index + minStill)
            return window.count == minStill
                && window.allSatisfy { abs(s.velocity[$0] ?? .infinity) < stillSpeed && height(s, $0) - bottom > maxDrop }
        }
        guard let stop else { return CriterionResult(.benchNoSinking, .passed(note: nil)) }
        let sink = KitFormat.centimeters(height(s, stop) - bottom)
        return CriterionResult(.benchNoSinking, .failed(reason: String(localized: "Gryf zapadł się o \(sink) cm po zatrzymaniu", bundle: KitStrings.bundle)))
    }

    private static func downwardPress(_ rep: RepPhases, _ s: BarSignal) -> CriterionResult {
        let drop = largestDrop(s, rep.pauseEnd...rep.end)
        guard drop > maxDrop else { return CriterionResult(.benchNoDownwardPress, .passed(note: nil)) }
        let cm = KitFormat.centimeters(drop)
        return CriterionResult(.benchNoDownwardPress, .failed(reason: String(localized: "Gryf opadł o \(cm) cm w trakcie wyciskania", bundle: KitStrings.bundle)))
    }

    /// Covers double bouncing: measured from the first arrival at the bottom, not from the deepest point.
    private static func downwardAscent(_ rep: RepPhases, _ s: BarSignal) -> CriterionResult {
        let bottom = height(s, rep.turn)
        let arrival = (rep.start...rep.turn).first { height(s, $0) <= bottom + arrivalTolerance } ?? rep.turn
        let firstRise = (arrival...rep.end).first { (s.velocity[$0] ?? 0) > 0 } ?? rep.turn
        let drop = largestDrop(s, firstRise...rep.end)
        guard drop > maxDrop else { return CriterionResult(.squatNoDownwardAscent, .passed(note: nil)) }
        let cm = KitFormat.centimeters(drop)
        return CriterionResult(.squatNoDownwardAscent, .failed(reason: String(localized: "Gryf opadł o \(cm) cm podczas wstawania", bundle: KitStrings.bundle)))
    }

    /// Settling as the shoulders come back at the very top is allowed (IPF 4.3 (4)).
    private static func downwardBeforeLockout(_ rep: RepPhases, _ s: BarSignal) -> CriterionResult {
        let base = height(s, rep.start)
        let settleFloor = base + lockoutZone * (height(s, rep.end) - base)
        let drop = largestDrop(s, rep.start...rep.end) { height(s, $0) < settleFloor }
        guard drop > maxDrop else { return CriterionResult(.deadliftNoDownwardBeforeLockout, .passed(note: nil)) }
        let cm = KitFormat.centimeters(drop)
        return CriterionResult(.deadliftNoDownwardBeforeLockout, .failed(reason: String(localized: "Gryf opadł o \(cm) cm przed wyprostem", bundle: KitStrings.bundle)))
    }

    /// Largest fall below the highest point reached so far, counting only frames accepted by `counts`.
    private static func largestDrop(_ s: BarSignal, _ range: ClosedRange<Int>, counts: (Int) -> Bool = { _ in true }) -> Double {
        var highest = -Double.infinity
        var drop = 0.0
        for index in range {
            let h = height(s, index)
            highest = max(highest, h)
            if counts(index) { drop = max(drop, highest - h) }
        }
        return drop
    }

    private static func height(_ s: BarSignal, _ index: Int) -> Double {
        s.height[index] ?? 0
    }
}
