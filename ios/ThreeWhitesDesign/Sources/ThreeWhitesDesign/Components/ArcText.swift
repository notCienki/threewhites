import SwiftUI
#if canImport(UIKit)
import UIKit
private typealias PlatformFont = UIFont
#else
import AppKit
private typealias PlatformFont = NSFont
#endif

/// Text set along a circular arc, centered at the top or bottom of a circle.
struct ArcText: View {
    enum Edge { case top, bottom }

    let text: String
    let radius: CGFloat
    let fontSize: CGFloat
    let edge: Edge
    var color: Color

    init(_ text: String, radius: CGFloat, fontSize: CGFloat, edge: Edge, color: Color) {
        self.text = text
        self.radius = radius
        self.fontSize = fontSize
        self.edge = edge
        self.color = color
    }

    static func arcAngle(text: String, radius: CGFloat, fontSize: CGFloat) -> Angle {
        .radians(Double(advances(text, fontSize: fontSize).reduce(0, +) / radius))
    }

    static func fittingFontSize(text: String, radius: CGFloat, maxArc: Angle, preferred: CGFloat) -> CGFloat {
        let angle = arcAngle(text: text, radius: radius, fontSize: preferred)
        guard angle > maxArc else { return preferred }
        return (preferred * maxArc.radians / angle.radians * 2).rounded(.down) / 2
    }

    /// Fits text on the arc, shrinking to `minimum` at most and truncating with an ellipsis beyond that.
    static func fitted(text: String, radius: CGFloat, maxArc: Angle, preferred: CGFloat,
                       minimum: CGFloat) -> (text: String, fontSize: CGFloat) {
        let size = fittingFontSize(text: text, radius: radius, maxArc: maxArc, preferred: preferred)
        guard size < minimum else { return (text, size) }
        var kept = text
        while !kept.isEmpty, arcAngle(text: kept + "…", radius: radius, fontSize: minimum) > maxArc {
            kept.removeLast()
        }
        return (kept.trimmingCharacters(in: .whitespaces) + "…", minimum)
    }

    var body: some View {
        let widths = Self.advances(text, fontSize: fontSize)
        let total = widths.reduce(0, +)
        ZStack {
            ForEach(Array(zip(text.indices, widths).enumerated()), id: \.offset) { index, pair in
                let offset = widths[..<index].reduce(0, +) + pair.1 / 2 - total / 2
                let angle = letterAngle(arcOffset: offset)
                Text(String(text[pair.0]))
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(color)
                    .rotationEffect(.radians(angle + (edge == .top ? .pi / 2 : -.pi / 2)))
                    .offset(x: cos(angle) * radius, y: sin(angle) * radius)
            }
        }
        .accessibilityHidden(true)
    }

    private func letterAngle(arcOffset: CGFloat) -> Double {
        let step = Double(arcOffset / radius)
        return edge == .top ? -.pi / 2 + step : .pi / 2 - step
    }

    private static func tracking(_ fontSize: CGFloat) -> CGFloat { fontSize * 0.18 }

    private static func advances(_ text: String, fontSize: CGFloat) -> [CGFloat] {
        let font = PlatformFont.systemFont(ofSize: fontSize, weight: .bold)
        return text.map { character in
            (String(character) as NSString).size(withAttributes: [.font: font]).width + tracking(fontSize)
        }
    }
}
