import SwiftUI
import UIKit

/// Transitions plein écran, jouées dans une fenêtre au-dessus de tout le reste.
enum Transition {
    case bilan
    case seconde(nouvelle: Bool)

    @MainActor private static var fenetre: UIWindow?

    /// `milieu` est appelé quand l'écran est entièrement couvert : c'est là qu'on change de page.
    @MainActor static func jouer(_ genre: Transition, milieu: @escaping () -> Void) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard fenetre == nil, !UIAccessibility.isReduceMotionEnabled,
              let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            milieu()
            return
        }
        let f = UIWindow(windowScene: scene)
        let hote = UIHostingController(rootView: VueTransition(genre: genre, milieu: milieu) {
            fenetre?.isHidden = true
            fenetre = nil
        })
        hote.view.backgroundColor = .clear
        f.rootViewController = hote
        f.windowLevel = .alert
        f.backgroundColor = .clear
        f.isHidden = false
        fenetre = f
    }
}

private struct VueTransition: View {
    let genre: Transition
    let milieu: () -> Void
    let fin: () -> Void
    @State private var depart = Date()
    @State private var images: [UIImage] = []
    @State private var couvert = false
    @State private var fini = false

    /// Instants, en secondes : couvert, puis début et fin de l'ouverture sur l'accueil.
    private var temps: (couvert: Double, ouvre: Double, fin: Double) {
        if case .bilan = genre { return (0.45, 2.3, 2.8) }
        return (0.5, 1.95, 2.5)
    }

