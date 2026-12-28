import AVFoundation
import SwiftUI
import UIKit

/// Lit en boucle une seconde de la vidéo, à partir de `debut`.
@MainActor
final class LecteurBoucle: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var duree: Double = 0
    @Published private(set) var charge = false
    private(set) var debut: Double = 0
    private var observateur: Any?
    private var fin: NSObjectProtocol?

    func charger(_ url: URL) async {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        let asset = AVURLAsset(url: url)
        // On se cale sur la piste vidéo : le son peut être un peu plus long.
        if let piste = try? await asset.loadTracks(withMediaType: .video).first,
           let plage = try? await piste.load(.timeRange) {
            duree = plage.end.seconds
        }
        charge = true
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .none
        retirer()
        observateur = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 50), queue: .main) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self, t.seconds >= self.debut + 0.98 else { return }
                self.revenir()
            }
        }
        fin = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.revenir()
            }
        }
        revenir()
        player.play()
    }

    func deplacer(_ nouveau: Double) {
        debut = max(0, min(nouveau, duree - 1))
        revenir()
    }

    func arreter() {
        player.pause()
        retirer()
    }

    private func revenir() {
        player.seek(to: CMTime(seconds: debut, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func retirer() {
        if let o = observateur { player.removeTimeObserver(o) }
        if let f = fin { NotificationCenter.default.removeObserver(f) }
        observateur = nil
        fin = nil
    }
}

struct VueLecteur: UIViewRepresentable {
    let player: AVPlayer

    final class Vue: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var calque: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> Vue {
        let v = Vue()
        v.calque.player = player
        v.calque.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ v: Vue, context: Context) {}
}
