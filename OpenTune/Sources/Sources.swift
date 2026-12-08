import Foundation

protocol MusicProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    var supportsFullTrack: Bool { get }
    var timeout: Double { get }
    func search(_ keyword: String) async -> [Song]
}

extension MusicProvider {
    var timeout: Double { 4.0 }
}

/// Audius 发现节点缓存：避免每次搜索都先打一次 api.audius.co 做跳转发现
actor AudiusHost {
    static let shared = AudiusHost()
    private var host: String?
    private var stamp = Date.distantPast

    func current() async -> String? {
        if let h = host, Date().timeIntervalSince(stamp) < 1800 { return h }
        if let u = URL(string: "https://api.audius.co"),
           let d = try? await HTTP.dict(u, timeout: 4),
           let hosts = d["data"] as? [String],
           let first = hosts.first {
            host = first
            stamp = Date()
            return first
        }
        return host
    }
}

/// 超时竞速：慢的源直接放弃，不拖住整体
enum Timeout {
    static func run<T: Sendable>(_ seconds: Double, fallback: T, _ op: @escaping @Sendable () async -> T) async -> T {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await op() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(0.2, seconds) * 1_000_000_000))
                return nil
            }
            var out = fallback
            if let first = await group.next(), let value = first { out = value }
            group.cancelAll()
            return out
        }
    }
}

// MARK: - Audius（完整 mp3，主力音源）
struct AudiusProvider: MusicProvider {
    let id = "audius"
    let displayName = "Audius"
    let supportsFullTrack = true
    var timeout: Double { 4.5 }

    func search(_ keyword: String) async -> [Song] {
        guard let h = await AudiusHost.shared.current() else { return [] }
        let u = h + "/v1/tracks/search?query=" + HTTP.enc(keyword) + "&app_name=OpenTune&limit=25"
        guard let url = HTTP.url(u), let d = try? await HTTP.dict(url, timeout: 5),
              let rows = d["data"] as? [[String: Any]] else { return [] }

        return rows.compactMap { r -> Song? in
            guard let tid = r["id"] as? String else { return nil }
            let title = (r["title"] as? String) ?? "Unknown"
            let artist = ((r["user"] as? [String: Any])?["name"] as? String) ?? ""
            let art = ((r["artwork"] as? [String: Any])?["480x480"] as? String)
                ?? ((r["artwork"] as? [String: Any])?["150x150"] as? String)
            return Song(uid: "audius:" + tid,
                        title: title, artist: artist, album: "",
                        artwork: art.flatMap { HTTP.url($0) },
                        streamURL: HTTP.url(h + "/v1/tracks/" + tid + "/stream?app_name=OpenTune"),
                        duration: (r["duration"] as? NSNumber)?.doubleValue ?? 0,
                        provider: id)
        }
    }
}

// MARK: - Apple 目录（试听 + 封面）
struct AppleCatalogProvider: MusicProvider {
    let id = "apple"
    let displayName = "Apple 目录"
    let supportsFullTrack = false
    var timeout: Double { 3.5 }

