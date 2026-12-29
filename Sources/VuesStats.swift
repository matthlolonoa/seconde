import SwiftUI
import UIKit

struct VueStats: View {
    @EnvironmentObject private var carnet: Carnet
    @EnvironmentObject private var biblio: Bibliotheque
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
        Page(onglet: .stats) {
            VStack(alignment: .leading, spacing: 15) {
                TitreCartoon(texte: "STATS", taille: 48).padding(.bottom, 4)
                if notes.isEmpty {
                    HStack(spacing: 14) {
                        Dessin(nom: "humeur-6").scaledToFit().frame(height: 130)
                        Text("Tes chiffres apparaîtront ici dès ton premier bilan noté.").font(Style.corps(17))
                    }
                    .carte()
                } else {
                    noteMoyenne(notes)
                }
                moyenneDesPas(d)
                joursTravailles(d)
                sport(d)
                alcool(d)
                if !notes.isEmpty { bloc("Mes journées, de 1 à 10") { repartition(notes) } }
                bloc("L'année en couleurs") { anneeEnCouleurs(d) }
                pasParMois(d)
                classement("Note selon la journée", moyennes(d) { $0.etiquettes })
                classement("Note selon la météo", moyennes(d) { $0.meteo.map { [$0] } ?? [] })
                records(d)
                exports(d)
            }
        }
    }

    // MARK: Cartes

    private func noteMoyenne(_ notes: [Int]) -> some View {
        let moyenne = Double(notes.reduce(0, +)) / Double(notes.count)
        let ronde = max(1, min(10, Int(moyenne.rounded())))
        return HStack(spacing: 12) {
            Dessin(nom: "humeur-\(ronde)").scaledToFit().frame(height: 132)
            VStack(alignment: .leading, spacing: 4) {
                Sous("Ma note moyenne", 22).lineLimit(1).minimumScaleFactor(0.7)
                TitreCartoon(texte: dec(moyenne), taille: 48, couleur: Style.note(ronde))
                Text("sur \(pluriel(notes.count, "jour"))").font(Style.corps(16))
            }
        }
        .carte()
    }

    /// Moyenne depuis le 1er janvier. Aujourd'hui n'est pas fini, il ne compte pas encore.
    @ViewBuilder private func moyenneDesPas(_ d: [String: Bilan]) -> some View {
        let pas = d.filter { $0.key < Jour.aujourdhui }.compactMap { $0.value.pas }.filter { $0 > 0 }
        if !pas.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Sous("Mes pas par jour", 22)
                TitreCartoon(texte: entier(pas.reduce(0, +) / pas.count), taille: 44, couleur: Style.moutarde)
                Text("en moyenne depuis le début").font(Style.corps(16))
            }
            .carte(Style.abricot)
        }
    }

    @ViewBuilder private func joursTravailles(_ d: [String: Bilan]) -> some View {
        let montage = d.values.filter { $0.etiquettes.contains(TypeJournee.montage.rawValue) }.count
        let tournage = d.values.filter { $0.etiquettes.contains(TypeJournee.tournage.rawValue) }.count
        let deux = d.values.filter {
            $0.etiquettes.contains(TypeJournee.montage.rawValue) && $0.etiquettes.contains(TypeJournee.tournage.rawValue)
        }.count
        if montage + tournage > 0 {
            VStack(alignment: .leading, spacing: 10) {
                Sous("Jours travaillés", 22)
                // Un jour avec montage et tournage ne compte qu'une fois.
                TitreCartoon(texte: "\(montage + tournage - deux)", taille: 48, couleur: Style.accent)
                HStack(spacing: 22) {
                    metier(.montage, montage)
                    metier(.tournage, tournage)
                }
                if deux > 0 { Text("dont \(pluriel(deux, "jour")) avec les deux").font(Style.corps(16)) }
            }
            .carte()
        }
    }

    private func metier(_ t: TypeJournee, _ n: Int) -> some View {
        HStack(spacing: 9) {
            Dessin(nom: "dessin-\(t.rawValue)").frame(width: 42, height: 42).padding(4)
                .background(t.fond, in: RoundedRectangle(cornerRadius: 9))
                .overlay { RoundedRectangle(cornerRadius: 9).stroke(Style.encre, lineWidth: 3) }
            VStack(alignment: .leading, spacing: 0) {
                Text("\(n)").font(Style.titre(26))
                Text(t.rawValue.lowercased()).font(Style.corps(15))
            }
        }
    }

    @ViewBuilder private func sport(_ d: [String: Bilan]) -> some View {
        let reponses = d.filter { $0.value.sport != nil }
        let seances = reponses.values.filter { $0.sport == true }.count
        if let premier = reponses.keys.min(), let debut = Jour.date(premier), let fin = Jour.date(Jour.aujourdhui) {
            let ecoules = (Jour.calendrier.dateComponents([.day], from: debut, to: fin).day ?? 0) + 1
            jauge("Sport", "dessin-sport", Double(seances) / Double(reponses.count), Color(hexa: 0x5F8FC0),
                  pluriel(seances, "séance"), "\(dec(Double(seances) / max(1, Double(ecoules) / 7))) par semaine")
        }
    }

    @ViewBuilder private func alcool(_ d: [String: Bilan]) -> some View {
        let avec = d.values.filter { $0.alcool == true }.count
        let sans = d.values.filter { $0.alcool == false }.count
        if avec + sans > 0 {
            jauge("Alcool", "dessin-alcool", Double(avec) / Double(avec + sans), Color(hexa: 0xB8364C),
                  "\(pluriel(avec, "jour")) avec", "\(pluriel(sans, "jour")) sans")
        }
    }

    private func jauge(_ titre: String, _ dessin: String, _ part: Double, _ couleur: Color,
                       _ gauche: String, _ droite: String) -> some View {
        HStack(spacing: 14) {
            Dessin(nom: dessin).frame(width: 62, height: 62)
            VStack(alignment: .leading, spacing: 6) {
                Sous(titre, 22)
                barre(part, couleur, 22)
                HStack {
                    Text(gauche)
                    Spacer()
                    Text(droite)
                }
                .font(Style.corps(15))
            }
        }
        .carte()
    }

    private func barre(_ part: Double, _ couleur: Color, _ hauteur: CGFloat) -> some View {
        GeometryReader { g in
            Style.sable
                .overlay(alignment: .leading) {
                    couleur.frame(width: g.size.width * CGFloat(max(0, min(1, part))))
                        .overlay(alignment: .trailing) { Style.encre.frame(width: part > 0 ? 3 : 0) }
                }
        }
        .frame(height: hauteur)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).stroke(Style.encre, lineWidth: 3) }
        .accessibilityHidden(true)
    }

    // MARK: Graphiques

    private func repartition(_ notes: [Int]) -> some View {
        var v: [(String, String, Double, Color)] = []
        for n in 1...10 {
            let jours = notes.filter { $0 == n }.count
            v.append(("\(n)", jours == 0 ? "" : "\(jours)", Double(jours), Style.note(n)))
        }
        return colonnes(v, police: 18)
    }

    @ViewBuilder private func pasParMois(_ d: [String: Bilan]) -> some View {
        let moyennes: [Double] = Mois.duProjet.map { mois in
            let pas = mois.jours.compactMap { d[$0]?.pas }
            return pas.isEmpty ? 0 : Double(pas.reduce(0, +)) / Double(pas.count)
        }
        if moyennes.contains(where: { $0 > 0 }) {
            bloc("Pas par jour, chaque mois") {
                colonnes(moisEnColonnes(moyennes), police: 16)
                Text("en milliers de pas").font(Style.corps(15)).foregroundStyle(Style.gris)
            }
        }
    }

    private func moisEnColonnes(_ moyennes: [Double]) -> [(String, String, Double, Color)] {
        var v: [(String, String, Double, Color)] = []
        for (i, m) in moyennes.enumerated() {
            v.append((String(Mois.noms[i].prefix(1)), m == 0 ? "" : dec(m / 1000), m, Style.accent))
        }
        return v
    }

    /// (nom, valeur écrite, hauteur, couleur)
    private func colonnes(_ v: [(String, String, Double, Color)], police: CGFloat) -> some View {
        let maximum = max(1, v.map(\.2).max() ?? 1)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(v.enumerated()), id: \.offset) { _, c in
                VStack(spacing: 2) {
                    Text(c.1).font(Style.corps(13)).lineLimit(1).minimumScaleFactor(0.6)
                    UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6).fill(c.3)
                        .overlay { UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6).stroke(Style.encre, lineWidth: 2.5) }
                        .frame(height: max(5, 88 * CGFloat(c.2 / maximum)))
                        .opacity(c.2 == 0 ? 0.35 : 1)
                    Sous(c.0, police)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(height: 134, alignment: .bottom)
    }

    private func anneeEnCouleurs(_ d: [String: Bilan]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Canvas { contexte, taille in
                let gauche: CGFloat = 16
                let pas = (taille.width - gauche) / 31
                let haut = taille.height / 12
                for (m, mois) in Mois.duProjet.enumerated() {
                    contexte.draw(Text(String(mois.nom.prefix(1)).uppercased()).font(Style.titre(13)).foregroundColor(Style.encre),
                                  at: CGPoint(x: 5, y: (CGFloat(m) + 0.5) * haut))
                    for (j, jour) in mois.jours.enumerated() {
                        let r = CGRect(x: gauche + CGFloat(j) * pas, y: CGFloat(m) * haut, width: pas - 1.5, height: haut - 1.5)
                        let teinte = d[jour]?.note.map { Style.note($0) } ?? Style.sable
                        contexte.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(teinte))
                    }
                }
            }
            .frame(height: 178)
            .accessibilityElement()
            .accessibilityLabel("Note de chaque jour de l'année, du rouge pour les pires au bleu pour les meilleures")
            HStack(spacing: 3) {
                Sous("1", 16)
                ForEach(1...10, id: \.self) { n in
                    RoundedRectangle(cornerRadius: 2).fill(Style.note(n)).frame(width: 15, height: 11)
                }
                Sous("10", 16)
            }
            .accessibilityHidden(true)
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
                        HStack(alignment: .firstTextBaseline) {
                            Text(v.id).font(Style.corps(16))
                            Text(pluriel(v.jours, "jour")).font(Style.corps(14)).foregroundStyle(Style.gris)
                            Spacer()
                            Text(dec(v.valeur)).font(Style.titre(20))
                        }
                        barre(v.valeur / 10, Style.note(Int(v.valeur.rounded())), 14)
                    }
                }
            }
        }
    }

    // MARK: Records

    @ViewBuilder private func records(_ d: [String: Bilan]) -> some View {
        let liste = Record.calculer(d, filmes: biblio.jours)
        if !liste.isEmpty {
            TitreCartoon(texte: "RECORDS", taille: 44).padding(.top, 14)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                ForEach(Array(liste.enumerated()), id: \.offset) { i, r in
                    VStack(spacing: 3) {
                        Dessin(nom: r.dessin).scaledToFit().frame(height: 58)
                        Sous(r.valeur, 27).foregroundStyle(Style.accent).lineLimit(1).minimumScaleFactor(0.5)
                        Text(r.detail).font(Style.corps(15)).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 138)
                    .padding(9)
                    .background((i / 2 + i) % 2 == 0 ? Style.blanc : Style.abricot, in: RoundedRectangle(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).stroke(Style.encre, lineWidth: 3.5) }
                    .accessibilityElement(children: .combine)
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
                    Button(copie ? "Liens copiés" : "Copier mes liens Spotify (\(liens.count))") {
                        UIPasteboard.general.string = liens.joined(separator: "\n")
                        copie = true
                    }
                    .buttonStyle(BoutonSecondaire())
                }
            }
            .padding(.top, 8)
        }
    }

    private func bloc<C: View>(_ titre: String, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Sous(titre, 22)
            contenu()
        }
        .carte()
    }
}

