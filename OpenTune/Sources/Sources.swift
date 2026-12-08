import Foundation

/// 统一音乐源协议：任何实现都能被搜索聚合器调用
protocol MusicProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    var supportsFullTrack: Bool { get }
    func search(_ keyword: String) async -> [Song]
}

// MARK: - 1. iTunes / Apple Music 目录（免费，无需 Key）
/// 返回 30 秒试听片段 + 完整元数据；用于补全封面、歌词对齐与"市面上所有音乐"的元数据覆盖
struct AppleCatalogProvider: MusicProvider {
    let id = "apple"
    let displayName = "Apple 目录(试听)"
    let supportsFullTrack = false

    func search(_ keyword: String) async -> [Song] {
        let country = SourceConfig.shared.storefront
        let u = "https://itunes.apple.com/search?term=" + HTTP.enc(keyword)
            + "&media=music&entity=song&limit=30&country=" + country
        guard let url = HTTP.url(u), let dict = try? await HTTP.dict(url),
              let rows = dict["results"] as? [[String: Any]] else { return [] }

        return rows.compactMap { r -> Song? in
            guard let tid = r["trackId"] as? Int else { return nil }
            let title = (r["trackName"] as? String) ?? "Unknown"
            let artist = (r["artistName"] as? String) ?? ""
            let album = (r["collectionName"] as? String) ?? ""
            let art = (r["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "600x600bb")
            let preview = r["previewUrl"] as? String
            return Song(uid: "apple:" + String(tid),
                        title: title, artist: artist, album: album,
                        artwork: art.flatMap { HTTP.url($0) },
                        streamURL: preview.flatMap { HTTP.url($0) },
                        duration: (r["trackTimeMillis"] as? Double ?? 0) / 1000,
                        provider: id,
                        previewOnly: true)
        }
    }
}

// MARK: - 2. Deezer 公开 API（免费，无需 Key，30s 预览）
struct DeezerProvider: MusicProvider {
    let id = "deezer"
    let displayName = "Deezer 目录(试听)"
    let supportsFullTrack = false

    func search(_ keyword: String) async -> [Song] {
        let u = "https://api.deezer.com/search?q=" + HTTP.enc(keyword) + "&limit=30"
        guard let url = HTTP.url(u), let dict = try? await HTTP.dict(url),
              let data = dict["data"] as? [[String: Any]] else { return [] }

        return data.compactMap { r -> Song? in
            guard let sid = r["id"] as? Int else { return nil }
            let title = (r["title"] as? String) ?? "Unknown"
            let artist = ((r["artist"] as? [String: Any])?["name"] as? String) ?? ""
            let album = ((r["album"] as? [String: Any])?["title"] as? String) ?? ""
            let cover = ((r["album"] as? [String: Any])?["cover_xl"] as? String)
            return Song(uid: "deezer:" + String(sid),
                        title: title, artist: artist, album: album,
                        artwork: cover.flatMap { HTTP.url($0) },
                        streamURL: (r["preview"] as? String).flatMap { HTTP.url($0) },
                        duration: r["duration"] as? Double ?? 0,
                        provider: id,
                        previewOnly: true)
        }
    }
}

// MARK: - 3. Audius 去中心化流媒体（免费，完整曲目 mp3）
struct AudiusProvider: MusicProvider {
    let id = "audius"
    let displayName = "Audius 完整音源"
    let supportsFullTrack = true

    private static func endpoint() async -> String? {
        guard let u = HTTP.url("https://api.audius.co"),
              let d = try? await HTTP.dict(u),
              let hosts = d["data"] as? [String], let first = hosts.first else { return nil }
        return first
    }

    func search(_ keyword: String) async -> [Song] {
        guard let h = await AudiusProvider.endpoint() else { return [] }
        let u = h + "/v1/tracks/search?query=" + HTTP.enc(keyword) + "&app_name=OpenTune&limit=30"
        guard let url = HTTP.url(u), let d = try? await HTTP.dict(url),
              let rows = d["data"] as? [[String: Any]] else { return [] }

        return rows.compactMap { r -> Song? in
            guard let tid = r["id"] as? String else { return nil }
            let title = (r["title"] as? String) ?? "Unknown"
            let artist = ((r["user"] as? [String: Any])?["name"] as? String) ?? ""
            let art = ((r["artwork"] as? [String: Any])?["480x480"] as? String)
            let stream = h + "/v1/tracks/" + tid + "/stream?app_name=OpenTune"
            return Song(uid: "audius:" + tid,
                        title: title, artist: artist, album: "",
                        artwork: art.flatMap { HTTP.url($0) },
                        streamURL: HTTP.url(stream),
                        duration: r["duration"] as? Double ?? 0,
                        provider: id)
        }
    }
}

// MARK: - 4. Jamendo 独立音乐库（完整曲目，CC 授权）
struct JamendoProvider: MusicProvider {
    let id = "jamendo"
    let displayName = "Jamendo 独立音乐"
    let supportsFullTrack = true

    func search(_ keyword: String) async -> [Song] {
        let cid = SourceConfig.shared.jamendoClientID
        guard !cid.isEmpty else { return [] }
        let u = "https://api.jamendo.com/v3.0/tracks/?client_id=" + cid
            + "&format=json&limit=30&audioformat=mp32&namesearch=" + HTTP.enc(keyword)
        guard let url = HTTP.url(u), let d = try? await HTTP.dict(url),
              let rows = d["results"] as? [[String: Any]] else { return [] }

        return rows.compactMap { r -> Song? in
            guard let tid = r["id"] as? String ?? (r["id"] as? Int).map({ String($0) }) else { return nil }
            let audio = r["audio"] as? String
            return Song(uid: "jamendo:" + tid,
                        title: (r["name"] as? String) ?? "Unknown",
                        artist: (r["artist_name"] as? String) ?? "",
                        album: (r["album_name"] as? String) ?? "",
                        artwork: (r["image"] as? String).flatMap { HTTP.url($0) },
                        streamURL: audio.flatMap { HTTP.url($0) },
                        duration: (r["duration"] as? Int).map(Double.init) ?? 0,
                        provider: id)
        }
    }
}

// MARK: - 5. Internet Archive / Live Music Archive（公版与现场录音，完整音源）
struct ArchiveProvider: MusicProvider {
    let id = "archive"
    let displayName = "Archive.org 全曲"
    let supportsFullTrack = true

    func search(_ keyword: String) async -> [Song] {
        let q = "https://archive.org/advancedsearch.php?q=" + HTTP.enc("(collection:etree OR mediatype:audio) AND " + keyword)
            + "&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=creator&fl%5B%5D=year&rows=12&page=1&output=json"
        guard let url = HTTP.url(q), let d = try? await HTTP.dict(url),
              let resp = d["response"] as? [String: Any],
              let docs = resp["docs"] as? [[String: Any]] else { return [] }

        var songs: [Song] = []
        for doc in docs.prefix(6) {
            guard let ident = doc["identifier"] as? String else { continue }
            let title = (doc["title"] as? String) ?? ident
            let artist = (doc["creator"] as? String) ?? "Archive"
            let m = "https://archive.org/metadata/" + ident
            guard let mu = HTTP.url(m), let meta = try? await HTTP.dict(mu),
                  let files = meta["files"] as? [[String: Any]] else { continue }
            let mp3 = files.first {
                let fmt = ($0["format"] as? String) ?? ""
                let nm = ($0["name"] as? String) ?? ""
                return fmt.contains("MP3") && nm.hasSuffix(".mp3")
            }
            guard let name = mp3?["name"] as? String else { continue }
            let src = "https://archive.org/download/" + ident + "/" + HTTP.enc(name)
            songs.append(Song(uid: "archive:" + ident + ":" + name,
                              title: title, artist: artist, album: "Archive.org",
                              streamURL: HTTP.url(src),
                              duration: Double(mp3?["length"] as? String ?? "") ?? 0,
                              provider: id))
            if songs.count >= 12 { break }
        }
        return songs
    }
}

// MARK: - 6. 自建/第三方聚合源（用户可配，兼容 Meting / Subsonic / Navidrome）
struct CustomProvider: MusicProvider {
    let id = "custom"
    let displayName = "自定义聚合源"
    let supportsFullTrack = true

    func search(_ keyword: String) async -> [Song] {
        let cfg = SourceConfig.shared
        guard cfg.customEnabled, !cfg.customBase.isEmpty,
              let url = HTTP.url(cfg.customBase + cfg.customSearchPath + HTTP.enc(keyword)) else { return [] }
        guard let root = try? await HTTP.object(url, headers: cfg.customHeaders) else { return [] }
        guard let arr = CustomProvider.pickArray(root, path: cfg.customRootPath) else { return [] }

        return arr.compactMap { r -> Song? in
            let title = (r[cfg.kTitle] as? String) ?? ""
            let artist = (r[cfg.kArtist] as? String) ?? ""
            var stream = (r[cfg.kURL] as? String) ?? ""
            if stream.hasPrefix("/") { stream = cfg.customBase + stream }
            guard !title.isEmpty else { return nil }
            return Song(uid: "custom:" + title + artist,
                        title: title, artist: artist,
                        album: (r[cfg.kAlbum] as? String) ?? "",
                        artwork: ((r[cfg.kCover] as? String) ?? "").isEmpty ? nil : HTTP.url(r[cfg.kCover] as? String ?? ""),
                        streamURL: stream.isEmpty ? nil : HTTP.url(stream),
                        provider: id)
        }
    }

    /// 兼容 Meting(顶层数组) 与 Navidrome/Subsonic(嵌套对象) 两种返回体
    static func pickArray(_ root: Any, path: String) -> [[String: Any]]? {
        if let arr = root as? [[String: Any]] { return arr }
        let keys = path.split(separator: ".").map(String.init).filter { !$0.isEmpty }
        if keys.isEmpty {
            if let d = root as? [String: Any] {
                for v in d.values {
                    if let inner = v as? [[String: Any]] { return inner }
                    if let o = v as? [String: Any] {
                        for vv in o.values {
                            if let deep = vv as? [[String: Any]] { return deep }
                        }
                    }
                }
            }
            return nil
        }
        var cur: Any = root
        for k in keys {
            guard let o = cur as? [String: Any], let next = o[k] else { return nil }
            cur = next
        }
        return cur as? [[String: Any]]
    }
}
