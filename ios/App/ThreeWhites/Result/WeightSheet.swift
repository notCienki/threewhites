import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

/// Weight in 2.5 kg steps (or typed), and the rep count, which the engine detected but the lifter may correct.
struct WeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var weight: Double?
    @Binding var reps: Int
    let lift: Lift

    @State private var entry = WeightEntry(kg: 0)
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 20) {
            TWLabel("\(lift.displayName) · ciężar")
            HStack(spacing: 24) {
                stepButton("minus", -1)
                TextField("0", text: $typed)
                    .keyboardType(.decimalPad)
                    .focused($isTyping)
                    .multilineTextAlignment(.center)
                    .twText(.metricHero)
                    .frame(minWidth: 140)
                    .onChange(of: typed) { _, text in
                        if let value = WeightEntry.parse(text) { entry.kg = value }
                    }
                stepButton("plus", 1)
            }
            Stepper(value: $reps, in: 1...30) {
                Text("Powtórzenia: \(reps)").twText(.body)
            }
            .padding(.horizontal, 8)
            Button("Gotowe") {
                if entry.kg > 0 { weight = entry.kg }
                dismiss()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
        .padding(24)
        .onAppear {
            entry = WeightEntry(kg: weight ?? 0)
            typed = weight.map(format) ?? ""
            isTyping = weight == nil
        }
    }

    private func stepButton(_ symbol: String, _ direction: Int) -> some View {
        Button {
            entry.step(direction)
            typed = format(entry.kg)
        } label: {
            Image(systemName: symbol).font(.title2.weight(.semibold)).frame(width: 52, height: 52)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(direction > 0 ? "Dodaj 2,5 kg" : "Odejmij 2,5 kg")
    }

    private func format(_ kg: Double) -> String {
        kg.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "pl_PL")))
    }
}
