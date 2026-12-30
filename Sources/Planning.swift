import Foundation

/// Réglages du projet : tout ce qui se modifie facilement est ici.
enum Projet {
    static let annee = 2027
    /// Vrai dès le 1er janvier : les essais de 2026 laissent la place à l'année.
    static var commence: Bool { Jour.aujourdhui >= "\(annee)-01-01" }
    static let debutFenetre = 8 * 60 + 30   // 8 h 30
    static let finFenetre = 20 * 60         // 20 h 00
    static let delaiRappel = 60             // rappel 1 h après, si rien n'est filmé
    static let heureBilan = 20 * 60         // notification du bilan, 20 h 00

    /// Repères de notation, à réécrire librement.
    static let echelle: [Int: (titre: String, exemple: String)] = [
        10: ("Journée parfaite", "Le FC Nantes a gagné, une bonne nouvelle"),
        9: ("Géniale", "Un moment dont je reparlerai longtemps"),
        8: ("Très bonne", "De bons moments et l'esprit léger"),
        7: ("Bonne", "Plus de plaisirs que de tracas"),
        6: ("Plutôt bonne", "Rien de fou, mais agréable"),
        5: ("Moyenne", "Meilleure ou pire, au choix"),
        4: ("Bof", "De la fatigue ou une contrariété"),
        3: ("Mauvaise", "Les tuiles se sont enchaînées"),
        2: ("Très mauvaise", "Vivement demain"),
        1: ("Horrible", "Le pire jour de ma vie")
    ]

    static let imagesParSeconde: Int32 = 25
    static let dureePrise = 3.0             // secondes filmées avant de choisir
}

/// Objectifs personnels, modifiables dans les réglages.
enum Objectif {
    static let clePas = "objectifPas", cleSeances = "objectifSeances"
    static let pas = 10_000, seances = 2
}

/// Un jour est représenté partout par une clé « 2027-01-31 », qui est aussi le nom du fichier.
enum Jour {
    static var calendrier: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "fr_FR")
        c.timeZone = .current
        c.firstWeekday = 2
        return c
    }

    static func cle(_ date: Date) -> String {
        let c = calendrier.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func cle(_ annee: Int, _ mois: Int, _ jour: Int) -> String {
        String(format: "%04d-%02d-%02d", annee, mois, jour)
    }

    static var aujourdhui: String { cle(Date()) }

    /// Midi, pour ne jamais tomber sur un changement d'heure.
    static func date(_ cle: String) -> Date? {
        let p = cle.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendrier.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    static func texte(_ cle: String) -> String {
        guard let d = date(cle) else { return cle }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE d MMMM"
        let t = f.string(from: d)
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// Du lundi au dimanche, la semaine qui contient ce jour.
    static func semaine(_ cle: String) -> [String] {
        guard let d = date(cle) else { return [] }
        let depuisLundi = (calendrier.component(.weekday, from: d) + 5) % 7
        return (0..<7).compactMap { calendrier.date(byAdding: .day, value: $0 - depuisLundi, to: d) }.map { self.cle($0) }
    }

    static func extraire(de nom: String) -> String? {
        guard let r = nom.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) else { return nil }
        let cle = String(nom[r])
        guard let d = date(cle), self.cle(d) == cle else { return nil }
        return cle
    }
}

struct Mois: Identifiable, Hashable {
    let annee: Int
    let mois: Int

    var id: String { String(format: "%04d-%02d", annee, mois) }

    static let noms = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet",
                       "août", "septembre", "octobre", "novembre", "décembre"]
    var nom: String { Mois.noms[mois - 1] }

    var nombreDeJours: Int {
        guard let d = Jour.date(Jour.cle(annee, mois, 1)),
              let r = Jour.calendrier.range(of: .day, in: .month, for: d) else { return 30 }
        return r.count
    }

    /// Cases vides avant le 1er, semaine commençant le lundi.
    var decalage: Int {
        guard let d = Jour.date(Jour.cle(annee, mois, 1)) else { return 0 }
        return (Jour.calendrier.component(.weekday, from: d) + 5) % 7
    }

    var jours: [String] { (1...nombreDeJours).map { Jour.cle(annee, mois, $0) } }

    static let essais = Mois(annee: Projet.annee - 1, mois: 12)
    static let duProjet: [Mois] = (1...12).map { Mois(annee: Projet.annee, mois: $0) }
}
