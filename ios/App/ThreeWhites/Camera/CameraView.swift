import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

struct CameraView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var camera = CameraModel()
    @State private var focus: FocusMark?
    @State private var isAdjustingExposure = false

    var body: some View {
        @Bindable var app = app
        ZStack {
            Color.black.ignoresSafeArea()
            switch camera.status {
            case .starting:
                Color.black.ignoresSafeArea()
            case .ready:
                CameraPreview(model: camera) { devicePoint, viewPoint, lock in
                    camera.engine.focus(at: devicePoint, lock: lock)
                    camera.exposureBias = 0
                    withAnimation(.spring(duration: 0.3)) { focus = FocusMark(point: viewPoint, locked: lock) }
                }
                .ignoresSafeArea()
                .transition(.opacity)
                if let focus, !camera.isRecording {
                    FocusBox(mark: focus)
                }
                controls
            case .unavailable:
                CameraMessage(text: "Kamera niedostępna na tym urządzeniu", close: { dismiss() })
            case .denied:
                CameraMessage(text: "ThreeWhites nie ma dostępu do kamery. Włącz go w Ustawieniach.", close: { dismiss() },
                              settings: true)
            }
        }
        .overlay {
            if camera.status == .ready && !app.preferences.hasSeenFilmingGuide {
                ZStack {
                    Color.black.opacity(0.5).ignoresSafeArea()
                    FilmingGuide { withAnimation(.spring(duration: 0.35)) { app.preferences.hasSeenFilmingGuide = true } }
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .task { await camera.start(app.preferences.capture) }
        .onDisappear { camera.stop() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .animation(.easeOut(duration: 0.25), value: camera.status)
        .onChange(of: app.preferences.capture) { old, new in
            if old.resolution != new.resolution || old.fps != new.fps { camera.reconfigure(new) }
            if old.torch != new.torch { camera.engine.setTorch(new.torch) }
        }
        .onChange(of: app.isResultOverCamera) { _, covered in
            covered ? camera.pause() : camera.resume()
        }
        .fullScreenCover(isPresented: $app.isResultOverCamera) {
            SessionFlowView()
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            if camera.isRecording {
                RecordingTimer(started: camera.recordingStarted)
            } else {
                CaptureCapsule(rotation: camera.iconRotation, exposureBias: camera.exposureBias) {
                    withAnimation(.spring(duration: 0.3)) { isAdjustingExposure.toggle() }
                }
                LiftPill()
                if camera.recordingFailed {
                    MessagePill(text: "Nagranie nie powiodło się. Spróbuj jeszcze raz.")
                } else if let hint = camera.hint {
                    HintPill(hint: hint).transition(.opacity.combined(with: .scale(scale: 0.95)))
                }
            }
            Spacer()
            if isAdjustingExposure && !camera.isRecording {
                ExposureSlider(bias: $camera.exposureBias).transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            if !camera.isRecording {
                LensPicker(lenses: camera.lenses, zoom: camera.zoom, rotation: camera.iconRotation) { factor in
                    camera.select(zoom: factor)
                    app.preferences.capture.lens = camera.lenses.lens(for: factor)
                }
            }
            HStack {
                RoundButton(systemImage: "xmark", label: "Zamknij", rotation: camera.iconRotation) { dismiss() }
                    .opacity(camera.isRecording ? 0 : 1)
                Spacer()
                ShutterButton(isRecording: camera.isRecording, toggle: toggleRecording)
                Spacer()
                LastSetThumbnail(rotation: camera.iconRotation)
                    .opacity(camera.isRecording ? 0 : 1)
            }
            .padding(.horizontal, 32)
        }
        .padding(.top, 8)
        .padding(.bottom, 24)
        .animation(.spring(duration: 0.35, bounce: 0.15), value: camera.isRecording)
        .animation(.spring(duration: 0.35), value: camera.hint)
    }

    private func toggleRecording() {
        if camera.isRecording {
            camera.stopRecording()
        } else {
            focus = nil
            camera.startRecording(to: app.recordings.newRecordingURL()) { url, success in
                guard success else { return }
                app.analyseNewRecording(at: url)
            }
        }
    }
}

struct FocusMark: Equatable {
    let point: CGPoint
    let locked: Bool
}

/// The yellow focus square where the camera focused and metered.
private struct FocusBox: View {
    let mark: FocusMark

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 3).stroke(Color.yellow, lineWidth: 1.5).frame(width: 72, height: 72)
            if mark.locked {
                Text("BLOKADA AE/AF").font(.caption2.bold()).foregroundStyle(.black)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(.yellow, in: Capsule()).offset(y: -26)
            }
        }
        .position(mark.point)
        .allowsHitTesting(false)
    }
}

/// Exposure compensation like the Camera app: −2 to +2 in tenths, with a click at zero.
private struct ExposureSlider: View {
    @Binding var bias: Float

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sun.min").foregroundStyle(.white.opacity(0.7))
            Slider(value: $bias, in: -2...2, step: 0.1)
                .tint(.yellow)
                .accessibilityLabel("Ekspozycja")
                .accessibilityValue(Text(bias, format: .number.precision(.fractionLength(1))))
            Image(systemName: "sun.max.fill").foregroundStyle(.white.opacity(0.9))
            Text(bias, format: .number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(.yellow)
                .frame(width: 38)
        }
        .padding(.horizontal, 16).frame(height: 48)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 24)
        .sensoryFeedback(.selection, trigger: bias == 0)
    }
}

