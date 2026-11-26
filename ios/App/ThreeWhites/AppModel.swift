import Foundation
import Observation
import PhotosUI
import SwiftUI
import Photos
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
    /// A deleted set kept for a few seconds so it can be brought back.
    private(set) var pendingDeletion: LiftSet?
    private var hiddenSetIDs: Set<UUID> = []
    /// The list row a result was opened from, for the zoom transition.
    private(set) var zoomSource: String?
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

    /// A new recording: remembered as pending at once and analysed from the local file; the gallery copy follows,
    /// so the first Photos permission prompt cannot interrupt or double the analysis.
    func analyseNewRecording(at url: URL) {
        let context = container.mainContext
        let pending = PendingRecording(createdAt: .now, lift: preferences.lift, mode: preferences.mode,
                                       video: .galleryPendingLocal(fileName: url.lastPathComponent),
                                       plateDiameterMeters: preferences.capture.plateDiameterMeters)
        context.insert(pending)
        try? context.save()
        zoomSource = nil
        isResultOpen = true
        Task {
            await session.start(pending)
            await settleGalleryCopies()
            changed()
        }
    }

    /// Picks up work left over: gallery copies that failed before and analyses cut short by closing or locking.
    func resumeLeftovers() async {
        await settleGalleryCopies()
        let context = container.mainContext
        guard session.phase == .idle, (try? context.fetchCount(FetchDescriptor<PendingRecording>())) ?? 0 > 0 else { return }
        isResultOpen = true
        await session.resumePending()
        if session.phase == .idle, session.failure == nil { isResultOpen = false }
        changed()
    }

    /// Locking the phone stops an analysis (Vision is unreliable in the background); it starts again on return.
    func enterBackground() {
        commitPendingDeletion()
        if case .analyzing = session.phase { session.cancel() }
    }

    private func settleGalleryCopies() async {
        let recordings = recordings
        await history.settleGalleryCopies { await recordings.settle($0) }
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
        let pending = PendingRecording(createdAt: await creationDate(of: reference) ?? .now, lift: preferences.lift,
                                       mode: preferences.mode, video: reference,
                                       plateDiameterMeters: preferences.capture.plateDiameterMeters)
        isResultOpen = true
        await session.start(pending)
        changed()
    }

    /// When an imported video was filmed, so its sets and records land on the right day.
    private func creationDate(of reference: VideoReference) async -> Date? {
        guard case .gallery(let id) = reference else { return nil }
        return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject?.creationDate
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

    func open(_ sets: [LiftSet], from source: String? = nil) {
        zoomSource = source
        session.review(sets)
        isResultOpen = true
    }

    func changed() {
        revision += 1
    }

    func latestByLift() -> [Lift: LiftSet] {
        var latest: [Lift: LiftSet] = [:]
        for set in savedSets() where latest[set.lift] == nil { latest[set.lift] = set }
        return latest
    }

    func drafts() -> [LiftSet] {
        _ = revision
        return ((try? history.drafts()) ?? []).filter { !hiddenSetIDs.contains($0.id) }
    }

    func savedSets() -> [LiftSet] {
        _ = revision
        return ((try? history.savedSets()) ?? []).filter { !hiddenSetIDs.contains($0.id) }
    }

    func isHidden(_ set: LiftSet) -> Bool {
        hiddenSetIDs.contains(set.id)
    }

    static let undoSeconds = 4.0

    /// Removes the set from view at once and deletes it for good unless „Cofnij” is tapped within a few seconds.
    func deleteWithUndo(_ set: LiftSet) {
        commitPendingDeletion()
        hiddenSetIDs.insert(set.id)
        pendingDeletion = set
        changed()
        let id = set.id
        Task {
            try? await Task.sleep(for: .seconds(Self.undoSeconds))
            if pendingDeletion?.id == id { commitPendingDeletion() }
        }
    }

    func undoDeletion() {
        if let set = pendingDeletion { hiddenSetIDs.remove(set.id) }
        pendingDeletion = nil
        changed()
    }

    func commitPendingDeletion() {
        guard let set = pendingDeletion else { return }
        pendingDeletion = nil
        try? history.delete(set)
        hiddenSetIDs.remove(set.id)
        changed()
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
