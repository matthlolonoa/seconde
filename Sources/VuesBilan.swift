import SwiftUI

struct VueBilan: View {
    let jour: String
    @EnvironmentObject private var carnet: Carnet
    @Environment(\.dismiss) private var fermer
    @State private var brouillon = Bilan()
    @State private var charge = false
    @State private var plus = false
    @State private var echelleOuverte = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    note
                    bloc("Ma journée") {
                        ChoixType(choisies: $brouillon.etiquettes)
                        Text("Une ou deux. La première donne le dessin du calendrier.")
                            .font(Style.corps(15)).foregroundStyle(Style.gris)
                    }
                    if plus {
                        bloc("Avec qui ?") {
                            Etiquettes(proposees: carnet.personnesProposees(), choisies: $brouillon.avec, ajout: "Ajouter un prénom")
                        }
                        bloc("Un petit mot") {
                            TextField("Si tu en as envie…", text: $brouillon.mot, axis: .vertical)
                                .lineLimit(3...10)
                                .champ()
                        }
                        bloc("La chanson du jour") { ChoixChanson(chanson: $brouillon.chanson) }
                    } else {
                        Button("Ajouter plus") { withAnimation { plus = true } }
                            .buttonStyle(BoutonSecondaire())
                    }
                    automatique
                }
                .padding()
            }
            .background(Papier())
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button("Enregistrer") {
                    brouillon.fait = true
                    sauver()
                    fermer()
                }
                .buttonStyle(BoutonPrincipal())
                .padding()
                .background(Style.sable.ignoresSafeArea())
            }
            .navigationTitle(Jour.texte(jour))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { fermer() } }
        }
        .onAppear {
            guard !charge else { return }
            brouillon = carnet.bilan(jour)
            // Déjà rempli : on montre tout.
            plus = !brouillon.avec.isEmpty || !brouillon.mot.isEmpty || brouillon.chanson != nil
            charge = true
        }
        // Fermer sans « Enregistrer » ne perd rien de ce qui a été saisi.
        .onDisappear { sauver() }
        .task { if jour == Jour.aujourdhui { await carnet.completerLieu() } }
    }

    private func sauver() {
        guard charge else { return }
        let b = brouillon
        carnet.modifier(jour) {
            $0.note = b.note
            $0.etiquettes = b.etiquettes
            $0.avec = b.avec
            $0.mot = b.mot
            $0.chanson = b.chanson
            $0.fait = b.fait
        }
        Rappels.programmer(filmes: Bibliotheque.partagee.jours)
    }

    private func bloc<C: View>(_ titre: String, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(titre).font(Style.titre(21))
            contenu()
        }
    }

    /// Échelle verticale, 10 en haut. Une fois la note choisie, elle se replie sur cette ligne.
    private var note: some View {
        bloc("Ta journée, de 1 à 10") {
            if let n = brouillon.note, !echelleOuverte {
                HStack {
                    Spacer()
                    Dessin(nom: "humeur-\(max(1, min(10, n)))").scaledToFit().frame(height: 190)
                    Spacer()
                }
                barreau(n)
                Button("Changer la note") { withAnimation { echelleOuverte = true } }
                    .font(Style.titre(18))
                    .foregroundStyle(Style.accent)
                    .frame(minHeight: 44)
            } else {
                VStack(spacing: 6) {
                    ForEach((1...10).reversed(), id: \.self) { barreau($0) }
                }
            }
        }
    }

    private func barreau(_ n: Int) -> some View {
        let choisi = brouillon.note == n
        let repere = Projet.echelle[n]
        return Button {
            withAnimation {
                // Repliée, la ligne rouvre l'échelle ; ouverte, elle choisit la note et replie.
                let repliee = choisi && !echelleOuverte
                brouillon.note = n
                echelleOuverte = repliee
            }
        } label: {
            HStack(spacing: 12) {
                Text("\(n)").font(Style.affiche(20))
                    .foregroundStyle(Style.encre)
                    .frame(width: 40)
                    .frame(minHeight: 54, maxHeight: .infinity)
                    .background(Style.note(n))
                    .overlay(alignment: .trailing) { Rectangle().fill(Style.encre).frame(width: 2.5) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(repere?.titre ?? "").font(Style.titre(18))
                    Text(repere?.exemple ?? "").font(Style.corps(15)).foregroundStyle(Style.gris)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 7)
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(choisi ? Style.abricot : Style.blanc)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).stroke(Style.encre, lineWidth: choisi ? 3.5 : 2.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choisi ? .isSelected : [])
    }

    private func informations(_ b: Bilan) -> [(String, String)] {
        var t: [(String, String)] = []
        if let pas = b.pas { t.append(("figure.walk", "\(pas.formatted()) pas")) }
        if let m = b.metres { t.append(("map", String(format: "%.1f km", locale: Locale(identifier: "fr_FR"), m / 1000))) }
        if let e = b.etages, e > 0 { t.append(("stairs", e == 1 ? "1 étage" : "\(e) étages")) }
        if let v = b.ville { t.append(("mappin", v)) }
        if let m = b.meteo {
            let degres = b.temperature.map { ", \(Int($0.rounded())) °C" } ?? ""
            t.append(("cloud.sun", m + degres))
        }
        return t
    }

    @ViewBuilder private var automatique: some View {
        let infos = informations(carnet.bilan(jour))
        if !infos.isEmpty {
            bloc("Rempli tout seul") {
                ForEach(infos, id: \.0) { i in
                    Label(i.1, systemImage: i.0).font(Style.corps(16)).foregroundStyle(Style.gris)
                }
            }
        }
    }
}

