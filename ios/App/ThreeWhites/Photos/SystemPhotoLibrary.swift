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

    func save(videoAt url: URL, toAlbum name: String) async throws -> String {
        let album = try await album(named: name)
        var identifier: String?
        try await PHPhotoLibrary.shared().performChanges {
            guard let request = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url),
                  let placeholder = request.placeholderForCreatedAsset else { return }
            identifier = placeholder.localIdentifier
            if let album { PHAssetCollectionChangeRequest(for: album)?.addAssets([placeholder] as NSArray) }
        }
        guard let identifier else { throw CocoaError(.fileWriteUnknown) }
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

    private func album(named name: String) async throws -> PHAssetCollection? {
        if let existing = Self.findAlbum(name) { return existing }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
        }
        return Self.findAlbum(name)
    }

    private static func findAlbum(_ name: String) -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", name)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options).firstObject
    }
}
