import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit
import SwiftData
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

/// The app's shared state: storage, the analysis session, preferences and what is on screen.
@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    let history: HistoryStore
    let recordings: RecordingStore
    let session: AnalysisSession
    let preferences: TrainingPreferences

    var isCameraOpen = false
    var isResultOpen = false
    /// Bumped after every change to saved sets so lists recompute.
    private(set) var revision = 0

    init(launch: LaunchOptions) {
        let inMemory = launch.sampleData
        container = Self.makeContainer(inMemory: inMemory)
        let context = container.mainContext
        let recordings = RecordingStore(directory: Self.recordingsDirectory(), library: SystemPhotoLibrary())
        self.recordings = recordings
        history = HistoryStore(context: context) { recordings.removeLocalCopy(of: $0) }
        session = AnalysisSession(analyzer: LiftAnalyzer(), context: context, history: history) { await recordings.url(for: $0) }
        preferences = TrainingPreferences(defaults: inMemory ? UserDefaults(suiteName: "sample") ?? .standard : .standard)
        if inMemory { SampleData.populate(context) }
    }

    /// A new recording: remembered as pending at once, handed to the gallery, then analysed.
    func analyseNewRecording(at url: URL) {
        let context = container.mainContext
        let pending = PendingRecording(createdAt: .now, lift: preferences.lift, mode: preferences.mode,
                                       video: .galleryPendingLocal(fileName: url.lastPathComponent),
                                       plateDiameterMeters: preferences.capture.plateDiameterMeters)
        context.insert(pending)
        try? context.save()
        isResultOpen = true
        Task {
            pending.video = await recordings.settle(pending.video)
            try? context.save()
            await withBackgroundTime { await self.session.start(pending) }
            changed()
        }
    }

    /// Picks up work left over when the app was closed: unfinished analyses and gallery copies that failed.
    func resumeLeftovers() async {
        let context = container.mainContext
        for set in (drafts() + savedSets()) where Self.isWaitingForGallery(set.video) {
            set.video = await recordings.settle(set.video)
        }
        try? context.save()
        guard session.phase == .idle, (try? context.fetchCount(FetchDescriptor<PendingRecording>())) ?? 0 > 0 else { return }
        isResultOpen = true
        await withBackgroundTime { await self.session.resumePending() }
        if session.phase == .idle, session.failure == nil { isResultOpen = false }
        changed()
    }

    /// Asks iOS for extra time so an analysis survives the screen locking between sets.
    private func withBackgroundTime(_ work: @escaping @MainActor () async -> Void) async {
        let task = UIApplication.shared.beginBackgroundTask(withName: "analysis")
        await work()
        if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
    }

    private static func isWaitingForGallery(_ reference: VideoReference) -> Bool {
        if case .galleryPendingLocal = reference { return true }
        return false
    }

    /// A video chosen from Photos: referenced in the library when possible, otherwise copied in.
    func importVideo(_ item: PhotosPickerItem) async {
        let reference: VideoReference
        if let id = item.itemIdentifier, await recordings.url(for: .gallery(assetID: id)) != nil {
            reference = .gallery(assetID: id)
        } else if let movie = try? await item.loadTransferable(type: ImportedMovie.self) {
            reference = .local(fileName: movie.fileName)
        } else {
            return
        }
        let pending = PendingRecording(createdAt: .now, lift: preferences.lift, mode: preferences.mode, video: reference,
                                       plateDiameterMeters: preferences.capture.plateDiameterMeters)
        isResultOpen = true
        await withBackgroundTime { await self.session.start(pending) }
        changed()
    }

    #if DEBUG
    func analyseCopy(of video: URL) async {
        let name = UUID().uuidString + ".mov"
        guard (try? FileManager.default.copyItem(at: video, to: Self.recordingsDirectory().appendingPathComponent(name))) != nil
        else { return }
        let pending = PendingRecording(createdAt: .now, lift: preferences.lift, mode: preferences.mode,
                                       video: .local(fileName: name), plateDiameterMeters: preferences.capture.plateDiameterMeters)
        isResultOpen = true
        await session.start(pending)
        changed()
    }
    #endif

    /// The result flow shows over the camera when it is open, otherwise over the tabs.
    var isResultOverTabs: Bool {
        get { isResultOpen && !isCameraOpen }
        set { if !newValue { isResultOpen = false } }
    }

    var isResultOverCamera: Bool {
        get { isResultOpen && isCameraOpen }
        set { if !newValue { isResultOpen = false } }
    }

    func open(_ sets: [LiftSet]) {
        session.review(sets)
        isResultOpen = true
    }

    func changed() {
        revision += 1
    }

    func latestByLift() -> [Lift: LiftSet] {
        _ = revision
        return (try? history.latestByLift()) ?? [:]
    }

    func drafts() -> [LiftSet] {
        _ = revision
        return (try? history.drafts()) ?? []
    }

    func savedSets() -> [LiftSet] {
        _ = revision
        return (try? history.savedSets()) ?? []
    }

    func hasRecord(_ set: LiftSet) -> Bool {
        RecordService.hasPlate(set, among: savedSets())
    }

    private static func makeContainer(inMemory: Bool) -> ModelContainer {
        let schema = Schema(CoreSchema.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Cannot open the training history: \(error)")
        }
    }

    nonisolated static func recordingsDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
