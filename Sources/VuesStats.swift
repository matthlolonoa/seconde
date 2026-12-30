import SwiftUI
import UIKit

struct VueStats: View {
    @EnvironmentObject private var carnet: Carnet
    @EnvironmentObject private var biblio: Bibliotheque

    @AppStorage(Objectif.clePas) private var objectifPas = Objectif.pas
    @AppStorage(Objectif.cleSeances) private var objectifSeances = Objectif.seances

    private struct Moyenne: Identifiable {
        let id: String
        let valeur: Double
        let jours: Int
    }

    /// Les bilans de l'année ou, avant le 1er janvier, les essais.
    private var donnees: [String: Bilan] {
        Projet.commence ? carnet.bilans.filter { $0.key.hasPrefix("\(Projet.annee)-") }
            : carnet.bilans.filter { $0.value.fait == true }
    }

    var body: some View {
        let d = donnees
        let notes = d.values.compactMap(\.note)
        Page(onglet: .stats) {
            // Un groupe par sujet, séparés par un espace plus large.
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 15) {
                    TitreCartoon(texte: "STATS", taille: 48).padding(.bottom, 4)
                    if !notes.isEmpty {
                        noteMoyenne(notes)
                        bloc("Mes journées, de 1 à 10") { repartition(notes) }
                    }
                    bloc("L'année en couleurs") { anneeEnCouleurs(d) }
                    classement("Note selon la journée", moyennes(d) { $0.etiquettes })
                    classement("Note selon la météo", moyennes(d) { $0.meteo.map { [$0] } ?? [] })
                }
                travailEtRepos(d)
                VStack(alignment: .leading, spacing: 15) {
                    moyenneDesPas(d)
                    pasRestants(d)
                    pasParMois(d)
                }
                VStack(alignment: .leading, spacing: 15) {
                    sport(d)
                    seancesRestantes
                }
                alcool(d)
                VStack(alignment: .leading, spacing: 15) { records(d) }
            }
        }
        // Tant que la page est ouverte, les pas du jour avancent.
        .task {
            while !Task.isCancelled {
                await carnet.completerPas()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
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
        .carte(Style.peche)
    }

    /// Pas des jours terminés. Un jour sans relevé ne compte ni en bien ni en mal.
    private func pasPasses(_ d: [String: Bilan]) -> [Int] {
        d.filter { $0.key < Jour.aujourdhui }.compactMap { $0.value.pas }.filter { $0 > 0 }
    }

    private var pasDuJour: Int { carnet.bilan(Jour.aujourdhui).pas ?? 0 }

    /// Moyenne des jours terminés ; le tout premier jour, les pas en cours.
    private func moyenneDesPas(_ d: [String: Bilan]) -> some View {
        let pas = pasPasses(d)
        return VStack(alignment: .leading, spacing: 7) {
            Sous("Mes pas par jour", 22)
            TitreCartoon(texte: entier(pas.isEmpty ? pasDuJour : pas.reduce(0, +) / pas.count), taille: 44, couleur: Style.moutarde)
            Text(pas.isEmpty ? "aujourd'hui" : "en moyenne depuis le début").font(Style.corps(16))
        }
        .carte(Style.peche)
        .accessibilityElement(children: .combine)
    }

    /// Ce qu'il reste à marcher aujourd'hui pour que la moyenne de l'année tienne l'objectif :
    /// 12 000 pas hier laissent 8 000 pas à faire aujourd'hui.
    private func pasRestants(_ d: [String: Bilan]) -> some View {
        let passes = pasPasses(d)
        let duJour = objectifPas * (passes.count + 1) - passes.reduce(0, +)
        let reste = duJour - pasDuJour
        return VStack(alignment: .leading, spacing: 7) {
            Sous("Objectif : \(entier(objectifPas)) pas", 22).lineLimit(1).minimumScaleFactor(0.7)
            if reste > 0 {
                TitreCartoon(texte: entier(reste), taille: 44, couleur: Style.accent)
                Text("pas à faire aujourd'hui pour rester dans ton objectif annuel").font(Style.corps(16))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Sous("Objectif atteint !", 32).foregroundStyle(Style.accent).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(entier(-reste)) pas d'avance sur ton objectif annuel").font(Style.corps(16))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 9) {
                barre(reste > 0 ? Double(pasDuJour) / Double(max(1, duJour)) : 1, Style.accent, 26)
                Dessin(nom: "dessin-objectif").frame(width: 48, height: 48)
            }
        }
        .carte(Style.peche)
        .accessibilityElement(children: .combine)
    }

    /// Un jour avec du montage, du tournage ou du travail est travaillé, même s'il a aussi une étiquette de repos.
    private func travailEtRepos(_ d: [String: Bilan]) -> some View {
        func avec(_ b: Bilan, _ types: [TypeJournee]) -> Bool { types.contains { b.etiquettes.contains($0.rawValue) } }
        let travailles = d.values.filter { avec($0, TypeJournee.travailles) }
        let libres = d.values.filter { avec($0, TypeJournee.chill) && !avec($0, TypeJournee.travailles) }
        return HStack(alignment: .top, spacing: 12) {
            jours("Jours\ntravaillés", travailles, TypeJournee.travailles, Style.accent)
            jours("Jours\nchill", libres, TypeJournee.chill, TypeJournee.repos.fond)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func jours(_ titre: String, _ bilans: [Bilan], _ types: [TypeJournee], _ couleur: Color) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Sous(titre, 21).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            TitreCartoon(texte: "\(bilans.count)", taille: 42, couleur: couleur)
            ForEach(types) { t in
                HStack(spacing: 9) {
                    vignette(t, 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(bilans.filter { $0.etiquettes.contains(t.rawValue) }.count)").font(Style.titre(23))
                        Text(t.rawValue.lowercased()).font(Style.corps(14)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .carte(Style.peche)
    }

    private func vignette(_ t: TypeJournee, _ cote: CGFloat) -> some View {
        Dessin(nom: "dessin-\(t.rawValue)").frame(width: cote, height: cote).padding(3)
            .background(t.fond, in: RoundedRectangle(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).stroke(Style.encre, lineWidth: 3) }
    }

    @ViewBuilder private func sport(_ d: [String: Bilan]) -> some View {
        let reponses = d.filter { $0.value.sport != nil }
        let avec = reponses.values.filter { $0.sport == true }.count
        if let premier = reponses.keys.min(), let debut = Jour.date(premier), let fin = Jour.date(Jour.aujourdhui) {
            let ecoules = (Jour.calendrier.dateComponents([.day], from: debut, to: fin).day ?? 0) + 1
            // Moins d'une semaine de recul : on ne gonfle pas le rythme.
            let rythme = Double(avec) / max(1, Double(ecoules) / 7)
            jauge("Sport", Double(avec) / Double(reponses.count), Color(hexa: 0x5F8FC0),
                  pluriel(avec, "séance"), "\(dec(rythme)) par semaine")
        }
    }

    /// Du lundi au dimanche, y compris les derniers jours de décembre pour la première semaine.
    private var seancesRestantes: some View {
        let faites = Jour.semaine(Jour.aujourdhui).filter { carnet.bilan($0).sport == true }.count
        let reste = objectifSeances - faites
        let cote: CGFloat = objectifSeances <= 4 ? 56 : 28
        let dernierJour = Jour.semaine(Jour.aujourdhui).last == Jour.aujourdhui
        return VStack(spacing: 9) {
            Sous("Objectif : \(pluriel(objectifSeances, "séance"))", 22)
            HStack(spacing: objectifSeances <= 4 ? 10 : 5) {
                ForEach(0..<objectifSeances, id: \.self) { i in
                    Dessin(nom: i < faites ? "dessin-sport" : "dessin-sans-sport").frame(width: cote, height: cote).padding(4)
                        .background(Color(hexa: i < faites ? 0xF0B45A : 0xD9D0BD), in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).stroke(Style.encre, lineWidth: 3) }
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 1) {
                Sous(reste > 0 ? "Encore \(pluriel(reste, "séance"))" : "Objectif atteint !", 23).foregroundStyle(Style.accent)
                Text(reste > 0 ? (dernierJour ? "d'ici ce soir" : "d'ici dimanche soir") : "\(pluriel(faites, "séance")) cette semaine")
                    .font(Style.corps(16))
            }
        }
        .frame(maxWidth: .infinity)
        .carte(Style.peche)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func alcool(_ d: [String: Bilan]) -> some View {
        let avec = d.values.filter { $0.alcool == true }.count
        let sans = d.values.filter { $0.alcool == false }.count
        if avec + sans > 0 {
            jauge("Alcool", Double(avec) / Double(avec + sans), Color(hexa: 0xE0A02C),
                  "\(pluriel(avec, "jour")) avec", "\(pluriel(sans, "jour")) sans")
        }
    }

    private func jauge(_ titre: String, _ part: Double, _ couleur: Color, _ gauche: String, _ droite: String) -> some View {
        HStack(spacing: 14) {
            Dessin(nom: "dessin-\(titre.lowercased())").frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 6) {
                Sous(titre, 22)
                barre(part, couleur, 26)
                HStack {
                    Text(gauche)
                    Spacer(minLength: 6)
                    Text(droite)
                }
                .font(Style.corps(15)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .carte(Style.peche)
        .accessibilityElement(children: .combine)
    }

    private func barre(_ part: Double, _ couleur: Color, _ hauteur: CGFloat, vide: Color = Style.sable) -> some View {
        GeometryReader { g in
            vide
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
                        let teinte = d[jour]?.note.map { Style.note($0) } ?? Color(hexa: 0xEBC992)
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
            TitreCartoon(texte: "RECORDS", taille: 44)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                ForEach(Array(liste.enumerated()), id: \.offset) { _, r in
                    VStack(spacing: 3) {
                        Sous(r.titre, 18).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                            .frame(minHeight: 42)
                        Dessin(nom: r.dessin).scaledToFit().frame(height: 66)
                        Sous(r.valeur, 28).foregroundStyle(Style.accent).lineLimit(1).minimumScaleFactor(0.5)
                        Text(r.detail).font(Style.corps(14.5)).foregroundStyle(Style.gris).multilineTextAlignment(.center)
                            .lineLimit(2).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 172)
                    .padding(9)
                    .background(Style.peche, in: RoundedRectangle(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).stroke(Style.encre, lineWidth: 3.5) }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func bloc<C: View>(_ titre: String, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Sous(titre, 22)
            contenu()
        }
        .carte(Style.peche)
    }
}

func dec(_ v: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "fr_FR"), v) }
func pluriel(_ n: Int, _ mot: String) -> String { "\(n) \(mot)\(n > 1 ? "s" : "")" }

struct Record {
    let titre: String
    let valeur: String
    let detail: String
    let dessin: String

    static func calculer(_ d: [String: Bilan], filmes: Set<String>) -> [Record] {
        var t: [Record] = []

        if let m = d.max(by: { ($0.value.pas ?? 0) < ($1.value.pas ?? 0) }), let pas = m.value.pas, pas > 0 {
            t.append(Record(titre: "Record de pas en une journée", valeur: entier(pas), detail: long(m.key), dessin: "record-pas"))
        }
        if let s = plusLongueSerie(Projet.commence ? filmes.filter { $0.hasPrefix("\(Projet.annee)-") } : filmes) {
            t.append(Record(titre: "Jours filmés d'affilée", valeur: pluriel(s.jours, "jour"), detail: plage(s.debut, s.fin),
                            dessin: "dessin-Tournage"))
        }
        if let s = semaineSportive(d) {
            t.append(Record(titre: "Semaine la plus sportive", valeur: pluriel(s.seances, "séance"), detail: plage(s.lundi, s.dimanche),
                            dessin: "dessin-sport"))
        }
        if let s = plusLongueSerie(Set(d.filter { $0.value.alcool == false }.keys)) {
            t.append(Record(titre: "Jours d'affilée sans alcool", valeur: pluriel(s.jours, "jour"), detail: plage(s.debut, s.fin),
                            dessin: "dessin-sans-alcool"))
        }
        if let m = d.filter({ $0.value.temperature != nil })
            .max(by: { ($0.value.temperature ?? 0) < ($1.value.temperature ?? 0) }), let v = m.value.temperature {
            t.append(Record(titre: "Journée la plus chaude", valeur: degres(v), detail: long(m.key), dessin: "record-chaud"))
        }
        // Le minimum du jour ; à défaut, le maximum pour les tout premiers bilans.
        func froid(_ b: Bilan) -> Double? { b.temperatureMin ?? b.temperature }
        if let m = d.filter({ froid($0.value) != nil })
            .min(by: { (froid($0.value) ?? 0) < (froid($1.value) ?? 0) }), let v = froid(m.value) {
            t.append(Record(titre: "Journée la plus froide", valeur: degres(v), detail: long(m.key), dessin: "record-froid"))
        }
        let dix = d.filter { $0.value.note == 10 }.keys.sorted()
        if let dernier = dix.last {
            t.append(Record(titre: "Journées à 10", valeur: pluriel(dix.count, "jour"), detail: "la dernière, le \(court(dernier))",
                            dessin: "filtre-humeur"))
        }
        // Cinq notes au minimum pour qu'un mois compte.
        if let m = meilleure(d, minimum: 5, { String($0.prefix(7)) }), let n = Int(m.cle.suffix(2)) {
            t.append(Record(titre: "Meilleur mois", valeur: Mois.noms[n - 1], detail: "\(dec(m.note)) de moyenne", dessin: "record-etoile"))
        }
        let semaine = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"]
        let parJour = meilleure(d, minimum: 2) { cle -> String in
            guard let date = Jour.date(cle) else { return "" }
            return semaine[Jour.calendrier.component(.weekday, from: date) - 1]
        }
        if let m = parJour {
            t.append(Record(titre: "Jour préféré", valeur: m.cle, detail: "\(dec(m.note)) de moyenne", dessin: "humeur-9"))
        }
        let villes = compter(d.values.compactMap(\.ville))
        if let v = villes.first {
            t.append(Record(titre: "Villes visitées", valeur: pluriel(villes.count, "ville"), detail: "surtout \(v.nom)", dessin: "dessin-Famille"))
        }
        if let c = compter(d.values.compactMap { $0.chanson?.titre }).first, c.nombre > 1 {
            t.append(Record(titre: "Chanson la plus choisie", valeur: "\(c.nombre) fois", detail: c.nom, dessin: "record-musique"))
        }
        let km = Int(d.values.compactMap(\.metres).reduce(0, +) / 1000)
        if km > 0 {
            t.append(Record(titre: "Distance à pied", valeur: "\(entier(km)) km", detail: Projet.commence ? "depuis le 1er janvier" : "depuis le début", dessin: "record-route"))
        }
        return t
    }

    // MARK: Dates

    private static func long(_ cle: String) -> String { Jour.texte(cle).lowercased() }

    /// « 13 avril »
    private static func court(_ cle: String) -> String {
        guard let m = Int(cle.dropFirst(5).prefix(2)), let j = Int(cle.suffix(2)), (1...12).contains(m) else { return cle }
        return "\(j == 1 ? "1er" : "\(j)") \(Mois.noms[m - 1].lowercased())"
    }

    /// « du 3 au 9 mai », « du 2 mars au 13 avril »
    private static func plage(_ debut: String, _ fin: String) -> String {
        if debut == fin { return "le \(court(debut))" }
        if debut.prefix(7) == fin.prefix(7) {
            return "du \(court(debut).components(separatedBy: " ")[0]) au \(court(fin))"
        }
        return "du \(court(debut)) au \(court(fin))"
    }

    private static func degres(_ v: Double) -> String { "\(Int(v.rounded())) °C" }

    // MARK: Calculs

    private static func compter(_ noms: [String]) -> [(nom: String, nombre: Int)] {
        Dictionary(noms.map { ($0, 1) }, uniquingKeysWith: +)
            .map { (nom: $0.key, nombre: $0.value) }
            .sorted { $0.nombre == $1.nombre ? $0.nom < $1.nom : $0.nombre > $1.nombre }
    }

    private static func decaler(_ cle: String, _ jours: Int) -> String? {
        Jour.date(cle).flatMap { Jour.calendrier.date(byAdding: .day, value: jours, to: $0) }.map { Jour.cle($0) }
    }

    /// Plus grand nombre de jours d'affilée ; à égalité, la première série.
    static func plusLongueSerie(_ jours: Set<String>) -> (jours: Int, debut: String, fin: String)? {
        var record: (jours: Int, debut: String, fin: String)?
        var serie = 0
        var debut = ""
        var attendu: String?
        for j in jours.sorted() {
            if j == attendu { serie += 1 } else { serie = 1; debut = j }
            if serie > (record?.jours ?? 0) { record = (jours: serie, debut: debut, fin: j) }
            attendu = decaler(j, 1)
        }
        return record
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

    /// Semaine du lundi au dimanche ; à égalité, la première.
    private static func semaineSportive(_ d: [String: Bilan]) -> (seances: Int, lundi: String, dimanche: String)? {
        var semaines: [String: Int] = [:]
        for (jour, b) in d where b.sport == true {
            guard let date = Jour.date(jour) else { continue }
            let depuisLundi = (Jour.calendrier.component(.weekday, from: date) + 5) % 7
            guard let lundi = decaler(jour, -depuisLundi) else { continue }
            semaines[lundi, default: 0] += 1
        }
        guard let m = semaines.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }),
              let dimanche = decaler(m.key, 6) else { return nil }
        return (seances: m.value, lundi: m.key, dimanche: dimanche)
    }
}
