import Foundation

/// 聚合搜索：多源并发，去重，按可用性排序
actor SearchEngine {
    static let shared = SearchEngine()

    private let providers: [MusicProvider] = [
        AppleCatalogProvider(), DeezerProvider(), AudiusProvider(),
        JamendoProvider(), ArchiveProvider(), CustomProvider()
    ]

    func search(_ keyword: String, includePreview: Bool) async -> [Song] {
        let active = providers.filter { includePreview || $0.supportsFullTrack }
        var all: [Song] = []
        await withTaskGroup(of: [Song].self) { group in
            for p in active {
                group.addTask { await p.search(keyword) }
            }
            for await batch in group { all.append(contentsOf: batch) }
        }
        return dedupe(all)
    }

    private func dedupe(_ songs: [Song]) -> [Song] {
        var seen: [String: Int] = [:]
        var out: [Song] = []
        for s in songs {
            let k = (s.title + "|" + s.artist).lowercased()
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "(", with: "")
                .replacingOccurrences(of: ")", with: "")
            if let idx = seen[k] {
                // 保留完整音源，试听片段只作为补位
                if out[idx].previewOnly && !s.previewOnly { out[idx] = s }
            } else {
                seen[k] = out.count
                out.append(s)
            }
        }
        return out.sorted {
            if $0.previewOnly != $1.previewOnly { return !$0.previewOnly }
            return $0.title < $1.title
        }
    }

    /// 根据标题+歌手在完整音源源里找一条可播放流
    func resolve(_ song: Song) async -> URL? {
        if let u = song.streamURL, !song.previewOnly { return u }
        let key = song.title + " " + song.artist
        let active = providers.filter { $0.supportsFullTrack }
        for p in active {
            let hits = await p.search(key)
            if let m = hits.first(where: { $0.streamURL != nil && $0.title.lowercased().contains(song.title.lowercased().prefix(6)) }),
               let u = m.streamURL { return u }
        }
        return song.streamURL
    }
}
