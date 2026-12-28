import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class Navigation: ObservableObject {
    static let partagee = Navigation()
    enum Onglet { case annee, stats, films, reglages }
    @Published var onglet: Onglet = .annee
    @Published var camera = false
    /// L'ouverture animée ne se joue qu'au démarrage, jamais en venant d'une notification.
    @Published var ouverture = true
    @Published var bilan: JourChoisi?
    @Published private(set) var fermetures = 0

    /// Depuis une notification : ferme d'abord toute fenêtre ouverte, puis lance la caméra.
    func ouvrirCamera() {
        ouverture = false
        onglet = .annee
        bilan = nil
        fermetures += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.camera = true }
    }

    func ouvrirBilan(_ jour: String) {
        guard bilan?.id != jour else { return }
        ouverture = false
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
        Style.preparer()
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
            Navigation.partagee.ouverture = false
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
            ZStack {
                VStack(spacing: 0) {
                    TabView(selection: $navigation.onglet) {
                        VueAnnee().toolbar(.hidden, for: .tabBar).tag(Navigation.Onglet.annee)
                        VueStats().toolbar(.hidden, for: .tabBar).tag(Navigation.Onglet.stats)
                        VueFilms().toolbar(.hidden, for: .tabBar).tag(Navigation.Onglet.films)
                        VueReglages().toolbar(.hidden, for: .tabBar).tag(Navigation.Onglet.reglages)
                    }
                    BarreOnglets(onglet: $navigation.onglet)
                }
                .background(Style.sable.ignoresSafeArea())
                if navigation.ouverture {
                    Ouverture { withAnimation(.easeOut(duration: 0.25)) { navigation.ouverture = false } }
                        .transition(.opacity)
                }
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
            .preferredColorScheme(.light)
            .foregroundStyle(Style.encre)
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

struct BarreOnglets: View {
    @Binding var onglet: Navigation.Onglet

    var body: some View {
        HStack(spacing: 0) {
            bouton("Année", "calendar", .annee)
            bouton("Stats", "chart.bar.fill", .stats)
            bouton("Films", "film", .films)
            bouton("Réglages", "slider.horizontal.3", .reglages)
        }
        .padding(.top, 9)
        .padding(.bottom, 4)
        .background(Style.sable.ignoresSafeArea())
        .overlay(alignment: .top) { Rectangle().fill(Style.encre).frame(height: 3.5) }
    }

    private func bouton(_ nom: String, _ icone: String, _ cible: Navigation.Onglet) -> some View {
        let actif = onglet == cible
        return Button { onglet = cible } label: {
            VStack(spacing: 3) {
                Image(systemName: icone).font(.system(size: 18, weight: .bold))
                    .foregroundStyle(actif ? Style.blanc : Style.encre)
                    .frame(width: 54, height: 32)
                    .background(actif ? Style.accent : Color.clear, in: Capsule())
                    .overlay { Capsule().stroke(actif ? Style.encre : Color.clear, lineWidth: 3) }
                Text(nom).font(Style.titre(15)).foregroundStyle(Style.encre)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(actif ? .isSelected : [])
    }
}
