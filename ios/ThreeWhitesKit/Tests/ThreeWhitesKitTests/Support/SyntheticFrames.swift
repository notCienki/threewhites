import CoreGraphics
import Foundation
@testable import ThreeWhitesKit

/// Grey 540×960 frames with textured "plates" drawn at known sub-pixel positions.
enum SyntheticFrames {
    enum Path {
        case sine(amplitude: Double, period: Double)
        case linear(speed: Double)

        func center(at time: Double) -> CGPoint {
            switch self {
            case .sine(let amplitude, let period): CGPoint(x: 200, y: 480 + amplitude * sin(2 * .pi * time / period))
            case .linear(let speed): CGPoint(x: 200, y: 700 - speed * time)
            }
        }
    }

    static let width = 540
    static let height = 960

    static func movingDisk(path: Path, radius: Double, fps: Double, seconds: Double,
                           occluded: Range<Int> = 0..<0) -> (frames: [GrayFrame], truth: [CGPoint]) {
        let count = Int(fps * seconds)
        let truth = (0..<count).map { path.center(at: Double($0) / fps) }
        let frames = (0..<count).map { index in
            render(index: index, fps: fps, disks: [truth[index]], radius: radius, occlude: occluded.contains(index))
        }
        return (frames, truth)
    }

    /// Two identical plates side by side, moving together, like stacked plates seen at an angle.
    static func twinDisks(offset: Double, radius: Double, fps: Double, seconds: Double) -> (frames: [GrayFrame], truth: [CGPoint]) {
        let path = Path.sine(amplitude: 100, period: 2)
        let count = Int(fps * seconds)
        let truth = (0..<count).map { path.center(at: Double($0) / fps) }
        let frames = (0..<count).map { index in
            let near = truth[index]
            return render(index: index, fps: fps, disks: [CGPoint(x: near.x + offset, y: near.y), near], radius: radius, occlude: false)
        }
        return (frames, truth)
    }

