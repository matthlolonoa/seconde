import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct JourChoisi: Identifiable { let id: String }

struct VueAnnee: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var navigation: Navigation
    @EnvironmentObject private var carnet: Carnet
    @AppStorage("calendrier") private var affichage = "illustrations"
    @State private var choisi: JourChoisi?

    var body: some View {
        NavigationStack {
            ScrollViewReader { defilement in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        entete
                        Picker("Calendrier", selection: $affichage) {
                            Text("Illustrations").tag("illustrations")
                            Text("Vidéos").tag("videos")
                        }
                        .pickerStyle(.segmented)
                        ForEach(biblio.moisAffiches) { mois in
                            GrilleMois(mois: mois) { choisi = JourChoisi(id: $0) }.id(mois.id)
                        }
                    }
                    .padding()
                }
                .toolbar {
                    Button("Ce mois-ci") {
                        withAnimation { defilement.scrollTo(String(Jour.aujourdhui.prefix(7)), anchor: .top) }
                    }
                }
            }
            .navigationTitle(String(Projet.annee))
        }
        .onChange(of: navigation.fermetures) { _, _ in choisi = nil }
        .sheet(item: $choisi) { VueJour(jour: $0.id) }
    }

    private var entete: some View {
        let aujourdhui = Jour.aujourdhui
        let filme = biblio.jours.contains(aujourdhui)
        let nombre = biblio.clipsDeLAnnee.count
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(nombre)").font(.system(size: 64, weight: .bold)).monospacedDigit()
                Text("sur 365 secondes").foregroundStyle(.secondary)
            }
            Text(statut(aujourdhui, filme: filme)).font(.subheadline).foregroundStyle(.secondary)
            Button(filme ? "Refaire la seconde du jour" : "Filmer ma seconde") { navigation.camera = true }
                .buttonStyle(BoutonPrincipal(discret: filme))
            Button(carnet.joursFaits.contains(aujourdhui) ? "Modifier mon bilan" : "Faire mon bilan") {
                navigation.bilan = JourChoisi(id: aujourdhui)
            }
            .buttonStyle(BoutonSecondaire())
        }
    }

    private func statut(_ aujourdhui: String, filme: Bool) -> String {
        if aujourdhui < "\(Projet.annee)-01-01" {
            return "L'année commence le 1er janvier. D'ici là, tes prises servent d'essai."
        }
        let manques = Mois.duProjet.flatMap(\.jours).filter { $0 < aujourdhui && !biblio.jours.contains($0) }.count
        let debut = filme ? "La seconde du jour est en boîte." : "Ta seconde du jour reste à filmer."
        return manques == 0 ? debut : "\(debut) \(manques) \(manques == 1 ? "jour" : "jours") à rattraper."
    }
}

struct GrilleMois: View {
    let mois: Mois
    let toucher: (String) -> Void
    @EnvironmentObject private var biblio: Bibliotheque

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(mois.nom.capitalized).font(.title3.weight(.semibold))
                if mois.annee != Projet.annee { Text("essais").foregroundStyle(.secondary) }
                Spacer()
                Text("\(biblio.clips(mois).count)/\(mois.nombreDeJours)")
                    .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(0..<mois.decalage, id: \.self) { _ in Color.clear.aspectRatio(0.8, contentMode: .fit) }
                ForEach(mois.jours, id: \.self) { jour in
                    CaseJour(jour: jour, filme: biblio.jours.contains(jour)) { toucher(jour) }
                }
            }
        }
    }
}

struct CaseJour: View {
    let jour: String
    let filme: Bool
    let action: () -> Void
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var carnet: Carnet
    @AppStorage("calendrier") private var affichage = "illustrations"
    @State private var image: UIImage?

