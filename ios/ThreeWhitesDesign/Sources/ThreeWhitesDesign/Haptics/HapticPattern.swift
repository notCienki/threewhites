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

    public static let fail = [HapticEvent(time: 0, intensity: 0.5, sharpness: 0.2)]

    public static let record = [
        HapticEvent(time: 0, intensity: 1.0, sharpness: 0.9),
        HapticEvent(time: 0.12, intensity: 0.6, sharpness: 0.4)
    ]

    public static let trainingDone = [HapticEvent(time: 0, intensity: 0.4, sharpness: 0.3)]
}
