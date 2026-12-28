import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class Navigation: ObservableObject {
    static let partagee = Navigation()
    enum Onglet { case annee, stats, films, reglages }
    @Published var onglet: Onglet = .annee
    @Published var camera = false
    @Published var bilan: JourChoisi?
    @Published private(set) var fermetures = 0

    /// Depuis une notification : ferme d'abord toute fenêtre ouverte, puis lance la caméra.
    func ouvrirCamera() {
        onglet = .annee
        bilan = nil
        fermetures += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.camera = true }
    }

    func ouvrirBilan(_ jour: String) {
        guard bilan?.id != jour else { return }
        onglet = .annee
        camera = false
        bilan = nil
        fermetures += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.bilan = JourChoisi(id: jour) }
    }
}

final class DelegueAppli: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ centre: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler fin: @escaping (UNNotificationPresentationOptions) -> Void) {
        fin([.banner, .sound])
    }

    func userNotificationCenter(_ centre: UNUserNotificationCenter, didReceive reponse: UNNotificationResponse,
                                withCompletionHandler fin: @escaping () -> Void) {
        let id = reponse.notification.request.identifier
        DispatchQueue.main.async {
            if id.hasPrefix("mois-") {
                Navigation.partagee.onglet = .films
            } else if id.hasPrefix("bilan-") {
                // Après minuit, on ouvre bien le bilan de la veille.
                Navigation.partagee.ouvrirBilan(Jour.extraire(de: id) ?? Jour.aujourdhui)
            } else if id != "relance" {
                Navigation.partagee.ouvrirCamera()
            }
            fin()
        }
    }
}

@main
struct AppliSeconde: App {
    @UIApplicationDelegateAdaptor(DelegueAppli.self) private var delegue
    @StateObject private var biblio = Bibliotheque.partagee
    @StateObject private var navigation = Navigation.partagee
    @StateObject private var carnet = Carnet.partage
    @State private var pret = false
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            TabView(selection: $navigation.onglet) {
                VueAnnee().tabItem { Label("Année", systemImage: "calendar") }.tag(Navigation.Onglet.annee)
                VueStats().tabItem { Label("Stats", systemImage: "chart.bar") }.tag(Navigation.Onglet.stats)
                VueFilms().tabItem { Label("Films", systemImage: "film") }.tag(Navigation.Onglet.films)
                VueReglages().tabItem { Label("Réglages", systemImage: "gearshape") }.tag(Navigation.Onglet.reglages)
            }
            .fullScreenCover(isPresented: $navigation.camera) {
                VueCapture().environmentObject(biblio).environmentObject(navigation)
            }
            .sheet(item: $navigation.bilan) { VueBilan(jour: $0.id).environmentObject(carnet) }
            .alert("À savoir", isPresented: Binding(
                get: { biblio.avertissement != nil || carnet.erreur != nil },
                set: { if !$0 { biblio.avertissement = nil; carnet.erreur = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(biblio.avertissement ?? carnet.erreur ?? "") }
            .environmentObject(biblio)
            .environmentObject(navigation)
            .environmentObject(carnet)
            .environment(\.locale, Locale(identifier: "fr_FR"))
            .tint(Style.accent)
            .preferredColorScheme(.dark)
            .task {
                _ = await Rappels.demanderAutorisation()
                Rappels.programmer(filmes: biblio.jours)
                await carnet.completerPas()
                pret = true
            }
            .onChange(of: phase) { _, p in
                guard p == .active else { return }
                biblio.relire()
                Rappels.programmer(filmes: biblio.jours)
                if pret { Task { await carnet.completerPas() } }
            }
        }
    }
}

enum Style {
    static let accent = Color(red: 1.0, green: 0.48, blue: 0.32)
}

struct BoutonPrincipal: ButtonStyle {
    var discret = false
    @Environment(\.isEnabled) private var actif
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(discret ? Color.white : Color.black)
            .background(discret ? Color.white.opacity(0.12) : Style.accent, in: RoundedRectangle(cornerRadius: 14))
            .opacity(!actif ? 0.4 : configuration.isPressed ? 0.7 : 1)
    }
}

struct BoutonSecondaire: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(.white)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
