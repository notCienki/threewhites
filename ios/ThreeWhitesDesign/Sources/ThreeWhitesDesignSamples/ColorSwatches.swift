import SwiftUI
import ThreeWhitesDesign

public struct ColorSwatches: View {
    let scheme: ColorScheme

    public init(scheme: ColorScheme) {
        self.scheme = scheme
    }
    private let tokens: [(String, TWColorToken)] = [
        ("background", .background), ("surface", .surface), ("text", .text), ("textSecondary", .textSecondary),
        ("line", .line), ("lightOff", .lightOff), ("lightOn", .lightOn),
        ("zoneFast", .zoneFast), ("zoneHeavy", .zoneHeavy), ("zoneNearFailure", .zoneNearFailure)
    ]

    public var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100, maximum: 130), spacing: 14)], spacing: 16) {
            ForEach(tokens, id: \.0) { name, token in
                VStack(alignment: .leading, spacing: 6) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.tw(token))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.tw(.line)))
                        .frame(height: 56)
                    Text(name).twText(.caption).foregroundStyle(Color.tw(.text))
                    Text(hex(TWPalette.rgb(token, scheme == .light ? .light : .dark)))
                        .twText(.caption)
                        .foregroundStyle(Color.tw(.textSecondary))
                }
            }
        }
    }

    private func hex(_ rgb: RGB) -> String {
        String(format: "#%02X%02X%02X", Int(rgb.r * 255), Int(rgb.g * 255), Int(rgb.b * 255))
    }
}
