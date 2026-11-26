import AVFoundation
import Photos
import ThreeWhitesCore

/// Photos access for recordings: add to the „ThreeWhites” album and read back. The app never deletes from Photos.
final class SystemPhotoLibrary: PhotoLibrary {
    func authorization() async -> PhotoAccess {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return switch status {
        case .authorized: .full
        case .limited: .limited
        default: .denied
        }
    }

    /// Saves the video first; putting it in the album is best effort, so limited access never blocks the save.
    func save(videoAt url: URL, toAlbum name: String) async throws -> String {
        var identifier: String?
        try await PHPhotoLibrary.shared().performChanges {
            identifier = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)?.placeholderForCreatedAsset?.localIdentifier
        }
        guard let identifier else { throw CocoaError(.fileWriteUnknown) }
        if let album = try? await album(named: name),
           let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject {
            try? await PHPhotoLibrary.shared().performChanges {
                PHAssetCollectionChangeRequest(for: album)?.addAssets([asset] as NSArray)
            }
        }
        return identifier
    }

    func url(forAsset id: String) async -> URL? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let options = PHVideoRequestOptions()
        options.version = .original
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                continuation.resume(returning: (avAsset as? AVURLAsset)?.url)
            }
        }
    }

    func exists(_ id: String) async -> Bool {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).count > 0
    }

    private static let albumKey = "photos.albumIdentifier"

    /// The album, found by the identifier remembered when it was created, so it is never created twice.
    private func album(named name: String) async throws -> PHAssetCollection? {
        if let id = UserDefaults.standard.string(forKey: Self.albumKey),
           let existing = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject {
            return existing
        }
        if let existing = Self.findAlbum(name) {
            UserDefaults.standard.set(existing.localIdentifier, forKey: Self.albumKey)
            return existing
        }
        var created: String?
        try await PHPhotoLibrary.shared().performChanges {
            created = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
                .placeholderForCreatedAssetCollection.localIdentifier
        }
        guard let created else { return nil }
        UserDefaults.standard.set(created, forKey: Self.albumKey)
        return PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [created], options: nil).firstObject
    }

    private static func findAlbum(_ name: String) -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", name)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options).firstObject
    }
}
