import Foundation
@testable import ThreeWhitesKit

/// Builds bar-height profiles (metres, up positive) and turns them into cleaned signals.
struct HeightProfile {
    let fps: Double
    private(set) var heights: [Double] = []

    init(fps: Double = 60, start: Double = 0) {
        self.fps = fps
        heights = [start]
    }

    var current: Double { heights.last ?? 0 }

    mutating func hold(_ seconds: Double) {
        heights += Array(repeating: current, count: Int(seconds * fps))
    }

    /// Smooth (cosine-eased) move to `target`.
    mutating func move(to target: Double, in seconds: Double) {
        let from = current
        let frames = max(1, Int(seconds * fps))
        heights += (1...frames).map { frame in
            let t = Double(frame) / Double(frames)
            return from + (target - from) * (1 - cos(.pi * t)) / 2
        }
    }

    /// The bar resting where it is, with the few millimetres of jitter a real track has.
    mutating func rest(_ seconds: Double, jitter: Double = 0.004) {
        let level = current
        heights += (0..<Int(seconds * fps)).map { level + jitter * sin(Double($0) * 2.1) * cos(Double($0) * 0.7) }
    }

    /// Constant-speed move to `target`.
    mutating func glide(to target: Double, in seconds: Double) {
        let from = current
        let frames = max(1, Int(seconds * fps))
        heights += (1...frames).map { from + (target - from) * Double($0) / Double(frames) }
    }

    var signal: BarSignal {
        TrajectoryCleaner.signal(from: trajectory(fps: fps, ys: heights.map { 500 - $0 / syntheticMetersPerPixel }))
    }
}

/// Unrack, `reps` paused reps, rerack. `stallAtFraction` adds a near-stop on the way up.
func syntheticBenchSet(reps: Int, rom: Double, pause: Double, stallAtFraction: Double? = nil) -> BarSignal {
    var p = HeightProfile()
    p.hold(1)
    p.move(to: 0.15, in: 0.5)
    p.hold(1)
    let top = 0.15
    for _ in 0..<reps {
        p.move(to: top - rom, in: 0.9)
        p.hold(pause)
        if let stall = stallAtFraction {
            p.move(to: top - rom + rom * stall, in: 0.3)
            p.glide(to: top - rom + rom * stall + 0.02, in: 0.6)
            p.move(to: top, in: 0.8)
        } else {
            p.move(to: top, in: 1.0)
        }
        p.hold(0.6)
    }
    p.hold(0.5)
    p.move(to: 0, in: 0.5)
    p.hold(1)
    return p.signal
}

/// Deadlift reps from the floor.
func syntheticDeadliftSet(reps: Int, rom: Double) -> BarSignal {
    var p = HeightProfile()
    p.hold(1.5)
    for _ in 0..<reps {
        p.move(to: rom, in: 1.0)
        p.hold(0.6)
        p.move(to: 0, in: 0.8)
        p.hold(1.2)
    }
    return p.signal
}

/// Deadlift reps pulled in `pull` seconds, each from a rest on the floor; `bump` adds a short pick-up after the set.
func syntheticDeadliftsFromRest(reps: Int, rom: Double, pull: Double, bump: Double? = nil) -> BarSignal {
    var p = HeightProfile()
    p.rest(2)
    for _ in 0..<reps {
        p.move(to: rom, in: pull)
        p.hold(0.8)
        // Dropped to the floor: the plates squash and bounce a few centimetres below where the bar then rests.
        p.move(to: -0.03, in: 0.5)
        p.move(to: 0.025, in: 0.15)
        p.rest(4)
        p.move(to: 0, in: 0.3)
    }
    if let bump {
        p.move(to: bump, in: 0.3)
        p.move(to: 0, in: 0.3)
        p.rest(2)
    }
    return p.signal
}

func reps(_ fixture: String, lift: Lift = .bench) -> [RepPhases] {
    RepSegmenter.reps(in: TrajectoryCleaner.signal(from: Fixture.load(fixture)), lift: lift)
}

/// Two bench sets (3 and 2 reps) separated by a rest with the bar in the rack.
func twoSetsSignal(restSeconds: Double) -> BarSignal {
    var p = HeightProfile()
    p.hold(1)
    for reps in [3, 2] {
        p.move(to: 0.15, in: 0.5)
        p.hold(1)
        for _ in 0..<reps {
            p.move(to: -0.26, in: 0.9)
            p.hold(0.5)
            p.move(to: 0.15, in: 1.0)
            p.hold(0.6)
        }
        p.move(to: 0, in: 0.5)
        p.hold(reps == 3 ? restSeconds : 1)
    }
    return p.signal
}

