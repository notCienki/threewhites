import Foundation
@testable import ThreeWhitesKit

/// Plate radius 80 px at 540 px width → 0.45 m / 160 px.
let syntheticMetersPerPixel = 0.45 / 160

func trajectory(fps: Double = 60, ys: [Double?], xs: [Double]? = nil) -> Trajectory {
    let points = ys.enumerated().map { index, y in
        y.map { TrackedPoint(x: xs?[index] ?? 100, y: $0, score: 0.9) }
    }
    return Trajectory(fps: fps, frameWidth: 540, plateRadiusPx: 80, points: points)
}

/// Bar rising at a constant speed after one still second.
func linearTrajectory(speed: Double, fps: Double = 60, seconds: Double = 3) -> Trajectory {
    let pixelsPerFrame = speed / fps / syntheticMetersPerPixel
    let still = Int(fps)
    let ys = (0..<Int(fps * seconds)).map { frame in
        500 - Double(max(0, frame - still)) * pixelsPerFrame
    }
    return trajectory(fps: fps, ys: ys)
}

/// Still bar where the tracker jumps 18 px sideways (and 3 px down) for five frames.
func glitchTrajectory(fps: Double = 60) -> Trajectory {
    let frames = Int(fps * 3)
    let glitch = 60..<65
    let ys = (0..<frames).map { glitch.contains($0) ? 503.0 : 500.0 }
    let xs = (0..<frames).map { glitch.contains($0) ? 118.0 : 100.0 }
    return trajectory(fps: fps, ys: ys, xs: xs)
}

/// Still bar with a run of untracked frames lasting `seconds`.
func gapTrajectory(seconds: Double, fps: Double = 60) -> Trajectory {
    let gap = 90..<(90 + Int(seconds * fps))
    let ys: [Double?] = (0..<Int(fps * 4)).map { gap.contains($0) ? nil : 500 }
    return trajectory(fps: fps, ys: ys)
}
