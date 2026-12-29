import UIKit
import SwiftUI

/// Le bilan en trois pages : la note, le résumé, le journal.
struct VueBilan: View {
    let jour: String
    @EnvironmentObject private var carnet: Carnet
    @EnvironmentObject private var navigation: Navigation
    @Environment(\.dismiss) private var fermer
    @State private var brouillon = Bilan()
    @State private var charge = false
    @State private var page = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                EnTete(titre: Jour.texte(jour)) { fermer() }
                pellicule
                TitreCartoon(texte: ["TA JOURNÉE", "EN RÉSUMÉ", "JOURNAL"][page - 1], taille: 31)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            TabView(selection: $page) {
                echelle.tag(1)
                resume.tag(2)
                journal.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 11) {
                if page > 1 {
                    Button("Retour") { aller(page - 1) }.buttonStyle(BoutonSecondaire()).frame(width: 130)
                }
                Button(page < 3 ? "Suivant" : "Enregistrer") { page < 3 ? aller(page + 1) : enregistrer() }
                    .buttonStyle(BoutonPrincipal())
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
        .padding(.top, 6)
        .foregroundStyle(Style.encre)
        .background(Papier())
        .onAppear {
            guard !charge else { return }
            brouillon = carnet.bilan(jour)
            charge = true
        }
        // Fermer sans « Enregistrer » ne perd rien de ce qui a été saisi.
        .onDisappear { sauver() }
        .task { if jour == Jour.aujourdhui { await carnet.completerLieu() } }
    }

    private func aller(_ p: Int) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation { page = p }
    }

    private func enregistrer() {
        brouillon.fait = true
        sauver()
        Transition.jouer(.bilan) { navigation.revenirAccueil() }
    }

    private func sauver() {
        guard charge else { return }
        let b = brouillon
        carnet.modifier(jour) {
            $0.note = b.note
            $0.etiquettes = b.etiquettes
            $0.sport = b.sport
            $0.alcool = b.alcool
            $0.mot = b.mot
            $0.chanson = b.chanson
            $0.fait = b.fait
        }
        Rappels.programmer(filmes: Bibliotheque.partagee.jours)
    }

    /// Trois images de pellicule, une par page.
    private var pellicule: some View {
        Canvas { c, t in
            c.fill(Path(roundedRect: CGRect(origin: .zero, size: t), cornerRadius: 6), with: .color(Style.encre))
            let large = (t.width - 20) / 3
            for i in 0..<3 {
                let r = CGRect(x: 5 + CGFloat(i) * (large + 5), y: 11, width: large, height: 17)
                c.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(i < page ? Style.accent : Color(hexa: 0x6B6157)))
            }
            for i in 0..<24 {
                for y in [4.0, 31.0] {
                    let r = CGRect(x: 8 + CGFloat(i) * (t.width - 23) / 23, y: y, width: 7, height: 4)
                    c.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(Style.creme))
                }
            }
        }
        .frame(height: 39)
        .accessibilityElement()
        .accessibilityLabel("Page \(page) sur 3")
    }

    // MARK: Page 1

    private var echelle: some View {
        VStack(spacing: 6) {
            ForEach((1...10).reversed(), id: \.self) { barreau($0) }
        }
        .frame(maxHeight: 620)
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func barreau(_ n: Int) -> some View {
        let choisi = brouillon.note == n
        let repere = Projet.echelle[n]
        return Button { brouillon.note = choisi ? nil : n } label: {
            HStack(spacing: 12) {
                Text("\(n)").font(Style.titre(29))
                    .foregroundStyle(Style.blanc)
                    .frame(width: 54)
                    .frame(maxHeight: .infinity)
                    .background(Style.note(n))
                    .overlay(alignment: .trailing) { Rectangle().fill(Style.encre).frame(width: 3) }
                VStack(alignment: .leading, spacing: 0) {
                    Sous(repere?.titre ?? "", 19).lineLimit(1).minimumScaleFactor(0.7)
                    Text(repere?.exemple ?? "").font(Style.corps(14)).foregroundStyle(Style.gris)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 6)
            }
            .frame(maxHeight: .infinity)
            .background(choisi ? Style.abricot : Style.blanc)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).stroke(choisi ? Style.accent : Style.encre, lineWidth: choisi ? 5 : 3) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choisi ? .isSelected : [])
    }

    // MARK: Page 2

    private var resume: some View {
        ScrollView {
            VStack(spacing: 18) {
                ChoixType(choisies: $brouillon.etiquettes)
                    .padding(.top, 8)
                Rectangle().fill(Color.clear).frame(height: 3)
                    .overlay {
                        Canvas { c, t in
                            var p = Path()
                            p.move(to: CGPoint(x: 0, y: t.height / 2))
                            p.addLine(to: CGPoint(x: t.width, y: t.height / 2))
                            c.stroke(p, with: .color(Style.encre), style: StrokeStyle(lineWidth: 3, dash: [7, 5]))
                        }
                    }
                question("Du sport ?", "dessin-sport", $brouillon.sport)
                question("De l'alcool ?", "dessin-alcool", $brouillon.alcool)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }

    private func question(_ titre: String, _ dessin: String, _ reponse: Binding<Bool?>) -> some View {
        HStack(spacing: 13) {
            Dessin(nom: dessin).frame(width: 66, height: 66)
            VStack(alignment: .leading, spacing: 6) {
                Sous(titre, 22)
                OuiNon(reponse: reponse)
            }
        }
    }

    // MARK: Page 3

    private var journal: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Sous("Un petit mot", 22)
                TextField("Si tu en as envie…", text: $brouillon.mot, axis: .vertical)
                    .font(Style.corps(17))
                    .lineLimit(7...16)
                    .carte()
                    .padding(.bottom, 12)
                Sous("La chanson du jour", 22)
                ChoixChanson(chanson: $brouillon.chanson).carte()
                Text("Tout est facultatif sur cette page.").font(Style.corps(15)).padding(.top, 4)
                automatique
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func informations(_ b: Bilan) -> [String] {
        var t: [String] = []
        if let v = b.ville { t.append(v) }
        if let m = b.meteo { t.append(m.lowercased() + (b.temperature.map { ", \(Int($0.rounded())) °C" } ?? "")) }
        if let pas = b.pas { t.append("\(entier(pas)) pas") }
        if let m = b.metres { t.append(String(format: "%.1f km", locale: Locale(identifier: "fr_FR"), m / 1000)) }
        return t
    }

    @ViewBuilder private var automatique: some View {
        let infos = informations(carnet.bilan(jour))
        if !infos.isEmpty {
            Text("Noté tout seul : " + infos.joined(separator: " · ")).font(Style.corps(15))
        }
    }
}

/// « 24 310 » avec une espace simple : l'espace fine n'existe pas dans les polices de la charte.
func entier(_ n: Int) -> String {
    n.formatted(.number.locale(Locale(identifier: "fr_FR")))
        .replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
}
