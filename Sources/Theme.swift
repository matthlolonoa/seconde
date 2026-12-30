import AVFoundation
import CoreText
import SwiftUI
import UIKit

/// Charte « dessin animé des années 1930 ».
enum Style {
    static let encre = Color(hexa: 0x1D1A1B)
    static let creme = Color(hexa: 0xF7ECD2)
    static let blanc = Color(hexa: 0xFFFAF0)
    static let accent = Color(hexa: 0xD8402F)
    static let moutarde = Color(hexa: 0xE4B23F)
    static let jaune = Color(hexa: 0xFFD23C)
    static let fond = Color(hexa: 0xD78C42)
    static let barre = Color(hexa: 0xE1A566)
    static let vif = Color(hexa: 0xE2862F)
    static let sable = Color(hexa: 0xEFE0BB)
    /// Orange très pâle, le fond de toutes les cases des stats.
    static let peche = Color(hexa: 0xFCE3C0)
    static let abricot = Color(hexa: 0xF8D9A6)
    static let gris = Color(hexa: 0x5B5148)

    /// Dégradé du rouge (journée horrible) au bleu (journée parfaite).
    private static let notes: [UInt32] = [0xD23A2C, 0xD04050, 0xC94B71, 0xBB5690, 0xA860AB,
                                          0x9168C1, 0x786ECE, 0x5D72D2, 0x4376CC, 0x2F78BD]
    static func note(_ n: Int) -> Color { Color(hexa: notes[max(1, min(10, n)) - 1]) }

    /// Titre 2 : lettres étroites, toujours en capitales (voir `Sous`).
    static func titre(_ taille: CGFloat) -> Font { .custom("LondrinaSolid-Black", size: taille) }
    static func corps(_ taille: CGFloat) -> Font { .custom("ReemKufi", size: taille) }

