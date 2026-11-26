import Foundation

public enum VideoAvailability: Equatable, Sendable {
    case available, missingFromGallery, missingLocally
}

/// Recordings start as files in the app and move to the gallery album; the local copy goes only once the gallery
/// confirmed the save. Without gallery access the file stays in the app.
public final class RecordingStore: Sendable {
    static let album = "ThreeWhites"

    private let directory: URL
    private let library: any PhotoLibrary

    public init(directory: URL, library: any PhotoLibrary) {
        self.directory = directory
        self.library = library
    }

    public func newRecordingURL() -> URL {
        directory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
    }

    /// Hands a finished recording over to the gallery when allowed.
    public func keep(recordedAt url: URL) async -> VideoReference {
        await settle(.galleryPendingLocal(fileName: url.lastPathComponent))
    }

    /// Retries the gallery copy of a recording that is still only in the app.
    public func settle(_ reference: VideoReference) async -> VideoReference {
        guard case .galleryPendingLocal(let name) = reference, let file = localURL(name) else { return reference }
        guard await library.authorization() != .denied else { return .local(fileName: name) }
        guard let id = try? await library.save(videoAt: file, toAlbum: Self.album) else { return reference }
        try? FileManager.default.removeItem(at: file)
        return .gallery(assetID: id)
    }

    public func url(for reference: VideoReference) async -> URL? {
        switch reference {
        case .gallery(let id): await library.url(forAsset: id)
        case .local(let name), .galleryPendingLocal(let name): localURL(name).flatMap { exists($0) ? $0 : nil }
        }
    }

    public func availability(of reference: VideoReference) async -> VideoAvailability {
        switch reference {
        case .gallery(let id): await library.exists(id) ? .available : .missingFromGallery
        case .local, .galleryPendingLocal: await url(for: reference) == nil ? .missingLocally : .available
        }
    }

    /// Deletes the app's own copy; a video in the gallery is never touched.
    public func removeLocalCopy(of reference: VideoReference) {
        switch reference {
        case .gallery: return
        case .local(let name), .galleryPendingLocal(let name):
            if let file = localURL(name) { try? FileManager.default.removeItem(at: file) }
        }
    }

    /// A plain file name inside the recordings directory; anything that could point elsewhere is rejected.
    private func localURL(_ name: String) -> URL? {
        guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains("\\") else { return nil }
        let url = directory.appendingPathComponent(name)
        guard url.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL else { return nil }
        return url
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }
}
