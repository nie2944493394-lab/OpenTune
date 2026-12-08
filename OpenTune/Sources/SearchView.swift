import SwiftUI

struct SearchView: View {
    @EnvironmentObject var cfg: SourceConfig
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var player: PlayerEngine

    @State private var keyword = ""
    @State private var results: [Song] = []
    @State private var loading = false
    @State private var searched = false

    private let hot = ["周杰伦", "Taylor Swift", "Lofi", "Billie Eilish", "粤语经典",
                       "The Weeknd", "钢琴", "摇滚", "Adele", "jazz"]

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                        TextField("搜索歌曲 / 歌手 / 专辑", text: $keyword)
                            .submitLabel(.search)
                            .onSubmit { Task { await run() } }
                        if !keyword.isEmpty {
                            Button { keyword = ""; results = []; searched = false } label: {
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

                if loading {
                    ProgressView("多源聚合中…").padding(.top, 40)
                    Spacer()
                } else if results.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(searched ? "没有找到结果，试试其它关键词" : "热门搜索")
                                .font(.system(size: 13)).foregroundColor(.secondary)
                            FlexibleTags(items: hot) { k in
                                keyword = k
                                Task { await run() }
                            }
                            SourceHint()
                        }
                        .padding(16)
                    }
                } else {
                    List {
                        Section {
                            ForEach(results) { s in
                                SongRow(song: s, list: results)
                            }
                        } header: {
                            Text("\(results.count) 首完整曲目 · 已合并去重").font(.system(size: 12))
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("OpenTune")
        }
        .navigationViewStyle(.stack)
    }

    @MainActor private func run() async {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        loading = true
        let r = await SearchEngine.shared.search(q, includePreview: cfg.includePreview)
        await MainActor.run {
            results = r
            loading = false
            searched = true
        }
    }
}

struct SourceHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("音源说明").font(.system(size: 12, weight: .semibold)).foregroundColor(.secondary)
            Text("· 当前只显示可完整播放的音源：Audius / Jamendo / Archive.org\n· 想要主流热门歌，在「我的 → 自定义聚合源」填入你自己的 Meting 或 Navidrome 接口\n· 需要 30 秒试听和封面时，在「我的 → 播放」里打开试听源")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineSpacing(3)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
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
            ArtworkView(url: song.artwork, size: 52, radius: 8)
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
                }
                Text(song.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Text(song.provider)
                    .font(.system(size: 9))
                    .foregroundColor(.secondary.opacity(0.7))
            }
            Spacer()
            Button {
                lib.toggleFavorite(song)
            } label: {
                Image(systemName: lib.isFavorite(song) ? "heart.fill" : "heart")
                    .foregroundColor(lib.isFavorite(song) ? .pink : .secondary)
                    .font(.system(size: 16))
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Task {
                lib.record(song)
                await player.play(song, in: list.isEmpty ? [song] : list)
            }
        }
    }
}
