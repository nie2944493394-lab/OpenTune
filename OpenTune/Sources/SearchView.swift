import SwiftUI

@MainActor
final class SearchModel: ObservableObject {
    @Published var results: [Song] = []
    @Published var loading = false
    @Published var searched = false
    @Published var sourceStatus: [String: String] = [:]

    private var task: Task<Void, Never>?

    func run(_ keyword: String) {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        task?.cancel()
        results = []
        sourceStatus = [:]
        loading = true
        searched = true

        task = Task { [weak self] in
            let engine = SearchEngine.shared
            let active = await engine.activeProviders(SourceConfig.shared.includePreview)
            var seen = Set<String>()
            for p in active { self?.sourceStatus[p.displayName] = "..." }

            for await batch in await engine.stream(q, includePreview: SourceConfig.shared.includePreview) {
                guard let self, !Task.isCancelled else { return }
                var fresh: [Song] = []
                for s in batch where seen.insert(s.matchKey).inserted {
                    fresh.append(s)
                }
                if !fresh.isEmpty {
                    self.results.append(contentsOf: fresh)
                    for p in Set(fresh.map({ $0.provider })) {
                        let name = active.first(where: { $0.id == p })?.displayName ?? p
                        self.sourceStatus[name] = "\(fresh.filter { $0.provider == p }.count)"
                    }
                }
            }
            guard let self else { return }
            for (k, v) in self.sourceStatus where v == "..." { self.sourceStatus[k] = "无结果" }
            self.loading = false
        }
    }

    func cancel() { task?.cancel(); loading = false }
}

struct SearchView: View {
    @EnvironmentObject var cfg: SourceConfig
    @StateObject private var model = SearchModel()
    @State private var keyword = ""

    private let hot = ["lofi", "jazz", "piano", "chill", "rock", "electronic",
                       "acoustic", "hip hop", "ambient", "classical"]

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                searchBar
                if model.loading && model.results.isEmpty {
                    loadingHUD
                } else if model.results.isEmpty {
                    emptyState
                } else {
                    resultList
                }
            }
            .navigationTitle("OpenTune")
        }
        .navigationViewStyle(.stack)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("搜索歌名 / 歌手", text: $keyword)
                    .submitLabel(.search)
                    .onSubmit { model.run(keyword) }
                if !keyword.isEmpty {
                    Button { keyword = ""; model.results = []; model.searched = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Color(.secondarySystemBackground))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private var loadingHUD: some View {
        VStack(spacing: 14) {
            ProgressView()
            Text("正在并行搜索音源…").font(.system(size: 12)).foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(model.sourceStatus.sorted(by: { $0.key < $1.key }), id: \.key) { k, v in
                    HStack {
                        Text(k).font(.system(size: 11)).foregroundColor(.secondary)
                        Spacer()
                        Text(v).font(.system(size: 11)).foregroundColor(v == "无结果" ? .secondary : .pink)
                    }
                }
            }
            .frame(width: 220)
        }
        .padding(.top, 50)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var emptyState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.searched ? "没有结果，换关键词试试" : "热门搜索")
                    .font(.system(size: 13)).foregroundColor(.secondary)
                FlexibleTags(items: hot) { k in
                    keyword = k
                    model.run(k)
                }
                sourceHint
            }
            .padding(16)
        }
    }

    private var sourceHint: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("当前音源").font(.system(size: 12, weight: .semibold)).foregroundColor(.secondary)
            Text("· Audius 完整曲目，开箱可用\n· 想听主流热门歌，在「我的 → 自定义聚合源」填你的 Meting / Navidrome\n· 慢速源已在设置里可单独关闭，关掉能明显提速")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineSpacing(3)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var resultList: some View {
        List {
            Section {
                ForEach(model.results) { s in
                    SongRow(song: s, list: model.results)
                }
            } header: {
                HStack {
                    Text("\(model.results.count) 首")
                    Spacer()
                    if model.loading { ProgressView().scaleEffect(0.6) }
                }
                .font(.system(size: 11))
            }
        }
        .listStyle(.plain)
    }
}

struct FlexibleTags: View {
    let items: [String]
    let onTap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], spacing: 8) {
            ForEach(items, id: \.self) { t in
                Button { onTap(t) } label: {
                    Text(t)
                        .font(.system(size: 13))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct SongRow: View {
    let song: Song
    var list: [Song] = []
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        HStack(spacing: 12) {
            CachedArtwork(url: song.artwork, size: 52, radius: 8)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(song.title)
                        .font(.system(size: 15, weight: .medium))
                        .lineLimit(1)
                    if song.previewOnly {
                        Text("试听")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 4).padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.2))
                            .foregroundColor(.orange)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    if player.current?.uid == song.uid {
                        Image(systemName: "waveform")
                            .font(.system(size: 10))
                            .foregroundColor(.pink)
                    }
                }
                Text(song.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button { lib.toggleFavorite(song) } label: {
                Image(systemName: lib.isFavorite(song) ? "heart.fill" : "heart")
                    .foregroundColor(lib.isFavorite(song) ? .pink : .secondary)
                    .font(.system(size: 16))
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            lib.record(song)
            Task { await player.play(song, in: list.isEmpty ? [song] : list) }
        }
    }
}

/// 磁盘级封面缓存，避免列表滚动重复解码
struct CachedArtwork: View {
    let url: URL?
    var size: CGFloat = 56
    var radius: CGFloat = 10
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [.pink.opacity(0.5), .purple.opacity(0.4)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(Image(systemName: "music.note").foregroundColor(.white.opacity(0.7)))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .task(id: url) { await load() }
    }

    private func load() async {
        guard let url, image == nil else { return }
        if let cached = ImageCache.shared.get(url) { image = cached; return }
        guard let (data, _) = try? await HTTP.session.data(from: url),
              let img = UIImage(data: data) else { return }
        ImageCache.shared.put(url, img)
        image = img
    }
}

final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()
    private let cache = NSCache<NSURL, UIImage>()
    private init() { cache.countLimit = 300 }

    func get(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }
    func put(_ url: URL, _ img: UIImage) { cache.setObject(img, forKey: url as NSURL) }
}