    func search(_ keyword: String) async -> [Song] {
        let country = SourceConfig.shared.storefront
        let u = "https://itunes.apple.com/search?term=" + HTTP.enc(keyword)
            + "&media=music&entity=song&limit=25&country=" + country
        guard let url = HTTP.url(u), let d = try? await HTTP.dict(url, timeout: 4),
              let rows = d["results"] as? [[String: Any]] else { return [] }

        return rows.compactMap { r -> Song? in
            guard let tid = r["trackId"] as? Int else { return nil }
            let art = (r["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "300x300bb")
            return Song(uid: "apple:" + String(tid),
                        title: (r["trackName"] as? String) ?? "Unknown",
                        artist: (r["artistName"] as? String) ?? "",
                        album: (r["collectionName"] as? String) ?? "",
                        artwork: art.flatMap { HTTP.url($0) },
                        streamURL: (r["previewUrl"] as? String).flatMap { HTTP.url($0) },
                        duration: ((r["trackTimeMillis"] as? NSNumber)?.doubleValue ?? 0) / 1000,
                        provider: id,
                        previewOnly: true)
        }
    }
}

// MARK: - Deezer（试听）
struct DeezerProvider: MusicProvider {
    let id = "deezer"
    let displayName = "Deezer"
    let supportsFullTrack = false
    var timeout: Double { 3.5 }

    func search(_ keyword: String) async -> [Song] {
        let u = "https://api.deezer.com/search?q=" + HTTP.enc(keyword) + "&limit=25"
        guard let url = HTTP.url(u), let d = try? await HTTP.dict(url, timeout: 4),
              let data = d["data"] as? [[String: Any]] else { return [] }

        return data.compactMap { r -> Song? in
            guard let sid = r["id"] as? Int else { return nil }
            let albumObj = r["album"] as? [String: Any]
            return Song(uid: "deezer:" + String(sid),
                        title: (r["title"] as? String) ?? "Unknown",
                        artist: ((r["artist"] as? [String: Any])?["name"] as? String) ?? "",
                        album: (albumObj?["title"] as? String) ?? "",
                        artwork: (albumObj?["cover_medium"] as? String).flatMap { HTTP.url($0) },
                        streamURL: (r["preview"] as? String).flatMap { HTTP.url($0) },
                        duration: (r["duration"] as? NSNumber)?.doubleValue ?? 0,
                        provider: id,
                        previewOnly: true)
        }
    }
}

// MARK: - Jamendo（完整曲目，需 client_id）
struct JamendoProvider: MusicProvider {
    let id = "jamendo"
    let displayName = "Jamendo"
    let supportsFullTrack = true
    var timeout: Double { 4.0 }

    func search(_ keyword: String) async -> [Song] {
        let cid = SourceConfig.shared.jamendoClientID
        guard !cid.isEmpty else { return [] }
        let u = "https://api.jamendo.com/v3.0/tracks/?client_id=" + cid
            + "&format=json&limit=20&audioformat=mp32&namesearch=" + HTTP.enc(keyword)
        guard let url = HTTP.url(u), let d = try? await HTTP.dict(url, timeout: 5),
              let rows = d["results"] as? [[String: Any]] else { return [] }

        return rows.compactMap { r -> Song? in
            let rawId = r["id"] as? NSNumber
            guard let tid = (r["id"] as? String) ?? rawId.map({ String($0.intValue) }) else { return nil }
            return Song(uid: "jamendo:" + tid,
                        title: (r["name"] as? String) ?? "Unknown",
                        artist: (r["artist_name"] as? String) ?? "",
                        album: (r["album_name"] as? String) ?? "",
                        artwork: (r["image"] as? String).flatMap { HTTP.url($0) },
                        streamURL: (r["audio"] as? String).flatMap { HTTP.url($0) },
                        duration: (r["duration"] as? NSNumber)?.doubleValue ?? 0,
                        provider: id)
        }
    }
}

// MARK: - Archive.org（完整曲目，并发取元数据）
struct ArchiveProvider: MusicProvider {
    let id = "archive"
    let displayName = "Archive.org"
    let supportsFullTrack = true
    var timeout: Double { 5.0 }

    func search(_ keyword: String) async -> [Song] {
        let q = "https://archive.org/advancedsearch.php?q=" + HTTP.enc("(collection:etree OR collection:audio_music) AND " + keyword)
            + "&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=creator&rows=6&page=1&output=json"
        guard let url = HTTP.url(q), let d = try? await HTTP.dict(url, timeout: 5),
              let resp = d["response"] as? [String: Any],
              let docs = resp["docs"] as? [[String: Any]] else { return [] }

        var songs: [Song] = []
        await withTaskGroup(of: Song?.self) { group in
            for doc in docs.prefix(4) {
                group.addTask { await ArchiveProvider.track(doc) }
            }
            for await s in group {
                if let s { songs.append(s) }
            }
        }
        return songs
    }

    static func track(_ doc: [String: Any]) async -> Song? {
        guard let ident = doc["identifier"] as? String else { return nil }
        guard let mu = HTTP.url("https://archive.org/metadata/" + ident),
              let meta = try? await HTTP.dict(mu, timeout: 5),
              let files = meta["files"] as? [[String: Any]] else { return nil }
        let mp3 = files.first { f in
            let fmt = (f["format"] as? String) ?? ""
            let nm = (f["name"] as? String) ?? ""
            return fmt.contains("MP3") && nm.hasSuffix(".mp3")
        }
        guard let name = mp3?["name"] as? String else { return nil }
        let title = (doc["title"] as? String) ?? ident
        let src = "https://archive.org/download/" + ident + "/" + HTTP.enc(name)
        return Song(uid: "archive:" + ident + ":" + name,
                    title: title,
                    artist: (doc["creator"] as? String) ?? "Archive.org",
                    album: "Archive.org",
                    streamURL: HTTP.url(src),
                    duration: Double((mp3?["length"] as? String) ?? "") ?? 0,
                    provider: "archive")
    }
}

// MARK: - 自定义聚合源（Meting / Navidrome / Subsonic）
struct CustomProvider: MusicProvider {
    let id = "custom"
    let displayName = "自定义源"
    let supportsFullTrack = true
    var timeout: Double { 5.0 }

    func search(_ keyword: String) async -> [Song] {
        let cfg = SourceConfig.shared
        guard cfg.customEnabled, !cfg.customBase.isEmpty,
              let url = HTTP.url(cfg.customBase + cfg.customSearchPath + HTTP.enc(keyword)) else { return [] }
        guard let root = try? await HTTP.object(url, headers: cfg.customHeaders, timeout: 6),
              let arr = CustomProvider.pickArray(root, path: cfg.customRootPath) else { return [] }

        return arr.compactMap { r -> Song? in
            let title = (r[cfg.kTitle] as? String) ?? ""
            let artist = (r[cfg.kArtist] as? String) ?? ""
            var stream = (r[cfg.kURL] as? String) ?? ""
            if stream.hasPrefix("/") { stream = cfg.customBase + stream }
            guard !title.isEmpty else { return nil }
            let cover = (r[cfg.kCover] as? String) ?? ""
            return Song(uid: "custom:" + title + artist,
                        title: title, artist: artist,
                        album: (r[cfg.kAlbum] as? String) ?? "",
                        artwork: cover.isEmpty ? nil : HTTP.url(cover),
                        streamURL: stream.isEmpty ? nil : HTTP.url(stream),
                        provider: id)
        }
    }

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
