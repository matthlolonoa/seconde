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

struct VueFilms: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var navigation: Navigation
    @StateObject private var atelier = Atelier()
    @State private var lecture: FilmChoisi?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ligne(nom: "\(Projet.annee) - annee complete", titre: "Le film de l'année", clips: biblio.clipsDeLAnnee)
                } footer: {
                    Text("Tu peux l'assembler quand tu veux, même en cours d'année. Garde l'appli ouverte à l'écran jusqu'à la fin.")
                }
                Section("Mini-films du mois") {
                    ForEach(biblio.moisAffiches) { mois in
                        ligne(nom: "\(mois.id) - \(mois.nom)",
                              titre: mois.annee == Projet.annee ? mois.nom.capitalized : "Essais de décembre",
                              clips: biblio.clips(mois))
                    }
                }
                Section {
                    if !biblio.clipsDeLAnnee.isEmpty {
                        ShareLink(items: biblio.clipsDeLAnnee) {
                            Label("Partager tous les clips", systemImage: "square.and.arrow.up")
                        }
                    }
                } header: {
                    Text("Pour ton montage")
                } footer: {
                    Text("Chaque clip est un fichier daté (2027-01-31.mov), aussi visible dans Fichiers > Sur mon iPhone > 365 Secondes > Clips.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Papier())
            .navigationTitle("Films")
        }
        .onChange(of: navigation.fermetures) { _, _ in lecture = nil }
        .sheet(item: $lecture) { film in VueFilm(url: film.url) }
        .alert("Assemblage interrompu", isPresented: Binding(
            get: { atelier.erreur != nil }, set: { if !$0 { atelier.erreur = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(atelier.erreur ?? "") }
    }

    private func ligne(nom: String, titre: String, clips: [URL]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(titre).font(Style.titre(21))
                Spacer()
                Text("\(clips.count) s").monospacedDigit().foregroundStyle(Style.gris)
            }
            if atelier.enCours == nom {
                ProgressView(value: atelier.progression) {
                    Text("Assemblage… \(Int(atelier.progression * 100)) %").font(Style.corps(15)).monospacedDigit()
                }
            } else if !clips.isEmpty {
                HStack(spacing: 20) {
                    let existe = atelier.existe(nom)
                    if existe {
                        Button("Regarder") { lecture = FilmChoisi(url: atelier.url(nom)) }
                        ShareLink(item: atelier.url(nom)) { Text("Partager") }
                    }
                    Button(existe ? "Refaire" : "Assembler") { atelier.assembler(nom, clips: clips) }
                        .disabled(atelier.enCours != nil)
                }
                .buttonStyle(.borderless)
                .font(Style.titre(18))
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Style.blanc)
    }
}

struct VueFilm: View {
    @State private var player: AVPlayer
    init(url: URL) { _player = State(initialValue: AVPlayer(url: url)) }

    var body: some View {
        VideoPlayer(player: player)
            .ignoresSafeArea()
            .onAppear {
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                player.play()
            }
            .onDisappear { player.pause() }
    }
}

struct VueReglages: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @AppStorage("qualite") private var qualite = Qualite.uhd.rawValue
    @State private var importer = false
    @State private var resultat: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Définition", selection: $qualite) {
                        ForEach(Qualite.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    LabeledContent("Format", value: "9:16, \(Projet.imagesParSeconde) i/s")
                } header: {
                    Text("Image")
                } footer: {
                    Text("À choisir avant le 1er janvier, puis à ne plus changer.")
                }
                Section {
                    LabeledContent("Seconde du jour", value: "8 h 30 à 20 h")
                    LabeledContent("Bilan", value: "20 h")
                    Button("Recevoir une notification de test") { Rappels.tester() }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("Elle arrive 5 secondes après. Verrouille l'écran pour la voir comme en vrai.")
                }
                Section {
                    Button("Restaurer clips et bilans") { importer = true }
                    if let resultat { Text(resultat).foregroundStyle(Style.gris) }
                } header: {
                    Text("Sauvegarde")
                } footer: {
                    Text("Reprend des clips nommés comme 2027-01-31.mov et le fichier bilan.json, sans écraser ce qui existe.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Papier())
            .navigationTitle("Réglages")
            .fileImporter(isPresented: $importer, allowedContentTypes: [.movie, .json], allowsMultipleSelection: true) { r in
                switch r {
                case .success(let urls): resultat = restaurer(urls)
                case .failure(let e): resultat = e.localizedDescription
                }
            }
        }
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
