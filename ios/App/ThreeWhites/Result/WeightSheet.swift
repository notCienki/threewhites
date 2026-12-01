import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

/// Weight in 2.5 kg steps (or typed), the rep count (detected, but the lifter may correct it), RPE and a note.
struct WeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var weight: Double?
    @Binding var reps: Int
    @Binding var rpe: Double?
    @Binding var note: String
    let lift: Lift

    private static let rpeValues = Array(stride(from: 6.0, through: 10.0, by: 0.5))

    @State private var entry = WeightEntry(kg: 0)
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 20) {
            TWLabel("\(lift.displayName) · ciężar")
            HStack(spacing: 24) {
                stepButton("minus", -1)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    TextField("0", text: $typed)
                        .keyboardType(.decimalPad)
                        .focused($isTyping)
                        .multilineTextAlignment(.center)
                        .twText(.metricHero)
                        .frame(minWidth: 120)
                        .onChange(of: typed) { _, text in
                            if let value = WeightEntry.parse(text) { entry.kg = value }
                        }
                    Text("kg").twText(.metricValue).foregroundStyle(Color.tw(.textSecondary))
                }
                stepButton("plus", 1)
            }
            Stepper(value: $reps, in: 1...30) {
                Text("Powtórzenia: \(reps)").twText(.body)
            }
            .padding(.horizontal, 8)
            VStack(alignment: .leading, spacing: 8) {
                TWLabel("RPE")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Self.rpeValues, id: \.self) { value in
                            Button { rpe = rpe == value ? nil : value } label: {
                                Text(value.formatted(.number.precision(.fractionLength(0...1))))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .frame(minWidth: 44, minHeight: 44)
                                    .foregroundStyle(rpe == value ? Color.tw(.background) : Color.tw(.text))
                                    .background(rpe == value ? Color.tw(.text) : Color.tw(.surface), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("RPE \(value.formatted())")
                            .accessibilityAddTraits(rpe == value ? .isSelected : [])
                        }
                    }
                }
                TextField("Notatka (opcjonalnie)", text: $note, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(10)
                    .background(Color.tw(.surface), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            Button {
                if entry.kg > 0 { weight = entry.kg }
                dismiss()
            } label: {
                Text("Gotowe").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.glassProminent)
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
        kg.formatted(.number.precision(.fractionLength(0...2)).locale(Locale.autoupdatingCurrent))
    }
}
