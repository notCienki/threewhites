import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign

/// Everything after the recording: analysis, plate tap, results, set by set, until done.
struct SessionFlowView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.tw(.background).ignoresSafeArea()
            switch app.session.phase {
            case .analyzing(let progress):
                AnalysisView(progress: progress)
                    .transition(.opacity)
            case .needsTap(let frameIndex, let image):
                PlateTapView(frameIndex: frameIndex, image: image)
                    .transition(.opacity)
            case .noReps(let notes):
                NoRepsView(notes: notes)
                    .transition(.opacity)
            case .results(let sets, let current):
                ResultView(liftSet: sets[current], position: current, count: sets.count)
                    .id(sets[current].id)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                                      removal: .opacity))
            case .idle, .finished:
                if let failure = app.session.failure {
                    FailureView(failure: failure, retry: retry, discard: discard, close: close)
                }
            }
        }
        .tint(Color.tw(.text))
        .animation(.spring(duration: 0.45, bounce: 0.1), value: PhaseKind(app.session.phase))
        .onChange(of: app.session.phase) { _, phase in
            if phase == .finished || (phase == .idle && app.session.failure == nil) { close() }
        }
    }

    private func retry() {
        guard let recording = app.session.recording else { return }
        Task { await app.session.start(recording) }
    }

    private func discard() {
        try? app.session.discardRecording()
    }

    private func close() {
        app.isResultOpen = false
        app.session.reset()
        app.changed()
    }
}

/// The phase without its payload, so animations run on screen changes only.
private enum PhaseKind: Equatable {
    case idle, analyzing, needsTap, noReps, results(Int), finished

    init(_ phase: AnalysisSession.Phase) {
        switch phase {
        case .idle: self = .idle
        case .analyzing: self = .analyzing
        case .needsTap: self = .needsTap
        case .noReps: self = .noReps
        case .results(_, let current): self = .results(current)
        case .finished: self = .finished
        }
    }
}

private struct FailureView: View {
    let failure: AnalysisSession.Failure
    let retry: () -> Void
    let discard: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            LightsView(mode: .idle, size: 18)
            Text(failure.text).twText(.body).multilineTextAlignment(.center).foregroundStyle(Color.tw(.text))
            if failure == .analysisFailed {
                Button("Spróbuj ponownie", action: retry).buttonStyle(.glassProminent).tint(Color.tw(.text))
                    .foregroundStyle(Color.tw(.background))
                Button("Odrzuć nagranie", action: discard).foregroundStyle(Color.tw(.textSecondary)).frame(minHeight: 44)
            } else {
                Button("Zamknij", action: close).buttonStyle(.glass)
            }
        }
        .padding(32)
    }
}
