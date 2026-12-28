import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct JourChoisi: Identifiable { let id: String }

/// Ce que montrent les cases du calendrier.
enum Affichage: String, CaseIterable, Identifiable {
    case etiquettes, humeur, videos
    var id: String { rawValue }
    var nom: String {
        switch self {
        case .etiquettes: return "Étiquettes"
        case .humeur: return "Humeur"
        case .videos: return "Vidéos"
        }
    }
    static func de(_ v: String) -> Affichage { Affichage(rawValue: v) ?? .etiquettes }
}

struct VueAnnee: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var navigation: Navigation
    @AppStorage("calendrier") private var affichage = Affichage.etiquettes.rawValue
    @State private var choisi: JourChoisi?

    var body: some View {
        ScrollViewReader { defilement in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        TitreCartoon(texte: "\(biblio.clipsDeLAnnee.count)", taille: 62)
                        Text("secondes sur 365").font(Style.titre(23))
                    }
                    .accessibilityElement(children: .combine)
                    Promenade(avancement: avancement)
                    if Jour.aujourdhui < "\(Projet.annee)-01-01" {
                        Text("L'année commence le 1er janvier. D'ici là, tes prises servent d'essai.")
                            .font(Style.corps(16))
                    }
                    filtre
                    Button("Aller à aujourd'hui") {
                        withAnimation { defilement.scrollTo(String(Jour.aujourdhui.prefix(7)), anchor: .top) }
                    }
                    .font(Style.titre(18)).foregroundStyle(Style.accent).frame(minHeight: 44)
                    ForEach(biblio.moisAffiches) { mois in
                        GrilleMois(mois: mois) { choisi = JourChoisi(id: $0) }.id(mois.id)
                    }
                }
                .padding(20)
            }
        }
        .background(Papier())
        .onChange(of: navigation.fermetures) { _, _ in choisi = nil }
        .sheet(item: $choisi) { VueJour(jour: $0.id) }
    }

    /// Part de l'année écoulée, aujourd'hui compris.
    private var avancement: Double {
        let jours = Mois.duProjet.flatMap(\.jours)
        return Double(jours.filter { $0 <= Jour.aujourdhui }.count) / Double(jours.count)
    }

    private var filtre: some View {
        HStack(spacing: 0) {
            ForEach(Affichage.allCases) { a in
                let actif = Affichage.de(affichage) == a
                Button { affichage = a.rawValue } label: {
                    Text(a.nom).font(Style.titre(19))
                        .foregroundStyle(actif ? Style.blanc : Style.encre)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(actif ? Style.encre : Color.clear, in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(actif ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Style.blanc, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).stroke(Style.encre, lineWidth: 3.5) }
    }
}

struct GrilleMois: View {
    let mois: Mois
    let toucher: (String) -> Void
    @EnvironmentObject private var biblio: Bibliotheque

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if mois.annee == Projet.annee && mois.mois == 1 {
                TitreCartoon(texte: String(Projet.annee), taille: 46, couleur: Style.moutarde)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(mois.nom.capitalized).font(Style.titre(27))
                if mois.annee != Projet.annee { Text("essais").font(Style.corps(16)) }
                Spacer()
                Text("\(biblio.clips(mois).count)/\(mois.nombreDeJours)").font(Style.titre(19))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(Array(["L", "M", "M", "J", "V", "S", "D"].enumerated()), id: \.offset) { _, l in
                    Text(l).font(Style.corps(15)).accessibilityHidden(true)
                }
                ForEach(0..<mois.decalage, id: \.self) { i in
                    Color.clear.aspectRatio(0.8, contentMode: .fit).id("vide-\(i)")
                }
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
    @AppStorage("calendrier") private var affichage = Affichage.etiquettes.rawValue
    @State private var image: UIImage?

    /// Dessin de la case, s'il y en a un pour ce jour.
    private var dessin: String? {
        let b = carnet.bilan(jour)
        switch Affichage.de(affichage) {
        case .etiquettes: return TypeJournee.de(b.etiquettes.first).map { "cellule-\($0.rawValue)" }
        case .humeur: return b.note.map { "visage-\(max(1, min(10, $0)))" }
        case .videos: return nil
        }
    }

    private var resume: String {
        let b = carnet.bilan(jour)
        var t = [Jour.texte(jour)]
        if let e = b.etiquettes.first { t.append(e) }
        if let n = b.note { t.append("\(n) sur 10") }
        t.append(filme ? "filmé" : "pas filmé")
        return t.joined(separator: ", ")
    }

    var body: some View {
        let futur = jour > Jour.aujourdhui
        let videos = Affichage.de(affichage) == .videos
        Button(action: action) {
            Style.encre.opacity(futur ? 0.03 : 0.1)
                .aspectRatio(0.8, contentMode: .fit)
                .overlay {
                    if videos {
                        if filme, let image { Image(uiImage: image).resizable().scaledToFill() }
                    } else if let dessin {
                        Dessin(nom: dessin).scaledToFill()
                    }
                }
                .overlay(alignment: .topLeading) {
                    Text("\(Int(jour.suffix(2)) ?? 0)").font(Style.affiche(12))
                        .foregroundStyle(Style.encre.opacity(futur ? 0.5 : 1))
                        .padding(.horizontal, 4).padding(.top, 3)
                        .frame(minWidth: 18)
                        .background(futur ? Color.clear : Style.blanc,
                                    in: UnevenRoundedRectangle(bottomTrailingRadius: 6))
                }
                .overlay(alignment: .bottomTrailing) {
                    if filme && !videos {
                        Image(systemName: "play.fill").font(.system(size: 7)).foregroundStyle(Style.blanc)
                            .padding(4).background(Style.encre, in: Circle()).padding(3)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(jour == Jour.aujourdhui ? Style.accent : Style.encre.opacity(futur ? 0.25 : 1),
                                lineWidth: jour == Jour.aujourdhui ? 4 : futur ? 1.5 : 2.5)
                }
        }
        .buttonStyle(.plain)
        .disabled(futur)
        .accessibilityLabel(resume)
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
                    Dessin(nom: "humeur-6").scaledToFit().frame(maxHeight: 210)
                    Text(jour == Jour.aujourdhui ? "Rien de filmé pour l'instant." : "Pas de seconde ce jour-là.")
                        .font(Style.titre(23))
                    Text("Tu peux en choisir une dans une vidéo de ta galerie.")
                        .foregroundStyle(Style.gris).multilineTextAlignment(.center)
                    Spacer()
                }
                if jour == Jour.aujourdhui {
                    Button(biblio.jours.contains(jour) ? "Refilmer ma seconde" : "Filmer ma seconde") { navigation.ouvrirCamera() }
                        .buttonStyle(BoutonPrincipal())
                }
                Button(carnet.joursFaits.contains(jour) ? "Voir le bilan" : "Faire le bilan") { bilan = true }
                    .buttonStyle(BoutonSecondaire())
                if let erreur { Text(erreur).font(Style.corps(15)).foregroundStyle(Style.accent) }
                PhotosPicker(selection: $selection, matching: .videos, preferredItemEncoding: .current) {
                    if chargement { ProgressView().tint(Style.encre) }
                    else { Text(biblio.jours.contains(jour) ? "Remplacer par une vidéo" : "Importer une vidéo") }
                }
                .buttonStyle(BoutonPrincipal(discret: jour == Jour.aujourdhui))
                .disabled(chargement)
            }
            .padding()
            .background(Papier())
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
