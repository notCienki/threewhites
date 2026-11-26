import CoreGraphics
import Foundation
import Observation
import SwiftData
import ThreeWhitesKit

/// Takes a recording from „analysing” to saved sets: plate tap when needed, one draft per set saved at once
/// (nothing is lost if the app closes), then save or skip set by set.
@MainActor
@Observable
public final class AnalysisSession {
    public enum Phase: Equatable {
        case idle
        case analyzing(progress: Double)
        case needsTap(frameIndex: Int, image: CGImage)
        case noReps(notes: [AnalysisNote])
        case results(sets: [LiftSet], current: Int)
        case finished
    }

    public enum Failure: Equatable, Sendable {
        case videoUnavailable, analysisFailed, plateNotFoundAtTap

        public var text: String {
            switch self {
            case .videoUnavailable: String(localized: "Nagranie jest niedostępne", bundle: CoreStrings.bundle)
            case .analysisFailed: String(localized: "Nie udało się przeanalizować nagrania", bundle: CoreStrings.bundle)
            case .plateNotFoundAtTap: String(localized: "Nie widzę talerza w tym miejscu", bundle: CoreStrings.bundle)
            }
        }
    }

    static let standardPlateMeters = 0.45
    static let minSetsForTypicalRange = 3

    public private(set) var phase: Phase = .idle
    public private(set) var failure: Failure?
    public private(set) var recording: PendingRecording?

    @ObservationIgnored private let analyzer: any SetAnalyzing
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let history: HistoryStore
    @ObservationIgnored private let videoURL: (VideoReference) async -> URL?
    @ObservationIgnored private var analysis: Task<Void, Never>?
    @ObservationIgnored private var isAnalysing = false
    /// Sets being analysed again from a corrected plate; they are replaced when the new analysis finishes.
    @ObservationIgnored private var replacing: [LiftSet] = []
    /// Recordings whose analysis failed since launch; resuming skips them so they do not loop or block newer ones.
    @ObservationIgnored private var failedThisRun: Set<UUID> = []

    public init(analyzer: any SetAnalyzing, context: ModelContext, history: HistoryStore,
                videoURL: @escaping (VideoReference) async -> URL?) {
        self.analyzer = analyzer
        self.context = context
        self.history = history
        self.videoURL = videoURL
    }

    /// Analyses a new or interrupted recording; returns when the analysis has finished or stopped.
    public func start(_ pending: PendingRecording) async {
        guard !isAnalysing else { return }
        if pending !== recording { replacing = [] }
        if pending.modelContext == nil { context.insert(pending) }
        try? context.save()
        recording = pending
        await analyse(pending, seed: nil)
    }

    /// Picks up a recording whose analysis was interrupted (app closed, phone locked).
    public func resumePending() async {
        guard !isAnalysing, phase == .idle || phase == .finished,
              let oldest = try? context.fetch(FetchDescriptor<PendingRecording>(sortBy: [SortDescriptor(\.createdAt)]))
                  .first(where: { !failedThisRun.contains($0.id) })
        else { return }
        await start(oldest)
    }

    /// Fits the plate around the tap and analyses again from it; nil when no plate was found there.
    @discardableResult
    public func tap(at point: CGPoint, radiusGuess: Double) async -> PlateSeed? {
        guard let seed = await fitPlate(at: point, radiusGuess: radiusGuess) else { return nil }
        await confirmPlate(seed)
        return seed
    }

    /// The plate ring around a tap, to show before analysing; the user may still adjust it.
    public func fitPlate(at point: CGPoint, radiusGuess: Double) async -> PlateSeed? {
        guard case .needsTap(let frameIndex, _) = phase, let pending = recording,
              let url = await videoURL(pending.video) else { return nil }
        guard let seed = try? await analyzer.seed(forTap: point, radiusGuess: radiusGuess, frameIndex: frameIndex, in: url) else {
            failure = .plateNotFoundAtTap
            return nil
        }
        failure = nil
        return seed
    }

    /// Analyses again from the plate the user confirmed.
    public func confirmPlate(_ seed: PlateSeed) async {
        guard case .needsTap = phase, let pending = recording else { return }
        await analyse(pending, seed: seed)
    }

    /// Analyses a set's recording again from a plate the user points at, when the bar was followed wrongly.
    /// Nothing is stored until the new analysis finishes; the weight, RPE and note carry over.
    public func repick(_ set: LiftSet) async {
        guard !isAnalysing, let analysis = set.analysis else { return }
        failure = nil
        guard let url = await videoURL(set.video), let frame = analysis.set.reps.first?.phases.start,
              let image = try? await analyzer.image(at: frame, in: url) else {
            failure = .videoUnavailable
            return
        }
        replacing = [set]
        recording = PendingRecording(createdAt: set.date.addingTimeInterval(-analysis.set.timeRange.lowerBound), lift: set.lift,
                                     mode: set.mode, video: set.video, plateDiameterMeters: set.plateDiameterMeters)
        phase = .needsTap(frameIndex: frame, image: image)
    }

    /// From „no reps found”: show a frame so the user can point at the plate.
    public func requestTap() async {
        guard case .noReps = phase, let pending = recording, let url = await videoURL(pending.video),
              let image = try? await analyzer.image(at: 0, in: url) else { return }
        phase = .needsTap(frameIndex: 0, image: image)
    }

    public func save(weightKg: Double, reps: Int, rpe: Double? = nil, note: String? = nil) throws {
        guard case .results(let sets, let current) = phase else { return }
        try history.save(sets[current], weightKg: weightKg, reps: reps, rpe: rpe, note: note)
        advance(sets, from: current)
    }

