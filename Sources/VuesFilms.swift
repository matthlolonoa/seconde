import AVKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Garde les films à jour tout seul : un par mois, puis celui de l'année, collé à partir des mois.
@MainActor
final class Atelier: ObservableObject {
    static let partage = Atelier()

    @Published private(set) var enCours: String?
    @Published private(set) var progression = 0.0
    /// Dernière mise à jour ratée, souvent parce que l'appli a été quittée. On réessaie à la prochaine ouverture.
    @Published private(set) var interrompu = false
    private var tache: Task<Void, Never>?
    private var aRefaire = false
    private var fond = UIBackgroundTaskIdentifier.invalid

    static let annee = "\(Projet.annee) - annee complete"
    static func nom(_ mois: Mois) -> String { "\(mois.id) - \(mois.nom)" }

    func url(_ nom: String) -> URL { Bibliotheque.partagee.dossierFilms.appendingPathComponent("\(nom).mov") }
    func existe(_ nom: String) -> Bool { FileManager.default.fileExists(atPath: url(nom).path) }

    // MARK: Ce qui a changé

    /// Empreinte des sources d'un film : si elle change, le film est à refaire.
    private func empreinte(_ sources: [URL]) -> String {
        let details = sources.map { u -> String in
            let date = (try? FileManager.default.attributesOfItem(atPath: u.path)[.modificationDate]) as? Date
            return "\(u.lastPathComponent)@\(Int(date?.timeIntervalSince1970 ?? 0))"
        }
        return ([Qualite.actuelle.rawValue] + details).joined(separator: "|")
    }

    private var empreintes: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "films") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "films") }
    }

    private func aJour(_ nom: String, _ sources: [URL]) -> Bool {
        existe(nom) && empreintes[nom] == empreinte(sources)
    }

    // MARK: Mise à jour

    func tenirAJour() {
        guard tache == nil else {
            aRefaire = true
            return
        }
        tache = Task {
            fond = UIApplication.shared.beginBackgroundTask(withName: "films") {
                Task { @MainActor in Atelier.partage.rendreLaMain() }
            }
            interrompu = false
            repeat {
                aRefaire = false
                interrompu = !(await passer())
            } while aRefaire && !interrompu
            enCours = nil
            tache = nil
            rendreLaMain()
        }
    }

    /// iOS accorde quelques secondes après la fermeture ; il faut les lui rendre à temps.
    private func rendreLaMain() {
        guard fond != .invalid else { return }
        UIApplication.shared.endBackgroundTask(fond)
        fond = .invalid
    }

    /// Refait les films qui ne correspondent plus à leurs clips. Faux si l'un d'eux a échoué.
    private func passer() async -> Bool {
        let biblio = Bibliotheque.partagee
        let taille = Qualite.actuelle.taille
        for mois in biblio.tousLesMois {
            let clips = biblio.clips(mois), nom = Self.nom(mois)
            if clips.isEmpty {
                retirer(nom)
            } else if !aJour(nom, clips) {
                guard await fabriquer(nom, clips, { sortie, suivi in
                    try await Montage.film(clips: clips, vers: sortie, taille: taille, progression: suivi)
                }) else { return false }
            }
        }
        let mois = Mois.duProjet.filter { !biblio.clips($0).isEmpty }.map { url(Self.nom($0)) }
        if mois.isEmpty {
            retirer(Self.annee)
        } else if !aJour(Self.annee, mois) {
            return await fabriquer(Self.annee, mois) { sortie, suivi in
                try await Montage.coller(mois, vers: sortie, taille: taille, progression: suivi)
            }
        }
        return true
    }

    private func retirer(_ nom: String) {
        guard existe(nom) else { return }
        try? FileManager.default.removeItem(at: url(nom))
        empreintes[nom] = nil
    }

    private func fabriquer(_ nom: String, _ sources: [URL],
                           _ travail: (URL, @escaping Montage.Progression) async throws -> Void) async -> Bool {
        // On ne gêne jamais la caméra.
        while Navigation.partagee.camera { try? await Task.sleep(nanoseconds: 1_000_000_000) }
        enCours = nom
        progression = 0
        let empreinteVoulue = empreinte(sources)
        // On travaille à côté : un film réussi n'est remplacé que si le nouveau est complet.
        let brouillon = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: brouillon) }
        do {
            try await travail(brouillon) { p in
                Task { @MainActor in Atelier.partage.progression = p }
            }
            try? FileManager.default.removeItem(at: url(nom))
            try FileManager.default.moveItem(at: brouillon, to: url(nom))
            empreintes[nom] = empreinteVoulue
            return true
        } catch {
            return false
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

    /// Chaque affiche montre Phopho dans l'humeur moyenne du mois.
    @MainActor static func duMois(_ mois: Mois, _ biblio: Bibliotheque, _ carnet: Carnet) -> Bobine {
        let notes = mois.jours.compactMap { carnet.bilan($0).note }
        let moyenne = notes.isEmpty ? 6 : Int((Double(notes.reduce(0, +)) / Double(notes.count)).rounded())
        return Bobine(id: Atelier.nom(mois), titre: mois == .essais ? "Essais" : mois.nom,
                      clips: biblio.clips(mois), note: max(1, min(10, moyenne)))
    }

    var duree: String {
        clips.count < 60 ? pluriel(clips.count, "seconde") : "\(clips.count / 60) min \(String(format: "%02d", clips.count % 60))"
    }
}

