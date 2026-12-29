import CoreLocation
import CoreMotion
import SwiftUI

struct Chanson: Codable, Equatable {
    var titre: String
    var artiste: String?
    var pochette: String?
    var spotify: String?   // lien exact, si la chanson a été collée depuis Spotify

    var url: URL? {
        if let spotify { return URL(string: spotify) }
        let recherche = [titre, artiste ?? ""].joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard let q = recherche.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return URL(string: "https://open.spotify.com/search/\(q)")
    }
}

/// Tout est facultatif : un bilan vide reste valable.
struct Bilan: Codable, Equatable {
    // Rempli à la main
    var note: Int?
    var etiquettes: [String] = []
    var avec: [String] = []
    var mot = ""
    var chanson: Chanson?
    var fait: Bool?
    var sport: Bool?
    var alcool: Bool?
    // Rempli tout seul
    var pas: Int?
    var metres: Double?
    var etages: Int?
    var ville: String?
    var temperature: Double?
    var temperatureMin: Double?
    var meteo: String?
    var minuteNotif: Int?
    var minutePrise: Int?
}

/// Les bilans vivent dans « Bilan/bilan.json », avec une copie pour tableur et une copie lisible.
@MainActor
final class Carnet: ObservableObject {
    static let partage = Carnet()

    @Published private(set) var bilans: [String: Bilan] = [:]
    @Published var erreur: String?

    let dossier: URL
    var tableur: URL { dossier.appendingPathComponent("bilan.csv") }
    var journal: URL { dossier.appendingPathComponent("journal.txt") }
    private var fichier: URL { dossier.appendingPathComponent("bilan.json") }
    private let localisation = Localisation()

    private init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dossier = documents.appendingPathComponent("Bilan", isDirectory: true)
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        guard let donnees = try? Data(contentsOf: fichier) else { return }
        if let lus = try? JSONDecoder().decode([String: Bilan].self, from: donnees) {
            bilans = lus
        } else {
            // Fichier illisible : on le met de côté au lieu de l'écraser.
            let copie = dossier.appendingPathComponent("bilan-illisible-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: fichier, to: copie)
        }
    }

    func bilan(_ jour: String) -> Bilan { bilans[jour] ?? Bilan() }
    var joursFaits: Set<String> { Set(bilans.filter { $0.value.fait == true }.keys) }

    func modifier(_ jour: String, _ changement: (inout Bilan) -> Void) {
        var b = bilan(jour)
        changement(&b)
        guard b != bilan(jour) else { return }
        bilans[jour] = b
        sauver()
    }

    // MARK: Données automatiques

    func noterPrise() {
        let c = Jour.calendrier.dateComponents([.hour, .minute], from: Date())
        let jour = Jour.aujourdhui
        modifier(jour) {
            guard $0.minutePrise == nil else { return }
            $0.minutePrise = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            $0.minuteNotif = Rappels.tirage(jour)
        }
    }

    /// L'iPhone garde 7 jours d'historique : on complète à chaque ouverture.
    func completerPas() async {
        guard CMPedometer.isStepCountingAvailable() else { return }
        let cal = Jour.calendrier
        let maintenant = Date()
        var releves: [String: ReleveMarche] = [:]
        for i in 0..<7 {
            guard let d = cal.date(byAdding: .day, value: -i, to: maintenant) else { continue }
            let debut = cal.startOfDay(for: d)
            let fin = min(cal.date(byAdding: .day, value: 1, to: debut) ?? maintenant, maintenant)
            if let r = await Self.marche(debut, fin) { releves[Jour.cle(d)] = r }
        }
        var change = false
        for (jour, r) in releves where r.pas >= (bilans[jour]?.pas ?? 0) {
            var b = bilan(jour)
            b.pas = r.pas
            b.metres = r.metres
            b.etages = r.etages
            if b != bilans[jour] { bilans[jour] = b; change = true }
        }
        if change { sauver() }
    }

    private struct ReleveMarche: Sendable { let pas: Int; let metres: Double?; let etages: Int? }

    private nonisolated static func marche(_ debut: Date, _ fin: Date) async -> ReleveMarche? {
        let podometre = CMPedometer()
        return await withCheckedContinuation { suite in
            podometre.queryPedometerData(from: debut, to: fin) { d, _ in
                _ = podometre   // gardé en vie jusqu'à la réponse
                suite.resume(returning: d.map {
                    ReleveMarche(pas: $0.numberOfSteps.intValue, metres: $0.distance?.doubleValue,
                                 etages: $0.floorsAscended?.intValue)
                })
            }
        }
    }

    /// Ville et météo du jour, relues au plus une fois par demi-heure. Sans réseau ou sans autorisation, on passe.
    func completerLieu() async {
        let jour = Jour.aujourdhui
        let b = bilan(jour)
        if let lu = TempsQuIlFait.partage.luA, Date().timeIntervalSince(lu) < 1800, b.ville != nil, b.meteo != nil { return }
        guard let position = await localisation.position() else { return }
        if b.ville == nil, let lieu = try? await CLGeocoder().reverseGeocodeLocation(position).first {
            modifier(jour) { $0.ville = lieu.locality ?? lieu.administrativeArea ?? $0.ville }
        }
        if let m = await Meteo.duJour(position.coordinate) {
            modifier(jour) {
                $0.temperature = m.maximum
                $0.temperatureMin = m.minimum
                $0.meteo = m.journee.nom
            }
            TempsQuIlFait.partage.noter(m.maintenant)
        }
    }

    // MARK: Fichiers

