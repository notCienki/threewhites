import Foundation

/// Where a set's recording lives. `galleryPendingLocal` is a local file still waiting to be copied to the gallery.
public enum VideoReference: Codable, Equatable, Sendable {
    case gallery(assetID: String)
    case local(fileName: String)
    case galleryPendingLocal(fileName: String)

    var storage: (kind: String, value: String) {
        switch self {
        case .gallery(let id): ("gallery", id)
        case .local(let name): ("local", name)
        case .galleryPendingLocal(let name): ("pending", name)
        }
    }

    init(kind: String, value: String) {
        switch kind {
        case "gallery": self = .gallery(assetID: value)
        case "pending": self = .galleryPendingLocal(fileName: value)
        default: self = .local(fileName: value)
        }
    }
}
