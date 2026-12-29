import AVKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Fabrique un film à la fois et publie son avancement.
@MainActor
final class Atelier: ObservableObject {
    @Published var enCours: String?
    @Published var progression = 0.0
    @Published var erreur: String?
    @Published var versions = 0   // force l'affichage à relire le dossier Films

    func url(_ nom: String) -> URL { Bibliotheque.partagee.dossierFilms.appendingPathComponent("\(nom).mov") }
    func existe(_ nom: String) -> Bool { FileManager.default.fileExists(atPath: url(nom).path) }

    func assembler(_ nom: String, clips: [URL]) {
        guard enCours == nil else { return }
        enCours = nom
        progression = 0
        erreur = nil
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            // On travaille à côté : un film déjà réussi n'est remplacé que si le nouveau est complet.
            let brouillon = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
            do {
                try await Montage.film(clips: clips, vers: brouillon, taille: Qualite.actuelle.taille) { p in
                    Task { @MainActor in self.progression = p }
                }
                try? FileManager.default.removeItem(at: url(nom))
                try FileManager.default.moveItem(at: brouillon, to: url(nom))
                await Bibliotheque.partagee.copierDansGalerie(url(nom), date: nil)
            } catch {
                erreur = "\(error.localizedDescription) Garde l'appli ouverte à l'écran pendant l'assemblage."
                try? FileManager.default.removeItem(at: brouillon)
            }
            UIApplication.shared.isIdleTimerDisabled = false
            enCours = nil
            versions += 1
        }
    }
}

struct FilmChoisi: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// Un film à fabriquer : l'année entière ou un mois.
struct Bobine: Identifiable {
    let id: String   // nom du fichier
    let titre: String
    let clips: [URL]
    let note: Int

    var duree: String {
        clips.count < 60 ? pluriel(clips.count, "seconde") : "\(clips.count / 60) min \(String(format: "%02d", clips.count % 60))"
    }
}

