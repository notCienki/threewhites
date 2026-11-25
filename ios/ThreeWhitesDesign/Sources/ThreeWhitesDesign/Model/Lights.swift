public enum LightState: Equatable, Sendable {
    case off, white, red
}

public enum LightsMode: Equatable, Sendable {
    case idle
    case scanning
    case verdict([LightState])
    case trainingDone
    case struggling
    case record
}

public struct LightStep: Equatable, Sendable {
    public let delay: Double
    public let index: Int
    public let state: LightState
}

public enum LightsTimeline {
    public static let stepInterval = 0.35

    public static func verdict(_ states: [LightState], reduceMotion: Bool) -> [LightStep] {
        states.enumerated().map { index, state in
            LightStep(delay: reduceMotion ? 0 : Double(index) * stepInterval, index: index, state: state)
        }
    }
}

public enum LightsPlayback {
    public static func shouldPlay(_ mode: LightsMode, lastPlayed: LightsMode?) -> Bool {
        mode != lastPlayed
    }
}
