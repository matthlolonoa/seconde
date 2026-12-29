import AVFoundation
import CoreGraphics

enum Qualite: String, CaseIterable, Identifiable {
    case uhd = "4K"
    case hd = "1080p"
    var id: String { rawValue }
    var taille: CGSize {
        self == .uhd ? CGSize(width: 2160, height: 3840) : CGSize(width: 1080, height: 1920)
    }
    static var actuelle: Qualite {
        Qualite(rawValue: UserDefaults.standard.string(forKey: "qualite") ?? "") ?? .uhd
    }
}

enum ErreurMontage: LocalizedError {
    case sansVideo, tropCourt, aucunClip, export(String)
    var errorDescription: String? {
        switch self {
        case .sansVideo: return "Ce fichier ne contient pas de vidéo lisible."
        case .tropCourt: return "Il faut au moins une seconde de vidéo."
        case .aucunClip: return "Aucune seconde à assembler pour cette période."
        case .export(let m): return "L'export a échoué : \(m)"
        }
    }
}

enum Montage {
    typealias Progression = @Sendable (Double) -> Void

    // MARK: Une seconde

    /// Extrait une seconde et la met au format du projet : 9:16, 25 i/s, Rec. 709, HEVC.
    static func extraireSeconde(de source: URL, debut: Double, vers sortie: URL, taille: CGSize) async throws {
        let asset = AVURLAsset(url: source)
        guard let piste = try await asset.loadTracks(withMediaType: .video).first else {
            throw ErreurMontage.sansVideo
        }
        let (plagePiste, taillePiste, orientation) = try await piste.load(.timeRange, .naturalSize, .preferredTransform)
        let uneSeconde = CMTime(value: 600, timescale: 600)
        let maxDebut = CMTimeSubtract(plagePiste.end, uneSeconde)
        guard CMTimeCompare(maxDebut, plagePiste.start) >= 0 else { throw ErreurMontage.tropCourt }
        let voulu = CMTime(seconds: debut, preferredTimescale: 600)
        let depart = CMTimeMaximum(plagePiste.start, CMTimeMinimum(voulu, maxDebut))
        let plage = CMTimeRange(start: depart, duration: uneSeconde)

        let compo = AVMutableComposition()
        guard let video = compo.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ErreurMontage.sansVideo
        }
        try video.insertTimeRange(plage, of: piste, at: .zero)

