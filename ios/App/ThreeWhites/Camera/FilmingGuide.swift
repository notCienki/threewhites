import SwiftUI
import ThreeWhitesDesign

/// How to place the phone, shown the first time the camera opens (and from the settings).
struct FilmingGuide: View {
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TWLabel("Jak nagrywać")
            Diagram().frame(height: 120)
            point("arrow.left.and.right", "Z boku, mniej więcej na wysokości gryfu.")
            point("circle.dashed", "Cały talerz i cała sylwetka w kadrze.")
            point("iphone.gen3", "Telefon nieruchomo: statyw albo oparcie.")
            Button("Rozumiem", action: done)
                .buttonStyle(.glassProminent)
                .tint(Color.tw(.text))
                .foregroundStyle(Color.tw(.background))
                .frame(maxWidth: .infinity)
        }
        .padding(22)
        .background(Color.tw(.surface), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(20)
    }

    private func point(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Color.tw(.textSecondary)).frame(width: 22)
            Text(text).twText(.body).foregroundStyle(Color.tw(.text)).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A phone on the left looking across at a barbell plate from the side.
    private struct Diagram: View {
        var body: some View {
            GeometryReader { geometry in
                let w = geometry.size.width, h = geometry.size.height
                ZStack {
                    Path { path in
                        path.move(to: CGPoint(x: w * 0.2, y: h * 0.5))
                        path.addLine(to: CGPoint(x: w * 0.66, y: h * 0.5))
                    }
                    .stroke(Color.tw(.textSecondary), style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
                    Image(systemName: "iphone.gen3").font(.system(size: 34)).foregroundStyle(Color.tw(.text))
                        .position(x: w * 0.12, y: h * 0.5)
                    Rectangle().fill(Color.tw(.textSecondary)).frame(width: w * 0.36, height: 4)
                        .position(x: w * 0.8, y: h * 0.5)
                    Circle().fill(Color.tw(.lightOn)).overlay(Circle().strokeBorder(Color.tw(.textSecondary).opacity(0.5), lineWidth: 1))
                        .frame(width: h * 0.8, height: h * 0.8)
                        .position(x: w * 0.8, y: h * 0.5)
                }
            }
            .accessibilityHidden(true)
        }
    }
}
