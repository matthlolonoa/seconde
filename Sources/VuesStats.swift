import Charts
import SwiftUI
import UIKit

struct VueStats: View {
    @EnvironmentObject private var carnet: Carnet
    @State private var copie = false

    private struct Moyenne: Identifiable {
        let id: String
        let valeur: Double
        let jours: Int
    }

    /// Les bilans de l'année ou, avant le 1er janvier, les essais.
    private var donnees: [String: Bilan] {
        let annee = carnet.bilans.filter { $0.key.hasPrefix("\(Projet.annee)-") }
        return annee.isEmpty ? carnet.bilans.filter { $0.value.fait == true } : annee
    }

    var body: some View {
        let d = donnees
        let notes = d.values.compactMap(\.note)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if notes.isEmpty {
                        Text("Tes graphiques apparaîtront ici dès ton premier bilan noté.")
                            .foregroundStyle(.secondary)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(dec(Double(notes.reduce(0, +)) / Double(notes.count)))
                                .font(.system(size: 64, weight: .bold)).monospacedDigit()
                            Text("de moyenne sur \(notes.count) \(notes.count == 1 ? "jour" : "jours")").foregroundStyle(.secondary)
                        }
                    }
                    bloc("L'année en couleurs") { anneeEnCouleurs(d) }
                    if !notes.isEmpty { bloc("Répartition des notes") { repartition(notes) } }
                    pasParMois(d)
                    classement("Note selon la journée", moyennes(d) { $0.etiquettes })
                    classement("Note selon les personnes", moyennes(d) { $0.avec })
                    classement("Note selon la météo", moyennes(d) { $0.meteo.map { [$0] } ?? [] })
                    records(d)
                    exports(d)
                }
                .padding()
            }
            .navigationTitle("Stats")
        }
    }

    // MARK: Graphiques

    private func anneeEnCouleurs(_ d: [String: Bilan]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Canvas { contexte, taille in
                let gauche: CGFloat = 16
                let pas = (taille.width - gauche) / 31
                let haut = taille.height / 12
                for (m, mois) in Mois.duProjet.enumerated() {
                    contexte.draw(Text(String(mois.nom.prefix(1)).uppercased()).font(.caption2).foregroundColor(.secondary),
                                  at: CGPoint(x: 5, y: (CGFloat(m) + 0.5) * haut))
                    for (j, jour) in mois.jours.enumerated() {
                        let r = CGRect(x: gauche + CGFloat(j) * pas, y: CGFloat(m) * haut, width: pas - 1.5, height: haut - 1.5)
                        contexte.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(couleur(d[jour]?.note)))
                    }
                }
            }
            .frame(height: 170)
            .accessibilityLabel("Note de chaque jour de l'année, plus la couleur est vive, meilleure est la journée")
            HStack(spacing: 3) {
                Text("1")
                ForEach(1...10, id: \.self) { n in
                    RoundedRectangle(cornerRadius: 2).fill(couleur(n)).frame(width: 14, height: 10)
                }
                Text("10")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func couleur(_ note: Int?) -> Color {
        guard let note else { return .white.opacity(0.06) }
        return Style.accent.opacity(0.19 + 0.09 * Double(note - 1))
    }

    private func repartition(_ notes: [Int]) -> some View {
        Chart(1...10, id: \.self) { n in
            BarMark(x: .value("Note", "\(n)"), y: .value("Jours", notes.filter { $0 == n }.count))
                .foregroundStyle(Style.accent)
        }
        .chartXScale(domain: (1...10).map { "\($0)" })
        .frame(height: 150)
    }

    @ViewBuilder private func pasParMois(_ d: [String: Bilan]) -> some View {
        let noms = ["Jan", "Fév", "Mar", "Avr", "Mai", "Jun", "Jul", "Aoû", "Sep", "Oct", "Nov", "Déc"]
        let valeurs: [Moyenne] = Mois.duProjet.enumerated().compactMap { i, mois in
            let pas = mois.jours.compactMap { d[$0]?.pas }
            guard !pas.isEmpty else { return nil }
            return Moyenne(id: noms[i], valeur: Double(pas.reduce(0, +)) / Double(pas.count), jours: pas.count)
        }
        if !valeurs.isEmpty {
            bloc("Pas par jour, en moyenne") {
                Chart(valeurs) { v in
                    BarMark(x: .value("Mois", v.id), y: .value("Pas", v.valeur)).foregroundStyle(Style.accent)
                }
                .chartXScale(domain: noms)
                .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.system(size: 9)) } }
                .frame(height: 170)
            }
        }
    }

    /// Trois jours au minimum, pour ne pas tirer de conclusion d'un seul.
    private func moyennes(_ d: [String: Bilan], _ cles: (Bilan) -> [String]) -> [Moyenne] {
        var notes: [String: [Int]] = [:]
        for b in d.values {
            guard let n = b.note else { continue }
            for c in cles(b) { notes[c, default: []].append(n) }
        }
        return notes.filter { $0.value.count >= 3 }
            .map { Moyenne(id: $0.key, valeur: Double($0.value.reduce(0, +)) / Double($0.value.count), jours: $0.value.count) }
            .sorted { $0.valeur == $1.valeur ? $0.id < $1.id : $0.valeur > $1.valeur }
    }

    @ViewBuilder private func classement(_ titre: String, _ valeurs: [Moyenne]) -> some View {
        if !valeurs.isEmpty {
            bloc(titre) {
                ForEach(valeurs.prefix(8)) { v in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(v.id)
                            Text("\(v.jours) jours").foregroundStyle(.secondary)
                            Spacer()
                            Text(dec(v.valeur)).fontWeight(.semibold).monospacedDigit()
                        }
                        .font(.subheadline)
                        ProgressView(value: v.valeur, total: 10)
                    }
                }
            }
        }
    }

    private func lignesRecords(_ d: [String: Bilan]) -> [(String, String)] {
        var t: [(String, String)] = []
        if let m = d.max(by: { ($0.value.pas ?? 0) < ($1.value.pas ?? 0) }), let pas = m.value.pas, pas > 0 {
            t.append(("Plus grosse marche", "\(pas.formatted()) pas, \(Jour.texte(m.key).lowercased())"))
        }
        let km = Int(d.values.compactMap(\.metres).reduce(0, +) / 1000)
        if km > 0 { t.append(("Distance totale", "\(km.formatted()) km")) }
        let villes = Set(d.values.compactMap(\.ville)).count
        if villes > 0 { t.append(("Villes différentes", "\(villes)")) }
        var delais: [Int] = []
        for b in d.values {
            if let n = b.minuteNotif, let p = b.minutePrise, p >= n { delais.append(p - n) }
        }
        delais.sort()
        if !delais.isEmpty { t.append(("Délai habituel pour filmer", "\(delais[delais.count / 2]) min")) }
        return t
    }

    @ViewBuilder private func records(_ d: [String: Bilan]) -> some View {
        let lignes = lignesRecords(d)
        if !lignes.isEmpty {
            bloc("Records") {
                ForEach(lignes, id: \.0) { l in
                    HStack(alignment: .firstTextBaseline) {
                        Text(l.0).foregroundStyle(.secondary)
                        Spacer()
                        Text(l.1).multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    @ViewBuilder private func exports(_ d: [String: Bilan]) -> some View {
        if FileManager.default.fileExists(atPath: carnet.tableur.path) {
            let liens = d.sorted { $0.key < $1.key }.compactMap { $0.value.chanson?.spotify }
            bloc("Récupérer mes données") {
                ShareLink(item: carnet.tableur) { Text("Tableau pour Excel") }.buttonStyle(BoutonSecondaire())
                ShareLink(item: carnet.journal) { Text("Journal à relire") }.buttonStyle(BoutonSecondaire())
                if !liens.isEmpty {
                    Button(copie ? "Liens copiés" : "Copier mes \(liens.count) liens Spotify") {
                        UIPasteboard.general.string = liens.joined(separator: "\n")
                        copie = true
                    }
                    .buttonStyle(BoutonSecondaire())
                }
            }
        }
    }

    private func bloc<C: View>(_ titre: String, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(titre).font(.headline)
            contenu()
        }
    }

    private func dec(_ v: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "fr_FR"), v) }
}