        if let son = try await asset.loadTracks(withMediaType: .audio).first {
            let commun = try await son.load(.timeRange).intersection(plage)
            if commun.duration.seconds > 0.05,
               let audio = compo.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try audio.insertTimeRange(commun, of: son, at: CMTimeSubtract(commun.start, depart))
            }
        }

        let calque = AVMutableVideoCompositionLayerInstruction(assetTrack: video)
        calque.setTransform(remplir(taillePiste, orientation, dans: taille), at: .zero)
        let rendu = composition(calque: calque, duree: uneSeconde, taille: taille)
        try await exporter(compo, rendu: rendu, mixage: nil, vers: sortie, progression: { _ in })
    }

    // MARK: Films

    /// Film d'une période. Par paquets de 31 clips au plus, pour ne jamais ouvrir
    /// des centaines de fichiers à la fois (iOS le refuse).
    static func film(clips: [URL], vers sortie: URL, taille: CGSize, progression: @escaping Progression) async throws {
        guard !clips.isEmpty else { throw ErreurMontage.aucunClip }
        let paquets = stride(from: 0, to: clips.count, by: 31).map {
            Array(clips[$0..<min($0 + 31, clips.count)])
        }
        if paquets.count == 1 {
            try await assembler(clips, fondusAudio: true, vers: sortie, taille: taille, progression: progression)
            return
        }
        let dossier = FileManager.default.temporaryDirectory.appendingPathComponent("film-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dossier) }

        var parties: [URL] = []
        let total = Double(paquets.count)
        for (i, paquet) in paquets.enumerated() {
            let partie = dossier.appendingPathComponent("\(i).mov")
            try await assembler(paquet, fondusAudio: true, vers: partie, taille: taille) { p in
                progression((Double(i) + p) / total * 0.6)
            }
            parties.append(partie)
        }
        try await assembler(parties, fondusAudio: false, vers: sortie, taille: taille) { p in
            progression(0.6 + p * 0.4)
        }
    }

    /// Met bout à bout des films déjà au bon format, sans les réencoder : presque immédiat, sans perte.
    static func coller(_ fichiers: [URL], vers sortie: URL, taille: CGSize, progression: @escaping Progression) async throws {
        let compo = AVMutableComposition()
        guard let video = compo.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ErreurMontage.sansVideo
        }
        var audio: AVMutableCompositionTrack?
        var curseur = CMTime.zero
        for fichier in fichiers {
            let asset = AVURLAsset(url: fichier)
            guard let piste = try await asset.loadTracks(withMediaType: .video).first else { continue }
            let plage = try await piste.load(.timeRange)
            try video.insertTimeRange(plage, of: piste, at: curseur)
            if let son = try await asset.loadTracks(withMediaType: .audio).first {
                let commun = try await son.load(.timeRange).intersection(plage)
                if commun.duration.seconds > 0.05 {
                    if audio == nil {
                        audio = compo.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                    }
                    try audio?.insertTimeRange(commun, of: son, at: CMTimeAdd(curseur, CMTimeSubtract(commun.start, plage.start)))
                }
            }
            curseur = CMTimeAdd(curseur, plage.duration)
        }
        guard curseur.seconds > 0 else { throw ErreurMontage.aucunClip }
        do {
            try await exporter(compo, reglage: AVAssetExportPresetPassthrough, rendu: nil, mixage: nil, vers: sortie, progression: progression)
        } catch {
            // Films de formats différents, après un changement de qualité par exemple.
            try await assembler(fichiers, fondusAudio: false, vers: sortie, taille: taille, progression: progression)
        }
    }

    private static func assembler(_ fichiers: [URL], fondusAudio: Bool, vers sortie: URL,
                                  taille: CGSize, progression: @escaping Progression) async throws {
        let compo = AVMutableComposition()
        guard let video = compo.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ErreurMontage.sansVideo
        }
        let calque = AVMutableVideoCompositionLayerInstruction(assetTrack: video)
        var audio: AVMutableCompositionTrack?
        var volumes: AVMutableAudioMixInputParameters?
        var curseur = CMTime.zero

        for fichier in fichiers {
            let asset = AVURLAsset(url: fichier)
            guard let piste = try await asset.loadTracks(withMediaType: .video).first else { continue }
            let (plage, taillePiste, orientation) = try await piste.load(.timeRange, .naturalSize, .preferredTransform)
            try video.insertTimeRange(plage, of: piste, at: curseur)
            calque.setTransform(remplir(taillePiste, orientation, dans: taille), at: curseur)

            if let son = try await asset.loadTracks(withMediaType: .audio).first {
                let commun = try await son.load(.timeRange).intersection(plage)
                if commun.duration.seconds > 0.05 {
                    if audio == nil {
                        audio = compo.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                        if fondusAudio { volumes = AVMutableAudioMixInputParameters(track: audio) }
                    }
                    let debut = CMTimeAdd(curseur, CMTimeSubtract(commun.start, plage.start))
                    try audio?.insertTimeRange(commun, of: son, at: debut)
                    // Fondus de 20 ms : évite un « clic » à chaque coupe.
                    let f = CMTime(value: 12, timescale: 600)
                    let fin = CMTimeAdd(debut, commun.duration)
                    volumes?.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1,
                                           timeRange: CMTimeRange(start: debut, duration: f))
                    volumes?.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0,
                                           timeRange: CMTimeRange(start: CMTimeSubtract(fin, f), duration: f))
                }
            }
            curseur = CMTimeAdd(curseur, plage.duration)
        }
        guard curseur.seconds > 0 else { throw ErreurMontage.aucunClip }

        var mixage: AVMutableAudioMix?
        if let volumes {
            let m = AVMutableAudioMix()
            m.inputParameters = [volumes]
            mixage = m
        }
        let rendu = composition(calque: calque, duree: curseur, taille: taille)
        try await exporter(compo, rendu: rendu, mixage: mixage, vers: sortie, progression: progression)
    }

    // MARK: Outils

    /// Remplit le cadre vertical, en recadrant au centre si la vidéo est plus large.
    private static func remplir(_ taille: CGSize, _ orientation: CGAffineTransform, dans cadre: CGSize) -> CGAffineTransform {
        let r = CGRect(origin: .zero, size: taille).applying(orientation)
        guard r.width > 0, r.height > 0 else { return orientation }
        let e = max(cadre.width / r.width, cadre.height / r.height)
        return orientation
            .concatenating(CGAffineTransform(translationX: -r.minX, y: -r.minY))
            .concatenating(CGAffineTransform(scaleX: e, y: e))
            .concatenating(CGAffineTransform(translationX: (cadre.width - r.width * e) / 2,
                                             y: (cadre.height - r.height * e) / 2))
    }

    private static func composition(calque: AVMutableVideoCompositionLayerInstruction,
                                    duree: CMTime, taille: CGSize) -> AVMutableVideoComposition {
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duree)
        instruction.layerInstructions = [calque]
        let c = AVMutableVideoComposition()
        c.renderSize = taille
        c.frameDuration = CMTime(value: 1, timescale: Projet.imagesParSeconde)
        c.instructions = [instruction]
        c.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        c.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        c.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        return c
    }

    private static func exporter(_ asset: AVAsset, reglage: String = AVAssetExportPresetHEVCHighestQuality,
                                 rendu: AVVideoComposition?, mixage: AVAudioMix?,
                                 vers sortie: URL, progression: @escaping Progression) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: reglage) else {
            throw ErreurMontage.export("format non pris en charge")
        }
        try? FileManager.default.removeItem(at: sortie)
        session.outputURL = sortie
        session.outputFileType = .mov
        if let rendu { session.videoComposition = rendu }
        if let mixage { session.audioMix = mixage }
        session.shouldOptimizeForNetworkUse = true

        let suivi = Task {
            while !Task.isCancelled {
                progression(Double(session.progress))
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        await withCheckedContinuation { (suite: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { suite.resume() }
        }
        suivi.cancel()
        guard session.status == .completed else {
            throw ErreurMontage.export(session.error?.localizedDescription ?? "interrompu")
        }
        progression(1)
    }
}
