import SwiftUI
import UIKit

/// Écran caméra : 3 secondes filmées, puis choix de la meilleure.
struct VueCapture: View {
    @StateObject private var camera = Camera()
    @Environment(\.dismiss) private var fermer
    @State private var avancement: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let prise = camera.prise {
                VueChoix(source: prise, jour: Jour.aujourdhui, texteRetour: "Refaire") {
                    Carnet.partage.noterPrise()
                    fermer()
                } retour: {
                    try? FileManager.default.removeItem(at: prise)
                    camera.prise = nil
                    Task { await camera.demarrer() }
                }
            } else {
                ecranCamera
            }
        }
        .task { await camera.demarrer() }
        .onChange(of: camera.prise) { _, prise in
            if prise != nil { camera.arreter() }
        }
        .onChange(of: camera.etat) { _, etat in
            if etat == .enregistre {
                withAnimation(.linear(duration: Projet.dureePrise)) { avancement = 1 }
            } else {
                withAnimation(.none) { avancement = 0 }
            }
        }
        .onDisappear { camera.arreter() }
        .statusBarHidden()
    }

    private var ecranCamera: some View {
        VStack(spacing: 20) {
            HStack {
                Button { fermer() } label: { Image(systemName: "xmark").font(.title2).frame(width: 44, height: 44) }
                    .accessibilityLabel("Fermer")
                Spacer()
                Text(Jour.texte(Jour.aujourdhui)).font(.subheadline.weight(.medium))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            ApercuCamera(session: camera.session)
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay { message }
            HStack {
                HStack(spacing: 6) {
                    ForEach(camera.zooms, id: \.self) { z in
                        Button(z == 0.5 ? "0,5" : "\(Int(z))") { camera.choisirZoom(z) }
                            .font(.footnote.weight(.semibold))
                            .frame(width: 32, height: 44)
                            .foregroundStyle(camera.zoom == z ? Style.accent : .white)
                    }
                }
                .frame(width: 110)
                Spacer()
                declencheur
                Spacer()
                Button { camera.retourner() } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera").font(.title2).frame(width: 110, height: 44)
                }
                .accessibilityLabel("Changer de caméra")
            }
            .disabled(camera.etat != .prete)
        }
        .foregroundStyle(.white)
        .padding(.horizontal)
        .padding(.bottom, 12)
    }

    private var declencheur: some View {
        Button { camera.filmer() } label: {
            ZStack {
                Circle().stroke(.white.opacity(0.35), lineWidth: 5)
                Circle().trim(from: 0, to: avancement)
                    .stroke(Style.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().fill(camera.etat == .enregistre ? Style.accent : .white).padding(9)
            }
            .frame(width: 76, height: 76)
        }
        .accessibilityLabel("Filmer trois secondes")
    }

    @ViewBuilder private var message: some View {
        switch camera.etat {
        case .refusee:
            VStack(spacing: 12) {
                Text("L'appli n'a pas accès à la caméra.")
                Button("Ouvrir les réglages") {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
        case .erreur(let m):
            VStack(spacing: 12) {
                Text(m).multilineTextAlignment(.center)
                Button("Réessayer") { Task { await camera.demarrer() } }.buttonStyle(.borderedProminent)
            }
            .padding()
        default:
            EmptyView()
        }
    }
}

/// Choix de la seconde à garder, pour une prise ou une vidéo importée.
struct VueChoix: View {
    let source: URL
    let jour: String
    let texteRetour: String
    let termine: () -> Void
    let retour: () -> Void

    @EnvironmentObject private var biblio: Bibliotheque
    @StateObject private var lecteur = LecteurBoucle()
    @State private var debut = 0.0
    @State private var enCours = false
    @State private var erreur: String?

    private var maximum: Double { max(0, lecteur.duree - 1) }
    private let image = 1.0 / Double(Projet.imagesParSeconde)

    var body: some View {
        VStack(spacing: 16) {
            Text("Choisis ta seconde").font(Style.titre(25))
            VueLecteur(player: lecteur.player)
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20))

            if lecteur.charge && lecteur.duree < 1 {
                Text("Cette vidéo dure moins d'une seconde.").foregroundStyle(Style.accent)
            } else if maximum > 0 {
                HStack(spacing: 8) {
                    Button { bouger(-image) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                        .accessibilityLabel("Reculer d'une image")
                    Slider(value: $debut, in: 0...maximum)
                    Button { bouger(image) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                        .accessibilityLabel("Avancer d'une image")
                }
            }
            if let erreur { Text(erreur).font(.footnote).foregroundStyle(Style.accent) }

            HStack(spacing: 12) {
                Button(texteRetour) { retour() }
                    .buttonStyle(BoutonSecondaire())
                Button { garder() } label: {
                    if enCours { ProgressView().tint(Style.blanc) } else { Text("Garder") }
                }
                .buttonStyle(BoutonPrincipal())
                .disabled(lecteur.duree < 1)
            }
            .disabled(enCours)
        }
        .foregroundStyle(.white)
        .padding()
        .background(Color.black.ignoresSafeArea())
        .interactiveDismissDisabled(enCours)
        .task(id: source) {
            debut = 0
            lecteur.deplacer(0)
            await lecteur.charger(source)
        }
        .onChange(of: debut) { _, d in lecteur.deplacer(d) }
        .onDisappear { lecteur.arreter() }
    }

    private func bouger(_ pas: Double) { debut = min(max(0, debut + pas), maximum) }

    private func garder() {
        enCours = true
        erreur = nil
        Task {
            do {
                try await biblio.enregistrer(source: source, debut: debut, jour: jour)
                try? FileManager.default.removeItem(at: source)
                termine()
            } catch {
                self.erreur = error.localizedDescription
            }
            enCours = false
        }
    }
}
