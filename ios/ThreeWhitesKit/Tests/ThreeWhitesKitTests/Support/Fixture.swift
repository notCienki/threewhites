import Foundation
@testable import ThreeWhitesKit

enum Fixture {
    private struct Payload: Decodable {
        let fps: Double
        let frameWidth: Int
        let plateRadiusPx: Double
        let points: [[Double]?]
    }

    static func load(_ name: String) -> Trajectory {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            fatalError("Missing fixture \(name)")
        }
        return Trajectory(
            fps: payload.fps,
            frameWidth: payload.frameWidth,
            plateRadiusPx: payload.plateRadiusPx,
            points: payload.points.map { $0.map { TrackedPoint(x: $0[0], y: $0[1], score: $0[2]) } }
        )
    }
}