struct VueFilms: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var carnet: Carnet
    @EnvironmentObject private var navigation: Navigation
    @ObservedObject private var atelier = Atelier.partage
    @State private var lecture: FilmChoisi?
    @State private var ouverte: JourChoisi?

    private var annee: Bobine {
        Bobine(id: Atelier.annee, titre: "Le film de l'année", clips: biblio.clipsDeLAnnee, note: 10)
    }

    var body: some View {
        let bobines = biblio.moisAffiches.map { Bobine.duMois($0, biblio, carnet) }
        Page(onglet: .films) {
            VStack(alignment: .leading, spacing: 14) {
                TitreCartoon(texte: "FILMS", taille: 48).padding(.bottom, 2)
                cinema
                CommandesFilm(bobine: annee, atelier: atelier) { lecture = FilmChoisi(url: atelier.url(annee.id)) }
                Sous("Les courts métrages", 28).padding(.top, 8)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 13), count: 2), spacing: 13) {
                    ForEach(bobines) { b in
                        Button { ouverte = JourChoisi(id: b.id) } label: { Affiche(bobine: b) }
                            .buttonStyle(.plain)
                            .disabled(b.clips.isEmpty)
                    }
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
                    Image(systemName: "play.fill").font(.system(size: 12, weight: .black))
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

/// Regarder ou partager. Les films se mettent à jour tout seuls.
struct CommandesFilm: View {
    let bobine: Bobine
    @ObservedObject var atelier: Atelier
    let regarder: () -> Void

    var body: some View {
        if bobine.clips.isEmpty {
            Text("Filme ta première seconde pour lancer le film.").font(Style.corps(16)).carte()
        } else {
            VStack(alignment: .leading, spacing: 9) {
                if atelier.existe(bobine.id) {
                    HStack(spacing: 10) {
                        Button("Regarder", action: regarder).buttonStyle(BoutonPrincipal())
                        ShareLink(item: atelier.url(bobine.id)) { Text("Partager") }.buttonStyle(BoutonSecondaire())
                    }
                } else if atelier.enCours == nil && !atelier.interrompu {
                    Text("Le film se prépare.").font(Style.corps(16)).carte()
                }
                if atelier.enCours != nil {
                    VStack(alignment: .leading, spacing: 7) {
                        Sous("Mise à jour des films", 18)
                        ProgressView(value: min(1, max(0, atelier.progression))).tint(Style.accent)
                    }
                    .carte()
                } else if atelier.interrompu {
                    Text("La mise à jour reprendra à la prochaine ouverture de l'appli.").font(Style.corps(15))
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
    @EnvironmentObject private var carnet: Carnet
    @Environment(\.dismiss) private var fermer
    @ObservedObject private var matchs = Matchs.partages
    @AppStorage("qualite") private var qualite = Qualite.uhd.rawValue
    @State private var importer = false
    @State private var resultat: String?
    @State private var copie = false
    @State private var essais = false
    @AppStorage(Objectif.clePas) private var objectifPas = Objectif.pas
    @AppStorage(Objectif.cleSeances) private var objectifSeances = Objectif.seances

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                EnTete(titre: "Réglages") { fermer() }
                bloc("Mes objectifs") {
                    reglage(entier(objectifPas), "pas par jour en moyenne", $objectifPas, 1_000...30_000, par: 500)
                    reglage(pluriel(objectifSeances, "séance"), "de sport par semaine", $objectifSeances, 1...7, par: 1)
                }
                bloc("Image") {
                    HStack(spacing: 10) {
                        ForEach(Qualite.allCases) { q in
                            Button(q.rawValue) { qualite = q.rawValue }
                                .buttonStyle(BoutonPrincipal(discret: qualite != q.rawValue))
                                .accessibilityAddTraits(qualite == q.rawValue ? .isSelected : [])
                        }
                    }
                }
                bloc("Notifications") {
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
                donnees
                if Projet.commence && aDesEssais {
                    bloc("Année \(String(Mois.essais.annee))") {
                        Button("Revoir mes essais") { essais = true }.buttonStyle(BoutonSecondaire())
                    }
                }
                bloc("Sauvegarde") {
                    Button("Restaurer clips et bilans") { importer = true }.buttonStyle(BoutonSecondaire())
                    if let resultat { Text(resultat).font(Style.corps(16)) }
                }
            }
            .padding(20)
        }
        .foregroundStyle(Style.encre)
        .background(Papier())
        .task { await matchs.actualiser() }
        .sheet(isPresented: $essais) { VueEssais() }
        .fileImporter(isPresented: $importer, allowedContentTypes: [.movie, .json], allowsMultipleSelection: true) { r in
            switch r {
            case .success(let urls): resultat = restaurer(urls)
            case .failure(let e): resultat = e.localizedDescription
            }
        }
    }

    private var aDesEssais: Bool {
        !biblio.clips(.essais).isEmpty || Mois.essais.jours.contains { carnet.bilan($0).fait == true }
    }

    private func reglage(_ valeur: String, _ unite: String, _ nombre: Binding<Int>,
                         _ limites: ClosedRange<Int>, par pas: Int) -> some View {
        HStack(spacing: 10) {
            cran("minus", nombre.wrappedValue > limites.lowerBound) {
                nombre.wrappedValue = max(limites.lowerBound, nombre.wrappedValue - pas)
            }
            VStack(spacing: 0) {
                Sous(valeur, 26).foregroundStyle(Style.accent)
                Text(unite).font(Style.corps(15)).foregroundStyle(Style.gris)
            }
            .frame(maxWidth: .infinity)
            cran("plus", nombre.wrappedValue < limites.upperBound) {
                nombre.wrappedValue = min(limites.upperBound, nombre.wrappedValue + pas)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(valeur) \(unite)")
        .accessibilityAdjustableAction { sens in
            let delta = sens == .increment ? pas : -pas
            nombre.wrappedValue = min(limites.upperBound, max(limites.lowerBound, nombre.wrappedValue + delta))
        }
    }

    private func cran(_ signe: String, _ actif: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: signe).font(.system(size: 17, weight: .black))
                .frame(width: 50, height: 48)
                .background(Style.blanc, in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 3.5) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!actif)
        .opacity(actif ? 1 : 0.4)
    }

    @ViewBuilder private var donnees: some View {
        let liens = carnet.bilans.sorted { $0.key < $1.key }.compactMap { $0.value.chanson?.spotify }
        let bilan = FileManager.default.fileExists(atPath: carnet.tableur.path)
        let clips = biblio.tousLesMois.flatMap { biblio.clips($0) }
        if bilan || !clips.isEmpty {
            bloc("Récupérer mes données") {
                if bilan {
                    ShareLink(item: carnet.tableur) { Text("Tableau pour Excel") }.buttonStyle(BoutonSecondaire())
                    ShareLink(item: carnet.journal) { Text("Journal à relire") }.buttonStyle(BoutonSecondaire())
                }
                if !liens.isEmpty {
                    Button(copie ? "Liens copiés" : "Copier mes liens Spotify") {
                        UIPasteboard.general.string = liens.joined(separator: "\n")
                        copie = true
                    }
                    .buttonStyle(BoutonSecondaire())
                }
                if !clips.isEmpty {
                    ShareLink(items: clips) { Text("Partager tous les clips") }.buttonStyle(BoutonSecondaire())
                }
            }
        }
    }

    private var texteMatchs: String {
        guard let lu = matchs.luLe else { return "Dates intégrées à l'appli, calendrier en ligne pas encore lu" }
        return "Calendrier lu en ligne \(Jour.texte(lu).lowercased())"
    }

    private func bloc<C: View>(_ titre: String, _ note: String = "", @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Sous(titre, 22)
            contenu()
            if !note.isEmpty { Text(note).font(Style.corps(15)).foregroundStyle(Style.gris) }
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
