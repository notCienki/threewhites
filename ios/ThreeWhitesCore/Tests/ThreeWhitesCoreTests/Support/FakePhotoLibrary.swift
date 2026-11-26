import Foundation
@testable import ThreeWhitesCore

/// An in-memory gallery. It has no way to delete assets, like the app's own access to Photos.
final class FakePhotoLibrary: PhotoLibrary, @unchecked Sendable {
    private let lock = NSLock()
    private var assets: [String: URL] = [:]
    var access: PhotoAccess = .full
    var failsToSave = false
    private(set) var albums: [String] = []

    func authorization() async -> PhotoAccess { access }

    func save(videoAt url: URL, toAlbum name: String) async throws -> String {
        if failsToSave { throw FakeError() }
        let id = UUID().uuidString
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("gallery-\(id).mov")
        try FileManager.default.copyItem(at: url, to: copy)
        lock.withLock {
            assets[id] = copy
            albums.append(name)
        }
        return id
    }

    func url(forAsset id: String) async -> URL? { lock.withLock { assets[id] } }
    func exists(_ id: String) async -> Bool { lock.withLock { assets[id] != nil } }
    func removeFromGalleryByUser(_ id: String) { lock.withLock { _ = assets.removeValue(forKey: id) } }
    var assetCount: Int { lock.withLock { assets.count } }
}
