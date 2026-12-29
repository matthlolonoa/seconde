import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class Navigation: ObservableObject {
    static let partagee = Navigation()
    enum Onglet { case annee, stats, films }
    @Published var onglet: Onglet = .annee
    @Published var camera = false
    /// L'ouverture animée ne se joue qu'au démarrage, jamais en venant d'une notification.
    @Published var ouverture = true
    @Published var bilan: JourChoisi?
    @Published private(set) var fermetures = 0
    /// Change quand on touche l'onglet déjà ouvert : la page remonte en haut.
    @Published var remontees = 0

    /// Après une transition : tout se ferme et l'accueil est dessous.
    func revenirAccueil() {
        onglet = .annee
        camera = false
        bilan = nil
        fermetures += 1
    }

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
                    }
                    BarreOnglets()
                }
                // Le clavier ne pousse pas la barre d'onglets.
                .ignoresSafeArea(.keyboard)
                .background(Style.barre.ignoresSafeArea())
                if navigation.ouverture {
                    Ouverture { withAnimation(.easeOut(duration: 0.25)) { navigation.ouverture = false } }
                        .transition(.opacity)
                }
            }
            .fullScreenCover(isPresented: $navigation.camera) {
                VueCapture().environmentObject(biblio).environmentObject(navigation)
            }
            .fullScreenCover(item: $navigation.bilan) { VueBilan(jour: $0.id).environmentObject(carnet) }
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
                await rafraichir()
            }
            // Une seconde ajoutée, remplacée ou supprimée : les films suivent.
            .onChange(of: biblio.revisions) { _, _ in Atelier.partage.tenirAJour() }
            .onChange(of: phase) { _, p in
                guard p == .active else { return }
                biblio.relire()
                Rappels.programmer(filmes: biblio.jours)
                if pret {
                    Task {
                        await carnet.completerPas()
                        await rafraichir()
                    }
                }
            }
        }
    }

    private func rafraichir() async {
        Atelier.partage.tenirAJour()
        await carnet.completerLieu()
        await Matchs.partages.actualiser()
    }
}

struct BarreOnglets: View {
    @EnvironmentObject private var navigation: Navigation

    var body: some View {
        HStack(spacing: 0) {
            bouton("Année", "annee", .annee)
            bouton("Stats", "stats", .stats)
            bouton("Films", "films", .films)
        }
        .padding(.horizontal, 22)
        .padding(.top, 9)
        .padding(.bottom, 2)
        .background(Style.barre.ignoresSafeArea())
        .overlay(alignment: .top) { Rectangle().fill(Style.encre).frame(height: 3.5) }
    }

    private func bouton(_ nom: String, _ dessin: String, _ cible: Navigation.Onglet) -> some View {
        let actif = navigation.onglet == cible
        return Button {
            if actif { navigation.remontees += 1 } else { navigation.onglet = cible }
        } label: {
            VStack(spacing: 1) {
                Dessin(nom: "onglet-\(dessin)-\(actif ? 1 : 0)").frame(width: 46, height: 46)
                Sous(nom, 16).foregroundStyle(actif ? Style.blanc : Style.encre)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(nom)
        .accessibilityAddTraits(actif ? .isSelected : [])
    }
}

/// Page qui défile, et remonte en haut quand on touche son onglet déjà ouvert.
struct Page<C: View>: View {
    let onglet: Navigation.Onglet
    @ViewBuilder let contenu: () -> C
    @EnvironmentObject private var navigation: Navigation

    var body: some View {
        ScrollViewReader { defilement in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 1).id("haut")
                    contenu().padding(20)
                }
            }
            .onChange(of: navigation.remontees) { _, _ in
                guard navigation.onglet == onglet else { return }
                withAnimation(.easeInOut(duration: 0.45)) { defilement.scrollTo("haut", anchor: .top) }
            }
        }
        .background(Papier())
    }
}
