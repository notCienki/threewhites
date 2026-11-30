import SwiftUI
import ThreeWhitesDesign
import ThreeWhitesKit

extension BodyAngle {
    var title: String {
        switch self {
        case .knee: String(localized: "Kolano")
        case .hip: String(localized: "Biodro")
        case .torso: String(localized: "Tułów")
        case .elbow: String(localized: "Łokieć")
        }
    }

    var color: Color {
        switch self {
        case .knee, .elbow: Color.tw(.zoneFast)
        case .hip: Color.tw(.zoneHeavy)
        case .torso: Color.tw(.plateGreen)
        }
    }

    /// The joint the angle is drawn at on the video.
    var vertex: BodyPart {
        switch self {
        case .knee: .knee
        case .hip, .torso: .hip
        case .elbow: .elbow
        }
    }
}

extension RepMoment {
    var title: String {
        switch self {
        case .start: String(localized: "Start")
        case .bottom: String(localized: "Dół")
        case .sticking: String(localized: "Zacięcie")
        case .lockout: String(localized: "Góra")
        }
    }
}

enum AngleFormat {
    static func degrees(_ value: Double) -> String { "\(Int(value.rounded()))°" }
}

/// A request to jump the video to `time` and pause; every request counts, even to the same moment.
struct VideoSeek: Equatable {
    let time: Double
    private let id = UUID()

    init(_ time: Double) { self.time = time }
}

/// What the recording shows over the video.
enum RecordingOverlay: String {
    case path, body
}
