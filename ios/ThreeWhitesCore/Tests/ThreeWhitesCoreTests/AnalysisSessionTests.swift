import CoreGraphics
import Foundation
import SwiftData
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct AnalysisSessionTests {
    private let url = URL(fileURLWithPath: "/tmp/set.mov")

    private func session(_ analyzer: FakeAnalyzer, _ context: ModelContext, video: URL? = URL(fileURLWithPath: "/tmp/set.mov")) -> AnalysisSession {
        AnalysisSession(analyzer: analyzer, context: context, history: HistoryStore(context: context), videoURL: { _ in video })
    }

    private func pending(lift: Lift = .bench) -> PendingRecording {
        PendingRecording(createdAt: monday, lift: lift, mode: .ipf, video: .gallery(assetID: "V"), plateDiameterMeters: 0.45)
    }

    private func pendingCount(_ context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<PendingRecording>())
    }

    @Test func analysisCreatesOneDraftPerSet() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([done([sampleSet(), sampleSet(velocities: [0.3, 0.28], start: 40)])]), context)
        await s.start(pending())
        guard case .results(let sets, let current) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(current == 0)
        #expect(sets.map(\.setIndex) == [0, 1])
        #expect(sets.allSatisfy { $0.setCount == 2 && $0.status == .draft })
        #expect(sets.map(\.date) == [monday + 2, monday + 40])
        #expect(try pendingCount(context) == 0)
        #expect(try HistoryStore(context: context).drafts().count == 2)
    }

    @Test func progressIsPublished() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([done([sampleSet()])])
        analyzer.progressValue = 0.5
        analyzer.delay = .milliseconds(300)
        let s = session(analyzer, context)
        let recording = pending()
        let started = Task { await s.start(recording) }
        var seen = false
        for _ in 0..<100 where !seen {
            try await Task.sleep(for: .milliseconds(5))
            if case .analyzing(let progress) = s.phase, progress == 0.5 { seen = true }
        }
        await started.value
        #expect(seen)
    }

    @Test func tapResumesWithTheFittedSeed() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([.success(.needsPlateTap(frameIndex: 12, image: tinyImage())), done([sampleSet()])])
        let seed = PlateSeed(frameIndex: 12, center: CGPoint(x: 100, y: 200), radius: 70)
        analyzer.tapSeed = seed
        let s = session(analyzer, context)
        await s.start(pending())
        guard case .needsTap(let frameIndex, _) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(frameIndex == 12)
        let fitted = await s.tap(at: CGPoint(x: 105, y: 195), radiusGuess: 65)
        #expect(fitted == seed)
        #expect(analyzer.recordedCalls.last?.seed == seed)
        guard case .results = s.phase else { Issue.record("\(s.phase)"); return }
    }

    @Test func fittedPlateCanBeAdjustedBeforeAnalysing() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([.success(.needsPlateTap(frameIndex: 5, image: tinyImage())), done([sampleSet()])])
        analyzer.tapSeed = PlateSeed(frameIndex: 5, center: CGPoint(x: 100, y: 200), radius: 70)
        let s = session(analyzer, context)
        await s.start(pending())
        let fitted = try #require(await s.fitPlate(at: CGPoint(x: 100, y: 200), radiusGuess: 65))
        guard case .needsTap = s.phase else { Issue.record("\(s.phase)"); return }
        let adjusted = PlateSeed(frameIndex: fitted.frameIndex, center: fitted.center, radius: 80)
        await s.confirmPlate(adjusted)
        #expect(analyzer.recordedCalls.last?.seed == adjusted)
        guard case .results = s.phase else { Issue.record("\(s.phase)"); return }
    }

    @Test func tapThatMissesStaysOnTheTapScreen() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([.success(.needsPlateTap(frameIndex: 3, image: tinyImage()))])
        let s = session(analyzer, context)
        await s.start(pending())
        #expect(await s.tap(at: .zero, radiusGuess: 60) == nil)
        guard case .needsTap = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(s.failure == .plateNotFoundAtTap)
    }

    @Test func savingTheLastSetFinishes() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([done([sampleSet(), sampleSet()])]), context)
        await s.start(pending())
        try s.save(weightKg: 120, reps: 3)
        guard case .results(_, let current) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(current == 1)
        try s.save(weightKg: 120, reps: 3)
        #expect(s.phase == .finished)
        #expect(try HistoryStore(context: context).savedSets().count == 2)
    }

    @Test func skippedSetLeavesNoDraft() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([done([sampleSet(), sampleSet()])]), context)
        await s.start(pending())
        try s.save(weightKg: 120, reps: 3)
        try s.skipCurrent()
        #expect(s.phase == .finished)
        let store = HistoryStore(context: context)
        #expect(try store.drafts().isEmpty)
        #expect(try store.savedSets().count == 1)
    }

    @Test func cancelKeepsThePendingRecording() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([done([sampleSet()])])
        analyzer.delay = .seconds(5)
        let s = session(analyzer, context)
        let recording = pending()
        let started = Task { await s.start(recording) }
        try await Task.sleep(for: .milliseconds(50))
        s.cancel()
        await started.value
        #expect(s.phase == .idle)
        #expect(try pendingCount(context) == 1)
        #expect(try HistoryStore(context: context).drafts().isEmpty)
    }

    @Test func pendingRecordingIsAnalysedAgainOnLaunch() async throws {
        let context = try inMemoryContext()
        context.insert(pending())
        try context.save()
        let s = session(FakeAnalyzer([done([sampleSet()])]), context)
        await s.resumePending()
        guard case .results(let sets, _) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(sets.count == 1)
        #expect(try pendingCount(context) == 0)
    }

    @Test func typicalRangeComesFromHistory() async throws {
        let context = try inMemoryContext()
        for offset in 0..<3 { insertSet(context, lift: .bench, at: monday - Double(offset + 1) * day, weight: 100) }
        let analyzer = FakeAnalyzer([done([sampleSet()]), done([sampleSet()])])
        let s = session(analyzer, context)
        await s.start(pending(lift: .bench))
        await s.start(pending(lift: .squat))
        #expect(analyzer.recordedCalls.map(\.options.typicalRangeMeters) == [0.41, nil])
    }

    @Test func failedAnalysisKeepsThePendingRecordingAndReportsAnError() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([.failure(FakeError())]), context)
        await s.start(pending())
        #expect(s.phase == .idle)
        #expect(s.failure == .analysisFailed)
        #expect(try pendingCount(context) == 1)
    }

    @Test func missingVideoReportsAnError() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([]), context, video: nil)
        await s.start(pending())
        #expect(s.failure == .videoUnavailable)
        #expect(s.phase == .idle)
    }

    @Test func noRepsKeepsTheRecordingForATap() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([done([], notes: [.noRepsFound])])
        let s = session(analyzer, context)
        await s.start(pending())
        #expect(s.phase == .noReps(notes: [.noRepsFound]))
        #expect(try pendingCount(context) == 1)
        await s.requestTap()
        guard case .needsTap(let frameIndex, _) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(frameIndex == 0)
    }

    @Test func discardingARecordingWithoutRepsFinishes() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([done([], notes: [.noRepsFound])]), context)
        await s.start(pending())
        try s.discardRecording()
        #expect(s.phase == .finished)
        #expect(try pendingCount(context) == 0)
    }

    @Test func reviewOpensSavedOrDraftSets() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context)
        let s = session(FakeAnalyzer([]), context)
        s.review([draft])
        #expect(s.phase == .results(sets: [draft], current: 0))
    }

    // MARK: Final review fixes

    @Test func resumeDuringStartDoesNotAnalyseTwice() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([done([sampleSet()]), done([sampleSet()])])
        analyzer.delay = .milliseconds(200)
        let s = session(analyzer, context)
        let recording = pending()
        let started = Task { await s.start(recording) }
        try await Task.sleep(for: .milliseconds(20))
        await s.resumePending()
        await started.value
        #expect(analyzer.recordedCalls.count == 1)
        #expect(try HistoryStore(context: context).drafts().count == 1)
    }

    @Test func secondStartWhileAnalysingIsIgnored() async throws {
        let context = try inMemoryContext()
        let analyzer = FakeAnalyzer([done([sampleSet()]), done([sampleSet()])])
        analyzer.delay = .milliseconds(200)
        let s = session(analyzer, context)
        let recording = pending()
        let first = Task { await s.start(recording) }
        try await Task.sleep(for: .milliseconds(20))
        await s.start(recording)
        await first.value
        #expect(analyzer.recordedCalls.count == 1)
    }

    @Test func unavailableVideoDropsThePending() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([]), context, video: nil)
        await s.start(pending())
        #expect(s.failure == .videoUnavailable)
        #expect(try pendingCount(context) == 0)
    }

    @Test func failingPendingDoesNotBlockNewerOnes() async throws {
        let context = try inMemoryContext()
        let broken = pending()
        context.insert(broken)
        let newer = PendingRecording(createdAt: monday + 60, lift: .squat, mode: .training, video: .gallery(assetID: "W"),
                                     plateDiameterMeters: 0.45)
        context.insert(newer)
        try context.save()
        let analyzer = FakeAnalyzer([.failure(FakeError()), done([sampleSet()])])
        let s = session(analyzer, context)
        await s.resumePending()
        #expect(s.failure == .analysisFailed)
        s.reset()
        await s.resumePending()
        guard case .results(let sets, _) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(sets.first?.lift == .squat)
    }

    @Test func setsFromOneVideoGetDistinctDates() async throws {
        let context = try inMemoryContext()
        let s = session(FakeAnalyzer([done([sampleSet(), sampleSet(start: 30)])]), context)
        await s.start(pending())
        guard case .results(let sets, _) = s.phase else { Issue.record(); return }
        #expect(sets[0].date != sets[1].date)
        #expect(sets[0].date < sets[1].date)
    }

    @Test func discardingARecordingReleasesItsLocalFile() async throws {
        let context = try inMemoryContext()
        var released: [VideoReference] = []
        let history = HistoryStore(context: context, onDelete: { released.append($0) })
        let s = AnalysisSession(analyzer: FakeAnalyzer([done([], notes: [.noRepsFound])]), context: context, history: history,
                                videoURL: { _ in URL(fileURLWithPath: "/tmp/x.mov") })
        await s.start(PendingRecording(createdAt: monday, lift: .bench, mode: .training, video: .local(fileName: "a.mov"),
                                       plateDiameterMeters: 0.45))
        try s.discardRecording()
        #expect(released == [.local(fileName: "a.mov")])
    }

    // MARK: Correcting the plate

    @Test func repickAsksForATapOnTheSetsFirstRep() async throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        let s = session(FakeAnalyzer([]), context)
        await s.repick(set)
        guard case .needsTap(let frameIndex, _) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(frameIndex == 0)
    }

    @Test func repickReplacesTheSetAndKeepsWhatTheLifterEntered() async throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        set.rpe = 8
        set.note = "łokcie"
        let analyzer = FakeAnalyzer([done([sampleSet(velocities: [0.5, 0.45])])])
        let s = session(analyzer, context)
        await s.repick(set)
        await s.confirmPlate(PlateSeed(frameIndex: 0, center: CGPoint(x: 100, y: 100), radius: 60))
        guard case .results(let sets, _) = s.phase, let replaced = sets.first else { Issue.record("\(s.phase)"); return }
        #expect(replaced.id != set.id)
        #expect(replaced.status == .saved)
        #expect(replaced.weightKg == 120)
        #expect(replaced.rpe == 8)
        #expect(replaced.note == "łokcie")
        #expect(replaced.reps == 2)
        #expect(try context.fetchCount(FetchDescriptor<LiftSet>()) == 1)
        #expect(try pendingCount(context) == 0)
    }

    @Test func cancellingARepickKeepsTheOriginalSet() async throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        let s = session(FakeAnalyzer([]), context)
        await s.repick(set)
        try s.discardRecording()
        #expect(try context.fetchCount(FetchDescriptor<LiftSet>()) == 1)
        #expect(set.status == .saved)
    }

    @Test func cancellingARepickReturnsToTheSetsResult() async throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        let s = session(FakeAnalyzer([]), context)
        await s.repick(set)
        try s.discardRecording()
        guard case .results(let sets, 0) = s.phase else { Issue.record("expected the result again"); return }
        #expect(sets.map(\.id) == [set.id])
    }

    @Test func repickKeepsOnlyTheSetItCorrects() async throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        (set.setIndex, set.setCount) = (0, 2)
        let other = sampleSet(velocities: [0.4, 0.35], start: 60)
        let s = session(FakeAnalyzer([done([sampleSet(velocities: [0.5, 0.45]), other])]), context)
        await s.repick(set)
        await s.confirmPlate(PlateSeed(frameIndex: 0, center: CGPoint(x: 100, y: 100), radius: 60))
        guard case .results(let sets, _) = s.phase else { Issue.record("\(s.phase)"); return }
        #expect(sets.count == 1)
        #expect(sets.first?.weightKg == 120)
        #expect(sets.first.map { [$0.setIndex, $0.setCount] } == [0, 2])
        #expect(try context.fetchCount(FetchDescriptor<LiftSet>()) == 1)
    }

    @Test func retryingAFailedRepickStillReplacesTheSet() async throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        let s = session(FakeAnalyzer([.failure(FakeError()), done([sampleSet(velocities: [0.5, 0.45])])]), context)
        await s.repick(set)
        await s.confirmPlate(PlateSeed(frameIndex: 0, center: CGPoint(x: 100, y: 100), radius: 60))
        #expect(s.failure == .analysisFailed)
        guard let recording = s.recording else { Issue.record("recording dropped"); return }
        await s.start(recording)
        #expect(try context.fetchCount(FetchDescriptor<LiftSet>()) == 1)
        #expect(try context.fetch(FetchDescriptor<LiftSet>()).first?.weightKg == 120)
    }
}
