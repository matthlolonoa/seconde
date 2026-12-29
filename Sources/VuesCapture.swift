import AVFoundation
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
                VueChoix(source: prise, jour: Jour.aujourdhui, texteRetour: "Refaire") { nouvelle in
                    Carnet.partage.noterPrise()
                    Transition.jouer(.seconde(nouvelle: nouvelle)) { Navigation.partagee.revenirAccueil() }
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
                Sous(Jour.texte(Jour.aujourdhui), 20)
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
    /// Reçoit `true` si ce jour n'avait pas encore de seconde.
    let termine: (Bool) -> Void
    let retour: () -> Void

    @EnvironmentObject private var biblio: Bibliotheque
    @StateObject private var lecteur = LecteurBoucle()
    @State private var debut = 0.0
    @State private var enCours = false
    @State private var garde = false
    @State private var erreur: String?

    private let image = 1.0 / Double(Projet.imagesParSeconde)
    private var maximum: Double { max(0, lecteur.duree - 1) }

    var body: some View {
        VStack(spacing: 14) {
            Sous("Choisis ta seconde", 30).foregroundStyle(Style.jaune)
            VueLecteur(player: lecteur.player)
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).stroke(Style.creme, lineWidth: 4) }

            if lecteur.charge && lecteur.duree < 1 {
                Text("Cette vidéo dure moins d'une seconde.").font(Style.corps(17))
            } else if maximum > 0 {
                BandeDeChoix(source: source, duree: lecteur.duree, debut: $debut) { lecteur.player.currentTime().seconds }
                    .padding(.vertical, 6)
                // Sur une longue vidéo, le doigt manque de précision : on affine image par image.
                if lecteur.duree > 10 {
                    HStack(spacing: 11) {
                        Button("− 1 image") { bouger(-image) }.buttonStyle(BoutonSecondaire(sombre: true))
                        Button("+ 1 image") { bouger(image) }.buttonStyle(BoutonSecondaire(sombre: true))
                    }
                }
            }
            if let erreur { Text(erreur).font(Style.corps(16)).foregroundStyle(Style.jaune) }

            HStack(spacing: 11) {
                Button(texteRetour) { retour() }.buttonStyle(BoutonSecondaire(sombre: true)).frame(width: 130)
                Button { garder() } label: {
                    if enCours { ProgressView().tint(Style.blanc) } else { Text("Garder") }
                }
                .buttonStyle(BoutonPrincipal())
                .disabled(lecteur.duree < 1)
            }
            .disabled(enCours || garde)
        }
        .foregroundStyle(Style.blanc)
        .padding(20)
        .background(Style.encre.ignoresSafeArea())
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
        let nouvelle = !biblio.jours.contains(jour)
        Task {
            do {
                try await biblio.enregistrer(source: source, debut: debut, jour: jour)
                try? FileManager.default.removeItem(at: source)
                garde = true
                termine(nouvelle)
            } catch {
                self.erreur = error.localizedDescription
            }
            enCours = false
        }
    }
}

/// Pellicule de la vidéo, avec un cadre d'une seconde qu'on fait glisser au doigt.
struct BandeDeChoix: View {
    let source: URL
    let duree: Double
    @Binding var debut: Double
    let position: () -> Double

    @State private var images: [UIImage] = []
    @State private var prise: CGFloat?
    private static let nombre = 9

    var body: some View {
        GeometryReader { g in
            let large = g.size.width
            // À l'échelle sur 3 secondes ; jamais plus étroit qu'un doigt sur une longue vidéo.
            let cadre = max(62, large / CGFloat(max(1, duree)))
            let course = max(1, large - cadre)
            let maximum = max(0.001, duree - 1)
            let x = course * CGFloat(debut / maximum)
            ZStack(alignment: .topLeading) {
                pellicule(large)
                Style.encre.opacity(0.62).frame(width: max(0, x), height: 68).offset(y: 12)
                Style.encre.opacity(0.62).frame(width: max(0, large - x - cadre), height: 68).offset(x: x + cadre, y: 12)
                TimelineView(.animation) { _ in
                    let part = max(0, min(1, position() - debut))
                    RoundedRectangle(cornerRadius: 2).fill(Style.blanc).frame(width: 3.5, height: 84)
                        .offset(x: x + (cadre - 4) * CGFloat(part), y: 4)
                }
                RoundedRectangle(cornerRadius: 11).stroke(Style.encre, lineWidth: 13)
                    .overlay { RoundedRectangle(cornerRadius: 11).stroke(Style.moutarde, lineWidth: 7.5) }
                    .overlay {
                        HStack {
                            Capsule().fill(Style.encre).frame(width: 3, height: 28).offset(x: -1.5)
                            Spacer()
                            Capsule().fill(Style.encre).frame(width: 3, height: 28).offset(x: 1.5)
                        }
                    }
                    .frame(width: cadre, height: 102)
                    .offset(x: x, y: -5)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if prise == nil {
                            // Doigt posé hors du cadre : le cadre vient dessous.
                            let dedans = v.startLocation.x >= x && v.startLocation.x <= x + cadre
                            prise = dedans ? v.startLocation.x - x : cadre / 2
                        }
                        let voulu = max(0, min(course, v.location.x - (prise ?? 0)))
                        debut = Double(voulu / course) * maximum
                    }
                    .onEnded { _ in prise = nil }
            )
        }
        .frame(height: 92)
        .accessibilityElement()
        .accessibilityLabel("Seconde choisie")
        .accessibilityValue("à partir de \(dec(debut)) secondes")
        .accessibilityAdjustableAction { sens in
            let pas = sens == .increment ? 0.1 : -0.1
            debut = max(0, min(duree - 1, debut + pas))
        }
        .task(id: source) { await charger() }
    }

    private func pellicule(_ large: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7).fill(Color(hexa: 0x0F0D0E))
            HStack(spacing: 3) {
                ForEach(0..<Self.nombre, id: \.self) { i in
                    Color.clear
                        .overlay { if i < images.count { Image(uiImage: images[i]).resizable().scaledToFill() } }
                        .clipped()
                }
            }
            .frame(height: 62)
            .padding(.horizontal, 2)
            VStack {
                trous(large)
                Spacer()
                trous(large)
            }
            .padding(.vertical, 5)
            RoundedRectangle(cornerRadius: 7).stroke(Style.creme, lineWidth: 2)
        }
        .frame(width: large, height: 92)
    }

    private func trous(_ large: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<max(1, Int(large / 11.5)), id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1).fill(Style.creme).frame(width: 6, height: 4.5).frame(maxWidth: .infinity)
            }
        }
    }

    private func charger() async {
        images = []
        let generateur = AVAssetImageGenerator(asset: AVURLAsset(url: source))
        generateur.appliesPreferredTrackTransform = true
        generateur.maximumSize = CGSize(width: 160, height: 284)
        for i in 0..<Self.nombre {
            let t = CMTime(seconds: duree * (Double(i) + 0.5) / Double(Self.nombre), preferredTimescale: 600)
            guard !Task.isCancelled else { return }
            if let cg = try? await generateur.image(at: t).image { images.append(UIImage(cgImage: cg)) }
        }
    }
}
