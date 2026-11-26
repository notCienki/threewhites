import CoreGraphics
import Foundation
import ThreeWhitesKit

public enum SetupHint: Equatable, Sendable {
    case holdStill, levelPhone, stepBack, turnToSide, ready

    public var text: String {
        switch self {
        case .holdStill: String(localized: "Trzymaj telefon nieruchomo", bundle: CoreStrings.bundle)
        case .levelPhone: String(localized: "Wypoziomuj telefon", bundle: CoreStrings.bundle)
        case .stepBack: String(localized: "Odsuń telefon, żeby cała sylwetka była w kadrze", bundle: CoreStrings.bundle)
        case .turnToSide: String(localized: "Ustaw telefon z boku zawodnika", bundle: CoreStrings.bundle)
        case .ready: String(localized: "Gotowe do nagrania", bundle: CoreStrings.bundle)
        }
    }
}

/// One short hint at a time while the camera is being set up. Person-based hints appear only once someone is
/// in the frame: the phone is usually placed before the lifter steps in.
public struct SetupAssistant: Sendable {
    static let maxMotion = 0.05
    static let maxRollDegrees = 4.0
    static let edgeMargin = 0.03
    static let framesToChange = 3

    private var shown: SetupHint?
    private var candidate: SetupHint?
    private var candidateCount = 0

    public init() {}

    public mutating func hint(rollDegrees: Double, motionMagnitude: Double, pose: PoseFrame?, frameSize: CGSize) -> SetupHint {
        let raw = Self.evaluate(rollDegrees: rollDegrees, motionMagnitude: motionMagnitude, pose: pose, frameSize: frameSize)
        guard let current = shown else {
            shown = raw
            return raw
        }
        if raw == current {
            candidate = nil
            candidateCount = 0
        } else {
            candidateCount = raw == candidate ? candidateCount + 1 : 1
            candidate = raw
            if candidateCount >= Self.framesToChange {
                shown = raw
                candidate = nil
                candidateCount = 0
            }
        }
        return shown ?? raw
    }

    private static func evaluate(rollDegrees: Double, motionMagnitude: Double, pose: PoseFrame?, frameSize: CGSize) -> SetupHint {
        if motionMagnitude > maxMotion { return .holdStill }
        if abs(rollDegrees) > maxRollDegrees { return .levelPhone }
        guard let pose else { return .ready }
        if !isWhollyInFrame(pose, frameSize) { return .stepBack }
        if !PoseCriteria.isSideView(pose) { return .turnToSide }
        return .ready
    }

    /// Head and feet both visible and clear of the frame edges.
    private static func isWhollyInFrame(_ pose: PoseFrame, _ size: CGSize) -> Bool {
        let head = [Joint.nose, .leftEar, .rightEar].compactMap { pose.joints[$0] }
        let feet = [Joint.leftAnkle, .rightAnkle].compactMap { pose.joints[$0] }
        guard !head.isEmpty, !feet.isEmpty else { return false }
        let mx = edgeMargin * size.width, my = edgeMargin * size.height
        return (head + feet).allSatisfy { $0.x > mx && $0.x < size.width - mx && $0.y > my && $0.y < size.height - my }
    }
}
