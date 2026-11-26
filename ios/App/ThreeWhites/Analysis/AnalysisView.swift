import SwiftUI
import ThreeWhitesDesign

/// The lights "read" the recording instead of a spinner.
struct AnalysisView: View {
    @Environment(AppModel.self) private var app
    let progress: Double

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            LightsView(mode: .scanning, size: 30)
            VStack(spacing: 10) {
                Text("Analizuję nagranie").twText(.body).foregroundStyle(Color.tw(.text))
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(Color.tw(.text))
                    .frame(width: 160)
                    .animation(.smooth, value: progress)
                    .accessibilityLabel("Postęp analizy")
                    .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
            }
            Spacer()
            Button("Anuluj") {
                try? app.session.discardRecording()
                app.session.cancel()
            }
                .foregroundStyle(Color.tw(.textSecondary))
                .frame(minHeight: 44)
        }
        .padding(.bottom, 24)
    }
}
