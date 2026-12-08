import Foundation

struct Song: Identifiable, Hashable, Codable, Sendable {
    let uid: String
    let title: String
    let artist: String
    let album: String
    let artwork: URL?
    let streamURL: URL?
    let duration: Double
    let provider: String
    let headers: [String: String]
    let previewOnly: Bool

    var id: String { uid }

    init(uid: String,
         title: String,
         artist: String,
         album: String = "",
         artwork: URL? = nil,
         streamURL: URL? = nil,
         duration: Double = 0,
         provider: String,
         headers: [String: String] = [:],
         previewOnly: Bool = false) {
        self.uid = uid
        self.title = title
        self.artist = artist
        self.album = album
        self.artwork = artwork
        self.streamURL = streamURL
        self.duration = duration
        self.provider = provider
        self.headers = headers
        self.previewOnly = previewOnly
    }

    var subtitle: String {
        album.isEmpty ? artist : artist + " · " + album
    }

    /// 跨源去重键
    var matchKey: String {
        (title + "|" + artist).lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ".", with: "")
    }
}

struct Playlist: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var name: String
    var songs: [Song]

    init(id: String = UUID().uuidString, name: String, songs: [Song] = []) {
        self.id = id
        self.name = name
        self.songs = songs
    }
}