    private func sauver() {
        do {
            let encodeur = JSONEncoder()
            encodeur.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encodeur.encode(bilans).write(to: fichier, options: .atomic)
            try Data(("\u{FEFF}" + csv()).utf8).write(to: tableur, options: .atomic)
            try Data(texteJournal().utf8).write(to: journal, options: .atomic)
        } catch {
            erreur = "Le bilan n'a pas pu être enregistré : \(error.localizedDescription)"
        }
    }

    func restaurer(_ url: URL) -> String {
        guard let donnees = try? Data(contentsOf: url),
              let lus = try? JSONDecoder().decode([String: Bilan].self, from: donnees) else {
            return "Ce fichier de bilan est illisible."
        }
        var ajoutes = 0
        for (jour, b) in lus where Jour.extraire(de: jour) == jour && bilans[jour]?.fait != true {
            bilans[jour] = b
            ajoutes += 1
        }
        sauver()
        return "\(ajoutes) bilan(s) restauré(s)."
    }

    private func csv() -> String {
        func c(_ v: Any?) -> String {
            guard let v else { return "" }
            return "\"" + String(describing: v).replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        func heure(_ m: Int?) -> String? { m.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) } }
        func ouiNon(_ v: Bool?) -> String? { v.map { $0 ? "oui" : "non" } }
        var lignes = ["Date;Note;Étiquettes;Sport;Alcool;Mot;Chanson;Artiste;Spotify;Pas;Mètres;Étages;Ville;Température max;Température min;Météo;Notification;Prise"]
        for (jour, b) in bilans.sorted(by: { $0.key < $1.key }) {
            let champs: [String] = [
                jour, c(b.note), c(b.etiquettes.joined(separator: ", ")), c(ouiNon(b.sport)), c(ouiNon(b.alcool)),
                c(b.mot), c(b.chanson?.titre), c(b.chanson?.artiste), c(b.chanson?.spotify),
                c(b.pas), c(b.metres.map { Int($0) }), c(b.etages), c(b.ville),
                c(b.temperature.map { Int($0.rounded()) }),
                c(b.temperatureMin.map { Int($0.rounded()) }), c(b.meteo), c(heure(b.minuteNotif)), c(heure(b.minutePrise))
            ]
            lignes.append(champs.joined(separator: ";"))
        }
        return lignes.joined(separator: "\r\n")
    }

    private func texteJournal() -> String {
        bilans.filter { $0.value.fait == true }.sorted { $0.key < $1.key }.map { (jour, b) -> String in
            var t = [Jour.texte(jour) + (b.note.map { " : \($0)/10" } ?? "")]
            if !b.etiquettes.isEmpty { t.append(b.etiquettes.joined(separator: ", ")) }
            if !b.avec.isEmpty { t.append("Avec : " + b.avec.joined(separator: ", ")) }
            if b.sport == true { t.append("Sport") }
            if b.alcool == true { t.append("Alcool") }
            if let s = b.chanson { t.append("Chanson : " + [s.titre, s.artiste].compactMap { $0 }.joined(separator: ", ")) }
            if !b.mot.isEmpty { t.append(b.mot) }
            return t.joined(separator: "\r\n")
        }.joined(separator: "\r\n\r\n")
    }
}

// MARK: - Position et météo

@MainActor
final class Localisation: NSObject, CLLocationManagerDelegate {
    private let gestionnaire = CLLocationManager()
    private var attente: CheckedContinuation<CLLocation?, Never>?

    func position() async -> CLLocation? {
        guard attente == nil else { return nil }
        return await withCheckedContinuation { suite in
            attente = suite
            gestionnaire.desiredAccuracy = kCLLocationAccuracyKilometer
            gestionnaire.delegate = self
            traiter(gestionnaire.authorizationStatus)
        }
    }

    private func traiter(_ statut: CLAuthorizationStatus) {
        guard attente != nil else { return }
        switch statut {
        case .notDetermined: gestionnaire.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: gestionnaire.requestLocation()
        default: repondre(nil)
        }
    }

    private func repondre(_ position: CLLocation?) {
        attente?.resume(returning: position)
        attente = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let statut = manager.authorizationStatus
        guard statut != .notDetermined else { return }
        Task { @MainActor in self.traiter(statut) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations positions: [CLLocation]) {
        let position = positions.last
        Task { @MainActor in self.repondre(position) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.repondre(nil) }
    }
}

enum Meteo {
    struct Releve { let maximum: Double, minimum: Double?, journee: Ciel, maintenant: Ciel }

    private struct Reponse: Decodable {
        struct Jour: Decodable {
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]?
            let weather_code: [Int?]
        }
        struct Maintenant: Decodable { let weather_code: Int? }
        let daily: Jour
        let current: Maintenant?
    }

    /// Open-Meteo, gratuit et sans compte. La position est arrondie à environ 10 km avant l'envoi.
    static func duJour(_ c: CLLocationCoordinate2D) async -> Releve? {
        var u = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        u?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.1f", c.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.1f", c.longitude)),
            URLQueryItem(name: "current", value: "weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,weather_code"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
        guard let url = u?.url,
              let (donnees, _) = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(Reponse.self, from: donnees),
              let t = r.daily.temperature_2m_max.first ?? nil,
              let code = r.daily.weather_code.first ?? nil else { return nil }
        return Releve(maximum: t, minimum: r.daily.temperature_2m_min?.first ?? nil,
                      journee: Ciel(code: code), maintenant: Ciel(code: r.current?.weather_code ?? code))
    }
}
