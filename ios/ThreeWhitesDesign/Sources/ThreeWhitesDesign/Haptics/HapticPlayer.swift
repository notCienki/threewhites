#if os(iOS)
import CoreHaptics

@MainActor
public final class HapticPlayer {
    public static let shared = HapticPlayer()

    private var engine: CHHapticEngine?

    private init() {}

    /// Missing or failing haptics never surface as app errors.
    public func play(_ events: [HapticEvent]) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, let engine = startedEngine() else { return }
        let hapticEvents = events.map { event in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: event.intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: event.sharpness)
                ],
                relativeTime: event.time
            )
        }
        try? engine.makePlayer(with: CHHapticPattern(events: hapticEvents, parameters: [])).start(atTime: CHHapticTimeImmediate)
    }

    private func startedEngine() -> CHHapticEngine? {
        if engine == nil {
            engine = try? CHHapticEngine()
            engine?.resetHandler = { [weak self] in
                Task { @MainActor in try? self?.engine?.start() }
            }
        }
        try? engine?.start()
        return engine
    }
}
#else
@MainActor
public final class HapticPlayer {
    public static let shared = HapticPlayer()
    private init() {}
    public func play(_ events: [HapticEvent]) {}
}
#endif
