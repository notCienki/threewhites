import SwiftUI

public struct RecordPlateView: View {
    private let plate: RecordPlate
    private let diameter: CGFloat
    private let reveal: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.twForceReducedMotion) private var forceReducedMotion
    @Environment(\.twStaticSnapshot) private var staticSnapshot
    @State private var scale: CGFloat = 1
    @State private var flash: Double = 0
    @State private var hasRevealed = false

    private var reduceMotion: Bool {
        TWMotion.isReduced(system: systemReduceMotion, forced: forceReducedMotion)
    }

    public init(plate: RecordPlate, diameter: CGFloat = 220, reveal: Bool = false) {
        self.plate = plate
        self.diameter = diameter
        self.reveal = reveal
    }

    public static func accessibilityText(for plate: RecordPlate) -> String {
        let set = TWFormat.set(kg: plate.weightKg, reps: plate.reps)
        let date = TWFormat.engravingDate(plate.date)
        return "\(String(localized: "Rekord", bundle: DesignStrings.bundle)): \(plate.lift.displayName) \(set), \(date)"
    }

    public var body: some View {
        ZStack {
            PlateBody(plate: plate, diameter: diameter)
            Circle()
                .fill(Color.white)
                .frame(width: diameter * 1.1, height: diameter * 1.1)
                .blur(radius: diameter * 0.08)
                .opacity(flash)
                .allowsHitTesting(false)
        }
        .scaleEffect(scale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(for: plate))
        .task(id: reveal) {
            guard reveal, !hasRevealed, !staticSnapshot else { return }
            hasRevealed = true
            await playReveal()
        }
    }

    private func playReveal() async {
        HapticPlayer.shared.play(HapticPattern.record)
        guard !reduceMotion else { return }
        scale = 0.82
        withAnimation(.easeOut(duration: 0.12)) { flash = 0.85 }
        withAnimation(TWMotion.flash) { scale = 1.03 }
        try? await Task.sleep(for: .seconds(0.12))
        withAnimation(.easeIn(duration: 0.28)) { flash = 0 }
        try? await Task.sleep(for: .seconds(0.2))
        withAnimation(TWMotion.settle) { scale = 1 }
    }
}

private struct PlateBody: View {
    let plate: RecordPlate
    let diameter: CGFloat

    private static let engraving = Color(hex: 0x7A7264)
    private static let faceEdge = Color(hex: 0xE7E1D6)
    private static let rimShade = Color(hex: 0xD8D2C6)
    private static let ring = Color(hex: 0xE2DCD0)
    private static let steelLight = Color(hex: 0xF0EEEA)
    private static let steelMid = Color(hex: 0xA6A299)
    private static let steelDark = Color(hex: 0x85817A)

    var body: some View {
        let d = diameter
        let engravingRadius = d * 0.385
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [.white, Self.rimShade], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.12), radius: d * 0.04, y: d * 0.02)
            Circle()
                .fill(RadialGradient(colors: [.white, Self.faceEdge], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: d * 0.6))
                .padding(d * 0.04)
            Circle()
                .strokeBorder(Self.ring, lineWidth: 1)
                .padding(d * 0.24)
            engraving(plate.engravingTop, radius: engravingRadius, preferred: d * 0.057, edge: .top)
            engraving(plate.engravingBottom, radius: engravingRadius, preferred: d * 0.048, edge: .bottom)
            HStack(spacing: d * 0.022) {
                ForEach(0..<3, id: \.self) { _ in
                    Circle().fill(.white).overlay(Circle().strokeBorder(Self.ring, lineWidth: 1))
                        .frame(width: d * 0.036, height: d * 0.036)
                }
            }
            .offset(y: -d * 0.215)
            Circle()
                .fill(LinearGradient(colors: [Self.steelLight, Self.steelMid, Self.steelDark], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: d * 0.26, height: d * 0.26)
            Circle()
                .fill(Color.tw(.background))
                .overlay(Circle().strokeBorder(Self.steelDark, lineWidth: 1))
                .frame(width: d * 0.12, height: d * 0.12)
        }
        .frame(width: d, height: d)
    }

    private func engraving(_ text: String, radius: CGFloat, preferred: CGFloat, edge: ArcText.Edge) -> ArcText {
        let fitted = ArcText.fitted(text: text, radius: radius, maxArc: .degrees(160),
                                    preferred: preferred, minimum: diameter * 0.036)
        return ArcText(fitted.text, radius: radius, fontSize: fitted.fontSize, edge: edge, color: Self.engraving)
    }
}
