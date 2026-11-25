import SwiftUI

public struct TWTypeSpec: Equatable, Sendable {
    public let size: CGFloat
    public let weight: Font.Weight
    public let width: Font.Width
    public let relativeTo: Font.TextStyle
    public var tracking: CGFloat = 0
    public var uppercase = false
    public var monospacedDigits = false
    public var lineLimit: Int?
    public var minimumScaleFactor: CGFloat = 1
}

public enum TWTextStyle: CaseIterable, Sendable {
    case metricHero, metricValue, body, label, caption

    public var spec: TWTypeSpec {
        switch self {
        case .metricHero:
            TWTypeSpec(size: 82, weight: .light, width: .condensed, relativeTo: .largeTitle,
                       monospacedDigits: true, lineLimit: 1, minimumScaleFactor: 0.5)
        case .metricValue:
            TWTypeSpec(size: 19, weight: .semibold, width: .condensed, relativeTo: .title3, monospacedDigits: true)
        case .body:
            TWTypeSpec(size: 17, weight: .regular, width: .standard, relativeTo: .body)
        case .label:
            TWTypeSpec(size: 11, weight: .semibold, width: .standard, relativeTo: .caption2, tracking: 1.2, uppercase: true)
        case .caption:
            TWTypeSpec(size: 13, weight: .regular, width: .standard, relativeTo: .footnote)
        }
    }
}

public extension View {
    func twText(_ style: TWTextStyle) -> some View {
        modifier(TWTextModifier(spec: style.spec))
    }
}

private struct TWTextModifier: ViewModifier {
    let spec: TWTypeSpec
    @ScaledMetric private var size: CGFloat

    init(spec: TWTypeSpec) {
        self.spec = spec
        _size = ScaledMetric(wrappedValue: spec.size, relativeTo: spec.relativeTo)
    }

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: spec.weight).width(spec.width))
            .monospacedDigit(spec.monospacedDigits)
            .tracking(spec.tracking)
            .textCase(spec.uppercase ? .uppercase : nil)
            .lineLimit(spec.lineLimit)
            .minimumScaleFactor(spec.minimumScaleFactor)
    }
}

private extension View {
    @ViewBuilder func monospacedDigit(_ enabled: Bool) -> some View {
        if enabled { monospacedDigit() } else { self }
    }
}
