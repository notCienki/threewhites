import Foundation
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct PreferencesTests {
    private func freshDefaults() -> UserDefaults {
        let name = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func defaultsAreBenchTrainingSixtyFps() {
        let preferences = TrainingPreferences(defaults: freshDefaults())
        #expect(preferences.lift == .bench)
        #expect(preferences.mode == .training)
        #expect(preferences.capture == CaptureSettings())
        #expect(preferences.capture.fps == 60)
        #expect(preferences.capture.plateDiameterMeters == 0.45)
    }

    @Test func preferencesPersistAcrossInstances() {
        let defaults = freshDefaults()
        let first = TrainingPreferences(defaults: defaults)
        first.lift = .deadlift
        first.mode = .ipf
        first.capture.resolution = .uhd4K
        first.capture.plateDiameterCm = 40
        let second = TrainingPreferences(defaults: defaults)
        #expect(second.lift == .deadlift)
        #expect(second.mode == .ipf)
        #expect(second.capture.resolution == .uhd4K)
        #expect(second.capture.plateDiameterMeters == 0.4)
    }

    @Test func plateRadiusGuessIsRememberedPerLift() {
        let defaults = freshDefaults()
        let preferences = TrainingPreferences(defaults: defaults)
        #expect(preferences.plateRadiusGuess(for: .bench, frameWidth: 540) == 0.12 * 540)
        preferences.rememberPlateRadius(72, for: .bench)
        #expect(TrainingPreferences(defaults: defaults).plateRadiusGuess(for: .bench, frameWidth: 540) == 72)
        #expect(preferences.plateRadiusGuess(for: .squat, frameWidth: 540) == 0.12 * 540)
    }

    @Test func appearanceDefaultsToSystemAndPersists() {
        let defaults = freshDefaults()
        let first = TrainingPreferences(defaults: defaults)
        #expect(first.appearance == .system)
        first.appearance = .dark
        #expect(TrainingPreferences(defaults: defaults).appearance == .dark)
    }

    @Test func filmingGuideIsShownOnce() {
        let defaults = freshDefaults()
        let first = TrainingPreferences(defaults: defaults)
        #expect(!first.hasSeenFilmingGuide)
        first.hasSeenFilmingGuide = true
        #expect(TrainingPreferences(defaults: defaults).hasSeenFilmingGuide)
    }
}