struct VueFilms: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var carnet: Carnet
    @EnvironmentObject private var navigation: Navigation
    @StateObject private var atelier = Atelier()
    @State private var lecture: FilmChoisi?
    @State private var ouverte: JourChoisi?

    private var annee: Bobine {
        Bobine(id: "\(Projet.annee) - annee complete", titre: "Le film de l'année", clips: biblio.clipsDeLAnnee, note: 10)
    }

    /// Chaque affiche montre Phopho dans l'humeur moyenne du mois.
    private func bobine(_ mois: Mois) -> Bobine {
        let notes = mois.jours.compactMap { carnet.bilan($0).note }
        let moyenne = notes.isEmpty ? 6 : Int((Double(notes.reduce(0, +)) / Double(notes.count)).rounded())
        return Bobine(id: "\(mois.id) - \(mois.nom)", titre: mois.annee == Projet.annee ? mois.nom : "Essais",
                      clips: biblio.clips(mois), note: max(1, min(10, moyenne)))
    }

    var body: some View {
        let bobines = biblio.moisAffiches.map { bobine($0) }
        Page(onglet: .films) {
            VStack(alignment: .leading, spacing: 14) {
                TitreCartoon(texte: "FILMS", taille: 48).padding(.bottom, 2)
                cinema
                CommandesFilm(bobine: annee, atelier: atelier) { lecture = FilmChoisi(url: atelier.url(annee.id)) }
                Text("Garde l'appli ouverte à l'écran pendant l'assemblage.").font(Style.corps(15))
                Sous("Les courts métrages", 28).padding(.top, 8)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 13), count: 2), spacing: 13) {
                    ForEach(bobines) { b in
                        Button { ouverte = JourChoisi(id: b.id) } label: { Affiche(bobine: b, pret: atelier.existe(b.id)) }
                            .buttonStyle(.plain)
                            .disabled(b.clips.isEmpty)
                    }
                }
                if !biblio.clipsDeLAnnee.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Sous("Pour ton montage", 22)
                        Text("Chaque clip est un fichier daté, comme 2027-01-31.mov. Tu les trouves aussi dans Fichiers > Sur mon iPhone > 365 Secondes > Clips.")
                            .font(Style.corps(15))
                        ShareLink(items: biblio.clipsDeLAnnee) { Text("Partager tous les clips") }.buttonStyle(BoutonSecondaire())
                    }
                    .carte()
                    .padding(.top, 8)
                }
            }
        }
        .onChange(of: navigation.fermetures) { _, _ in
            lecture = nil
            ouverte = nil
        }
        .fullScreenCover(item: $lecture) { film in VueFilm(url: film.url) }
        .sheet(item: $ouverte) { choix in
            if let b = bobines.first(where: { $0.id == choix.id }) {
                FicheFilm(bobine: b, atelier: atelier).presentationDetents([.height(470)]).presentationCornerRadius(26)
            }
        }
        .alert("Assemblage interrompu", isPresented: Binding(
            get: { atelier.erreur != nil }, set: { if !$0 { atelier.erreur = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(atelier.erreur ?? "") }
    }

    /// Salle de cinéma, avec la durée du film à l'écran.
    private var cinema: some View {
        Dessin(nom: "cinema").aspectRatio(350.0 / 242.0, contentMode: .fit)
            .overlay {
                GeometryReader { g in
                    let e = g.size.width / 350
                    Text(annee.duree).font(Style.corps(19 * e)).foregroundStyle(Style.encre)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: 104 * e, alignment: .leading)
                        .position(x: 238 * e, y: 136 * e)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Le film de l'année, \(annee.duree)")
    }
}

/// Affiche d'un court métrage mensuel.
private struct Affiche: View {
    let bobine: Bobine
    let pret: Bool

    var body: some View {
        let vide = bobine.clips.isEmpty
        VStack(spacing: 0) {
            Sous(bobine.titre, 25).foregroundStyle(Style.jaune).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity).padding(.vertical, 6).background(Style.encre)
            ZStack {
                if vide {
                    Style.sable
                    Text("Bientôt").font(Style.corps(17))
                } else {
                    Style.note(bobine.note).overlay { Style.creme.opacity(0.35) }
                    Dessin(nom: "humeur-\(bobine.note)").scaledToFit().padding(.top, 5)
                }
            }
            .frame(height: 132)
            HStack {
                Text(vide ? "0 seconde" : bobine.duree).font(Style.corps(15)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                if !vide {
                    Image(systemName: pret ? "play.fill" : "plus").font(.system(size: 12, weight: .black))
                        .foregroundStyle(Style.blanc).frame(width: 28, height: 28)
                        .background(Style.accent, in: Circle())
                        .overlay { Circle().stroke(Style.encre, lineWidth: 2.5) }
                }
            }
            .frame(minHeight: 30)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Style.blanc)
            .overlay(alignment: .top) { Style.encre.frame(height: 3) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 4) }
        .opacity(vide ? 0.7 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Regarder, refaire, partager, ou assembler la première fois.
private struct CommandesFilm: View {
    let bobine: Bobine
    @ObservedObject var atelier: Atelier
    let regarder: () -> Void

    var body: some View {
        if atelier.enCours == bobine.id {
            VStack(alignment: .leading, spacing: 8) {
                Sous("Assemblage… \(Int(atelier.progression * 100)) %", 20)
                ProgressView(value: atelier.progression).tint(Style.accent)
            }
            .carte()
        } else if bobine.clips.isEmpty {
            Text("Filme ta première seconde pour lancer le film.").font(Style.corps(16)).carte()
        } else {
            HStack(spacing: 10) {
                if atelier.existe(bobine.id) {
                    Button("Regarder", action: regarder).buttonStyle(BoutonPrincipal())
                    Button("Refaire") { atelier.assembler(bobine.id, clips: bobine.clips) }.buttonStyle(BoutonSecondaire())
                        .disabled(atelier.enCours != nil)
                    ShareLink(item: atelier.url(bobine.id)) { Text("Partager") }.buttonStyle(BoutonSecondaire())
                } else {
                    Button("Assembler") { atelier.assembler(bobine.id, clips: bobine.clips) }.buttonStyle(BoutonPrincipal())
                        .disabled(atelier.enCours != nil)
                }
            }
        }
    }
}

private struct FicheFilm: View {
    let bobine: Bobine
    @ObservedObject var atelier: Atelier
    @Environment(\.dismiss) private var fermer
    @State private var lecture: FilmChoisi?

    var body: some View {
        VStack(spacing: 16) {
            EnTete(titre: "Court métrage", clair: true) { fermer() }
            HStack(spacing: 14) {
                Dessin(nom: "humeur-\(bobine.note)").scaledToFit().frame(height: 170)
                VStack(alignment: .leading, spacing: 6) {
                    Sous(bobine.titre, 34).lineLimit(1).minimumScaleFactor(0.6)
                    Text(bobine.duree).font(Style.corps(19))
                }
                Spacer(minLength: 0)
            }
            CommandesFilm(bobine: bobine, atelier: atelier) { lecture = FilmChoisi(url: atelier.url(bobine.id)) }
            Text("Garde l'appli ouverte à l'écran pendant l'assemblage.").font(Style.corps(15))
            Spacer(minLength: 0)
        }
        .padding(20)
        .foregroundStyle(Style.encre)
        .background(Papier(creme: true))
        .fullScreenCover(item: $lecture) { film in VueFilm(url: film.url) }
    }
}

struct VueFilm: View {
    @State private var player: AVPlayer
    @Environment(\.dismiss) private var fermer
    init(url: URL) { _player = State(initialValue: AVPlayer(url: url)) }

    var body: some View {
        VideoPlayer(player: player)
            .ignoresSafeArea()
            .background(Color.black.ignoresSafeArea())
            .overlay(alignment: .topTrailing) {
                Button { fermer() } label: {
                    Sous("Fermer", 18).foregroundStyle(Style.blanc)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Style.encre.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 16).padding(.top, 54)
            }
            .onAppear {
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                player.play()
            }
            .onDisappear { player.pause() }
    }
}

struct VueReglages: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @Environment(\.dismiss) private var fermer
    @ObservedObject private var matchs = Matchs.partages
    @AppStorage("qualite") private var qualite = Qualite.uhd.rawValue
    @State private var importer = false
    @State private var resultat: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                EnTete(titre: "Réglages") { fermer() }
                bloc("Image", "Format 9:16, \(Projet.imagesParSeconde) images par seconde. À choisir avant le 1er janvier, puis à ne plus changer.") {
                    HStack(spacing: 10) {
                        ForEach(Qualite.allCases) { q in
                            Button(q.rawValue) { qualite = q.rawValue }
                                .buttonStyle(BoutonPrincipal(discret: qualite != q.rawValue))
                                .accessibilityAddTraits(qualite == q.rawValue ? .isSelected : [])
                        }
                    }
                }
                bloc("Notifications", "Seconde du jour entre 8 h 30 et 20 h, bilan à 20 h. Le test arrive 5 secondes après : verrouille l'écran pour le voir comme en vrai.") {
                    Button("Tester une notification") { Rappels.tester() }.buttonStyle(BoutonSecondaire())
                }
                bloc("Matchs de Nantes", texteMatchs) {
                    if let m = matchs.prochain {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.nom).font(Style.corps(18))
                            Text(Jour.texte(m.jour)).font(Style.corps(16)).foregroundStyle(Style.gris)
                        }
                    }
                }
                bloc("Sauvegarde", "Reprend des clips nommés comme 2027-01-31.mov et le fichier bilan.json, sans écraser ce qui existe.") {
                    Button("Restaurer clips et bilans") { importer = true }.buttonStyle(BoutonSecondaire())
                    if let resultat { Text(resultat).font(Style.corps(16)) }
                }
            }
            .padding(20)
        }
        .foregroundStyle(Style.encre)
        .background(Papier())
        .task { await matchs.actualiser() }
        .fileImporter(isPresented: $importer, allowedContentTypes: [.movie, .json], allowsMultipleSelection: true) { r in
            switch r {
            case .success(let urls): resultat = restaurer(urls)
            case .failure(let e): resultat = e.localizedDescription
            }
        }
    }

    private var texteMatchs: String {
        guard let lu = matchs.luLe else { return "Phopho sort son écharpe ces jours-là. Dates intégrées à l'appli, le calendrier en ligne n'a pas encore été lu." }
        return "Phopho sort son écharpe ces jours-là. Calendrier lu en ligne : \(Jour.texte(lu).lowercased())."
    }

    private func bloc<C: View>(_ titre: String, _ note: String, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Sous(titre, 22)
            contenu()
            Text(note).font(Style.corps(15)).foregroundStyle(Style.gris)
        }
        .carte()
    }

    private func restaurer(_ urls: [URL]) -> String {
        var messages: [String] = []
        let bilans = urls.filter { $0.pathExtension.lowercased() == "json" }
        for u in bilans {
            let acces = u.startAccessingSecurityScopedResource()
            messages.append(Carnet.partage.restaurer(u))
            if acces { u.stopAccessingSecurityScopedResource() }
        }
        let clips = urls.filter { !bilans.contains($0) }
        if !clips.isEmpty { messages.append(biblio.restaurer(clips)) }
        return messages.joined(separator: " ")
    }
}