func firstSet(_ fixture: String, lift: Lift = .bench) -> (signal: BarSignal, reps: [RepPhases]) {
    let signal = TrajectoryCleaner.signal(from: Fixture.load(fixture))
    return (signal, SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: lift), in: signal, lift: lift).first ?? [])
}

func measureFirst(_ fixture: String) -> RepMetrics {
    let set = firstSet(fixture)
    return RepMetrics.measure(set.reps[0], in: set.signal, lift: .bench)
}

func measureSet(_ fixture: String) -> SetMetrics {
    let set = firstSet(fixture)
    return SetMetrics(reps: set.reps.map { RepMetrics.measure($0, in: set.signal, lift: .bench) })
}

/// One bench rep with a sharp arrival at the chest (constant-speed approach) so the pause is exact.
func benchRep(pause: Double, dipCm: Double = 0, sinkCm: Double = 0) -> BarSignal {
    var p = HeightProfile()
    p.hold(1)
    p.move(to: 0.15, in: 0.5)
    p.hold(1)
    if sinkCm > 0 {
        p.glide(to: -0.26 + sinkCm / 100, in: 0.8)
        p.hold(0.3)
        p.glide(to: -0.26, in: 0.3)
    } else {
        p.glide(to: -0.26, in: 0.8)
    }
    p.hold(pause)
    p.glide(to: -0.05, in: 0.5)
    if dipCm > 0 {
        p.glide(to: -0.05 - dipCm / 100, in: 0.2)
    }
    p.move(to: 0.15, in: 0.7)
    p.hold(1)
    p.move(to: 0, in: 0.5)
    p.hold(1)
    return p.signal
}

func squatRep(doubleBounce: Bool) -> BarSignal {
    var p = HeightProfile()
    p.hold(1.5)
    p.move(to: -0.6, in: 1.2)
    if doubleBounce {
        p.move(to: -0.55, in: 0.2)
        p.move(to: -0.6, in: 0.2)
    }
    p.move(to: 0, in: 1.2)
    p.hold(1.5)
    return p.signal
}

/// Deadlift with a downward movement of `cm`: either a settle at the very top or a hitch halfway up.
func deadliftRep(downCm: Double, atTop: Bool) -> BarSignal {
    var p = HeightProfile()
    p.hold(1.5)
    if atTop {
        p.move(to: 0.55, in: 1.0)
        p.move(to: 0.55 - downCm / 100, in: 0.25)
    } else {
        p.move(to: 0.3, in: 0.6)
        p.move(to: 0.3 - downCm / 100, in: 0.2)
        p.move(to: 0.55, in: 0.6)
    }
    p.hold(1)
    p.move(to: 0, in: 0.8)
    p.hold(1)
    return p.signal
}

func criteria(_ signal: BarSignal, lift: Lift) -> [CriterionResult] {
    let rep = RepSegmenter.reps(in: signal, lift: lift)[0]
    return BarPathCriteria.evaluate(rep, in: signal, lift: lift)
}

func outcome(_ criterion: IPFCriterion, in results: [CriterionResult]) -> CriterionOutcome? {
    results.first { $0.criterion == criterion }?.outcome
}

func isFailed(_ outcome: CriterionOutcome?) -> Bool {
    if case .failed = outcome { return true }
    return false
}

func fixtureCriteria(_ fixture: String) -> [CriterionResult] {
    let set = firstSet(fixture)
    return BarPathCriteria.evaluate(set.reps[0], in: set.signal, lift: .bench)
}

/// Bench rep whose bar settles 1.5 cm after lockout and then drifts above the lockout before the rerack.
func benchRepWithDriftAfterLockout(driftTo drift: Double = 0.16, in driftSeconds: Double = 0.6) -> BarSignal {
    var p = HeightProfile()
    p.hold(1)
    p.move(to: 0.15, in: 0.5)
    p.hold(1)
    p.glide(to: -0.26, in: 0.8)
    p.hold(0.5)
    p.move(to: 0.15, in: 1.0)
    p.move(to: 0.135, in: 0.2)
    p.hold(0.5)
    p.glide(to: drift, in: driftSeconds)
    p.hold(0.5)
    p.move(to: 0, in: 0.5)
    p.hold(1)
    return p.signal
}
