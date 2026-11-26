import SwiftUI
import ThreeWhitesDesign
import ThreeWhitesKit

struct NewSetCard: View {
    @Environment(AppModel.self) private var model
    let onRecord: () -> Void
    let onImport: () -> Void
    @State private var isExplainingModes = false

    var body: some View {
        @Bindable var preferences = model.preferences
        TWCard {
            VStack(spacing: 12) {
                Picker("Bój", selection: $preferences.lift) {
                    ForEach(Lift.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                HStack(spacing: 8) {
                    Picker("Tryb", selection: $preferences.mode) {
                        ForEach([AnalysisMode.training, .ipf], id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Button { isExplainingModes = true } label: {
                        Image(systemName: "info.circle").font(.body).foregroundStyle(Color.tw(.textSecondary))
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel("Czym różnią się tryby")
                }
                Button(action: onRecord) {
                    HStack(spacing: 10) {
                        Circle().fill(Color.tw(.zoneNearFailure)).frame(width: 14, height: 14)
                        Text("Nagraj serię").font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color.tw(.background))
                    .background(Color.tw(.text), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .sensoryFeedback(.impact(weight: .light), trigger: model.isCameraOpen)
                Button("Importuj film z galerii", action: onImport)
                    .font(.subheadline)
                    .foregroundStyle(Color.tw(.textSecondary))
                    .frame(minHeight: 44)
            }
        }
        .sheet(isPresented: $isExplainingModes) {
            ModesExplanation().presentationDetents([.medium, .large]).tint(Color.tw(.text))
        }
    }
}

/// Shrinks slightly under the finger and springs back.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.3), value: configuration.isPressed)
    }
}
