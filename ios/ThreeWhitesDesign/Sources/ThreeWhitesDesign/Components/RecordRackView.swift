import SwiftUI
import ThreeWhitesKit

public struct RecordRackView: View {
    public struct Section: Equatable, Sendable {
        public let lift: Lift
        public let plates: [RecordPlate]
    }

    private let plates: [RecordPlate]
    private let onSelect: (RecordPlate) -> Void
    @Environment(\.twStaticSnapshot) private var staticSnapshot

    public init(plates: [RecordPlate], onSelect: @escaping (RecordPlate) -> Void) {
        self.plates = plates
        self.onSelect = onSelect
    }

    public static func sections(_ plates: [RecordPlate]) -> [Section] {
        Lift.allCases.map { lift in Section(lift: lift, plates: plates.filter { $0.lift == lift }) }
    }

    public static func plateWidth(count: Int) -> CGFloat { 16 }
    public static let hitTargetWidth: CGFloat = 44

    public static func plateHeight(index: Int, maxHeight: CGFloat) -> CGFloat {
        max(maxHeight * 0.4, maxHeight * pow(0.97, CGFloat(index)))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(Self.sections(plates), id: \.lift) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(section.lift.displayName)
                        .twText(.label)
                        .foregroundStyle(Color.tw(.textSecondary))
                    if section.plates.isEmpty {
                        Text("Brak rekordów", bundle: DesignStrings.bundle)
                            .twText(.caption)
                            .foregroundStyle(Color.tw(.textSecondary))
                            .frame(height: 100, alignment: .center)
                    } else {
                        rack(section.plates)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rack(_ plates: [RecordPlate]) -> some View {
        if staticSnapshot {
            Color.clear
                .frame(height: 100)
                .overlay(alignment: .leading) { row(plates).fixedSize() }
                .clipped()
        } else {
            ScrollView(.horizontal, showsIndicators: false) { row(plates) }
        }
    }

    private func row(_ plates: [RecordPlate]) -> some View {
        HStack(alignment: .center, spacing: 0) {
            ForEach(Array(plates.enumerated()), id: \.element.id) { index, plate in
                Button { onSelect(plate) } label: {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.tw(.line), lineWidth: 1))
                        .frame(width: Self.plateWidth(count: plates.count),
                               height: Self.plateHeight(index: index, maxHeight: 100))
                        .frame(width: Self.hitTargetWidth, height: 100)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(RecordPlateView.accessibilityText(for: plate))
            }
        }
        .frame(height: 100)
        .background(alignment: .center) {
            Capsule().fill(Color.tw(.textSecondary).opacity(0.5)).frame(height: 4)
        }
    }
}
