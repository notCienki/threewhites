import Foundation
import ThreeWhitesKit
import SwiftUI
import ThreeWhitesKit
import AppKit
@testable import ThreeWhitesDesign

@MainActor
func renderPNG<V: View>(_ view: V, scheme: ColorScheme, size: CGSize) -> Data? {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme).frame(width: size.width, height: size.height))
    renderer.scale = 2
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
    return bitmap.representation(using: .png, properties: [:])
}

func samplePlate() -> RecordPlate {
    let warsaw = TimeZone(identifier: "Europe/Warsaw")!
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = warsaw
    let date = calendar.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 12))!
    return RecordBook.plates(from: [LiftEntry(lift: .bench, weightKg: 120, reps: 1, date: date)], timeZone: warsaw)[0]
}