private struct CaptureCapsule: View {
    @Environment(AppModel.self) private var app
    let rotation: Double
    let exposureBias: Float
    let toggleExposure: () -> Void

    var body: some View {
        @Bindable var preferences = app.preferences
        HStack(spacing: 0) {
            Button {
                preferences.capture.torch.toggle()
            } label: {
                Image(systemName: preferences.capture.torch ? "flashlight.on.fill" : "flashlight.off.fill")
                    .rotationEffect(.degrees(rotation))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(preferences.capture.torch ? "Wyłącz latarkę" : "Włącz latarkę")
            divider
            Button(action: toggleExposure) {
                Image(systemName: exposureBias == 0 ? "plusminus.circle" : "plusminus.circle.fill")
                    .foregroundStyle(exposureBias == 0 ? Color.white : Color.yellow)
                    .rotationEffect(.degrees(rotation))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Ekspozycja")
            divider
            Menu {
                Picker("Rozdzielczość", selection: $preferences.capture.resolution) {
                    Text("1080p").tag(CaptureSettings.Resolution.hd1080)
                    Text("4K").tag(CaptureSettings.Resolution.uhd4K)
                }
                Picker("Klatki na sekundę", selection: $preferences.capture.fps) {
                    Text("60 kl./s").tag(60)
                    Text("30 kl./s").tag(30)
                }
            } label: {
                Text("\(preferences.capture.resolution == .uhd4K ? "4K" : "1080p") · \(preferences.capture.fps)")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .rotationEffect(.degrees(rotation))
                    .padding(.horizontal, 12).frame(height: 44)
            }
            divider
            Menu {
                Picker("Talerz", selection: $preferences.capture.plateDiameterCm) {
                    ForEach([45.0, 40, 35, 30, 25], id: \.self) { Text("\(Int($0)) cm").tag($0) }
                }
            } label: {
                Text("⌀ \(Int(preferences.capture.plateDiameterCm)) cm")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .rotationEffect(.degrees(rotation))
                    .padding(.horizontal, 12).frame(height: 44)
            }
        }
        .foregroundStyle(.white)
        .glassEffect(.regular, in: .capsule)
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.18)).frame(width: 1, height: 16)
    }
}

private struct LiftPill: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var preferences = app.preferences
        Menu {
            Picker("Bój", selection: $preferences.lift) {
                ForEach(Lift.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Picker("Tryb", selection: $preferences.mode) {
                Text("Trening").tag(AnalysisMode.training)
                Text("Zasady IPF").tag(AnalysisMode.ipf)
            }
        } label: {
            HStack(spacing: 6) {
                Text(preferences.lift.displayName)
                Text("·").foregroundStyle(.white.opacity(0.5))
                Text(preferences.mode.title)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).frame(height: 44)
            .glassEffect(.regular, in: .capsule)
        }
    }
}

