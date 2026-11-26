import Foundation
import Testing
import ThreeWhitesDesign
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct ShareOverlayTests {
    init() {
        useSourceCopy()
    }

    @Test func clipIsTheSetWithASecondEachSide() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        let overlay = try #require(ShareOverlay(set: set, videoDuration: 20))
        #expect(overlay.clip == 1...12)
    }

    @Test func clipStaysInsideTheVideo() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        let overlay = try #require(ShareOverlay(set: set, videoDuration: 11.5))
        #expect(overlay.clip == 1...11.5)
    }

    @Test func pathTimesStartAtTheClip() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        let overlay = try #require(ShareOverlay(set: set, videoDuration: 20))
        #expect(overlay.path.map(\.time) == [0.5, 2])
    }

    @Test func titleShowsLiftWeightAndReps() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        #expect(ShareOverlay(set: set, videoDuration: 20)?.title == "Wyciskanie · \(TWFormat.set(kg: 120, reps: 3))")
    }

    @Test func detailShowsVelocityAndRpe() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        set.rpe = 8
        let mean = (0.45 + 0.4 + 0.33) / 3
        #expect(ShareOverlay(set: set, videoDuration: 20)?.detail == "\(TWFormat.velocity(mean)) · RPE 8")
    }

    @Test func ipfSetCarriesItsLights() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, mode: .ipf, weight: 120, reps: 3,
                            verdicts: [sampleVerdict(.white), sampleVerdict(.white), sampleVerdict(.red, reason: "x")])
        #expect(ShareOverlay(set: set, videoDuration: 20)?.lights == .verdict([.red, .red, .red]))
    }
}
