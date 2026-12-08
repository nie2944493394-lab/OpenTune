import Foundation

/// 聚合搜索 + 直连解析：所有网络操作都有超时上限，慢源不阻塞播放
actor SearchEngine {
    static let shared = SearchEngine()

    private let providers: [MusicProvider] = [
        AudiusProvider(), ArchiveProvider(), JamendoProvider(),
        AppleCatalogProvider(), DeezerProvider(), CustomProvider()
    ]

    /// uid -> 已解析的直连地址（跳过 302，首字节更快）
    private var directCache: [String: URL] = [:]
    private var resolving: [String: Task<URL?, Never>] = [:]

    func activeProviders(_ includePreview: Bool) -> [MusicProvider] {
        let cfg = SourceConfig.shared
        return providers.filter { p in
            if !includePreview && !p.supportsFullTrack { return false }
            switch p.id {
            case "audius": return cfg.useAudius
            case "archive": return cfg.useArchive
            case "apple": return cfg.useApple
            case "deezer": return cfg.useDeezer
            default: return true
            }
        }
    }

    /// 流式搜索：谁的先回来谁先上屏
    func stream(_ keyword: String, includePreview: Bool) -> AsyncStream<[Song]> {
        let active = activeProviders(includePreview)
        return AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: [Song].self) { group in
                    for p in active {
                        group.addTask {
                            await Timeout.run(p.timeout, fallback: []) { await p.search(keyword) }
                        }
                    }
                    var seen = Set<String>()
                    for await batch in group {
                        var fresh: [Song] = []
                        for s in batch where seen.insert(s.matchKey).inserted {
                            fresh.append(s)
                        }
                        if !fresh.isEmpty { continuation.yield(fresh) }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// 一次性拿全量（供发现页等使用）
    func search(_ keyword: String, includePreview: Bool) async -> [Song] {
        var all: [Song] = []
        for await batch in stream(keyword, includePreview: includePreview) {
            all.append(contentsOf: batch)
        }
        return all
    }

    /// 把 Audius 的 302 跳转提前解掉，播放器直接打 CDN
    private func direct(_ url: URL) async -> URL {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        req.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        req.setValue("OpenTune/1.2 (iOS)", forHTTPHeaderField: "User-Agent")
        if let (_, resp) = try? await HTTP.session.data(for: req), let final = resp.url {
            return final
        }
        return url
    }

    func resolve(_ song: Song) async -> URL? {
        if let cached = directCache[song.uid] { return cached }
        if let running = resolving[song.uid] { return await running.value }

        let task = Task<URL?, Never> { [song] in
            var target = song.streamURL
            if target == nil || song.previewOnly {
                let key = song.title + " " + song.artist
                let hits = await Timeout.run(4.0, fallback: [Song]()) {
                    await AudiusProvider().search(key)
                }
                if let u = hits.first(where: { $0.streamURL != nil })?.streamURL { target = u }
            }
            guard let t = target else { return nil }
            let d = await self.direct(t)
            await self.storeDirect(song.uid, url: d)
            return d
        }
        resolving[song.uid] = task
        let result = await task.value
        resolving[song.uid] = nil
        return result
    }

    private func storeDirect(_ uid: String, url: URL) {
        directCache[uid] = url
        if directCache.count > 300 { directCache.removeAll() }
    }

    /// 预取下一首的直连地址，切歌秒开
    func prefetch(_ song: Song) {
        Task.detached(priority: .utility) {
            _ = await SearchEngine.shared.resolve(song)
        }
    }
}