/// Pastilles à choix multiple, avec ajout libre.
struct Etiquettes: View {
    let proposees: [String]
    @Binding var choisies: [String]
    let ajout: String
    @State private var nouvelle = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Flux(espace: 8) {
                ForEach(proposees + choisies.filter { !proposees.contains($0) }, id: \.self) { e in
                    let oui = choisies.contains(e)
                    Button(e) {
                        if oui { choisies.removeAll { $0 == e } } else { choisies.append(e) }
                    }
                    .buttonStyle(Pastille(choisie: oui, large: false))
                    .accessibilityAddTraits(oui ? .isSelected : [])
                }
            }
            HStack {
                TextField(ajout, text: $nouvelle).submitLabel(.done).onSubmit(ajouter)
                if !nouvelle.isEmpty { Button("Ajouter", action: ajouter).fontWeight(.semibold) }
            }
            .font(Style.corps(16))
            .champ()
        }
    }

    private func ajouter() {
        let n = nouvelle.trimmingCharacters(in: .whitespaces)
        nouvelle = ""
        guard !n.isEmpty else { return }
        // « tournage » et « Tournage » sont la même étiquette.
        let e = proposees.first { $0.compare(n, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame } ?? n
        if !choisies.contains(e) { choisies.append(e) }
    }
}

struct Pastille: ButtonStyle {
    let choisie: Bool
    let large: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Style.titre(18))
            .padding(.horizontal, large ? 0 : 14)
            .frame(maxWidth: large ? .infinity : nil, minHeight: 44)
            .foregroundStyle(choisie ? Style.blanc : Style.encre)
            .background(choisie ? Style.accent : Style.blanc, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 2.5) }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Aligne les pastilles et passe à la ligne quand il n'y a plus de place.
struct Flux: Layout {
    let espace: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let largeur = proposal.width ?? 320
        return CGSize(width: largeur, height: placer(subviews, largeur).hauteur)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let points = placer(subviews, bounds.width).points
        for (vue, p) in zip(subviews, points) {
            vue.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y),
                      proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func placer(_ vues: Subviews, _ largeur: CGFloat) -> (points: [CGPoint], hauteur: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, ligne: CGFloat = 0
        for vue in vues {
            let t = vue.sizeThatFits(ProposedViewSize(width: largeur, height: nil))
            if x > 0, x + t.width > largeur {
                x = 0
                y += ligne + espace
                ligne = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += t.width + espace
            ligne = max(ligne, t.height)
        }
        return (points, y + ligne)
    }
}
