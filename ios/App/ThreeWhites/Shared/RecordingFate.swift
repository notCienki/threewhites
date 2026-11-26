import ThreeWhitesCore

/// What happens to the recording when a set goes away: gallery videos stay, the app's own copies are removed
/// once no other set from the same video needs them.
enum RecordingFate {
    static func text(for video: VideoReference) -> String {
        if case .gallery = video { return String(localized: "Nagranie zostaje w galerii.") }
        return String(localized: "Nagranie zapisane tylko w aplikacji zostanie usunięte, gdy nie będzie go potrzebować żadna inna seria.")
    }
}
