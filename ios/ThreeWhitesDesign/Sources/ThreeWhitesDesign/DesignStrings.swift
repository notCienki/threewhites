import Foundation

/// Where this module looks up its user-facing text: its own translations. Tests point it at a bundle without
/// translations, so they read the source (Polish) copy whatever the machine's language is.
public enum DesignStrings {
    nonisolated(unsafe) public static var bundle: Bundle = .module
}
