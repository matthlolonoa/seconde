import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct JourChoisi: Identifiable { let id: String }

/// Ce que montrent les cases du calendrier.
enum Affichage: String, CaseIterable, Identifiable {
    case videos, humeur, journee, musique, sport, alcool
    static let cle = "calendrier3"
    var id: String { rawValue }

    var nom: String {
        switch self {
        case .videos: return "Vidéos"
        case .humeur: return "Humeur"
        case .journee: return "Journée"
        case .musique: return "Musique"
        case .sport: return "Sport"
        case .alcool: return "Alcool"
        }
    }
    var dessin: String {
        switch self {
        case .videos: return "filtre-videos"
        case .humeur: return "filtre-humeur"
        case .journee: return "dessin-Tournage"
        case .musique: return "filtre-musique"
        case .sport: return "dessin-sport"
        case .alcool: return "dessin-alcool"
        }
    }
    var fond: Color {
        switch self {
        case .videos: return Color(hexa: 0x8FB7CF)
        case .humeur: return Style.note(9)
        case .journee: return TypeJournee.tournage.fond
        case .musique: return Style.moutarde
        case .sport: return Color(hexa: 0xF0B45A)
        case .alcool: return Color(hexa: 0xE9B7A0)
        }
    }

    /// Dessin plein cadre d'une case, s'il y en a un pour ce jour.
    func cellule(_ b: Bilan) -> String? {
        switch self {
        case .videos, .musique: return nil
        case .humeur: return b.note.map { "cellule-humeur-\(max(1, min(10, $0)))" }
        case .journee: return TypeJournee.premiere(b.etiquettes).map { "cellule-\($0.rawValue)" }
        case .sport: return b.sport.map { $0 ? "cellule-sport" : "cellule-sans-sport" }
        case .alcool: return b.alcool.map { $0 ? "cellule-alcool" : "cellule-sans-alcool" }
        }
    }
}

struct VueAnnee: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var navigation: Navigation
    @AppStorage(Affichage.cle) private var affichage = Affichage.videos
    @State private var choisi: JourChoisi?
    @State private var filtres = false
    @State private var reglages = false

    var body: some View {
        Page(onglet: .annee) {
            LazyVStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .bottom, spacing: 0) {
                    TitreCartoon(texte: "\(biblio.clipsDeLAnnee.count)", taille: 54)
                    Sous("secondes sur 365", 23).lineLimit(1).minimumScaleFactor(0.6).padding(.bottom, 9)
                }
                .accessibilityElement(children: .combine)
                Promenade(avancement: avancement)
                if !Projet.commence {
                    Text("L'année commence le 1er janvier. D'ici là, tes prises servent d'essai.")
                        .font(Style.corps(16))
                }
                ForEach(biblio.moisAffiches) { mois in
                    VStack(alignment: .leading, spacing: 10) {
                        if mois == biblio.moisAffiches.first { ligneAnnee }
                        GrilleMois(mois: mois) { choisi = JourChoisi(id: $0) }
                    }
                }
                Button { reglages = true } label: {
                    HStack(spacing: 11) {
                        Dessin(nom: "onglet-reglages").frame(width: 36, height: 36)
                        Text("Réglages")
                    }
                }
                .buttonStyle(BoutonSecondaire())
                .padding(.top, 4)
            }
        }
        .onChange(of: navigation.fermetures) { _, _ in
            choisi = nil
            filtres = false
            reglages = false
        }
        .sheet(item: $choisi) { VueJour(jour: $0.id) }
        .sheet(isPresented: $filtres) {
            PanneauFiltres(affichage: $affichage).presentationDetents([.height(390)]).presentationCornerRadius(26)
        }
        .sheet(isPresented: $reglages) { VueReglages() }
    }

    /// « 2027 » et le bouton de filtre, au-dessus du premier mois.
    private var ligneAnnee: some View {
        HStack(alignment: .center) {
            TitreCartoon(texte: String(Projet.annee), taille: 42, couleur: Style.jaune)
            Spacer()
            BoutonFiltre { filtres = true }
        }
    }

    /// Part de l'année écoulée, aujourd'hui compris.
    private var avancement: Double {
        let jours = Mois.duProjet.flatMap(\.jours)
        return Double(jours.filter { $0 <= Jour.aujourdhui }.count) / Double(jours.count)
    }
}

struct BoutonFiltre: View {
    let action: () -> Void
    @AppStorage(Affichage.cle) private var affichage = Affichage.videos

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Dessin(nom: "entonnoir").frame(width: 25, height: 25)
                Sous(affichage.nom, 21)
            }
            .padding(.horizontal, 13)
            .frame(minHeight: 46)
            .background(Style.blanc, in: RoundedRectangle(cornerRadius: 13))
            .overlay { RoundedRectangle(cornerRadius: 13).stroke(Style.encre, lineWidth: 3.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filtre : \(affichage.nom)")
    }
}

