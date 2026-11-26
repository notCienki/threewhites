import AVFoundation
import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

/// The set's recording with the plate's path drawn over it; tap to play or pause.
struct RecordingCard: View {
    @Environment(AppModel.self) private var app
    let liftSet: LiftSet
    let analysis: StoredSetAnalysis
    /// Seconds of video to show (a single rep); the whole set when nil.
    let focus: ClosedRange<Double>?

    @State private var player: AVPlayer?
    @State private var missing: VideoAvailability?
    @State private var time: Double = 0
    @State private var isPlaying = false
    @State private var observer: Any?

    private var range: ClosedRange<Double> {
        let base = focus ?? analysis.set.timeRange
        return max(0, base.lowerBound - 0.5)...(base.upperBound + 0.5)
    }

    var body: some View {
        ZStack {
            Color.black
            if let player {
                PlayerLayer(player: player)
                Canvas { context, size in draw(in: &context, size: size) }
                    .allowsHitTesting(false)
                if !isPlaying {
                    Image(systemName: "play.fill").font(.title2).foregroundStyle(.white)
                        .padding(14).glassEffect(.regular, in: .circle)
                }
            } else if let missing {
                Label(missing == .missingFromGallery ? "Nagranie usunięte z galerii" : "Nagranie niedostępne",
                      systemImage: "film.stack")
                    .twText(.caption).foregroundStyle(.white.opacity(0.7))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            } else {
                ProgressView().tint(.white)
            }
        }
        .aspectRatio(missing == nil ? analysis.frameSize : CGSize(width: 4, height: 1), contentMode: .fit)
        .frame(maxHeight: missing == nil ? 420 : nil)
        .frame(minHeight: missing == nil ? nil : 72)
        .animation(.smooth, value: missing)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(perform: togglePlayback)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Nagranie serii z torem gryfu")
        .accessibilityAddTraits(.startsMediaSession)
        .task(id: liftSet.id) { await load() }
        .onDisappear {
            player?.pause()
            if let observer { player?.removeTimeObserver(observer) }
        }
    }

    private func load() async {
        guard let url = await app.recordings.url(for: liftSet.video) else {
            let availability = await app.recordings.availability(of: liftSet.video)
            missing = availability == .available ? .missingLocally : availability
            return
        }
        let player = AVPlayer(url: url)
        player.isMuted = true
        await player.seek(to: CMTime(seconds: range.lowerBound, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { now in
            MainActor.assumeIsolated {
                time = now.seconds
                if now.seconds >= range.upperBound {
                    player.pause()
                    isPlaying = false
                }
            }
        }
        time = range.lowerBound
        self.player = player
    }

    private func togglePlayback() {
        guard let player else { return }
        if isPlaying {
            player.pause()
        } else {
            if time >= range.upperBound - 0.05 {
                player.seek(to: CMTime(seconds: range.lowerBound, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            }
            player.play()
        }
        isPlaying.toggle()
    }

    /// The whole path faintly, the part already played brightly, and the plate's current position.
    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let samples = analysis.set.barPath.filter { range.contains($0.time) }
        guard samples.count > 1 else { return }
        func point(_ sample: BarPathSample) -> CGPoint { CGPoint(x: sample.x * size.width, y: sample.y * size.height) }
        var whole = Path()
        whole.addLines(samples.map(point))
        context.stroke(whole, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        let played = samples.filter { $0.time <= time }
        guard let current = played.last else { return }
        var trail = Path()
        trail.addLines(played.map(point))
        context.stroke(trail, with: .color(.white), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        let dot = point(current)
        context.fill(Path(ellipseIn: CGRect(x: dot.x - 5, y: dot.y - 5, width: 10, height: 10)), with: .color(.white))
    }
}

private struct PlayerLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.playerLayer.player = player
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
