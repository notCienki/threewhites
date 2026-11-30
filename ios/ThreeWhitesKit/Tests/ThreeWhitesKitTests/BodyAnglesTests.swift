import CoreGraphics
import Testing
@testable import ThreeWhitesKit

private let frameSize = CGSize(width: 540, height: 960)

/// A body frame from analysis-frame pixels.
func bodyFrame(_ time: Double, _ parts: [BodyPart: CGPoint]) -> BodyFrame {
    BodyFrame(time: time, parts: parts.mapValues { BodyPoint(x: $0.x / frameSize.width, y: $0.y / frameSize.height) })
}

/// Side view: hip at the origin of the leg, the knee bent to `knee` degrees, the torso leaning `torso` degrees.
func leg(_ time: Double, knee: Double, torso: Double = 10) -> BodyFrame {
    let hip = CGPoint(x: 270, y: 500)
    let kneePoint = CGPoint(x: hip.x, y: hip.y + 200)
    let shin = (180 - knee) * .pi / 180
    let ankle = CGPoint(x: kneePoint.x - 200 * sin(shin), y: kneePoint.y + 200 * cos(shin))
    let lean = torso * .pi / 180
    let shoulder = CGPoint(x: hip.x + 250 * sin(lean), y: hip.y - 250 * cos(lean))
    return bodyFrame(time, [.shoulder: shoulder, .hip: hip, .knee: kneePoint, .ankle: ankle])
}

@Suite struct BodyAnglesTests {
    @Test func straightLegIsOneHundredEighty() {
        let frame = bodyFrame(0, [.hip: CGPoint(x: 270, y: 400), .knee: CGPoint(x: 270, y: 600), .ankle: CGPoint(x: 270, y: 800)])
        #expect(abs((BodyAngles.angle(.knee, in: frame, frameSize: frameSize) ?? 0) - 180) < 0.01)
    }

    /// Points are stored normalised to a tall frame; angles must come out in real pixels.
    @Test func anglesUseTheRealShapeOfTheFrame() {
        let frame = bodyFrame(0, [.hip: CGPoint(x: 270, y: 240), .knee: CGPoint(x: 270, y: 480), .ankle: CGPoint(x: 510, y: 720)])
        #expect(abs((BodyAngles.angle(.knee, in: frame, frameSize: frameSize) ?? 0) - 135) < 0.01)
    }

    @Test func torsoLeanIsMeasuredFromUpright() {
        let frame = bodyFrame(0, [.shoulder: CGPoint(x: 300, y: 300), .hip: CGPoint(x: 400, y: 400)])
        #expect(abs((BodyAngles.angle(.torso, in: frame, frameSize: frameSize) ?? 0) - 45) < 0.01)
    }

    @Test func hipAngleIsBetweenTorsoAndThigh() {
        let frame = bodyFrame(0, [.shoulder: CGPoint(x: 270, y: 200), .hip: CGPoint(x: 270, y: 400), .knee: CGPoint(x: 470, y: 400)])
        #expect(abs((BodyAngles.angle(.hip, in: frame, frameSize: frameSize) ?? 0) - 90) < 0.01)
    }

    @Test func missingPartGivesNoAngle() {
        let frame = bodyFrame(0, [.hip: CGPoint(x: 270, y: 400), .knee: CGPoint(x: 270, y: 600)])
        #expect(BodyAngles.angle(.knee, in: frame, frameSize: frameSize) == nil)
    }

    @Test func eachLiftShowsTheAnglesThatMatterForIt() {
        #expect(BodyAngles.angles(for: .squat) == [.knee, .hip, .torso])
        #expect(BodyAngles.angles(for: .deadlift) == [.knee, .hip, .torso])
        #expect(BodyAngles.angles(for: .bench) == [.elbow])
    }

    @Test func seriesSmoothsASingleOutlier() {
        let frames = [170.0, 170, 120, 170, 170].enumerated().map { leg(Double($0.offset) / 15, knee: $0.element) }
        let series = BodyAngles.series(.knee, in: frames, frameSize: frameSize)
        #expect(series.count == 5)
        #expect(abs(series[2].degrees - 170) < 0.5)
    }

    @Test func seriesBreaksWhereTheBodyWasNotSeen() {
        let frames = [leg(0, knee: 170), leg(1.0 / 15, knee: 168), leg(0.6, knee: 150), leg(0.6 + 1.0 / 15, knee: 148)]
        let segments = BodyAngles.segments(BodyAngles.series(.knee, in: frames, frameSize: frameSize))
        #expect(segments.map(\.count) == [2, 2])
    }

    @Test func valueIsTakenFromTheNearestSampleOnly() {
        let series = BodyAngles.series(.knee, in: [leg(1, knee: 150)], frameSize: frameSize)
        #expect(BodyAngles.value(at: 1.05, in: series).map { abs($0 - 150) < 0.5 } == true)
        #expect(BodyAngles.value(at: 1.5, in: series) == nil)
    }
}

@Suite struct BodyMomentsTests {
    private func rep(body: [BodyFrame], sticking: Int?) -> RepAnalysis {
        RepAnalysis(phases: RepPhases(start: 30, turn: 60, pauseStart: 60, pauseEnd: 63, end: 90),
                    metrics: RepMetrics(rangeMeters: 0.5, eccentricSeconds: 1, pauseSeconds: 0.1, concentricSeconds: 1,
                                        meanVelocity: 0.5, peakVelocity: 0.8,
                                        stickingPoint: sticking.map { StickingPoint(heightAboveTurnMeters: 0.1, fractionOfRange: 0.2,
                                                                                    minVelocity: 0.2, frameIndex: $0) }),
                    verdict: nil, body: body)
    }

    private let fps = 30.0

    @Test func squatIsShownAtTheBottomTheStickingPointAndTheTop() {
        let body = [leg(2.0, knee: 75, torso: 40), leg(2.5, knee: 110, torso: 35), leg(3.0, knee: 176, torso: 5)]
        let moments = BodyMoments.moments(of: rep(body: body, sticking: 75), lift: .squat, fps: fps, frameSize: frameSize)
        #expect(moments.map(\.moment) == [.bottom, .sticking, .lockout])
        #expect(moments.first.map { abs(($0.values[.knee] ?? 0) - 75) < 0.5 } == true)
        #expect(moments.last.map { abs(($0.values[.torso] ?? 0) - 5) < 0.5 } == true)
    }

    @Test func deadliftStartsFromTheFloor() {
        let body = [leg(1.0, knee: 100, torso: 55), leg(3.0, knee: 176, torso: 3)]
        let moments = BodyMoments.moments(of: rep(body: body, sticking: nil), lift: .deadlift, fps: fps, frameSize: frameSize)
        #expect(moments.map(\.moment) == [.start, .lockout])
    }

    @Test func momentsWithoutTheBodyAreLeftOut() {
        let moments = BodyMoments.moments(of: rep(body: [leg(3.0, knee: 176)], sticking: 75), lift: .squat, fps: fps, frameSize: frameSize)
        #expect(moments.map(\.moment) == [.lockout])
    }
}
