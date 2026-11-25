public struct HapticEvent: Equatable, Sendable {
    public let time: Double
    public let intensity: Float
    public let sharpness: Float
}

public enum HapticPattern {
    public static func verdict(lightCount: Int = 3) -> [HapticEvent] {
        (0..<lightCount).map {
            HapticEvent(time: Double($0) * LightsTimeline.stepInterval, intensity: 0.7, sharpness: 0.8)
        }
    }

    /// Whole verdict in one pattern, keeping the left-to-right rhythm even when the visuals are instant.
    public static func verdict(states: [LightState]) -> [HapticEvent] {
        let tap = verdict(lightCount: 1)[0]
        return states.enumerated().compactMap { index, state in
            let time = Double(index) * LightsTimeline.stepInterval
            switch state {
            case .off: return nil
            case .white: return HapticEvent(time: time, intensity: tap.intensity, sharpness: tap.sharpness)
            case .red: return HapticEvent(time: time, intensity: fail[0].intensity, sharpness: fail[0].sharpness)
            }
        }
    }

    public static let fail = [HapticEvent(time: 0, intensity: 0.5, sharpness: 0.2)]

    public static let record = [
        HapticEvent(time: 0, intensity: 1.0, sharpness: 0.9),
        HapticEvent(time: 0.12, intensity: 0.6, sharpness: 0.4)
    ]

    public static let trainingDone = [HapticEvent(time: 0, intensity: 0.4, sharpness: 0.3)]
}