private struct HintPill: View {
    let hint: SetupHint

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: hint == .ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(hint == .ready ? Color.tw(.plateGreen) : Color.tw(.zoneHeavy))
            Text(hint.text).font(.footnote.weight(.medium)).foregroundStyle(.white)
        }
        .padding(.horizontal, 14).frame(minHeight: 34)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
    }
}

private struct MessagePill: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text).font(.footnote.weight(.medium)).foregroundStyle(.white)
            .padding(.horizontal, 14).frame(minHeight: 34)
            .glassEffect(.regular, in: .capsule)
    }
}

private struct RecordingTimer: View {
    let started: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(started ?? context.date)))
            Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(Color.tw(.zoneNearFailure), in: RoundedRectangle(cornerRadius: 8))
        }
        .accessibilityLabel("Nagrywanie")
    }
}

private struct LensPicker: View {
    let lenses: CaptureEngine.Lenses
    let zoom: CGFloat
    let rotation: Double
    let select: (CGFloat) -> Void

    var body: some View {
        HStack(spacing: 6) {
            if let ultraWide = lenses.ultraWide { lens(".5", ultraWide) }
            lens("1×", lenses.wide)
            if let tele = lenses.tele { lens("2", tele) }
        }
        .padding(4)
        .glassEffect(.regular, in: .capsule)
    }

    private func lens(_ title: String, _ factor: CGFloat) -> some View {
        Button { select(factor) } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(abs(zoom - factor) < 0.01 ? Color.yellow : .white)
                .rotationEffect(.degrees(rotation))
                .frame(width: 36, height: 36)
                .background(.white.opacity(abs(zoom - factor) < 0.01 ? 0.18 : 0.06), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .accessibilityLabel("Obiektyw \(title)")
    }
}

private struct ShutterButton: View {
    let isRecording: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            ZStack {
                Circle().stroke(.white, lineWidth: 4).frame(width: 78, height: 78)
                RoundedRectangle(cornerRadius: isRecording ? 8 : 31, style: .continuous)
                    .fill(Color.tw(.zoneNearFailure))
                    .frame(width: isRecording ? 30 : 62, height: isRecording ? 30 : 62)
            }
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.impact(weight: .medium), trigger: isRecording)
        .accessibilityLabel(isRecording ? "Zatrzymaj nagrywanie" : "Nagraj serię")
    }
}

private struct RoundButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let rotation: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .rotationEffect(.degrees(rotation))
                .frame(width: 48, height: 48)
                .glassEffect(.regular, in: .circle)
        }
        .accessibilityLabel(label)
    }
}

/// Opens the newest set's result.
private struct LastSetThumbnail: View {
    @Environment(AppModel.self) private var app
    let rotation: Double

    var body: some View {
        let latest = (app.drafts() + app.savedSets()).max { $0.date < $1.date }
        Button {
            if let latest { app.open([latest]) }
        } label: {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.12))
                .overlay {
                    if let latest {
                        Text(latest.lift.displayName.prefix(1)).font(.headline).foregroundStyle(.white)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white.opacity(0.4), lineWidth: 1.5))
                .rotationEffect(.degrees(rotation))
                .frame(width: 48, height: 48)
        }
        .disabled(latest == nil)
        .accessibilityLabel("Ostatnia seria")
    }
}

private struct CameraMessage: View {
    let text: LocalizedStringKey
    let close: () -> Void
    var settings = false

    var body: some View {
        VStack(spacing: 20) {
            LightsView(mode: .idle, size: 14)
            Text(text).multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 40)
            if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Otwórz Ustawienia", destination: url).buttonStyle(.glassProminent)
                .tint(Color.tw(.text))
            }
            Button("Zamknij", action: close).foregroundStyle(.white.opacity(0.7))
        }
    }
}
