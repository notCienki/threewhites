import SwiftUI

public struct LightsView: View {
    private let mode: LightsMode
    private let size: CGFloat
    private let playsHaptics: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.twForceReducedMotion) private var forceReducedMotion
    @Environment(\.twStaticSnapshot) private var staticSnapshot
    @State private var lit: [LightState] = [.off, .off, .off]
    @State private var blinkingIndex: Int?
    @State private var emphasis: CGFloat = 1
    @State private var lastPlayed: LightsMode?

    private var reduceMotion: Bool {
        TWMotion.isReduced(system: systemReduceMotion, forced: forceReducedMotion)
    }

    public init(mode: LightsMode, size: CGFloat = 26, playsHaptics: Bool = false) {
        self.mode = mode
        self.size = size
        self.playsHaptics = playsHaptics
    }

    public var body: some View {
        TimelineView(.animation(paused: !isContinuouslyAnimated)) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: size * 0.55) {
                ForEach(0..<3, id: \.self) { index in
                    LightDot(state: displayedState(index), size: size, brightness: brightness(index, at: seconds))
                }
            }
            .scaleEffect(emphasis)
            .offset(x: tremble(at: seconds))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(for: mode))
        .task(id: mode) {
            guard !staticSnapshot else { return }
            guard LightsPlayback.shouldPlay(mode, lastPlayed: lastPlayed) else {
                lit = Self.finalStates(for: mode)
                return
            }
            lastPlayed = mode
            await run(mode)
        }
    }

    public static func finalStates(for mode: LightsMode) -> [LightState] {
        switch mode {
        case .idle: [.off, .off, .off]
        case .scanning, .trainingDone, .struggling, .record: [.white, .white, .white]
        case .verdict(let states): (0..<3).map { states.indices.contains($0) ? states[$0] : .off }
        }
    }

    public static func accessibilityText(for mode: LightsMode) -> String {
        switch mode {
        case .idle: String(localized: "Trzy światła", bundle: DesignStrings.bundle)
        case .scanning: String(localized: "Analiza nagrania", bundle: DesignStrings.bundle)
        case .trainingDone: String(localized: "Analiza zakończona", bundle: DesignStrings.bundle)
        case .struggling: String(localized: "Zacięcie", bundle: DesignStrings.bundle)
        case .record: String(localized: "Nowy rekord", bundle: DesignStrings.bundle)
        case .verdict(let states): verdictText(states)
        }
    }

    private static func verdictText(_ states: [LightState]) -> String {
        let white = states.filter { $0 == .white }.count
        let red = states.filter { $0 == .red }.count
        var parts: [String] = []
        if white > 0 { parts.append("\(numeral(white)) \(String(localized: "białe", bundle: DesignStrings.bundle))") }
        if red > 0 { parts.append("\(numeral(red)) \(String(localized: "czerwone", bundle: DesignStrings.bundle))") }
        return "\(String(localized: "Werdykt", bundle: DesignStrings.bundle)): \(parts.joined(separator: ", "))"
    }

    private static func numeral(_ count: Int) -> String {
        switch count {
        case 1: String(localized: "jedno", bundle: DesignStrings.bundle)
        case 2: String(localized: "dwa", bundle: DesignStrings.bundle)
        default: String(localized: "trzy", bundle: DesignStrings.bundle)
        }
    }

    private var isContinuouslyAnimated: Bool {
        !reduceMotion && (mode == .scanning || mode == .struggling)
    }

    private func displayedState(_ index: Int) -> LightState {
        if staticSnapshot { return Self.finalStates(for: mode)[index] }
        if mode == .idle, blinkingIndex == index { return .white }
        return lit[index]
    }

    private func brightness(_ index: Int, at seconds: TimeInterval) -> Double {
        guard mode == .scanning else { return 1 }
        guard !reduceMotion else { return 0.5 }
        let phase = seconds.truncatingRemainder(dividingBy: 1.6) / 1.6
        let position = phase * 4 - 0.5
        return max(0.15, exp(-pow(Double(index) - position, 2) / 0.35))
    }

    private func tremble(at seconds: TimeInterval) -> CGFloat {
        guard mode == .struggling, !reduceMotion else { return 0 }
        return sin(seconds * 2 * .pi * 12)
    }

    private func run(_ mode: LightsMode) async {
        blinkingIndex = nil
        emphasis = 1
        switch mode {
        case .idle:
            lit = [.off, .off, .off]
            await blinkOccasionally()
        case .scanning, .struggling:
            lit = [.white, .white, .white]
        case .verdict(let states):
            await revealVerdict(states)
        case .trainingDone:
            await pulse(scale: 1.08, haptic: HapticPattern.trainingDone)
        case .record:
            await pulse(scale: 1.15, haptic: HapticPattern.record)
        }
    }

    private func revealVerdict(_ states: [LightState]) async {
        if reduceMotion {
            lit = Self.finalStates(for: .verdict(states))
            haptic(HapticPattern.verdict(states: Array(states.prefix(3))))
            return
        }
        lit = [.off, .off, .off]
        var elapsed = 0.0
        for step in LightsTimeline.verdict(states, reduceMotion: false) where lit.indices.contains(step.index) {
            if step.delay > elapsed {
                try? await Task.sleep(for: .seconds(step.delay - elapsed))
                elapsed = step.delay
            }
            guard !Task.isCancelled else { return }
            withAnimation(TWMotion.respecting(TWMotion.ignite, reduceMotion: reduceMotion)) { lit[step.index] = step.state }
            haptic(step.state == .red ? HapticPattern.fail : HapticPattern.verdict(lightCount: 1))
        }
    }

    private func pulse(scale: CGFloat, haptic pattern: [HapticEvent]) async {
        withAnimation(TWMotion.respecting(TWMotion.ignite, reduceMotion: reduceMotion)) { lit = [.white, .white, .white] }
        haptic(pattern)
        guard !reduceMotion else { return }
        withAnimation(TWMotion.flash) { emphasis = scale }
        try? await Task.sleep(for: .seconds(0.25))
        withAnimation(TWMotion.settle) { emphasis = 1 }
    }

    private func blinkOccasionally() async {
        guard !reduceMotion else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 6...10)))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.06)) { blinkingIndex = Int.random(in: 0..<3) }
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.easeIn(duration: 0.1)) { blinkingIndex = nil }
        }
    }

    private func haptic(_ pattern: [HapticEvent]) {
        guard playsHaptics else { return }
        HapticPlayer.shared.play(pattern)
    }
}

private struct LightDot: View {
    let state: LightState
    let size: CGFloat
    let brightness: Double

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Circle()
            .fill(Color.tw(.lightOff))
            .overlay(Circle().fill(litColor).opacity(litOpacity))
            .overlay {
                // A white light on a warm-white card needs a visible rim, more so at list size.
                if scheme == .light {
                    Circle().strokeBorder(Color.tw(.textSecondary).opacity(size < 12 ? 0.55 : 0.3), lineWidth: 1)
                }
            }
            .shadow(color: glow, radius: 6)
            .frame(width: size, height: size)
    }

    private var litColor: Color {
        state == .red ? Color.tw(.zoneNearFailure) : Color.tw(.lightOn)
    }

    private var litOpacity: Double {
        switch state {
        case .off: 0
        case .white: brightness
        case .red: 1
        }
    }

    private var glow: Color {
        scheme == .dark && state == .white ? Color.white.opacity(0.18 * brightness) : .clear
    }
}

public extension EnvironmentValues {
    /// Renders components in their final state without running animations (snapshots, brand book).
    @Entry var twStaticSnapshot = false
}
