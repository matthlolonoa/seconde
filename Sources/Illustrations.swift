import SwiftUI

/// Les six étiquettes. La première choisie décide du dessin du calendrier.
enum TypeJournee: String, CaseIterable, Identifiable {
    case montage = "Montage", tournage = "Tournage", repos = "Repos"
    case vacances = "Vacances", famille = "Famille", sortie = "Sortie"
    var id: String { rawValue }

    static func de(_ nom: String?) -> TypeJournee? { nom.flatMap { TypeJournee(rawValue: $0) } }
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
                        Dessin(nom: "etiquette-\(t.rawValue)")
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(rang == nil ? Style.encre : Style.accent, lineWidth: rang == nil ? 3 : 6)
                            }
                            .overlay(alignment: .topTrailing) {
                                if let rang {
                                    Text("\(rang + 1)").font(Style.affiche(15)).foregroundStyle(Style.blanc)
                                        .frame(width: 26, height: 26).background(Style.accent, in: Circle())
                                        .overlay { Circle().stroke(Style.encre, lineWidth: 2.5) }
                                        .padding(5)
                                }
                            }
                        Text(t.rawValue).font(Style.titre(19)).foregroundStyle(rang == nil ? Style.encre : Style.accent)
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