    public func skipCurrent() throws {
        guard case .results(let sets, let current) = phase else { return }
        try history.discard(sets[current])
        advance(sets, from: current)
    }

    /// Gives up on a recording without reps; the video itself stays where it is.
    /// Giving up on a corrected plate goes back to the set as it was.
    public func discardRecording() throws {
        if !replacing.isEmpty {
            let sets = replacing
            replacing = []
            recording = nil
            phase = .results(sets: sets, current: 0)
            return
        }
        let video = recording?.video
        if let recording, recording.modelContext != nil { context.delete(recording) }
        try context.save()
        recording = nil
        phase = .finished
        if let video { history.release(video) }
    }

    public func cancel() {
        analysis?.cancel()
    }

    /// Shows stored sets (a draft left from before, or a set from history).
    public func review(_ sets: [LiftSet]) {
        guard !sets.isEmpty else { return }
        phase = .results(sets: sets, current: 0)
    }

    public func reset() {
        phase = .idle
        failure = nil
    }

    private func analyse(_ pending: PendingRecording, seed: PlateSeed?) async {
        failure = nil
        phase = .analyzing(progress: 0)
        isAnalysing = true
        let task = Task { await run(pending, seed: seed) }
        analysis = task
        await task.value
        isAnalysing = false
    }

    private func run(_ pending: PendingRecording, seed: PlateSeed?) async {
        guard let url = await videoURL(pending.video) else {
            if pending.modelContext != nil { context.delete(pending) }
            try? context.save()
            recording = nil
            fail(.videoUnavailable)
            return
        }
        let options = AnalysisOptions(lift: pending.lift, mode: pending.mode, plateDiameterMeters: pending.plateDiameterMeters,
                                      typicalRangeMeters: typicalRange(for: pending.lift, plate: pending.plateDiameterMeters))
        do {
            let outcome = try await analyzer.analyze(url, options: options, seed: seed) { value in
                Task { @MainActor [weak self] in self?.report(progress: value) }
            }
            try Task.checkCancellation()
            switch outcome {
            case .needsPlateTap(let frameIndex, let image):
                phase = .needsTap(frameIndex: frameIndex, image: image)
            case .done(let result):
                finish(pending, with: result)
            }
        } catch is CancellationError {
            phase = .idle
        } catch {
            failedThisRun.insert(pending.id)
            fail(.analysisFailed)
        }
    }

    private func finish(_ pending: PendingRecording, with result: AnalysisResult) {
        let stored = corrected(StoredSetAnalysis.sets(from: result))
        guard !stored.isEmpty else {
            phase = .noReps(notes: result.notes)
            return
        }
        let sets = stored.enumerated().map { index, analysis in
            LiftSet(date: pending.createdAt.addingTimeInterval(analysis.set.timeRange.lowerBound), lift: pending.lift, mode: pending.mode, video: pending.video, analysis: analysis,
                    setIndex: index, setCount: stored.count, plateDiameterMeters: pending.plateDiameterMeters)
        }
        sets.forEach(context.insert)
        carryOver(into: sets)
        if pending.modelContext != nil { context.delete(pending) }
        try? context.save()
        recording = nil
        phase = .results(sets: sets, current: 0)
    }

    /// A corrected plate re-reads the whole recording; only the set being corrected is kept, the recording's other sets stay as they are.
    private func corrected(_ stored: [StoredSetAnalysis]) -> [StoredSetAnalysis] {
        let targets = replacing.compactMap { $0.analysis?.set.timeRange }
        guard !targets.isEmpty, !stored.isEmpty else { return stored }
        let overlapping = stored.filter { analysis in targets.contains { $0.overlaps(analysis.set.timeRange) } }
        if !overlapping.isEmpty { return overlapping }
        let start = targets[0].lowerBound
        return stored.min { abs($0.set.timeRange.lowerBound - start) < abs($1.set.timeRange.lowerBound - start) }.map { [$0] } ?? []
    }

    /// A corrected set keeps what the lifter entered; the sets it replaces go.
    private func carryOver(into sets: [LiftSet]) {
        for (old, new) in zip(replacing.sorted { $0.setIndex < $1.setIndex }, sets) {
            (new.setIndex, new.setCount) = (old.setIndex, old.setCount)
            guard old.status == .saved else { continue }
            new.weightKg = old.weightKg
            new.rpe = old.rpe
            new.note = old.note
            new.status = .saved
        }
        replacing.forEach(context.delete)
        replacing = []
    }

    private func report(progress: Double) {
        guard case .analyzing = phase else { return }
        phase = .analyzing(progress: progress)
    }

    private func fail(_ failure: Failure) {
        self.failure = failure
        phase = .idle
    }

    private func advance(_ sets: [LiftSet], from current: Int) {
        phase = current + 1 < sets.count ? .results(sets: sets, current: current + 1) : .finished
    }

    /// The lifter's usual range of motion in this lift, from saved sets filmed with a standard plate.
    private func typicalRange(for lift: Lift, plate: Double) -> Double? {
        let ranges = ((try? history.savedSets()) ?? [])
            .filter { $0.lift == lift && $0.plateDiameterMeters == Self.standardPlateMeters }
            .compactMap { $0.analysis.map { Statistics.median($0.set.reps.map(\.metrics.rangeMeters)) } }
        guard ranges.count >= Self.minSetsForTypicalRange else { return nil }
        return Statistics.median(ranges)
    }
}
