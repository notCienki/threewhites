import SwiftUI

extension EnvironmentValues {
    /// Shared by list rows and the result cover so a result grows out of the row it was opened from.
    @Entry var resultZoom: Namespace.ID?
}

extension View {
    /// Marks a row as the place its result zooms out of.
    func resultZoomSource(_ id: String) -> some View {
        modifier(ResultZoomSource(id: id))
    }

    /// Zooms the result out of its row when it was opened from one; a plain cover otherwise.
    func resultZoomTransition(from source: String?) -> some View {
        modifier(ResultZoomTransition(source: source))
    }
}

private struct ResultZoomSource: ViewModifier {
    let id: String
    @Environment(\.resultZoom) private var namespace

    func body(content: Content) -> some View {
        if let namespace { content.matchedTransitionSource(id: id, in: namespace) } else { content }
    }
}

private struct ResultZoomTransition: ViewModifier {
    let source: String?
    @Environment(\.resultZoom) private var namespace

    func body(content: Content) -> some View {
        if let source, let namespace { content.navigationTransition(.zoom(sourceID: source, in: namespace)) } else { content }
    }
}

enum ZoomID {
    static func set(_ id: UUID) -> String { "set-\(id.uuidString)" }
}