func dec(_ v: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "fr_FR"), v) }
func pluriel(_ n: Int, _ mot: String) -> String { "\(n) \(mot)\(n > 1 ? "s" : "")" }

struct Record {
    let valeur: String
    let detail: String
    let dessin: String

    static func calculer(_ d: [String: Bilan], filmes: Set<String>) -> [Record] {
        var t: [Record] = []
        let cal = Jour.calendrier

        if let m = d.max(by: { ($0.value.pas ?? 0) < ($1.value.pas ?? 0) }), let pas = m.value.pas, pas > 0 {
            t.append(Record(valeur: entier(pas), detail: "pas, plus grosse marche", dessin: "record-pas"))
        }
        let annee = filmes.filter { $0.hasPrefix("\(Projet.annee)-") }
        let serie = plusLongueSerie(annee.isEmpty ? filmes : annee)
        if serie > 0 { t.append(Record(valeur: pluriel(serie, "jour"), detail: "plus longue série filmée", dessin: "dessin-Tournage")) }

        let dix = d.values.filter { $0.note == 10 }.count
        if dix > 0 { t.append(Record(valeur: "\(dix) fois", detail: "une journée à 10", dessin: "filtre-humeur")) }

        // Cinq notes au minimum pour qu'un mois compte.
        if let m = meilleure(d, minimum: 5, { String($0.prefix(7)) }), let n = Int(m.cle.suffix(2)) {
            t.append(Record(valeur: Mois.noms[n - 1], detail: "meilleur mois : \(dec(m.note))", dessin: "record-etoile"))
        }
        let sobres = Set(d.filter { $0.value.alcool == false }.keys)
        let sobre = plusLongueSerie(sobres)
        if sobre > 1 { t.append(Record(valeur: pluriel(sobre, "jour"), detail: "plus longue série sans alcool", dessin: "record-eau")) }

        let semaine = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
        if let m = meilleure(d, minimum: 2, { cle in
            Jour.date(cle).map { semaine[cal.component(.weekday, from: $0) - 1] } ?? ""
        }) {
            t.append(Record(valeur: m.cle, detail: "ton jour préféré : \(dec(m.note))", dessin: "humeur-9"))
        }

        if let s = semaineSportive(d) {
            t.append(Record(valeur: pluriel(s.seances, "séance"), detail: "semaine la plus sportive, du \(s.lundi)", dessin: "dessin-sport"))
        }
        if let chaud = d.values.compactMap(\.temperature).max() {
            t.append(Record(valeur: "\(Int(chaud.rounded())) °C", detail: "journée la plus chaude", dessin: "dessin-Vacances"))
        }
        let villes = compter(d.values.compactMap(\.ville))
        if let v = villes.first {
            t.append(Record(valeur: pluriel(villes.count, "ville"), detail: "la plus visitée : \(v.nom)", dessin: "dessin-Famille"))
        }
        let chansons = compter(d.values.compactMap { $0.chanson?.titre })
        if let c = chansons.first, c.nombre > 1 {
            t.append(Record(valeur: "\(c.nombre) fois", detail: "la même chanson : \(c.nom)", dessin: "record-musique"))
        }
        let km = Int(d.values.compactMap(\.metres).reduce(0, +) / 1000)
        if km > 0 { t.append(Record(valeur: "\(entier(km)) km", detail: "à pied depuis le début", dessin: "record-route")) }
        return t
    }

