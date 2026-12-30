import SwiftUI

/// Les six étiquettes. La première choisie décide du dessin du calendrier.
/// Couleurs chaudes pour le travail, bleues pour le reste.
enum TypeJournee: String, CaseIterable, Identifiable {
    case montage = "Montage", tournage = "Tournage", travail = "Travail"
    case repos = "Repos", vacances = "Vacances", famille = "Famille"
    var id: String { rawValue }

    static let travailles: [TypeJournee] = [.montage, .tournage, .travail]
    static let chill: [TypeJournee] = [.repos, .vacances, .famille]

    var fond: Color {
        switch self {
        case .montage: return Color(hexa: 0xF2AD3D)
        case .tournage: return Color(hexa: 0xE5752F)
        case .travail: return Color(hexa: 0xCF4030)
        case .repos: return Color(hexa: 0x46609F)
        case .vacances: return Color(hexa: 0x5B9BD5)
        case .famille: return Color(hexa: 0xA3CDEA)
        }
    }

    /// Ignore les étiquettes des essais qui n'existent plus.
    static func premiere(_ noms: [String]) -> TypeJournee? { noms.lazy.compactMap { TypeJournee(rawValue: $0) }.first }
}

/// Une ou deux étiquettes par jour. La première, marquée « 1 », donne le dessin du calendrier.
struct ChoixType: View {
    @Binding var choisies: [String]

    var body: some View {
        let connues = choisies.filter { TypeJournee(rawValue: $0) != nil }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
            ForEach(TypeJournee.allCases) { t in
                let rang = connues.firstIndex(of: t.rawValue)
                Button { toucher(t.rawValue) } label: {
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 13).fill(t.fond)
                            .frame(minHeight: 70, maxHeight: 100)
                            .overlay { Dessin(nom: "dessin-\(t.rawValue)").scaledToFit().padding(9) }
                            .overlay {
                                if rang != nil { RoundedRectangle(cornerRadius: 13).strokeBorder(Style.blanc, lineWidth: 7.5) }
                                RoundedRectangle(cornerRadius: 13).stroke(Style.encre, lineWidth: 3.5)
                            }
                            .overlay(alignment: .topTrailing) {
                                if let rang, connues.count > 1 {
                                    Text("\(rang + 1)").font(Style.titre(17)).foregroundStyle(Style.blanc)
                                        .frame(width: 25, height: 25).background(Style.accent, in: Circle())
                                        .overlay { Circle().stroke(Style.encre, lineWidth: 2.5) }
                                        .offset(x: 6, y: -6)
                                }
                            }
                        Sous(t.rawValue, 19).foregroundStyle(rang == nil ? Style.encre : Style.blanc)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(rang == nil ? [] : .isSelected)
            }
        }
    }

    private func toucher(_ e: String) {
        choisies.removeAll { TypeJournee(rawValue: $0) == nil }
        if let i = choisies.firstIndex(of: e) {
            choisies.remove(at: i)
        } else {
            // Une troisième remplace la deuxième : la principale ne change pas par erreur.
            if choisies.count == 2 { choisies.removeLast() }
            choisies.append(e)
        }
    }
}
