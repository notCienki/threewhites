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

    /// Angles are told apart by line style, not hue: in the brand blue and yellow mean speed zones only.
    var stroke: Color { self == .torso ? Color.tw(.textSecondary) : Color.tw(.text) }

    var dash: [CGFloat] { self == .hip ? [5, 3] : [] }

    /// The joint the angle is drawn at on the video.
    var vertex: BodyPart {
        switch self {
        case .knee: .knee
        case .hip, .torso: .hip
        case .elbow: .elbow
        }
    }
}

/// A short sample of an angle's line, as in the chart.
struct AngleKey: View {
    let angle: BodyAngle

    var body: some View {
        Canvas { context, size in
            var line = Path()
            line.move(to: CGPoint(x: 0, y: size.height / 2))
            line.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(line, with: .color(angle.stroke), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: angle.dash))
        }
        .frame(width: 14, height: 6)
        .accessibilityHidden(true)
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

extension Lift {
    /// Speed zones for this lift's bars: squats and deadlifts fail at a higher bar speed than the bench.
    var velocityThresholds: VelocityThresholds {
        switch self {
        case .bench: .defaultBench
        case .squat: .defaultSquat
        case .deadlift: .defaultDeadlift
        }
    }
}
