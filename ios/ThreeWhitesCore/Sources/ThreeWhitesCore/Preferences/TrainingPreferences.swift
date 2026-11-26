import Foundation
import Observation
import ThreeWhitesKit

/// The last lift and mode, camera options and the plate size seen on screen, kept between sessions.
@MainActor
@Observable
public final class TrainingPreferences {
    static let defaultRadiusOfFrameWidth = 0.12

    @ObservationIgnored private let defaults: UserDefaults

    public var lift: Lift { didSet { defaults.set(lift.rawValue, forKey: Key.lift) } }
    public var mode: AnalysisMode { didSet { defaults.set(mode.rawValue, forKey: Key.mode) } }
    public var capture: CaptureSettings {
        didSet { defaults.set(try? JSONEncoder().encode(capture), forKey: Key.capture) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lift = defaults.string(forKey: Key.lift).flatMap(Lift.init(rawValue:)) ?? .bench
        mode = defaults.string(forKey: Key.mode).flatMap(AnalysisMode.init(rawValue:)) ?? .training
        capture = defaults.data(forKey: Key.capture).flatMap { try? JSONDecoder().decode(CaptureSettings.self, from: $0) }
            ?? CaptureSettings()
    }

    /// Expected plate radius in analysis-frame pixels: the last confirmed one for this lift, else a typical size.
    public func plateRadiusGuess(for lift: Lift, frameWidth: Double) -> Double {
        let stored = defaults.double(forKey: Key.plateRadius(lift))
        return stored > 0 ? stored : Self.defaultRadiusOfFrameWidth * frameWidth
    }

    public func rememberPlateRadius(_ radius: Double, for lift: Lift) {
        defaults.set(radius, forKey: Key.plateRadius(lift))
    }

    private enum Key {
        static let lift = "training.lift"
        static let mode = "training.mode"
        static let capture = "training.capture"
        static func plateRadius(_ lift: Lift) -> String { "training.plateRadius.\(lift.rawValue)" }
    }
}
