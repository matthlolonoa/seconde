import Foundation

/// Jours de match du FC Nantes, pour que Phopho sorte son écharpe.
/// Le calendrier est relu chaque jour : reports et nouvelle saison arrivent tout seuls.
@MainActor
final class Matchs: ObservableObject {
    static let partages = Matchs()

    /// « 2027-01-02 » : « Dijon - Nantes »
    @Published private(set) var jours: [String: String]
    @Published private(set) var luLe: String?

    private static let cleJours = "matchs", cleDate = "matchsLusLe"

    /// Dates connues le 29 décembre 2026, utilisées tant que rien n'a pu être lu.
    private static let connus = [
        "2027-01-02": "Dijon - Nantes", "2027-01-16": "Nantes - Metz", "2027-01-22": "Dunkerque - Nantes",
        "2027-01-30": "Nantes - Guingamp", "2027-02-05": "Rodez - Nantes", "2027-02-13": "Nantes - Boulogne"
    ]

    private init() {
        let d = UserDefaults.standard
        jours = d.dictionary(forKey: Self.cleJours) as? [String: String] ?? Self.connus
        luLe = d.string(forKey: Self.cleDate)
    }

    var aujourdhui: Bool { jours[Jour.aujourdhui] != nil }

    var prochain: (jour: String, nom: String)? {
        jours.filter { $0.key >= Jour.aujourdhui }.min(by: { $0.key < $1.key }).map { (jour: $0.key, nom: $0.value) }
    }

    func actualiser() async {
        guard luLe != Jour.aujourdhui else { return }
        var lus = await Self.lireAgenda()
        if lus.isEmpty { lus = await Self.lireSecours() }
        let futurs = lus.filter { $0.key >= Jour.aujourdhui }
        // Réponse vide ou périmée : on garde les dernières dates connues.
        guard !futurs.isEmpty else { return }
        jours = futurs
        luLe = Jour.aujourdhui
        UserDefaults.standard.set(futurs, forKey: Self.cleJours)
        UserDefaults.standard.set(luLe, forKey: Self.cleDate)
    }

    private nonisolated static func telecharger(_ adresse: String) async -> Data? {
        guard let url = URL(string: adresse) else { return nil }
        let demande = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        guard let (donnees, reponse) = try? await URLSession.shared.data(for: demande),
              (reponse as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return donnees
    }

    // MARK: Agenda FotMob, celui auquel on peut abonner l'app Calendrier

    private nonisolated static func lireAgenda() async -> [String: String] {
        guard let d = await telecharger("https://pub.fotmob.com/prod/pub/api/v2/calendar/team/9830.ics"),
              let texte = String(data: d, encoding: .utf8) else { return [:] }
        return analyser(texte)
    }

    nonisolated static func analyser(_ texte: String) -> [String: String] {
        // Une ligne longue continue sur la suivante, qui commence alors par une espace.
        let deplie = texte.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: "").replacingOccurrences(of: "\n\t", with: "")
        var resultat: [String: String] = [:]
        var jour: String?
        var nom = "Match de Nantes"
        for ligne in deplie.components(separatedBy: "\n") {
            if ligne == "BEGIN:VEVENT" {
                jour = nil
                nom = "Match de Nantes"
            } else if ligne.hasPrefix("DTSTART"), let valeur = ligne.components(separatedBy: ":").last {
                jour = cle(valeur)
            } else if ligne.hasPrefix("SUMMARY"), let i = ligne.firstIndex(of: ":") {
                nom = String(ligne[ligne.index(after: i)...]).replacingOccurrences(of: "\\,", with: ",")
            } else if ligne == "END:VEVENT", let jour {
                resultat[jour] = nom
            }
        }
        return resultat
    }

    /// « 20270102T180000Z » est en temps universel ; sans Z ou sans heure, la date est déjà la bonne.
    private nonisolated static func cle(_ valeur: String) -> String? {
        let v = valeur.trimmingCharacters(in: .whitespaces)
        if v.hasSuffix("Z") {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            return f.date(from: v).map { Jour.cle($0) }
        }
        let c = v.prefix(8)
        guard c.count == 8, c.allSatisfy(\.isNumber) else { return nil }
        return "\(c.prefix(4))-\(c.dropFirst(4).prefix(2))-\(c.suffix(2))"
    }

    // MARK: Secours : calendrier public d'ESPN, en Ligue 2 puis en Ligue 1

    private struct Programme: Decodable {
        struct Rencontre: Decodable { let date: String; let name: String? }
        let events: [Rencontre]?
    }

    private nonisolated static func lireSecours() async -> [String: String] {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm'Z'"
        var resultat: [String: String] = [:]
        for ligue in ["fra.2", "fra.1"] {
            guard let d = await telecharger("https://site.api.espn.com/apis/site/v2/sports/soccer/\(ligue)/teams/165/schedule?fixture=true"),
                  let p = try? JSONDecoder().decode(Programme.self, from: d) else { continue }
            for r in p.events ?? [] {
                guard let date = f.date(from: r.date) else { continue }
                // « Nantes at Dijon » : le club qui reçoit est en second.
                let equipes = (r.name ?? "").components(separatedBy: " at ")
                resultat[Jour.cle(date)] = equipes.count == 2 ? "\(equipes[1]) - \(equipes[0])" : "Match de Nantes"
            }
        }
        return resultat
    }
}
