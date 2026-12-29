import SwiftUI
import UIKit

enum Saison: String {
    case printemps, ete, automne, hiver

    static var actuelle: Saison {
        switch Int(Jour.aujourdhui.suffix(5).replacingOccurrences(of: "-", with: "")) ?? 0 {
        case 320..<621: return .printemps
        case 621..<922: return .ete
        case 922..<1221: return .automne
        default: return .hiver
        }
    }

    /// Couleur du ciel par beau temps.
    var ciel: Color {
        switch self {
        case .printemps: return Color(hexa: 0xF9E3AA)
        case .ete: return Color(hexa: 0xF5CD8C)
        case .automne: return Color(hexa: 0xEFBF80)
        case .hiver: return Color(hexa: 0xDFE3DC)
        }
    }
}

enum Ciel: String {
    case soleil, nuages, pluie, orage, neige, brouillard

    /// Codes météo de l'OMM, ceux d'Open-Meteo.
    init(code: Int) {
        switch code {
        case 0, 1: self = .soleil
        case 2, 3: self = .nuages
        case 45, 48: self = .brouillard
        case 71...77, 85, 86: self = .neige
        case 95...99: self = .orage
        default: self = .pluie
        }
    }

    var nom: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// Le temps qu'il fait, gardé d'une ouverture à l'autre dans la même journée.
@MainActor
final class TempsQuIlFait: ObservableObject {
    static let partage = TempsQuIlFait()
    @Published private(set) var ciel: Ciel
    private(set) var luA: Date?
    private static let cle = "ciel"

    private init() {
        // « 2027-01-31 pluie » ; un autre jour, on repart sur du soleil.
        let mots = (UserDefaults.standard.string(forKey: Self.cle) ?? "").components(separatedBy: " ")
        ciel = mots.count == 2 && mots[0] == Jour.aujourdhui ? Ciel(rawValue: mots[1]) ?? .soleil : .soleil
    }

    func noter(_ nouveau: Ciel) {
        luA = Date()
        ciel = nouveau
        UserDefaults.standard.set("\(Jour.aujourdhui) \(nouveau.rawValue)", forKey: Self.cle)
    }
}

/// Phopho marche devant des paysages qui défilent, au-dessus d'une pellicule de 12 images, une par mois.
struct Promenade: View {
    /// 0 le 1er janvier, 1 le 31 décembre.
    let avancement: Double
    @ObservedObject private var temps = TempsQuIlFait.partage

    var body: some View {
        let saison = Saison.actuelle
        GeometryReader { g in
            let e = g.size.width / 350
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    Paysage(ciel: temps.ciel, saison: saison).frame(width: 350 * e, height: 152 * e)
                    pellicule.frame(width: 350 * e, height: 34 * e)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 4) }
                // Phopho et ce qu'il tient passent devant le cadre.
                Phopho(ciel: temps.ciel, saison: saison)
                    .frame(width: 155.4 * e, height: 172.2 * e)
                    .offset(x: (44 + 252 * avancement - 72) * e, y: -18 * e)
                if temps.ciel == .brouillard {
                    Brume(devant: true).frame(width: 350 * e, height: 152 * e)
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 10, topTrailingRadius: 10).inset(by: 2))
                        .allowsHitTesting(false)
                }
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
                c.fill(Path(roundedRect: r, cornerRadius: 2 * e), with: .color(Color(hexa: 0x6B6157)))
                let part = min(1, max(0, avancement * 12 - Double(i)))
                if part > 0 {
                    let plein = CGRect(x: r.minX, y: r.minY, width: r.width * CGFloat(part), height: r.height)
                    c.fill(Path(roundedRect: plein, cornerRadius: 2 * e), with: .color(Style.accent))
                }
            }
            for i in 0..<30 {
                for y in [2.5, 28.0] {
                    let r = CGRect(x: (9 + CGFloat(i) * 11.35) * e, y: CGFloat(y) * e, width: 5.5 * e, height: 3.5 * e)
                    c.fill(Path(roundedRect: r, cornerRadius: e), with: .color(Style.creme))
                }
            }
        }
        .accessibilityLabel("Année parcourue à \(Int(avancement * 100)) %")
    }
}