/// Décembre 2026, rangé dans les réglages dès le 1er janvier.
struct VueEssais: View {
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var carnet: Carnet
    @Environment(\.dismiss) private var fermer
    @ObservedObject private var atelier = Atelier.partage
    @AppStorage(Affichage.cle) private var affichage = Affichage.videos
    @State private var choisi: JourChoisi?
    @State private var filtres = false
    @State private var lecture: FilmChoisi?

    var body: some View {
        let film = Bobine.duMois(.essais, biblio, carnet)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                EnTete(titre: "Mes essais") { fermer() }
                HStack {
                    TitreCartoon(texte: String(Mois.essais.annee), taille: 42, couleur: Style.jaune)
                    Spacer()
                    BoutonFiltre { filtres = true }
                }
                GrilleMois(mois: .essais) { choisi = JourChoisi(id: $0) }
                if !film.clips.isEmpty {
                    VStack(alignment: .leading, spacing: 13) {
                        HStack(spacing: 14) {
                            Dessin(nom: "humeur-\(film.note)").scaledToFit().frame(width: 84, height: 92).padding(4)
                                .background(Style.note(film.note), in: RoundedRectangle(cornerRadius: 12))
                                .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 3) }
                            VStack(alignment: .leading, spacing: 3) {
                                Sous("Le film des essais", 24)
                                Text(film.duree).font(Style.corps(17))
                            }
                        }
                        CommandesFilm(bobine: film, atelier: atelier) { lecture = FilmChoisi(url: atelier.url(film.id)) }
                    }
                    .carte()
                }
            }
            .padding(20)
        }
        .foregroundStyle(Style.encre)
        .background(Papier())
        .sheet(item: $choisi) { VueJour(jour: $0.id) }
        .sheet(isPresented: $filtres) {
            PanneauFiltres(affichage: $affichage).presentationDetents([.height(390)]).presentationCornerRadius(26)
        }
        .fullScreenCover(item: $lecture) { VueFilm(url: $0.url) }
    }
}

struct PanneauFiltres: View {
    @Binding var affichage: Affichage
    @Environment(\.dismiss) private var fermer

    var body: some View {
        VStack(spacing: 12) {
            EnTete(titre: "Afficher", clair: true) { fermer() }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                ForEach(Affichage.allCases) { a in
                    let actif = a == affichage
                    Button {
                        affichage = a
                        fermer()
                    } label: {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 14).fill(a.fond)
                                .frame(height: 94)
                                .overlay { Dessin(nom: a.dessin).scaledToFit().padding(11) }
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(actif ? Style.accent : Style.encre, lineWidth: actif ? 6 : 3.5)
                                }
                            Sous(a.nom, 20).foregroundStyle(actif ? Style.accent : Style.encre)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(a.nom)
                    .accessibilityAddTraits(actif ? .isSelected : [])
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .foregroundStyle(Style.encre)
        .background(Papier(creme: true))
    }
}

struct GrilleMois: View {
    let mois: Mois
    let toucher: (String) -> Void
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var carnet: Carnet
    @AppStorage(Affichage.cle) private var affichage = Affichage.videos

    /// À droite du nom du mois : le compte de ce qui est affiché.
    private var compte: String {
        func nombre(_ test: (Bilan) -> Bool) -> Int { mois.jours.filter { test(carnet.bilan($0)) }.count }
        switch affichage {
        case .videos: return "\(biblio.clips(mois).count)/\(mois.nombreDeJours)"
        case .humeur: return "\(nombre { $0.note != nil })/\(mois.nombreDeJours)"
        case .journee: return "\(nombre { !$0.etiquettes.isEmpty })/\(mois.nombreDeJours)"
        case .musique: return "\(nombre { $0.chanson != nil })/\(mois.nombreDeJours)"
        case .sport: return "\(nombre { $0.sport == true }) avec, \(nombre { $0.sport == false }) sans"
        case .alcool: return "\(nombre { $0.alcool == true }) avec, \(nombre { $0.alcool == false }) sans"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Sous(mois.nom, 28)
                if mois == .essais && !Projet.commence { Text("essais").font(Style.corps(16)) }
                Spacer()
                Sous(compte, 20)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(Array(["L", "M", "M", "J", "V", "S", "D"].enumerated()), id: \.offset) { _, l in
                    Text(l).font(Style.corps(14)).accessibilityHidden(true)
                }
                ForEach(0..<mois.decalage, id: \.self) { i in
                    Color.clear.aspectRatio(0.78, contentMode: .fit).id("vide-\(i)")
                }
                ForEach(mois.jours, id: \.self) { jour in
                    CaseJour(jour: jour, filme: biblio.jours.contains(jour), affichage: affichage) { toucher(jour) }
                }
            }
        }
    }
}

struct CaseJour: View {
    let jour: String
    let filme: Bool
    let affichage: Affichage
    let action: () -> Void
    @EnvironmentObject private var biblio: Bibliotheque
    @EnvironmentObject private var carnet: Carnet
    @State private var image: UIImage?

