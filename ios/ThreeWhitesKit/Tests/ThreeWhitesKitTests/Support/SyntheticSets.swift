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
    return (signal, SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: lift), in: signal).first ?? [])
}

func measureFirst(_ fixture: String) -> RepMetrics {
    let set = firstSet(fixture)
    return RepMetrics.measure(set.reps[0], in: set.signal, lift: .bench)
}

func measureSet(_ fixture: String) -> SetMetrics {
    let set = firstSet(fixture)
    return SetMetrics(reps: set.reps.map { RepMetrics.measure($0, in: set.signal, lift: .bench) })
}
