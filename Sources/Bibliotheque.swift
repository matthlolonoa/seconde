import AVFoundation
import Photos
import SwiftUI
import UIKit

/// Les clips sont de simples fichiers « Clips/2027-01-31.mov », visibles dans l'appli Fichiers.
/// La présence du fichier fait foi : aucune base de données à perdre.
@MainActor
final class Bibliotheque: ObservableObject {
    static let partagee = Bibliotheque()

    @Published private(set) var jours: Set<String> = []
    @Published var avertissement: String?
    /// Change quand un clip est remplacé, pour rafraîchir sa vignette et sa lecture.
    @Published private(set) var revisions: [String: Int] = [:]

    let dossierClips: URL
    let dossierFilms: URL
    private let dossierVignettes: URL
    private var vignettes: [String: UIImage] = [:]

    private init() {
        let fm = FileManager.default
        let documents = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        dossierClips = documents.appendingPathComponent("Clips", isDirectory: true)
        dossierFilms = documents.appendingPathComponent("Films", isDirectory: true)
        dossierVignettes = caches.appendingPathComponent("Vignettes", isDirectory: true)
        for d in [dossierClips, dossierFilms, dossierVignettes] {
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        }
        relire()
    }

    func relire() {
        let fichiers = (try? FileManager.default.contentsOfDirectory(at: dossierClips, includingPropertiesForKeys: nil)) ?? []
        jours = Set(fichiers.filter { $0.pathExtension == "mov" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .filter { Jour.extraire(de: $0) == $0 })
    }

    func url(_ jour: String) -> URL { dossierClips.appendingPathComponent("\(jour).mov") }

    func clips(_ mois: Mois) -> [URL] { mois.jours.filter { jours.contains($0) }.map { url($0) } }
    var clipsDeLAnnee: [URL] { Mois.duProjet.flatMap { clips($0) } }

    /// Les 12 mois, plus décembre 2026 si des essais y ont été filmés.
    var tousLesMois: [Mois] { (clips(.essais).isEmpty ? [] : [.essais]) + Mois.duProjet }
    /// À partir du 1er janvier, les essais ne se voient plus que depuis les réglages.
    var moisAffiches: [Mois] { Projet.commence ? Mois.duProjet : tousLesMois }

    // MARK: Ajouter, supprimer

    func enregistrer(source: URL, debut: Double, jour: String) async throws {
        let temporaire = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: temporaire) }
        try await Montage.extraireSeconde(de: source, debut: debut, vers: temporaire, taille: Qualite.actuelle.taille)
        try deposer(temporaire, jour: jour)
        await copierDansGalerie(url(jour), date: jour == Jour.aujourdhui ? Date() : Jour.date(jour))
    }

    private func deposer(_ fichier: URL, jour: String) throws {
        let fm = FileManager.default
        let destination = url(jour)
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: fichier)
        } else {
            try fm.moveItem(at: fichier, to: destination)
        }
        oublierVignette(jour)
        jours.insert(jour)
        Rappels.programmer(filmes: jours)
    }

    func supprimer(_ jour: String) {
        do {
            try FileManager.default.removeItem(at: url(jour))
        } catch {
            avertissement = "Suppression impossible : \(error.localizedDescription)"
            return
        }
        oublierVignette(jour)
        jours.remove(jour)
        Rappels.programmer(filmes: jours)
    }

    /// Restaure des clips sauvegardés, d'après la date contenue dans leur nom.
    func restaurer(_ fichiers: [URL]) -> String {
        var ajoutes = 0, ignores = 0
        for f in fichiers {
            let acces = f.startAccessingSecurityScopedResource()
            defer { if acces { f.stopAccessingSecurityScopedResource() } }
            guard f.pathExtension.lowercased() == "mov",
                  let jour = Jour.extraire(de: f.lastPathComponent), !jours.contains(jour) else {
                ignores += 1
                continue
            }
            do {
                try FileManager.default.copyItem(at: f, to: url(jour))
                jours.insert(jour)
                ajoutes += 1
            } catch { ignores += 1 }
        }
        Rappels.programmer(filmes: jours)
        return "\(ajoutes) clip(s) restauré(s), \(ignores) ignoré(s)."
    }

    // MARK: Galerie

    @discardableResult
    func copierDansGalerie(_ fichier: URL, date: Date?) async -> Bool {
        let statut = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard statut == .authorized || statut == .limited else {
            signaler("Enregistré dans l'appli, mais pas dans la galerie : autorise l'accès dans Réglages > Apps > 365 Secondes > Photos.")
            return false
        }
        do {
            try await Self.ajouterAuxPhotos(fichier, date: date)
            return true
        } catch {
            signaler("Enregistré dans l'appli, mais la copie dans la galerie a échoué : \(error.localizedDescription)")
            return false
        }
    }

    /// Hors du fil principal : Photos exécute ce bloc sur sa propre file.
    private nonisolated static func ajouterAuxPhotos(_ fichier: URL, date: Date?) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let demande = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = fichier.lastPathComponent
            demande.addResource(with: .video, fileURL: fichier, options: options)
            if let date { demande.creationDate = date }
        }
    }

    /// Laisse la transition se terminer, sinon l'alerte ne s'affiche pas.
    private func signaler(_ message: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { self.avertissement = message }
    }

    // MARK: Vignettes

    func vignette(_ jour: String) async -> UIImage? {
        if let image = vignettes[jour] { return image }
        let fichier = dossierVignettes.appendingPathComponent("\(jour).jpg")
        if let image = UIImage(contentsOfFile: fichier.path) {
            vignettes[jour] = image
            return image
        }
        let generateur = AVAssetImageGenerator(asset: AVURLAsset(url: url(jour)))
        generateur.appliesPreferredTrackTransform = true
        generateur.maximumSize = CGSize(width: 180, height: 320)
        guard let cg = try? await generateur.image(at: CMTime(value: 1, timescale: 2)).image else { return nil }
        let image = UIImage(cgImage: cg)
        try? image.jpegData(compressionQuality: 0.8)?.write(to: fichier)
        vignettes[jour] = image
        return image
    }

    private func oublierVignette(_ jour: String) {
        vignettes[jour] = nil
        revisions[jour, default: 0] += 1
        try? FileManager.default.removeItem(at: dossierVignettes.appendingPathComponent("\(jour).jpg"))
    }
}
