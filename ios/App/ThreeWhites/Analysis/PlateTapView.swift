import SwiftUI
import ThreeWhitesDesign
import ThreeWhitesCore
import ThreeWhitesKit

/// "Tap the plate": the tap places a ring that snaps to the plate; two fingers resize it, one drags it.
struct PlateTapView: View {
    @Environment(AppModel.self) private var app
    let frameIndex: Int
    let image: CGImage

    @State private var center: CGPoint?
    @State private var radius: Double = 0
    @State private var pinchStart: Double?
    @State private var isFitting = false

    var body: some View {
        VStack(spacing: 16) {
            Text(center == nil ? "Stuknij w talerz na gryfie" : "Popraw okrąg dwoma palcami, jeśli trzeba")
                .twText(.body)
                .foregroundStyle(Color.tw(.text))
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)
            if let failure = app.session.failure {
                Text(failure.text).twText(.caption).foregroundStyle(Color.tw(.zoneNearFailure))
            }
            GeometryReader { geometry in
                let fit = Fit(image: image, in: geometry.size)
                ZStack(alignment: .topLeading) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .frame(width: fit.size.width, height: fit.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .offset(x: fit.origin.x, y: fit.origin.y)
                    if let center {
                        Circle()
                            .stroke(Color.white, lineWidth: 2.5)
                            .shadow(color: .black.opacity(0.6), radius: 3)
                            .frame(width: radius * 2 * fit.scale, height: radius * 2 * fit.scale)
                            .position(x: fit.origin.x + center.x * fit.scale, y: fit.origin.y + center.y * fit.scale)
                            .transition(.scale(scale: 1.4).combined(with: .opacity))
                    }
                }
                // The touch area covers the whole space, not just the image's unshifted frame.
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture { location in
                    guard fit.contains(location) else { return }
                    place(at: fit.imagePoint(location))
                }
                .gesture(MagnifyGesture()
                    .onChanged { value in
                        guard center != nil else { return }
                        let start = pinchStart ?? radius
                        pinchStart = start
                        radius = max(10, start * value.magnification)
                    }
                    .onEnded { _ in pinchStart = nil })
                .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
                    guard center != nil else { return }
                    center = fit.imagePoint(value.location)
                })
            }
            HStack(spacing: 12) {
                Button { try? app.session.discardRecording() } label: {
                    Text("Anuluj").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glass)
                .foregroundStyle(Color.tw(.text))
                Button(action: confirm) {
                    Text("Analizuj").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.glassProminent)
                .tint(Color.tw(.text))
                .foregroundStyle(Color.tw(.background))
                .disabled(center == nil || isFitting)
            }
        }
        .padding(16)
        #if DEBUG
        .task { await tapByItself() }
        #endif
        .sensoryFeedback(.selection, trigger: center)
    }

    private var guess: Double {
        app.preferences.plateRadiusGuess(for: app.preferences.lift, frameWidth: Double(image.width))
    }

    private func place(at point: CGPoint) {
        withAnimation(.spring(duration: 0.3)) {
            center = point
            radius = guess
        }
        isFitting = true
        Task {
            if let seed = await app.session.fitPlate(at: point, radiusGuess: guess) {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
                    center = seed.center
                    radius = seed.radius
                }
            }
            isFitting = false
        }
    }

    #if DEBUG
    /// `-tapPlate x,y`: taps and confirms as a finger would, for demos on the simulator.
    private func tapByItself() async {
        guard let point = LaunchOptions().tapPlate else { return }
        try? await Task.sleep(for: .seconds(2))
        place(at: point)
        while isFitting { try? await Task.sleep(for: .milliseconds(100)) }
        try? await Task.sleep(for: .seconds(2))
        confirm()
    }
    #endif

    private func confirm() {
        guard let center else { return }
        app.preferences.rememberPlateRadius(radius, for: app.preferences.lift)
        Task { await app.session.confirmPlate(PlateSeed(frameIndex: frameIndex, center: center, radius: radius)) }
    }

    /// Where the image sits inside the view and how to map a touch back to image pixels.
    struct Fit {
        let scale: Double
        let size: CGSize
        let origin: CGPoint

        init(image: CGImage, in bounds: CGSize) {
            let width = Double(image.width), height = Double(image.height)
            scale = min(bounds.width / width, bounds.height / height)
            size = CGSize(width: width * scale, height: height * scale)
            origin = CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
        }

        func contains(_ point: CGPoint) -> Bool {
            CGRect(origin: origin, size: size).contains(point)
        }

        func imagePoint(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale)
        }
    }
}

struct NoRepsView: View {
    @Environment(AppModel.self) private var app
    let notes: [AnalysisNote]

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            LightsView(mode: .verdict([.off, .off, .off]), size: 22)
            Text("Nie znalazłem powtórzeń").twText(.body).foregroundStyle(Color.tw(.text))
            Text(hint).twText(.caption).foregroundStyle(Color.tw(.textSecondary)).multilineTextAlignment(.center)
            Spacer()
            Button("Stuknij w talerz") { Task { await app.session.requestTap() } }
                .buttonStyle(.glassProminent)
                .tint(Color.tw(.text))
            Button("Odrzuć") { try? app.session.discardRecording() }
                .foregroundStyle(Color.tw(.textSecondary))
                .frame(minHeight: 44)
        }
        .padding(32)
    }

    private var hint: String {
        notes.contains(.seedLost)
            ? String(localized: "Talerz zgubił się zaraz po starcie. Wskaż go palcem.")
            : String(localized: "Najlepiej nagrywać z boku, z całym talerzem w kadrze. Możesz też wskazać talerz palcem.")
    }
}
