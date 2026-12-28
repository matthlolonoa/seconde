import AVFoundation
import CoreText
import SwiftUI
import UIKit

/// Charte « dessin animé des années 1930 ».
enum Style {
    static let encre = Color(hexa: 0x1D1A1B)
    static let creme = Color(hexa: 0xF7ECD2)
    static let blanc = Color(hexa: 0xFFFAF0)
    static let accent = Color(hexa: 0xC8382A)
    static let moutarde = Color(hexa: 0xE4B23F)
    static let sable = Color(hexa: 0xEFDDB6)
    static let abricot = Color(hexa: 0xF8D9A6)
    static let gris = Color(hexa: 0x6B6157)

    /// Du rouge (journée horrible) au bleu (journée magnifique).
    private static let notes: [UInt32] = [0xAB2F2C, 0xCC5134, 0xDE7A38, 0xE6A040, 0xE3C04C,
                                          0x8FB562, 0x79B786, 0x6FA9D8, 0x3F8CC0, 0x2F6FB0]
    static func note(_ n: Int) -> Color { Color(hexa: notes[max(1, min(10, n)) - 1]) }

    static func affiche(_ taille: CGFloat) -> Font { .custom("LuckiestGuy-Regular", size: taille) }
    static func titre(_ taille: CGFloat) -> Font { .custom("Ranchers-Regular", size: taille) }
    static func corps(_ taille: CGFloat) -> Font { .custom("JosefinSans-Thin", size: taille) }

    /// À appeler une fois, avant le premier affichage.
    static func preparer() {
        for nom in ["LuckiestGuy", "Ranchers", "JosefinSans"] {
            guard let url = Dessins.url(nom, "ttf", dossier: "polices") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        let encre = UIColor(Style.encre)
        let barre = UINavigationBarAppearance()
        barre.configureWithOpaqueBackground()
        barre.backgroundColor = UIColor(Style.creme)
        barre.shadowColor = .clear
        barre.titleTextAttributes = [.font: UIFont(name: "Ranchers-Regular", size: 22) ?? .boldSystemFont(ofSize: 20),
                                     .foregroundColor: encre]
        barre.largeTitleTextAttributes = [.font: UIFont(name: "LuckiestGuy-Regular", size: 38) ?? .boldSystemFont(ofSize: 34),
                                          .foregroundColor: UIColor(Style.accent)]
        UINavigationBar.appearance().standardAppearance = barre
        UINavigationBar.appearance().scrollEdgeAppearance = barre
        UINavigationBar.appearance().compactAppearance = barre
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
    var body: some View {
        Style.creme.overlay { Dessin(nom: "papier", type: "jpg").scaledToFill() }.clipped().ignoresSafeArea()
    }
}

/// Lettrage épais avec contour et relief noirs.
struct TitreCartoon: View {
    let texte: String
    let taille: CGFloat
    var couleur = Style.accent

    var body: some View {
        let contour = max(1.5, taille * 0.055)
        let relief = taille * 0.13
        Text(texte).font(Style.affiche(taille)).foregroundStyle(couleur)
            .background {
                ZStack {
                    ForEach(0..<32, id: \.self) { i in
                        let angle = Double(i % 8) * .pi / 4
                        let r = relief * CGFloat(i / 8) / 3
                        Text(texte).font(Style.affiche(taille)).foregroundStyle(Style.encre)
                            .offset(x: contour * CGFloat(cos(angle)) - r * 0.6, y: contour * CGFloat(sin(angle)) + r)
                    }
                }
                .accessibilityHidden(true)
            }
            .lineLimit(1)
            .fixedSize()
            .padding(.leading, relief * 0.6 + contour)
            .padding(.bottom, relief)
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
        CorpsDeBouton(configuration: configuration, discret: discret)
    }
}

struct BoutonSecondaire: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CorpsDeBouton(configuration: configuration, discret: true)
    }
}

private struct CorpsDeBouton: View {
    let configuration: ButtonStyleConfiguration
    let discret: Bool
    @Environment(\.isEnabled) private var actif

    var body: some View {
        configuration.label
            .font(Style.titre(21))
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(discret ? Style.encre : Style.blanc)
            .background(discret ? Style.blanc : Style.accent, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(Style.encre, lineWidth: 3.5) }
            .contentShape(Rectangle())
            .opacity(!actif ? 0.45 : configuration.isPressed ? 0.75 : 1)
    }
}

// MARK: - Phopho

enum Occupation: String, CaseIterable {
    case siffle, tapote, selfie, photo, etire, salut, trebuche, danse, glace, echarpe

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
        }
    }
}

/// Phopho marche : boucles de 50 images à 25 images par seconde.
/// Il change d'occupation toutes les 8 secondes, ou dès qu'on le touche.
struct Phopho: View {
    @Environment(\.accessibilityReduceMotion) private var calme
    @State private var images: [UIImage] = []
    @State private var occupation = Occupation.salut
    @State private var file: [Occupation] = []
    @State private var tour = 0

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
        .task(id: tour) {
            while !Task.isCancelled {
                if file.isEmpty { file = Occupation.allCases.shuffled() }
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

    private nonisolated static func charger(_ o: Occupation) async -> [UIImage] {
        (0..<50).compactMap { i -> UIImage? in
            guard let u = Dessins.url(String(format: "%@-%02d", o.rawValue, i), "png", dossier: "phopho"),
                  let image = UIImage(contentsOfFile: u.path) else { return nil }
            return image.preparingForDisplay() ?? image
        }
    }
}

/// Le décor : Phopho avance sur une pellicule de 12 images, une par mois.
struct Promenade: View {
    /// 0 le 1er janvier, 1 le 31 décembre.
    let avancement: Double

    var body: some View {
        GeometryReader { g in
            let e = g.size.width / 350
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    Dessin(nom: "paysage", type: "jpg").frame(width: 350 * e, height: 152 * e)
                    pellicule.frame(width: 350 * e, height: 34 * e)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 4) }
                // Les pieds sont à 388 sur 410 dans le dessin.
                Phopho()
                    .frame(width: 155 * e, height: 172 * e)
                    .offset(x: (44 + 252 * avancement - 72) * e, y: -11 * e)
            }
        }
        .aspectRatio(350.0 / 186.0, contentMode: .fit)
    }

    private var pellicule: some View {
        Canvas { c, t in
            c.fill(Path(CGRect(origin: .zero, size: t)), with: .color(Style.encre))
            let e = t.width / 350
            for i in 0..<12 {
                let r = CGRect(x: (9 + CGFloat(i) * 28) * e, y: 8.5 * e, width: 24 * e, height: 17 * e)
                c.fill(Path(roundedRect: r, cornerRadius: 2 * e), with: .color(Style.gris))
                let part = min(1, max(0, avancement * 12 - Double(i)))
                if part > 0 {
                    let plein = CGRect(x: r.minX, y: r.minY, width: r.width * CGFloat(part), height: r.height)
                    c.fill(Path(roundedRect: plein, cornerRadius: 2 * e), with: .color(Color(hexa: 0xD8402F)))
                }
            }
            for i in 0..<30 {
                for y in [2.5, 28.0] {
                    let r = CGRect(x: (6 + CGFloat(i) * 11.4) * e, y: CGFloat(y) * e, width: 5.5 * e, height: 3.5 * e)
                    c.fill(Path(roundedRect: r, cornerRadius: e), with: .color(Style.creme))
                }
            }
        }
        .accessibilityLabel("Année parcourue à \(Int(avancement * 100)) %")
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
                try? await Task.sleep(nanoseconds: 2_300_000_000)
                fin()
            }
            .onDisappear { player.pause() }
    }
}
