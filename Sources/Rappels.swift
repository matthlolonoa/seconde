import Foundation
import UserNotifications

/// Notifications locales, sans serveur. iOS en garde 64 au maximum en attente :
/// on programme 20 jours d'avance (3 par jour) et on complète à chaque ouverture.
enum Rappels {
    private static let cleTirages = "tirages"
    private static let joursDavance = 20

    static func demanderAutorisation() async -> Bool {
        let centre = UNUserNotificationCenter.current()
        return (try? await centre.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    @MainActor
    static func programmer(filmes: Set<String>) {
        let centre = UNUserNotificationCenter.current()
        let cal = Jour.calendrier
        let maintenant = Date()
        guard let midi = Jour.date(Jour.aujourdhui) else { return }
        let bilansFaits = Carnet.partage.joursFaits
        // L'heure tirée est conservée : rouvrir l'appli ne relance pas les dés.
        var tirages = UserDefaults.standard.dictionary(forKey: cleTirages) as? [String: Int] ?? [:]

        for i in 0..<joursDavance {
            guard let date = cal.date(byAdding: .day, value: i, to: midi) else { continue }
            let cle = Jour.cle(date)
            if cle > "\(Projet.annee)-12-31" { break }

            let bilan = "bilan-\(cle)"
            if bilansFaits.contains(cle) {
                centre.removePendingNotificationRequests(withIdentifiers: [bilan])
                centre.removeDeliveredNotifications(withIdentifiers: [bilan])
            } else {
                ajouter(id: bilan, titre: "Alors, cette journée ?",
                        texte: "Une note de 1 à 10, et le reste si tu en as envie.",
                        cle: cle, minute: Projet.heureBilan, apres: maintenant)
            }

            let ids = ["jour-\(cle)", "rappel-\(cle)"]
            if filmes.contains(cle) {
                centre.removePendingNotificationRequests(withIdentifiers: ids)
                centre.removeDeliveredNotifications(withIdentifiers: ids)
                continue
            }
            let minute = tirages[cle] ?? Int.random(in: Projet.debutFenetre...Projet.finFenetre)
            tirages[cle] = minute

            ajouter(id: ids[0], titre: "Il est l'heure de filmer !",
                    texte: "Ta seconde du jour, là, maintenant.",
                    cle: cle, minute: minute, apres: maintenant)
            ajouter(id: ids[1], titre: "Phopho va être triste si tu filmes pas",
                    texte: "N'oublie pas de filmer avant la fin de la journée.",
                    cle: cle, minute: minute + Projet.delaiRappel, apres: maintenant)
        }

        let aujourdhui = Jour.aujourdhui
        UserDefaults.standard.set(tirages.filter { $0.key >= aujourdhui }, forKey: cleTirages)

        // Filet de sécurité si l'appli n'est pas ouverte pendant 20 jours.
        if let d = cal.date(byAdding: .day, value: joursDavance, to: midi), Jour.cle(d) <= "\(Projet.annee)-12-31" {
            ajouter(id: "relance", titre: "Ouvre l'appli",
                    texte: "Sans ça, les notifications des prochains jours s'arrêtent.",
                    cle: Jour.cle(d), minute: 12 * 60, apres: maintenant)
        } else {
            centre.removePendingNotificationRequests(withIdentifiers: ["relance"])
        }

        // Le 1er du mois : mini-film du mois écoulé.
        let c = cal.dateComponents([.year, .month], from: maintenant)
        if let a = c.year, let m = c.month, a == Projet.annee {
            let premier = m == 12 ? Jour.cle(a + 1, 1, 1) : Jour.cle(a, m + 1, 1)
            ajouter(id: "mois-\(premier)", titre: "Le film du mois est prêt",
                    texte: "Regarde tes secondes du mois de \(Mois.noms[m - 1]).",
                    cle: premier, minute: 10 * 60, apres: maintenant)
        }
    }

    static func tirage(_ jour: String) -> Int? {
        (UserDefaults.standard.dictionary(forKey: cleTirages) as? [String: Int])?[jour]
    }

    static func tester() {
        let contenu = UNMutableNotificationContent()
        contenu.title = "Il est l'heure de filmer !"
        contenu.body = "Ta seconde du jour, là, maintenant. (Essai)"
        contenu.sound = .default
        let quand = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "jour-test", content: contenu, trigger: quand))
    }

    private static func ajouter(id: String, titre: String, texte: String,
                                cle: String, minute: Int, apres: Date) {
        guard let jour = Jour.date(cle) else { return }
        var c = Jour.calendrier.dateComponents([.year, .month, .day], from: jour)
        c.hour = minute / 60
        c.minute = minute % 60
        guard let date = Jour.calendrier.date(from: c), date > apres else { return }
        let contenu = UNMutableNotificationContent()
        contenu.title = titre
        contenu.body = texte
        contenu.sound = .default
        let quand = UNCalendarNotificationTrigger(dateMatching: c, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: contenu, trigger: quand))
    }
}