    private var resume: String {
        let b = carnet.bilan(jour)
        var t = [Jour.texte(jour)]
        if let e = b.etiquettes.first { t.append(e) }
        if let n = b.note { t.append("\(n) sur 10") }
        if let s = b.sport { t.append(s ? "sport" : "sans sport") }
        if let a = b.alcool { t.append(a ? "alcool" : "sans alcool") }
        t.append(filme ? "filmé" : "pas filmé")
        return t.joined(separator: ", ")
    }

    var body: some View {
        let futur = jour > Jour.aujourdhui
        let bilan = carnet.bilan(jour)
        Button(action: action) {
            Style.sable.opacity(futur ? 0.55 : 1)
                .aspectRatio(0.78, contentMode: .fit)
                .overlay {
                    if let dessin = affichage.cellule(bilan) {
                        Dessin(nom: dessin).scaledToFill()
                    } else if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else if affichage == .musique, bilan.chanson != nil {
                        // Pochette absente ou pas encore chargée.
                        Style.moutarde.overlay { Dessin(nom: "filtre-musique").scaledToFit().padding(8) }
                    }
                }
                .overlay(alignment: .topLeading) {
                    Text("\(Int(jour.suffix(2)) ?? 0)").font(Style.titre(14))
                        .foregroundStyle(Style.encre)
                        .padding(.horizontal, 3).padding(.vertical, 1)
                        .frame(minWidth: 18)
                        .background(Style.blanc, in: UnevenRoundedRectangle(bottomTrailingRadius: 6))
                        .overlay { UnevenRoundedRectangle(bottomTrailingRadius: 6).stroke(Style.encre, lineWidth: 1.5) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(jour == Jour.aujourdhui ? Style.accent : Style.encre, lineWidth: jour == Jour.aujourdhui ? 4.5 : 2.5)
                }
        }
        .buttonStyle(.plain)
        .disabled(futur)
        .accessibilityLabel(resume)
        .task(id: "\(affichage.rawValue)-\(filme)-\(biblio.revisions[jour] ?? 0)-\(bilan.chanson?.pochette ?? "")") {
            switch affichage {
            case .videos: image = filme ? await biblio.vignette(jour) : nil
            case .musique: image = await Pochettes.image(bilan.chanson?.pochette)
            default: image = nil
            }
        }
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
            VueChoix(source: importee, jour: jour, texteRetour: "Annuler") { nouvelle in
                Transition.jouer(.seconde(nouvelle: nouvelle)) { navigation.revenirAccueil() }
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
        VStack(spacing: 16) {
            EnTete(titre: Jour.texte(jour)) { fermer() }
            Group {
                if biblio.jours.contains(jour) {
                    VueLecteur(player: lecteur.player)
                        .aspectRatio(9.0 / 16.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay { RoundedRectangle(cornerRadius: 18).stroke(Style.encre, lineWidth: 4) }
                        .task { await lecteur.charger(biblio.url(jour)) }
                        .onDisappear { lecteur.arreter() }
                    HStack(spacing: 12) {
                        Button("Supprimer") { confirmer = true }.buttonStyle(BoutonSecondaire())
                        ShareLink(item: biblio.url(jour)) { Text("Partager") }.buttonStyle(BoutonSecondaire())
                    }
                } else {
                    Spacer()
                    Dessin(nom: "humeur-6").scaledToFit().frame(maxHeight: 210)
                    Sous(jour == Jour.aujourdhui ? "Rien de filmé pour l'instant" : "Pas de seconde ce jour-là", 24)
                        .multilineTextAlignment(.center)
                    Text("Tu peux en choisir une dans une vidéo de ta galerie.")
                        .font(Style.corps(17)).multilineTextAlignment(.center)
                    Spacer()
                }
                if jour == Jour.aujourdhui {
                    Button(biblio.jours.contains(jour) ? "Refilmer ma seconde" : "Filmer ma seconde") { navigation.ouvrirCamera() }
                        .buttonStyle(BoutonPrincipal())
                }
                Button(carnet.joursFaits.contains(jour) ? "Voir le bilan" : "Faire le bilan") { bilan = true }
                    .buttonStyle(BoutonSecondaire())
                if let erreur { Text(erreur).font(Style.corps(16)) }
                PhotosPicker(selection: $selection, matching: .videos, preferredItemEncoding: .current) {
                    if chargement { ProgressView().tint(Style.encre) }
                    else { Text(biblio.jours.contains(jour) ? "Remplacer par une vidéo" : "Importer une vidéo") }
                }
                .buttonStyle(BoutonPrincipal(discret: jour == Jour.aujourdhui))
                .disabled(chargement)
            }
        }
            .padding(20)
            .foregroundStyle(Style.encre)
            .background(Papier())
            .fullScreenCover(isPresented: $bilan) { VueBilan(jour: jour) }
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