    static func render(index: Int, fps: Double, disks: [CGPoint], radius: Double, occlude: Bool) -> GrayFrame {
        var pixels = [UInt8](repeating: 40, count: width * height)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        for (k, center) in disks.enumerated() {
            drawPlate(context, center: center, radius: radius, shade: k == disks.count - 1 ? 1.0 : 0.97)
        }
        if occlude {
            context.setFillColor(gray: 0.05, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return GrayFrame(index: index, time: Double(index) / fps, width: width, height: height, pixels: pixels)
    }

    static func drawPlate(_ context: CGContext, center: CGPoint, radius: Double, shade: Double, turn: Double = 0, lettering: Bool = false) {
        func circle(_ r: Double, gray: Double) {
            context.setFillColor(gray: gray * shade, alpha: 1)
            context.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        }
        circle(radius, gray: 0.92)
        circle(radius * 0.85, gray: 0.75)
        circle(radius * 0.3, gray: 0.5)
        circle(radius * 0.12, gray: 0.1)
        context.setFillColor(gray: 0.3 * shade, alpha: 1)
        for k in 0..<6 {
            let angle = Double(k) * .pi / 3 + 0.4 + turn
            let spot = CGPoint(x: center.x + 0.6 * radius * cos(angle), y: center.y + 0.6 * radius * sin(angle))
            context.fillEllipse(in: CGRect(x: spot.x - 4 - Double(k), y: spot.y - 3, width: 8 + Double(k), height: 6))
        }
        // Lettering that is not symmetric, so a turning plate looks different from frame to frame.
        guard lettering else { return }
        context.setFillColor(gray: 0.02, alpha: 1)
        for k in 0..<7 {
            let angle = Double(k) * 0.3 + turn
            let spot = CGPoint(x: center.x + 0.68 * radius * cos(angle), y: center.y + 0.68 * radius * sin(angle))
            context.fill(CGRect(x: spot.x - 0.12 * radius, y: spot.y - 0.12 * radius, width: 0.24 * radius, height: 0.24 * radius))
        }
    }
}

struct ArrayFrameSource: FrameSource {
    let frames: [GrayFrame]
    var frameCount: Int { frames.count }
    var fps: Double { frames.count > 1 ? 1 / (frames[1].time - frames[0].time) : 60 }

    func read(range: Range<Int>?, _ body: (GrayFrame) throws -> Void) throws {
        for frame in frames where range?.contains(frame.index) ?? true { try body(frame) }
    }
}

extension SyntheticFrames {
    static let staticCenter = CGPoint(x: 420, y: 250)

    /// A plate moving up and down (the barbell) and an identical plate standing still (stored in the background).
    static func movingAndStaticDisk(fps: Double = 15, seconds: Double = 4) -> (frames: [GrayFrame], moving: [CGPoint]) {
        let path = Path.sine(amplitude: 150, period: 2)
        let count = Int(fps * seconds)
        let moving = (0..<count).map { path.center(at: Double($0) / fps) }
        let frames = (0..<count).map { render(index: $0, fps: fps, disks: [staticCenter, moving[$0]], radius: 40, occlude: false) }
        return (frames, moving)
    }

    static func empty() -> [GrayFrame] {
        [render(index: 0, fps: 15, disks: [], radius: 40, occlude: false)]
    }

    static func diskFrame(radius: Double) -> GrayFrame {
        render(index: 0, fps: 15, disks: [CGPoint(x: 270, y: 480)], radius: radius, occlude: false)
    }
}

func candidate(at center: CGPoint, frame: Int = 0, radius: Double = 40) -> PlateCandidate {
    PlateCandidate(frameIndex: frame, center: center, radius: radius, ellipseFit: 0.95)
}

extension SyntheticFrames {
    /// The barbell plate hidden for `hidden` frames while an identical plate stands `offset` px to its right.
    static func occludedNextToLookAlike(offset: Double, hidden: Range<Int>, fps: Double = 30, seconds: Double = 3)
        -> (frames: [GrayFrame], truth: [CGPoint]) {
        let path = Path.sine(amplitude: 60, period: 2)
        let count = Int(fps * seconds)
        let truth = (0..<count).map { path.center(at: Double($0) / fps) }
        let frames = (0..<count).map { index -> GrayFrame in
            var pixels = [UInt8](repeating: 40, count: width * height)
            let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            drawPlate(context, center: CGPoint(x: 200 + offset, y: 480), radius: 40, shade: 1)
            drawPlate(context, center: truth[index], radius: 40, shade: 1)
            if hidden.contains(index) {
                context.setFillColor(gray: 0.05, alpha: 1)
                context.fill(CGRect(x: 140, y: 0, width: 120, height: height))
            }
            return GrayFrame(index: index, time: Double(index) / fps, width: width, height: height, pixels: pixels)
        }
        return (frames, truth)
    }
}

extension SyntheticFrames {
    /// Plates of the given radii drawn at the given centres on the usual grey background.
    static func plates(_ plates: [(center: CGPoint, radius: Double)]) -> GrayFrame {
        var pixels = [UInt8](repeating: 40, count: width * height)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        for plate in plates { drawPlate(context, center: plate.center, radius: plate.radius, shade: 1) }
        return GrayFrame(index: 0, time: 0, width: width, height: height, pixels: pixels)
    }
}

extension SyntheticFrames {
    /// A deadlift pull: the plate rises fast and the bar rolls, turning the plate by `turns` of a full turn.
    static func spinningDisk(radius: Double = 85, fps: Double = 30, seconds: Double = 1, rise: Double = 480,
                             turns: Double = 0.3) -> (frames: [GrayFrame], truth: [CGPoint]) {
        let count = Int(fps * seconds)
        let truth = (0..<count).map { CGPoint(x: 270, y: 800 - rise * Double($0) / Double(count - 1)) }
        let frames = (0..<count).map { index -> GrayFrame in
            var pixels = [UInt8](repeating: 40, count: width * height)
            let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            // A bright platform below, the lifter's legs behind the bar above it.
            context.setFillColor(gray: 0.85, alpha: 1)
            context.fill(CGRect(x: 0, y: 720, width: width, height: height - 720))
            context.setFillColor(gray: 0.45, alpha: 1)
            context.fill(CGRect(x: 120, y: 150, width: 110, height: 570))
            // A long indoor shutter smears the plate along its motion.
            let step = rise / Double(count - 1)
            let turn = 2 * .pi * turns * Double(index) / Double(count - 1)
            for shift in [-0.5, 0.5, -0.25, 0.25, 0] {
                context.setAlpha(shift == 0 ? 1 : 0.35)
                drawPlate(context, center: CGPoint(x: truth[index].x, y: truth[index].y + step * shift), radius: radius,
                          shade: 1, turn: turn, lettering: true)
            }
            return GrayFrame(index: index, time: Double(index) / fps, width: width, height: height, pixels: pixels)
        }
        return (frames, truth)
    }
}