/// Outils de dessin communs au paysage et à la brume. Tout est exprimé sur 350 points de large.
private enum Trace {
    static let encre = GraphicsContext.Shading.color(Style.encre)

    static func reste(_ v: Double, _ m: Double) -> Double {
        let r = v.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    /// Un même nombre « au hasard » à chaque image, entre 0 et 1.
    static func hasard(_ i: Int, _ k: Int) -> Double {
        reste(sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453, 1)
    }

    /// Secondes, ramenées à deux heures. L'animation de Phopho suit la même horloge.
    static func secondes(_ d: Date) -> Double { reste(d.timeIntervalSinceReferenceDate, 7200) }
}

struct Paysage: View {
    let ciel: Ciel
    let saison: Saison
    @Environment(\.accessibilityReduceMotion) private var calme
    @State private var images: [String: UIImage] = [:]

    private struct Nuage { let x: Double, y: Double, taille: Double, visage: Bool }

    private var variante: String { ciel == .neige ? "neige" : saison.rawValue }

    private var nuages: [Nuage] {
        switch ciel {
        case .soleil: return [Nuage(x: 60, y: 30, taille: 0.62, visage: false)]
        case .nuages: return [Nuage(x: 50, y: 34, taille: 0.95, visage: true), Nuage(x: 190, y: 17, taille: 0.52, visage: false),
                              Nuage(x: 300, y: 38, taille: 1.05, visage: true)]
        case .pluie: return [Nuage(x: 40, y: 30, taille: 1.05, visage: false), Nuage(x: 170, y: 17, taille: 0.52, visage: false),
                             Nuage(x: 296, y: 32, taille: 1.15, visage: true)]
        case .orage: return [Nuage(x: 44, y: 28, taille: 1.1, visage: false), Nuage(x: 176, y: 17, taille: 0.52, visage: false),
                             Nuage(x: 292, y: 32, taille: 1.2, visage: true)]
        case .neige: return [Nuage(x: 50, y: 28, taille: 0.95, visage: false), Nuage(x: 180, y: 17, taille: 0.52, visage: false),
                             Nuage(x: 292, y: 32, taille: 1.05, visage: true)]
        case .brouillard: return []
        }
    }

    private var couleurDuCiel: Color {
        switch ciel {
        case .soleil: return saison.ciel
        case .nuages: return Color(hexa: 0xDCCFAE)
        case .pluie: return Color(hexa: 0x9DB0B6)
        case .orage: return Color(hexa: 0x77708C)
        case .neige: return Color(hexa: 0xCFDDE2)
        case .brouillard: return Color(hexa: 0xDDD3BD)
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 25.0, paused: calme || images.isEmpty)) { horloge in
            let t = calme ? 1 : Trace.secondes(horloge.date)
            Canvas { contexte, taille in
                contexte.scaleBy(x: taille.width / 350, y: taille.width / 350)
                dessiner(contexte, t)
            }
        }
        .background(couleurDuCiel)
        .overlay { if ciel == .brouillard { Brume(devant: false) } }
        .accessibilityElement()
        .accessibilityLabel("Temps du jour : \(ciel.nom.lowercased())")
        .task(id: "\(ciel.rawValue)-\(variante)") { images = await Self.charger(ciel, variante) }
    }

    private nonisolated static func charger(_ ciel: Ciel, _ variante: String) async -> [String: UIImage] {
        var noms = ["fond-\(variante)", "sol-\(variante)", "ailes", "bateau", "couronne", "visage", "petale"]
        noms += (0..<3).flatMap { ["feuille-\($0)", "nuage-\(ciel.rawValue)-\($0)"] }
        var lues: [String: UIImage] = [:]
        for n in noms {
            guard let u = Dessins.url(n, "png", dossier: "decor"), let i = UIImage(contentsOfFile: u.path) else { continue }
            lues[n] = i.preparingForDisplay() ?? i
        }
        return lues
    }