    var body: some View {
        GeometryReader { g in
            TimelineView(.animation) { horloge in
                let t = horloge.date.timeIntervalSince(depart)
                switch genre {
                case .bilan: carton(t, g.size)
                case .seconde(let nouvelle): theatre(t, g.size, nouvelle)
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { if couvert { terminer() } }
        .accessibilityElement()
        .accessibilityLabel("C'est enregistré")
        .task {
            if case .bilan = genre { images = await Phopho.charger(.salut) }
            depart = Date()
            try? await Task.sleep(nanoseconds: UInt64(temps.couvert * 1_000_000_000) + 30_000_000)
            guard !Task.isCancelled else { return }
            couvert = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            milieu()
            try? await Task.sleep(nanoseconds: UInt64((temps.fin - temps.couvert) * 1_000_000_000))
            terminer()
        }
    }

    private func terminer() {
        guard !fini else { return }
        fini = true
        fin()
    }

    // MARK: Le rond qui se ferme et s'ouvre

    private func carton(_ t: Double, _ taille: CGSize) -> some View {
        let e = Double(taille.width) / 390
        let grand = Double(hypot(taille.width, taille.height))
        let centre = CGPoint(x: taille.width / 2, y: taille.height / 2)
        let visage = CGPoint(x: centre.x, y: centre.y - 14 * e)
        return ZStack {
            if t >= 0.45 && t < 2.3 {
                Rayons(tour: t * 17).frame(width: taille.width, height: taille.height)
                Circle().fill(Color(hexa: 0xF3DFAE)).overlay { Circle().stroke(Style.encre, lineWidth: 7 * e) }
                    .frame(width: 300 * e, height: 300 * e)
                    .position(x: centre.x, y: centre.y + 26 * e)
                if !images.isEmpty {
                    Image(uiImage: images[Int(t * 25) % images.count]).resizable()
                        .frame(width: 322 * e, height: 357 * e)
                        .position(x: centre.x + 10 * e, y: centre.y + 1 * e)
                }
                VStack(spacing: -8 * e) {
                    TitreCartoon(texte: "BILAN", taille: 74 * e, couleur: Style.accent)
                    Bandeau(texte: "Dans la boîte !", taille: 38 * e, couleur: Style.jaune)
                }
                .scaleEffect(ressort((t - 0.65) / 0.35))
                .rotationEffect(.degrees(-4))
                .position(x: centre.x, y: centre.y - 232 * e)
            }
            Canvas { c, s in
                let r: Double
                var ou = visage
                if t < 0.45 {
                    let u = doux(t / 0.42)
                    r = grand * (1 - u)
                    let bas = Double(taille.height) * 0.95
                    ou = CGPoint(x: Double(centre.x), y: bas + (Double(visage.y) - bas) * u)
                } else if t < 1.85 { r = grand * doux((t - 0.5) / 0.35) }
                else if t < 2.05 { r = grand + (84 * e - grand) * doux((t - 1.85) / 0.2) }
                else if t < 2.17 { r = 84 * e }
                else if t < 2.3 { r = 84 * e * (1 - doux((t - 2.17) / 0.1)) }
                else { r = grand * doux((t - 2.33) / 0.42) }
                iris(c, s, ou, r, t)
            }
        }
    }

    private func iris(_ c: GraphicsContext, _ s: CGSize, _ centre: CGPoint, _ rayon: Double, _ t: Double) {
        let cadre = Path(CGRect(origin: .zero, size: s).insetBy(dx: -10, dy: -10))
        guard rayon > 2 else { return c.fill(cadre, with: .color(Style.accent)) }
        // Le bord tremble un peu, comme dessiné à la main.
        let image = Double(Int(t * 25))
        func cercle(_ r: Double) -> Path {
            Path { p in
                for k in 0...90 {
                    let a = 2 * Double.pi * Double(k) / 90
                    let q = r + min(1.8, r * 0.008) * sin(7 * a + image * 2.1)
                    let point = CGPoint(x: Double(centre.x) + q * cos(a), y: Double(centre.y) + q * sin(a))
                    if k == 0 { p.move(to: point) } else { p.addLine(to: point) }
                }
                p.closeSubpath()
            }
        }
        var masque = cadre
        masque.addPath(cercle(rayon))
        c.fill(masque, with: .color(Style.accent), style: FillStyle(eoFill: true))
        var anneau = cercle(rayon + min(34, 8 + rayon * 0.2))
        anneau.addPath(cercle(rayon))
        c.fill(anneau, with: .color(Style.vif), style: FillStyle(eoFill: true))
        c.stroke(anneau, with: .color(Style.encre), lineWidth: 5)
    }

    // MARK: Le rideau

    private func theatre(_ t: Double, _ taille: CGSize, _ nouvelle: Bool) -> some View {
        let e = Double(taille.width) / 390
        let centre = CGPoint(x: taille.width / 2, y: taille.height / 2)
        let u = doux(t / 0.46) * (1 - doux((t - 1.98) / 0.5))
        let sortie = 620 * e * doux((t - 1.8) / 0.25)
        let saut = 420 * e * (1 - doux((t - 0.5) / 0.32)) - (t > 0.82 ? 22 * e * abs(sin((t - 0.82) * 8.2)) : 0)
        return ZStack {
            Canvas { c, s in
                if u > 0.01 {
                    rideau(c, s, u, t, e)
                    lambrequin(c, s, min(1, u * 1.3), e)
                }
            }
            if t > 0.5 && t < 2.1 {
                Circle().fill(Color(hexa: 0xF3DFAE)).overlay { Circle().stroke(Style.encre, lineWidth: 7 * e) }
                    .frame(width: 304 * e, height: 304 * e)
                    .position(x: centre.x, y: centre.y + 48 * e + sortie)
                Dessin(nom: "phopho-saut")
                    .frame(width: 287 * e, height: 331 * e)
                    .position(x: centre.x + 2 * e, y: centre.y + 16 * e + saut + sortie)
                VStack(spacing: -10 * e) {
                    TitreCartoon(texte: nouvelle ? "+1" : "HOP !", taille: (nouvelle ? 108 : 74) * e, couleur: Style.jaune)
                    Bandeau(texte: nouvelle ? "Seconde" : "Seconde refaite", taille: 38 * e, couleur: Style.creme)
                }
                .scaleEffect(ressort((t - 0.7) / 0.32))
                .rotationEffect(.degrees(-4))
                .position(x: centre.x, y: centre.y - 212 * e - sortie * 1.2)
            }
        }
    }

    private func rideau(_ c: GraphicsContext, _ s: CGSize, _ u: Double, _ t: Double, _ e: Double) {
        let large = (Double(s.width) / 2 + 10) * u
        let onde = 5 * e * sin(t * 13.75) * (1 - abs(2 * u - 1) * 0.4)
        for cote in [1.0, -1.0] {
            let bord: Double = cote > 0 ? 0 : Double(s.width)
            func x(_ q: Double, _ y: Double) -> Double {
                bord + cote * (large * q + (q > 0 ? onde * sin(y / (170 * e) + q * 2) : 0))
            }
            func pli(_ q: Double) -> Path {
                Path { p in
                    p.move(to: CGPoint(x: x(q, 0), y: -10))
                    for y in stride(from: 0.0, through: Double(s.height) + 40, by: 40) { p.addLine(to: CGPoint(x: x(q, y), y: y)) }
                }
            }
            var tissu = pli(1)
            tissu.addLine(to: CGPoint(x: bord - cote * 12, y: s.height + 40))
            tissu.addLine(to: CGPoint(x: bord - cote * 12, y: -10))
            tissu.closeSubpath()
            c.fill(tissu, with: .color(Style.accent))
            for i in 1..<7 {
                c.stroke(pli(Double(i) / 7), with: .color(i % 2 == 1 ? Color(hexa: 0x8F2419) : Color(hexa: 0xEA6A55).opacity(0.6)),
                         lineWidth: (i % 2 == 1 ? 7 : 4) * e)
            }
            c.stroke(tissu, with: .color(Style.encre), lineWidth: 6 * e)
        }
    }

    private func lambrequin(_ c: GraphicsContext, _ s: CGSize, _ u: Double, _ e: Double) {
        // Assez haut pour passer sous l'encoche.
        let bas = 74 * e
        let y = (bas + 60 * e) * (u - 1)
        let pas = Double(s.width) / 7
        var p = Path()
        p.move(to: CGPoint(x: -10, y: -20 + y))
        p.addLine(to: CGPoint(x: s.width + 10, y: -20 + y))
        p.addLine(to: CGPoint(x: s.width, y: bas + y))
        for i in 0..<7 {
            let d = Double(s.width) - pas * Double(i)
            p.addQuadCurve(to: CGPoint(x: d - pas, y: bas + y), control: CGPoint(x: d - pas / 2, y: bas + 56 * e + y))
        }
        p.closeSubpath()
        c.fill(p, with: .color(Style.moutarde))
        c.stroke(p, with: .color(Style.encre), style: StrokeStyle(lineWidth: 6 * e, lineJoin: .round))
    }

    private func doux(_ v: Double) -> Double {
        let u = max(0, min(1, v))
        return u * u * (3 - 2 * u)
    }

    /// Arrive de zéro, dépasse un peu, puis se pose.
    private func ressort(_ v: Double) -> Double {
        let u = max(0, min(1, v)) - 1
        return max(0.001, 1 + 2.2 * u * u * u + 1.2 * u * u)
    }
}

private struct Bandeau: View {
    let texte: String
    let taille: CGFloat
    let couleur: Color
    var body: some View {
        Sous(texte, taille).foregroundStyle(couleur).lineLimit(1).fixedSize()
            .padding(.horizontal, taille * 0.45).padding(.vertical, taille * 0.1)
            .background(Style.encre)
    }
}

/// Rayons de soleil qui tournent lentement.
struct Rayons: View {
    /// En degrés.
    let tour: Double
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Style.vif))
            let centre = CGPoint(x: s.width / 2, y: s.height * 0.56)
            let r = Double(hypot(s.width, s.height))
            for i in 0..<18 {
                let a = (Double(i) * 20 + tour) * Double.pi / 180
                let b = a + Double.pi / 18
                var p = Path()
                p.move(to: centre)
                p.addLine(to: CGPoint(x: Double(centre.x) + r * cos(a), y: Double(centre.y) + r * sin(a)))
                p.addLine(to: CGPoint(x: Double(centre.x) + r * cos(b), y: Double(centre.y) + r * sin(b)))
                p.closeSubpath()
                c.fill(p, with: .color(Color(hexa: 0xEDA94E)))
            }
        }
    }
}
