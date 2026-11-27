import CoreGraphics
import Foundation
@testable import ThreeWhitesKit

/// Local recordings that never leave the machine; tests using them are skipped elsewhere.
enum Recordings {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("nagrania")

    static let bench6739 = root.appendingPathComponent("wyciskanie/2026-10-01_skos-od-nog_IMG_6739.MOV")

    static let bench6771 = root.appendingPathComponent("wyciskanie/2026-10-13_skos-od-nog_IMG_6771.MOV")

    static let bench6765 = root.appendingPathComponent("wyciskanie/2026-10-09_skos-od-nog_IMG_6765.MOV")
    static let bench6878 = root.appendingPathComponent("wyciskanie/2026-11-06_przod_IMG_6878.MOV")

    /// Side-on deadlifts filmed low; the plate rim on a frame where the bar rests on the floor (analysis pixels)
    /// and the reps in the clip, counted by the owner.
    struct Deadlift: Sendable, CustomStringConvertible {
        let file: String
        let plate: PlateSeed
        let reps: Int
        var url: URL { root.appendingPathComponent("martwy_ciag/2026-11-27_bok_\(file).MOV") }
        var description: String { file }
    }

    static let deadlifts = [
        Deadlift(file: "IMG_6992", plate: PlateSeed(frameIndex: 0, center: CGPoint(x: 343, y: 561), radius: 92), reps: 7),
        Deadlift(file: "IMG_6993", plate: PlateSeed(frameIndex: 39, center: CGPoint(x: 290, y: 591), radius: 80), reps: 5),
        Deadlift(file: "IMG_6994", plate: PlateSeed(frameIndex: 39, center: CGPoint(x: 325, y: 603), radius: 80), reps: 3),
        Deadlift(file: "IMG_6995", plate: PlateSeed(frameIndex: 0, center: CGPoint(x: 264, y: 619), radius: 94), reps: 2),
        Deadlift(file: "IMG_6996", plate: PlateSeed(frameIndex: 234, center: CGPoint(x: 267, y: 603), radius: 94), reps: 3),
        Deadlift(file: "IMG_6997", plate: PlateSeed(frameIndex: 156, center: CGPoint(x: 248, y: 608), radius: 97), reps: 3),
        Deadlift(file: "IMG_6998", plate: PlateSeed(frameIndex: 0, center: CGPoint(x: 312, y: 529), radius: 90), reps: 1),
        Deadlift(file: "IMG_6999", plate: PlateSeed(frameIndex: 156, center: CGPoint(x: 276, y: 597), radius: 88), reps: 4),
        Deadlift(file: "IMG_7001", plate: PlateSeed(frameIndex: 0, center: CGPoint(x: 257, y: 592), radius: 84), reps: 5),
        Deadlift(file: "aplikacja_9F7E8AF9", plate: PlateSeed(frameIndex: 0, center: CGPoint(x: 335, y: 545), radius: 79), reps: 8)
    ]

    static var available: Bool { FileManager.default.fileExists(atPath: bench6739.path) }

    /// Full analyses of real recordings take minutes in debug builds, so they run on request.
    static var regressionRequested: Bool {
        available && ProcessInfo.processInfo.environment["THREEWHITES_RECORDINGS"] == "1"
    }

    /// The plate where the lab prototype started tracking it.
    static func seed(fromFixture name: String) -> PlateSeed? {
        let fixture = Fixture.load(name)
        guard let first = fixture.points.firstIndex(where: { $0 != nil }), let point = fixture.points[first] else { return nil }
        return PlateSeed(frameIndex: first, center: CGPoint(x: point.x, y: point.y), radius: fixture.plateRadiusPx)
    }
}