    /// Pose une image, centrée en (x, y), tournée d'un angle en degrés.
    private func poser(_ c: GraphicsContext, _ nom: String, _ x: Double, _ y: Double, _ l: Double, _ h: Double, angle: Double = 0) {
        guard let image = images[nom] else { return }
        var k = c
        k.translateBy(x: x, y: y)
        if angle != 0 { k.rotate(by: .degrees(angle)) }
        k.draw(Image(uiImage: image), in: CGRect(x: -l / 2, y: -h / 2, width: l, height: h))
    }

    private func dessiner(_ c: GraphicsContext, _ t: Double) {
        if ciel == .soleil {
            poser(c, "couronne", 293, 37, 68.2, 68.2, angle: t * 10)
            poser(c, "visage", 293, 37, 68.2, 68.2)
        }
        for (i, n) in nuages.enumerated() {
            // Les nuages avec un visage restent en place, les autres traversent le ciel.
            let x = n.visage ? n.x + 4 * sin(t + Double(i)) : Trace.reste(n.x - t * 7 + 70, 490) - 70
            // Le centre de l'image est à (+2, -1) du centre du nuage.
            poser(c, "nuage-\(ciel.rawValue)-\(i)", x + 2 * n.taille, n.y - n.taille + 1.5 * sin(t * 1.4 + Double(i)),
                  100 * n.taille, 66 * n.taille)
        }
        if ciel == .orage { eclair(c, Trace.reste(t, 2)) }

        let p = Trace.reste(t * 20, 1400)
        for tour in 0..<2 {
            let x = Double(tour) * 1400 - p
            guard x > -1400, x < 350 else { continue }
            poser(c, "fond-\(variante)", x + 700, 76, 1400, 152)
            poser(c, "ailes", x + 214, 66, 72, 72, angle: Trace.reste(t * 70, 360))
            poser(c, "bateau", x + 562, 93 + 2 * sin(t * 2.4), 64, 68, angle: 4 * sin(t * 2))
        }
        let q = Trace.reste(t * 46, 350)
        for tour in 0..<2 { poser(c, "sol-\(variante)", Double(tour) * 350 - q + 175, 135, 350.5, 34) }

        let tout = Path(CGRect(x: 0, y: 0, width: 350, height: 152))
        switch ciel {
        case .pluie:
            c.fill(tout, with: .color(Color(hexa: 0x2F3D55).opacity(0.16)))
            pluie(c, t)
        case .orage:
            c.fill(tout, with: .color(Color(hexa: 0x2F3D55).opacity(0.28)))
            pluie(c, t)
        case .neige: neige(c, t)
        default: break
        }
        if ciel == .neige { return }
        if saison == .automne {
            for i in 0..<8 {
                let n = Double(i)
                poser(c, "feuille-\(i % 3)", Trace.reste(n * 71.3 - t * 32 + 16 * sin(t * 1.7 + n), 390) - 20,
                      Trace.reste(n * 37.9 + t * 30, 180) - 20, 18, 18, angle: 60 * sin(t * 1.9 + n) + n * 40)
            }
        } else if saison == .printemps && (ciel == .soleil || ciel == .nuages) {
            for i in 0..<9 {
                let n = Double(i)
                poser(c, "petale", Trace.reste(n * 61.3 - t * 24 + 12 * sin(t * 1.5 + n), 390) - 20,
                      Trace.reste(n * 31.9 + t * 22, 170) - 15, 12, 8, angle: 70 * sin(t * 1.6 + n))
            }
        }
    }

