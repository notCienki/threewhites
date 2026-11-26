import Foundation
import Testing
@testable import ThreeWhitesCore

@Suite struct RecordingStoreTests {
    private let directory: URL
    private let library = FakePhotoLibrary()
    private var store: RecordingStore { RecordingStore(directory: directory, library: library) }

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("recordings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func recordFile() throws -> URL {
        let url = store.newRecordingURL()
        try Data("video".utf8).write(to: url)
        return url
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func newRecordingsLiveInTheDirectory() {
        let url = store.newRecordingURL()
        #expect(url.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL)
        #expect(url.pathExtension == "mov")
    }

    @Test func savedToGalleryDeletesTheLocalCopy() async throws {
        let file = try recordFile()
        let reference = await store.keep(recordedAt: file)
        guard case .gallery = reference else { Issue.record("\(reference)"); return }
        #expect(!exists(file))
        #expect(library.albums == ["ThreeWhites"])
        #expect(await store.url(for: reference) != nil)
    }

    @Test func galleryDeniedKeepsTheLocalFile() async throws {
        library.access = .denied
        let file = try recordFile()
        let reference = await store.keep(recordedAt: file)
        #expect(reference == .local(fileName: file.lastPathComponent))
        #expect(exists(file))
        #expect(await store.url(for: reference)?.standardizedFileURL == file.standardizedFileURL)
    }

    @Test func galleryFailureKeepsTheLocalFile() async throws {
        library.failsToSave = true
        let file = try recordFile()
        #expect(await store.keep(recordedAt: file) == .galleryPendingLocal(fileName: file.lastPathComponent))
        #expect(exists(file))
    }

    @Test func pendingCopyIsSettledLater() async throws {
        library.failsToSave = true
        let file = try recordFile()
        let pending = await store.keep(recordedAt: file)
        library.failsToSave = false
        guard case .gallery = await store.settle(pending) else { Issue.record(); return }
        #expect(!exists(file))
    }

    @Test func missingGalleryAssetResolvesToMissing() async throws {
        let reference = await store.keep(recordedAt: try recordFile())
        guard case .gallery(let id) = reference else { Issue.record(); return }
        #expect(await store.availability(of: reference) == .available)
        library.removeFromGalleryByUser(id)
        #expect(await store.availability(of: reference) == .missingFromGallery)
        #expect(await store.url(for: reference) == nil)
    }

    @Test func deletingASetNeverTouchesTheGallery() async throws {
        let reference = await store.keep(recordedAt: try recordFile())
        store.removeLocalCopy(of: reference)
        #expect(library.assetCount == 1)
        #expect(await store.availability(of: reference) == .available)
    }

    @Test func removingALocalCopyDeletesTheFile() async throws {
        library.access = .denied
        let file = try recordFile()
        store.removeLocalCopy(of: await store.keep(recordedAt: file))
        #expect(!exists(file))
    }

    @Test func localReferenceCannotEscapeTheDirectory() async throws {
        let outside = directory.deletingLastPathComponent().appendingPathComponent("outside-\(UUID().uuidString).mov")
        try Data("x".utf8).write(to: outside)
        let escaping = VideoReference.local(fileName: "../\(outside.lastPathComponent)")
        #expect(await store.url(for: escaping) == nil)
        store.removeLocalCopy(of: escaping)
        #expect(exists(outside))
    }
}
