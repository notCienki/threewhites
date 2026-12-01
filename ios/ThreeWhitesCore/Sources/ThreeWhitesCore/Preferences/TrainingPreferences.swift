import Foundation
import Observation
import ThreeWhitesKit

public enum Appearance: String, CaseIterable, Sendable {
    case system, light, dark
}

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

    public var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
    public var hasSeenFilmingGuide: Bool { didSet { defaults.set(hasSeenFilmingGuide, forKey: Key.filmingGuide) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        lift = defaults.string(forKey: Key.lift).flatMap(Lift.init(rawValue:)) ?? .bench
        mode = defaults.string(forKey: Key.mode).flatMap(AnalysisMode.init(rawValue:)) ?? .training
        capture = defaults.data(forKey: Key.capture).flatMap { try? JSONDecoder().decode(CaptureSettings.self, from: $0) }
            ?? CaptureSettings()
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .system
        hasSeenFilmingGuide = defaults.bool(forKey: Key.filmingGuide)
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
        static let appearance = "app.appearance"
        static let filmingGuide = "camera.filmingGuideSeen"
        /// Version 2: sizes remembered before the plate fitter found the outer rim were often the lettering ring.
        static func plateRadius(_ lift: Lift) -> String { "training.plateRadius.v2.\(lift.rawValue)" }
    }
}