    private func eclair(_ c: GraphicsContext, _ u: Double) {
        guard u < 0.34 else { return }
        if u < 0.12 {
            c.fill(Path(CGRect(x: 0, y: 0, width: 350, height: 152)), with: .color(Color(hexa: 0xFFF6D2).opacity(0.65)))
        }
        var p = Path()
        p.addLines([CGPoint(x: 284, y: 58), CGPoint(x: 266, y: 92), CGPoint(x: 281, y: 92), CGPoint(x: 264, y: 132),
                    CGPoint(x: 306, y: 82), CGPoint(x: 290, y: 82), CGPoint(x: 302, y: 58)])
        p.closeSubpath()
        c.fill(p, with: .color(Color(hexa: 0xFFD84A)))
        c.stroke(p, with: Trace.encre, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
    }

    private func pluie(_ c: GraphicsContext, _ t: Double) {
        var p = Path()
        for i in 0..<34 {
            let n = Double(i)
            let x = Trace.reste(n * 61.7 + 13 - t * 70, 380) - 10
            let y = Trace.reste(n * 47.3 + t * 330, 190) - 20
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x - 4, y: y + 14))
        }
        c.stroke(p, with: Trace.encre, style: StrokeStyle(lineWidth: 4.6, lineCap: .round))
        c.stroke(p, with: .color(Color(hexa: 0xCDEAF6)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
    }

    private func neige(_ c: GraphicsContext, _ t: Double) {
        for i in 0..<30 {
            let n = Double(i)
            let r = 2.6 + Double(i % 3) * 0.8
            let x = Trace.reste(n * 53.9 + 7 - t * 14 + 7 * sin(t * 1.6 + n), 370) - 10
            let y = Trace.reste(n * 41.7 + t * 36, 175) - 12
            let flocon = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            c.fill(flocon, with: .color(.white))
            c.stroke(flocon, with: Trace.encre, lineWidth: 1.6)
        }
    }
}

/// Nappes fondues qui dérivent lentement, derrière puis devant Phopho.
struct Brume: View {
    let devant: Bool
    @Environment(\.accessibilityReduceMotion) private var calme

    private static let teintes: [Gradient] = [nappe(0xFBF6EA, 0.95), nappe(0xE9E2D2, 0.9), nappe(0xFFFFFF, 0.8)]

    private static func nappe(_ hexa: UInt32, _ force: Double) -> Gradient {
        let c = Color(hexa: hexa)
        return Gradient(stops: [.init(color: c.opacity(force), location: 0), .init(color: c.opacity(force * 0.62), location: 0.5),
                                .init(color: c.opacity(0), location: 1)])
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 25.0, paused: calme)) { horloge in
            let t = calme ? 1 : Trace.secondes(horloge.date)
            Canvas { contexte, taille in
                contexte.scaleBy(x: taille.width / 350, y: taille.width / 350)
                if !devant {
                    contexte.fill(Path(CGRect(x: 0, y: 0, width: 350, height: 152)), with: .color(Color(hexa: 0xE6DECB).opacity(0.34)))
                } else {
                    contexte.opacity = 0.72
                }
                for i in 0..<(devant ? 9 : 20) { nappe(contexte, devant ? i + 40 : i, t) }
            }
        }
    }

    private func nappe(_ c: GraphicsContext, _ i: Int, _ t: Double) {
        func entre(_ a: Double, _ b: Double, _ k: Int) -> Double { a + (b - a) * Trace.hasard(i, k) }
        let phase = entre(0, 6, 1)
        let vitesse = entre(5, 13, 2) * (devant ? 1.5 : 1)
        let x = Trace.reste(entre(0, 560, 3) - vitesse * t, 560) - 105
        let y = (devant ? entre(104, 150, 4) : entre(26, 146, 4)) + 5 * sin(t * 0.7 + phase)
        let large = entre(48, 105, 5) * (1 + 0.1 * sin(t * 0.5 + phase))
        let haut = entre(17, 34, 6) * (1 + 0.14 * sin(t * 0.6 + phase))
        var k = c
        k.translateBy(x: x, y: y)
        k.scaleBy(x: large, y: haut)
        k.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
               with: .radialGradient(Self.teintes[i % 3], center: .zero, startRadius: 0, endRadius: 1))
    }
}
