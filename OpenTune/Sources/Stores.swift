import Foundation
import SwiftUI

final class SourceConfig: ObservableObject {
    static let shared = SourceConfig()

    @Published var storefront: String
    @Published var jamendoClientID: String
    @Published var includePreview: Bool

    @Published var useAudius: Bool
    @Published var useArchive: Bool
    @Published var useApple: Bool
    @Published var useDeezer: Bool

    @Published var customEnabled: Bool
    @Published var customBase: String
    @Published var customSearchPath: String
    @Published var customRootPath: String

    @Published var kTitle = "name"
    @Published var kArtist = "artist"
    @Published var kAlbum = "album"
    @Published var kURL = "url"
    @Published var kCover = "pic"

    private let k = "opentune.cfg.v2"

    private init() {
        let d = UserDefaults.standard.dictionary(forKey: k) ?? [:]
        storefront = d["storefront"] as? String ?? "cn"
        jamendoClientID = d["jamendo"] as? String ?? ""
        includePreview = d["preview"] as? Bool ?? false
        useAudius = d["useAudius"] as? Bool ?? true
        useArchive = d["useArchive"] as? Bool ?? false
        useApple = d["useApple"] as? Bool ?? true
        useDeezer = d["useDeezer"] as? Bool ?? false
        customEnabled = d["cEnabled"] as? Bool ?? false
        customBase = d["cBase"] as? String ?? ""
        customSearchPath = d["cPath"] as? String ?? "/search?keyword="
        customRootPath = d["cRoot"] as? String ?? ""
    }

    func save() {
        UserDefaults.standard.set([
            "storefront": storefront,
            "jamendo": jamendoClientID,
            "preview": includePreview,
            "useAudius": useAudius,
            "useArchive": useArchive,
            "useApple": useApple,
            "useDeezer": useDeezer,
            "cEnabled": customEnabled,
            "cBase": customBase,
            "cPath": customSearchPath,
            "cRoot": customRootPath
        ], forKey: k)
    }

    var customHeaders: [String: String] { [:] }
}

final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published var favorites: [Song] = []
    @Published var history: [Song] = []
    @Published var playlists: [Playlist] = []

    private let favKey = "opentune.fav"
    private let hisKey = "opentune.his"
    private let plKey = "opentune.pl"

    private init() { load() }

    func toggleFavorite(_ s: Song) {
        if let i = favorites.firstIndex(of: s) { favorites.remove(at: i) }
        else { favorites.insert(s, at: 0) }
        persist()
    }

    func isFavorite(_ s: Song) -> Bool { favorites.contains(s) }

    func record(_ s: Song) {
        history.removeAll { $0.uid == s.uid }
        history.insert(s, at: 0)
        if history.count > 100 { history.removeLast(history.count - 100) }
        persist()
    }

    func addPlaylist(_ name: String) {
        playlists.append(Playlist(name: name))
        persist()
    }

    func add(_ s: Song, to pid: String) {
        guard let i = playlists.firstIndex(where: { $0.id == pid }) else { return }
        if !playlists[i].songs.contains(where: { $0.uid == s.uid }) { playlists[i].songs.append(s) }
        persist()
    }

    private func persist() {
        let e = JSONEncoder()
        UserDefaults.standard.set(try? e.encode(favorites), forKey: favKey)
        UserDefaults.standard.set(try? e.encode(history), forKey: hisKey)
        UserDefaults.standard.set(try? e.encode(playlists), forKey: plKey)
    }

    private func load() {
        let d = JSONDecoder()
        if let b = UserDefaults.standard.data(forKey: favKey), let v = try? d.decode([Song].self, from: b) { favorites = v }
        if let b = UserDefaults.standard.data(forKey: hisKey), let v = try? d.decode([Song].self, from: b) { history = v }
        if let b = UserDefaults.standard.data(forKey: plKey), let v = try? d.decode([Playlist].self, from: b) { playlists = v }
    }
}
