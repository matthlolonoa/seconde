import SwiftUI

/// Les six étiquettes. La première choisie décide de l'illustration du calendrier.
enum TypeJournee: String, CaseIterable, Identifiable {
    case montage = "Montage", tournage = "Tournage", repos = "Repos"
    case vacances = "Vacances", famille = "Famille", sortie = "Sortie"
    var id: String { rawValue }

    /// Dessins sur une grille de 40 × 50. r = rectangle, c = cercle, p = polygone, puis la couleur.
    var dessin: String {
        switch self {
        case .tournage: return "r 0 0 40 50 2e4057;r 0 41 40 9 1f2d3e;p 16 30 19 30 12 46 9 46 d8d3c5;p 18 30 21 30 21 47 18 47 d8d3c5;p 20 30 23 30 31 46 28 46 d8d3c5;r 13 15 9 3 d8d3c5;r 10 18 18 12 f2efe6;p 28 22 34 19 34 29 28 26 d8d3c5;c 14 22 1.8 ff5a45"
        case .montage: return "r 0 0 40 50 3b3560;r 0 42 40 8 2a2546;r 18 34 4 6 b9b4d6;r 12 39 16 3 b9b4d6;r 5 15 30 20 15131f;r 7 17 26 9 6fb3c9;r 7 28 10 2 ff7a52;r 18 28 15 2 ffd27a;r 7 31 17 2 7bd0a0"
        case .repos: return "r 0 0 40 50 4a5a7a;r 0 43 40 7 39465f;c 30 14 5 ffe9b8;c 32.5 12.5 4.5 4a5a7a;r 6 26 28 12 d98b6a;r 5 34 30 8 c47556;r 3 30 5 14 b5664a;r 32 30 5 14 b5664a"
        case .vacances: return "r 0 0 40 50 3f93b8;c 31 13 5 ffe08a;r 0 26 40 10 1f6f96;r 0 35 40 15 eac98f;r 14.3 20 1.4 24 ffffff;p 4 28 8 21 15 18 22 21 26 28 f2604c;p 11.5 28 13 18.7 17 18.7 18.5 28 fff3e2"
        case .sortie: return "r 0 0 40 50 3a2352;c 6 17 1.7 ffd27a;c 15 20 1.7 ffd27a;c 25 20 1.7 ffd27a;c 34 17 1.7 ffd27a;p 8 27 18 27 15.5 37 10.5 37 ff9a6b;r 12.3 37 1.4 7 e8dff0;r 9.5 43.5 7 1.4 e8dff0;p 22 27 32 27 29.5 37 24.5 37 f2d16b;r 26.3 37 1.4 7 e8dff0;r 23.5 43.5 7 1.4 e8dff0"
        case .famille: return "r 0 0 40 50 55859c;r 0 41 40 9 5c8a52;r 10 26 20 17 f3e2c4;p 6 27 20 15 34 27 c4553f;r 17 33 6 10 7a4a35;r 11.5 29.5 4 4 ffb84d;r 24.5 29.5 4 4 ffb84d"
        }
    }

    static func de(_ nom: String?) -> TypeJournee? { nom.flatMap { TypeJournee(rawValue: $0) } }
}

struct Illustration: View {
    let type: TypeJournee

    var body: some View {
        Canvas { contexte, taille in
            let e = max(taille.width / 40, taille.height / 50)
            contexte.translateBy(x: (taille.width - 40 * e) / 2, y: (taille.height - 50 * e) / 2)
            contexte.scaleBy(x: e, y: e)
            for forme in type.dessin.split(separator: ";") {
                let mots = forme.split(separator: " ")
                guard let genre = mots.first, let hexa = mots.last else { continue }
                let v = mots.dropFirst().dropLast().compactMap { Double(String($0)) }.map { CGFloat($0) }
                var trace = Path()
                switch genre {
                case "r" where v.count == 4:
                    trace.addRect(CGRect(x: v[0], y: v[1], width: v[2], height: v[3]))
                case "c" where v.count == 3:
                    trace.addEllipse(in: CGRect(x: v[0] - v[2], y: v[1] - v[2], width: v[2] * 2, height: v[2] * 2))
                case "p" where v.count >= 6:
                    trace.move(to: CGPoint(x: v[0], y: v[1]))
                    for i in stride(from: 2, to: v.count - 1, by: 2) { trace.addLine(to: CGPoint(x: v[i], y: v[i + 1])) }
                    trace.closeSubpath()
                default: continue
                }
                contexte.fill(trace, with: .color(couleur(String(hexa))))
            }
        }
    }

    private func couleur(_ hexa: String) -> Color {
        let n = UInt32(hexa, radix: 16) ?? 0
        return Color(red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, blue: Double(n & 255) / 255)
    }
}

/// Une ou deux étiquettes par jour. La première, marquée « 1 », donne le dessin du calendrier.
struct ChoixType: View {
    @Binding var choisies: [String]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
            ForEach(TypeJournee.allCases) { t in
                let rang = choisies.firstIndex(of: t.rawValue)
                Button { toucher(t.rawValue) } label: {
                    VStack(spacing: 6) {
                        Illustration(type: t)
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(rang == nil ? Color.clear : Style.accent, lineWidth: 3)
                            }
                            .overlay(alignment: .topTrailing) {
                                if let rang, choisies.count > 1 {
                                    Text("\(rang + 1)").font(.caption.weight(.bold)).foregroundStyle(.black)
                                        .frame(width: 22, height: 22).background(Style.accent, in: Circle()).padding(6)
                                }
                            }
                        Text(t.rawValue).font(.subheadline.weight(rang == nil ? .regular : .semibold))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(rang == nil ? [] : .isSelected)
            }
        }
    }

    private func toucher(_ e: String) {
        if let i = choisies.firstIndex(of: e) {
            choisies.remove(at: i)
        } else {
            // Une troisième remplace la deuxième : la principale ne change pas par erreur.
            if choisies.count == 2 { choisies.removeLast() }
            choisies.append(e)
        }
    }
}
