import SwiftUI
import UIKit

/// Recherche sans compte : catalogue public d'Apple, ou lien collé depuis Spotify.
enum Musique {
    private struct Catalogue: Decodable {
        struct Titre: Decodable { let trackName: String?; let artistName: String?; let artworkUrl100: String? }
        let results: [Titre]
    }
    private struct Fiche: Decodable { let title: String; let thumbnail_url: String? }

    static func lienSpotify(_ texte: String) -> String? {
        texte.split(whereSeparator: \.isWhitespace).map(String.init).first {
            $0.hasPrefix("https://open.spotify.com/") || $0.hasPrefix("https://spotify.link/")
        }
    }

    static func chercher(_ texte: String) async throws -> [Chanson] {
        if let lien = lienSpotify(texte) {
            // Le « ?si=… » ajouté par Spotify sert au suivi des partages : inutile ici.
            let propre = lien.components(separatedBy: "?")[0]
            var u = URLComponents(string: "https://open.spotify.com/oembed")
            u?.queryItems = [URLQueryItem(name: "url", value: propre)]
            guard let url = u?.url else { return [] }
            let (d, _) = try await URLSession.shared.data(from: url)
            let f = try JSONDecoder().decode(Fiche.self, from: d)
            return [Chanson(titre: f.title, artiste: nil, pochette: f.thumbnail_url, spotify: propre)]
        }
        var u = URLComponents(string: "https://itunes.apple.com/search")
        u?.queryItems = [
            URLQueryItem(name: "term", value: texte), URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: "FR"), URLQueryItem(name: "limit", value: "8")
        ]
        guard let url = u?.url else { return [] }
        let (d, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(Catalogue.self, from: d).results.compactMap { t in
            t.trackName.map { Chanson(titre: $0, artiste: t.artistName, pochette: t.artworkUrl100, spotify: nil) }
        }
    }
}

/// Pochettes gardées sur le téléphone : le calendrier s'affiche aussi sans réseau.
enum Pochettes {
    @MainActor private static var memoire: [String: UIImage] = [:]

    @MainActor static func image(_ adresse: String?) async -> UIImage? {
        guard let adresse else { return nil }
        if let i = memoire[adresse] { return i }
        guard let i = await lire(adresse) else { return nil }
        memoire[adresse] = i
        return i
    }

    private nonisolated static func lire(_ adresse: String) async -> UIImage? {
        // Apple propose la même image en plus grand, à la même adresse.
        guard let url = URL(string: adresse.replacingOccurrences(of: "100x100", with: "200x200")) else { return nil }
        let dossier = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pochettes", isDirectory: true)
        let nom = Data(adresse.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
        let fichier = dossier.appendingPathComponent("\(nom.suffix(180)).jpg")
        if let i = UIImage(contentsOfFile: fichier.path) { return i }
        guard let (d, _) = try? await URLSession.shared.data(from: url), let i = UIImage(data: d) else { return nil }
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        try? d.write(to: fichier)
        return i
    }
}

struct ChoixChanson: View {
    @Binding var chanson: Chanson?
    @Environment(\.openURL) private var ouvrir
    @State private var texte = ""
    @State private var resultats: [Chanson] = []
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let c = chanson {
                HStack(spacing: 10) {
                    ligne(c)
                    Button { chanson = nil } label: {
                        Sous("Changer", 17).foregroundStyle(Style.accent).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if let url = c.url {
                    Button { ouvrir(url) } label: {
                        Sous("Ouvrir dans Spotify", 17).foregroundStyle(Style.accent).frame(minHeight: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } else {
                TextField("Titre, artiste ou lien Spotify", text: $texte)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .font(Style.corps(17))
                    .frame(minHeight: 32)
                if let message { Text(message).font(Style.corps(15)).foregroundStyle(Style.gris) }
                ForEach(Array(resultats.enumerated()), id: \.offset) { _, c in
                    Button {
                        chanson = c
                        texte = ""
                        resultats = []
                    } label: { ligne(c) }
                    .buttonStyle(.plain)
                }
            }
        }
        .task(id: texte) { await chercher() }
    }

    private func ligne(_ c: Chanson) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: c.pochette.flatMap { URL(string: $0) }) { $0.resizable().scaledToFill() } placeholder: {
                Style.sable.overlay { Image(systemName: "music.note").foregroundStyle(Style.gris) }
            }
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).stroke(Style.encre, lineWidth: 2.5) }
            VStack(alignment: .leading, spacing: 2) {
                Text(c.titre).font(Style.corps(17)).lineLimit(1)
                if let a = c.artiste { Text(a).font(Style.corps(15)).foregroundStyle(Style.gris).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private func chercher() async {
        message = nil
        let q = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { resultats = []; return }
        // Attend la fin de la frappe : une nouvelle lettre annule cette tâche.
        try? await Task.sleep(nanoseconds: 450_000_000)
        guard !Task.isCancelled else { return }
        do {
            let r = try await Musique.chercher(q)
            guard !Task.isCancelled else { return }
            resultats = r
            if r.isEmpty { message = "Aucun titre trouvé." }
        } catch {
            guard !Task.isCancelled else { return }
            resultats = []
            message = "Recherche impossible pour l'instant."
        }
    }
}