    var body: some View {
        let aujourdhui = Jour.aujourdhui
        let illustre = affichage == "illustrations"
        let type = TypeJournee.de(carnet.bilan(jour).etiquettes.first)
        let numero = Int(jour.suffix(2)) ?? 0
        Button(action: action) {
            Color.white.opacity(jour > aujourdhui ? 0.05 : 0.12)
                .aspectRatio(0.8, contentMode: .fit)
                .overlay {
                    if illustre, let type {
                        Illustration(type: type)
                    } else if !illustre, filme, let image {
                        Image(uiImage: image).resizable().scaledToFill().overlay(Color.black.opacity(0.25))
                    }
                }
                .overlay(alignment: .topLeading) {
                    Text("\(numero)")
                        .font(.caption.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(.white.opacity(jour > aujourdhui ? 0.35 : 1))
                        .padding(5)
                }
                .overlay(alignment: .bottomTrailing) {
                    if illustre && filme {
                        Image(systemName: "play.fill").font(.system(size: 8)).foregroundStyle(.white)
                            .padding(4).background(.black.opacity(0.55), in: Circle()).padding(3)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay {
                    if jour == aujourdhui {
                        RoundedRectangle(cornerRadius: 7).stroke(Style.accent, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(jour > aujourdhui)
        .accessibilityLabel("\(Jour.texte(jour)), \(type.map { $0.rawValue + ", " } ?? "")\(filme ? "filmé" : "pas filmé")")
        .task(id: "\(filme)-\(biblio.revisions[jour] ?? 0)") { image = filme ? await biblio.vignette(jour) : nil }
    }
}

/// Vidéo choisie dans la galerie, copiée dans un dossier temporaire.
struct VideoImportee: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { recu in
            let copie = FileManager.default.temporaryDirectory
                .appendingPathComponent("import-\(UUID().uuidString).\(recu.file.pathExtension)")
            try FileManager.default.copyItem(at: recu.file, to: copie)
            return VideoImportee(url: copie)
        }
    }
}

struct VueJour: View {
    let jour: String
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var navigation: Navigation
    @Environment(\.dismiss) private var fermer
    @StateObject private var lecteur = LecteurBoucle()
    @State private var selection: PhotosPickerItem?
    @State private var importee: URL?
    @State private var chargement = false
    @State private var erreur: String?
    @State private var confirmer = false
    @State private var bilan = false
    @EnvironmentObject private var carnet: Carnet

    var body: some View {
        if let importee {
            VueChoix(source: importee, jour: jour, texteRetour: "Annuler") {
                fermer()
            } retour: {
                try? FileManager.default.removeItem(at: importee)
                self.importee = nil
                selection = nil
            }
        } else {
            contenu
        }
    }

    private var contenu: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if biblio.jours.contains(jour) {
                    VueLecteur(player: lecteur.player)
                        .aspectRatio(9.0 / 16.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .task { await lecteur.charger(biblio.url(jour)) }
                        .onDisappear { lecteur.arreter() }
                    HStack(spacing: 12) {
                        Button("Supprimer") { confirmer = true }.buttonStyle(BoutonSecondaire())
                        ShareLink(item: biblio.url(jour)) { Text("Partager") }.buttonStyle(BoutonSecondaire())
                    }
                } else {
                    Spacer()
                    Text(jour == Jour.aujourdhui ? "Rien de filmé pour l'instant." : "Pas de seconde ce jour-là.")
                        .font(.title3.weight(.semibold))
                    Text("Tu peux en choisir une dans une vidéo de ta galerie.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Spacer()
                }
                Button(carnet.joursFaits.contains(jour) ? "Voir le bilan" : "Faire le bilan") { bilan = true }
                    .buttonStyle(BoutonSecondaire())
                if let erreur { Text(erreur).font(.footnote).foregroundStyle(Style.accent) }
                PhotosPicker(selection: $selection, matching: .videos, preferredItemEncoding: .current) {
                    if chargement { ProgressView().tint(.black) }
                    else { Text(biblio.jours.contains(jour) ? "Remplacer par une vidéo" : "Importer une vidéo") }
                }
                .buttonStyle(BoutonPrincipal())
                .disabled(chargement)
            }
            .padding()
            .navigationTitle(Jour.texte(jour))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { fermer() } }
            .sheet(isPresented: $bilan) { VueBilan(jour: jour) }
            .confirmationDialog("Supprimer cette seconde ?", isPresented: $confirmer, titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) {
                    biblio.supprimer(jour)
                    fermer()
                }
            } message: {
                Text("La copie dans ta galerie est conservée.")
            }
            .onChange(of: selection) { _, element in
                guard let element else { return }
                importer(element)
            }
        }
    }

    private func importer(_ element: PhotosPickerItem) {
        chargement = true
        erreur = nil
        Task {
            do {
                if let video = try await element.loadTransferable(type: VideoImportee.self) {
                    importee = video.url
                } else {
                    erreur = "Cette vidéo n'a pas pu être lue."
                }
            } catch {
                erreur = "Import impossible : \(error.localizedDescription)"
            }
            chargement = false
        }
    }
}