    private static func compter(_ noms: [String]) -> [(nom: String, nombre: Int)] {
        Dictionary(noms.map { ($0, 1) }, uniquingKeysWith: +)
            .map { (nom: $0.key, nombre: $0.value) }
            .sorted { $0.nombre == $1.nombre ? $0.nom < $1.nom : $0.nombre > $1.nombre }
    }

    /// Nombre de jours d'affilée le plus élevé.
    static func plusLongueSerie(_ jours: Set<String>) -> Int {
        var meilleure = 0, serie = 0
        var attendu: String?
        for j in jours.sorted() {
            serie = j == attendu ? serie + 1 : 1
            meilleure = max(meilleure, serie)
            attendu = Jour.date(j).flatMap { Jour.calendrier.date(byAdding: .day, value: 1, to: $0) }.map { Jour.cle($0) }
        }
        return meilleure
    }

    private static func meilleure(_ d: [String: Bilan], minimum: Int, _ groupe: (String) -> String) -> (cle: String, note: Double)? {
        var notes: [String: [Int]] = [:]
        for (jour, b) in d {
            if let n = b.note { notes[groupe(jour), default: []].append(n) }
        }
        return notes.filter { $0.value.count >= minimum }
            .map { (cle: $0.key, note: Double($0.value.reduce(0, +)) / Double($0.value.count)) }
            .max { $0.note == $1.note ? $0.cle > $1.cle : $0.note < $1.note }
    }

    /// Semaine du lundi au dimanche.
    private static func semaineSportive(_ d: [String: Bilan]) -> (seances: Int, lundi: String)? {
        var semaines: [String: Int] = [:]
        for (jour, b) in d where b.sport == true {
            guard let date = Jour.date(jour) else { continue }
            let depuisLundi = (Jour.calendrier.component(.weekday, from: date) + 5) % 7
            guard let lundi = Jour.calendrier.date(byAdding: .day, value: -depuisLundi, to: date) else { continue }
            semaines[Jour.cle(lundi), default: 0] += 1
        }
        guard let m = semaines.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }) else { return nil }
        return (seances: m.value, lundi: Jour.texte(m.key).lowercased())
    }
}
