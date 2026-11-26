import SwiftUI
import ThreeWhitesDesign

/// The brand's three lights at list size, without animation.
struct MiniLights: View {
    let mode: LightsMode

    var body: some View {
        LightsView(mode: mode, size: 7)
            .environment(\.twStaticSnapshot, true)
    }
}

/// A small white plate marking a set that set a record.
struct RecordMark: View {
    var body: some View {
        Circle()
            .fill(Color.tw(.lightOn))
            .overlay(Circle().inset(by: 3).stroke(Color.tw(.textSecondary).opacity(0.35), lineWidth: 1))
            .overlay(Circle().strokeBorder(Color.tw(.textSecondary).opacity(0.55), lineWidth: 1))
            .frame(width: 14, height: 14)
            .accessibilityLabel("Rekord")
    }
}
