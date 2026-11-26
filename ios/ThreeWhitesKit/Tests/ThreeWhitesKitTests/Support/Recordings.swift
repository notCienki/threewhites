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
