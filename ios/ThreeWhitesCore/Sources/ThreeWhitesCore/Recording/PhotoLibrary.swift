import Foundation

public enum PhotoAccess: Sendable {
    case full, limited, denied
}

/// The gallery as the app uses it: add videos to an album and read them back. Deleting is deliberately not part of it.
public protocol PhotoLibrary: Sendable {
    func authorization() async -> PhotoAccess
    func save(videoAt url: URL, toAlbum name: String) async throws -> String
    func url(forAsset id: String) async -> URL?
    func exists(_ id: String) async -> Bool
}