    /// À appeler une fois, avant le premier affichage.
    static func preparer() {
        for nom in ["RammettoOne", "LondrinaSolid", "ReemKufi"] {
            guard let url = Dessins.url(nom, "ttf", dossier: "polices") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Color {
    init(hexa: UInt32) {
        self.init(red: Double((hexa >> 16) & 255) / 255, green: Double((hexa >> 8) & 255) / 255, blue: Double(hexa & 255) / 255)
    }
}

/// Images livrées dans le dossier « Ressources » de l'appli.
enum Dessins {
    private static let cache = NSCache<NSString, UIImage>()

    static func url(_ nom: String, _ type: String, dossier: String? = nil) -> URL? {
        let chemin = dossier.map { "Ressources/\($0)" } ?? "Ressources"
        return Bundle.main.url(forResource: nom, withExtension: type, subdirectory: chemin)
    }

    static func image(_ nom: String, _ type: String = "png") -> UIImage {
        if let i = cache.object(forKey: nom as NSString) { return i }
        guard let u = url(nom, type), let i = UIImage(contentsOfFile: u.path) else { return UIImage() }
        cache.setObject(i, forKey: nom as NSString)
        return i
    }
}

struct Dessin: View {
    let nom: String
    var type = "png"
    var body: some View { Image(uiImage: Dessins.image(nom, type)).resizable() }
}

/// Papier vieilli, avec son grain.
struct Papier: View {
    var creme = false
    var body: some View {
        (creme ? Style.creme : Style.fond)
            .overlay { Dessin(nom: creme ? "papier-creme" : "papier", type: "jpg").scaledToFill() }
            .clipped().ignoresSafeArea()
    }
}

/// Titre 1 : lettrage découpé, lettres qui dansent et relief noir à gauche.
struct TitreCartoon: View {
    let texte: String
    let taille: CGFloat
    var couleur = Style.creme
    /// Filet clair autour des lettres, inutile quand elles sont déjà claires.
    var filet = true

    private struct Lettre { let trace: Path; let centre: CGFloat; let danse: CGFloat }

    private var lettres: (liste: [Lettre], largeur: CGFloat) {
        let police = CTFontCreateWithName("RammettoOne-Regular" as CFString, taille, nil)
        var x: CGFloat = 0
        var liste: [Lettre] = []
        for (i, c) in texte.enumerated() {
            let codes = Array(String(c).utf16)
            let nombre = codes.count
            var glyphes = [CGGlyph](repeating: 0, count: nombre)
            CTFontGetGlyphsForCharacters(police, codes, &glyphes, nombre)
            var avance = CGSize.zero
            CTFontGetAdvancesForGlyphs(police, .horizontal, glyphes, &avance, 1)
            let largeur = avance.width * 0.97
            // Le tracé est centré sur zéro, la ligne de base en y = 0.
            var pose = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -avance.width / 2, ty: 0)
            if let trace = CTFontCreatePathForGlyph(police, glyphes[0], &pose) {
                liste.append(Lettre(trace: Path(trace), centre: x + largeur / 2, danse: CGFloat((i * 7 + 3) % 5 - 2)))
            }
            x += largeur
        }
        return (liste, x)
    }

    var body: some View {
        let l = lettres
        let s = taille
        let contour = max(3, s * 0.09), relief = s * 0.17
        let couches = max(3, Int(relief / 2))
        Canvas { contexte, _ in
            func dessiner(_ dx: CGFloat, _ dy: CGFloat, _ teinte: Color, _ trait: CGFloat) {
                for lettre in l.liste {
                    var c = contexte
                    c.translateBy(x: s * 0.17 + lettre.centre + dx, y: s * 1.12 + lettre.danse * s * 0.012 + dy)
                    c.rotate(by: .degrees(Double(lettre.danse) * 1.5))
                    c.fill(lettre.trace, with: .color(teinte))
                    if trait > 0 {
                        c.stroke(lettre.trace, with: .color(teinte), style: StrokeStyle(lineWidth: trait, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            for k in stride(from: couches, through: 0, by: -1) {
                let part = CGFloat(k) / CGFloat(couches)
                dessiner(-relief * 0.55 * part, relief * part, Style.encre, contour * 1.5)
            }
            if filet && couleur != Style.creme { dessiner(s * 0.012, -s * 0.012, Style.creme, s * 0.03) }
            dessiner(-s * 0.012, s * 0.012, couleur, 0)
        }
        .frame(width: l.largeur + s * 0.34, height: s * 1.42)
        // La place des accents est réservée dans le dessin, pas dans la mise en page.
        .padding(.top, -s * 0.24)
        .accessibilityElement()
        .accessibilityLabel(texte)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// Titre 2, en capitales.
struct Sous: View {
    let texte: String
    let taille: CGFloat
    init(_ texte: String, _ taille: CGFloat) { self.texte = texte; self.taille = taille }
    var body: some View {
        Text(texte.uppercased(with: Locale(identifier: "fr_FR"))).font(Style.titre(taille)).tracking(taille * 0.02)
    }
}

/// En-tête des fenêtres : un titre et « Fermer ».
struct EnTete: View {
    let titre: String
    var clair = false
    let fermer: () -> Void
    var body: some View {
        HStack {
            Sous(titre, 25).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 10)
            Button(action: fermer) {
                Sous("Fermer", 19).foregroundStyle(clair ? Style.accent : Style.blanc)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

extension View {
    /// Encadré à l'encre, comme une case de bande dessinée.
    func carte(_ fond: Color = Style.blanc, rayon: CGFloat = 15) -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading)
            .padding(15)
            .background(fond, in: RoundedRectangle(cornerRadius: rayon))
            .overlay { RoundedRectangle(cornerRadius: rayon).stroke(Style.encre, lineWidth: 3.5) }
    }

    func champ() -> some View {
        self.padding(12)
            .background(Style.blanc, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 2.5) }
    }
}

struct BoutonPrincipal: ButtonStyle {
    var discret = false
    func makeBody(configuration: Configuration) -> some View {
        CorpsDeBouton(configuration: configuration, texte: discret ? Style.encre : Style.blanc,
                      fond: discret ? Style.blanc : Style.accent, bord: Style.encre)
    }
}

struct BoutonSecondaire: ButtonStyle {
    /// Sur fond noir : bouton noir cerclé de crème.
    var sombre = false
    func makeBody(configuration: Configuration) -> some View {
        CorpsDeBouton(configuration: configuration, texte: sombre ? Style.creme : Style.encre,
                      fond: sombre ? Style.encre : Style.blanc, bord: sombre ? Style.creme : Style.encre)
    }
}

private struct CorpsDeBouton: View {
    let configuration: ButtonStyleConfiguration
    let texte: Color
    let fond: Color
    let bord: Color
    @Environment(\.isEnabled) private var actif

    var body: some View {
        configuration.label
            .font(Style.titre(21))
            .textCase(.uppercase)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(texte)
            .background(fond, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(bord, lineWidth: 3.5) }
            .contentShape(Rectangle())
            .opacity(!actif ? 0.45 : configuration.isPressed ? 0.75 : 1)
    }
}

/// Deux réponses côte à côte. Toucher la réponse choisie l'efface : rien n'est obligatoire.
struct OuiNon: View {
    @Binding var reponse: Bool?
    var body: some View {
        HStack(spacing: 10) { choix("Non", false); choix("Oui", true) }
    }
    private func choix(_ nom: String, _ valeur: Bool) -> some View {
        Button(nom) { reponse = reponse == valeur ? nil : valeur }
            .buttonStyle(BoutonPrincipal(discret: reponse != valeur))
            .accessibilityAddTraits(reponse == valeur ? .isSelected : [])
    }
}

// MARK: - Phopho

enum Occupation: String, CaseIterable {
    case siffle, tapote, selfie, photo, etire, salut, trebuche, danse, glace, echarpe
    case plage, fleur, feuille, chocolat, parapluie, peur, neige, cherche

    var description: String {
        switch self {
        case .siffle: return "Phopho sifflote"
        case .tapote: return "Phopho pianote sur son téléphone"
        case .selfie: return "Phopho se prend en selfie"
        case .photo: return "Phopho prend des photos"
        case .etire: return "Phopho s'étire"
        case .salut: return "Phopho te salue"
        case .trebuche: return "Phopho trébuche"
        case .danse: return "Phopho danse"
        case .glace: return "Phopho mange une glace"
        case .echarpe: return "Phopho brandit une écharpe jaune et verte"
        case .plage: return "Phopho part à la plage avec sa serviette"
        case .fleur: return "Phopho sent une marguerite"
        case .feuille: return "Phopho agite une feuille d'érable"
        case .chocolat: return "Phopho boit un chocolat chaud"
        case .parapluie: return "Phopho s'abrite sous son parapluie"
        case .peur: return "Phopho a peur de l'orage"
        case .neige: return "Phopho se réchauffe les mains"
        case .cherche: return "Phopho cherche son chemin dans le brouillard"
        }
    }

    /// Celles qui sortent toute l'année.
    private static let habituelles: [Occupation] = [.siffle, .tapote, .selfie, .photo, .etire, .salut, .trebuche, .danse]

    private static func duMoment(_ ciel: Ciel, _ saison: Saison) -> [Occupation] {
        switch ciel {
        case .pluie: return [.parapluie]
        case .orage: return [.peur]
        case .neige: return [.neige]
        case .brouillard: return [.cherche]
        case .soleil, .nuages:
            switch saison {
            case .printemps: return ciel == .soleil ? [.fleur, .glace] : [.fleur]
            case .ete: return [.plage, .glace]
            case .automne: return [.feuille]
            case .hiver: return [.chocolat]
            }
        }
    }

    /// Une animation liée à la météo, une habituelle, et l'écharpe de Nantes les jours de match.
    static func tirage(match: Bool, ciel: Ciel, saison: Saison) -> [Occupation] {
        let moment = duMoment(ciel, saison).shuffled()
        return habituelles.shuffled().enumerated().flatMap { i, o in
            (match ? [.echarpe] : []) + [moment[i % moment.count], o]
        }
    }
}

/// Phopho marche : boucles de 50 images à 25 images par seconde.
/// Il change d'occupation toutes les 8 secondes, ou dès qu'on le touche.
struct Phopho: View {
    let ciel: Ciel
    let saison: Saison
    @Environment(\.accessibilityReduceMotion) private var calme
    @State private var images: [UIImage] = []
    @State private var occupation = Occupation.salut
    @State private var file: [Occupation] = []
    @State private var tour = 0
    @State private var fileFaitePour = ""

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 25.0, paused: calme || images.isEmpty)) { temps in
            if images.isEmpty {
                Color.clear
            } else {
                let i = calme ? 0 : Int(temps.date.timeIntervalSinceReferenceDate * 25) % images.count
                Image(uiImage: images[i]).resizable().scaledToFit()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { tour += 1 }
        .accessibilityElement()
        .accessibilityLabel(occupation.description)
        .accessibilityAddTraits(.isButton)
        .task(id: "\(tour)-\(ciel.rawValue)-\(saison.rawValue)") {
            // Le temps a changé : on refait la file des animations.
            if fileFaitePour != ciel.rawValue + saison.rawValue {
                file = []
                fileFaitePour = ciel.rawValue + saison.rawValue
            }
            while !Task.isCancelled {
                if file.isEmpty { file = Occupation.tirage(match: Matchs.partages.aujourdhui, ciel: ciel, saison: saison) }
                let suivante = file.removeFirst()
                let lues = await Self.charger(suivante)
                guard !Task.isCancelled else { return }
                if !lues.isEmpty {
                    images = lues
                    occupation = suivante
                }
                try? await Task.sleep(nanoseconds: 8_000_000_000)
            }
        }
    }

    nonisolated static func charger(_ o: Occupation) async -> [UIImage] {
        (0..<50).compactMap { i -> UIImage? in
            guard let u = Dessins.url(String(format: "%@-%02d", o.rawValue, i), "png", dossier: "phopho"),
                  let image = UIImage(contentsOfFile: u.path) else { return nil }
            return image.preparingForDisplay() ?? image
        }
    }
}

/// Ouverture animée, 2 secondes. On la passe en touchant l'écran.
struct Ouverture: View {
    let fin: () -> Void
    @State private var player = AVPlayer()

    var body: some View {
        VueLecteur(player: player)
            .background(Color("Noir"))
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture(perform: fin)
            .accessibilityLabel("365 Secondes, une seconde par jour")
            .task {
                guard let url = Dessins.url("lancement", "mp4") else { return fin() }
                player.isMuted = true
                player.replaceCurrentItem(with: AVPlayerItem(url: url))
                player.play()
                try? await Task.sleep(nanoseconds: 2_200_000_000)
                fin()
            }
            .onDisappear { player.pause() }
    }
}
