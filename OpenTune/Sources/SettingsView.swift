import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var cfg: SourceConfig
    @EnvironmentObject var lib: LibraryStore

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("音源开关"),
                        footer: Text("关掉连不上的源可以明显加快搜索。Audius 是开箱即用的完整音源。")) {
                    Toggle("Audius（完整曲目）", isOn: $cfg.useAudius).onChange(of: cfg.useAudius) { _ in cfg.save() }
                    Toggle("Archive.org（完整曲目）", isOn: $cfg.useArchive).onChange(of: cfg.useArchive) { _ in cfg.save() }
                    Toggle("Apple 目录（仅 30 秒）", isOn: $cfg.useApple).onChange(of: cfg.useApple) { _ in cfg.save() }
                    Toggle("Deezer（仅 30 秒）", isOn: $cfg.useDeezer).onChange(of: cfg.useDeezer) { _ in cfg.save() }
                }

                Section(header: Text("播放"),
                        footer: Text("默认只出完整曲目。打开后才会混入 30 秒试听条目。")) {
                    Toggle("包含 30 秒试听源", isOn: $cfg.includePreview)
                        .onChange(of: cfg.includePreview) { _ in cfg.save() }
                }

                Section(header: Text("Apple 目录地区")) {
                    Picker("Storefront", selection: $cfg.storefront) {
                        ForEach(["cn", "us", "jp", "hk", "tw", "gb", "kr", "de"], id: \.self) { c in
                            Text(c.uppercased()).tag(c)
                        }
                    }
                    .onChange(of: cfg.storefront) { _ in cfg.save() }
                }

                Section(header: Text("Jamendo Client ID"),
                        footer: Text("在 developer.jamendo.com 免费注册。近期官方会停用公共示例 key，请用自己的。")) {
                    TextField("client_id", text: $cfg.jamendoClientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: cfg.jamendoClientID) { _ in cfg.save() }
                }

                Section(header: Text("自定义聚合源"),
                        footer: Text("Meting: /api?server=netease&type=search&id= ｜ Navidrome: /rest/search3?...&query=")) {
                    Toggle("启用", isOn: $cfg.customEnabled)
                        .onChange(of: cfg.customEnabled) { _ in cfg.save() }
                    TextField("https://your.host", text: $cfg.customBase)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: cfg.customBase) { _ in cfg.save() }
                    TextField("搜索路径", text: $cfg.customSearchPath)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: cfg.customSearchPath) { _ in cfg.save() }
                    TextField("数组路径 如 subsonic-response.searchResult3.song", text: $cfg.customRootPath)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onChange(of: cfg.customRootPath) { _ in cfg.save() }
                }

                Section(header: Text("数据")) {
                    NavigationLink("我的收藏（\(lib.favorites.count)）") { FavoritesView() }
                    NavigationLink("播放历史（\(lib.history.count)）") { HistoryView() }
                }

                Section(header: Text("关于")) {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("我的")
        }
        .navigationViewStyle(.stack)
    }
}

struct FavoritesView: View {
    @EnvironmentObject var lib: LibraryStore

    var body: some View {
        Group {
            if lib.favorites.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "heart").font(.system(size: 40)).foregroundColor(.secondary)
                    Text("还没有收藏").foregroundColor(.secondary)
                }
            } else {
                List(lib.favorites) { s in
                    SongRow(song: s, list: lib.favorites)
                }
                .listStyle(.plain)
            }
        }
    }
}

struct HistoryView: View {
    @EnvironmentObject var lib: LibraryStore

    var body: some View {
        List(lib.history) { s in
            SongRow(song: s, list: lib.history)
        }
        .listStyle(.plain)
        .navigationTitle("播放历史")
    }
}

struct DiscoveryView: View {
    @EnvironmentObject var lib: LibraryStore
    @State private var trending: [Song] = []
    @State private var loading = false

    var body: some View {
        NavigationView {
            Group {
                if loading && trending.isEmpty {
                    ProgressView("加载热门…")
                } else {
                    List {
                        if !lib.history.isEmpty {
                            Section("最近播放") {
                                ForEach(lib.history.prefix(10)) { s in
                                    SongRow(song: s, list: Array(lib.history.prefix(10)))
                                }
                            }
                        }
                        Section("热门趋势") {
                            ForEach(trending) { s in
                                SongRow(song: s, list: trending)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("发现")
            .task { await load() }
        }
        .navigationViewStyle(.stack)
    }

    @MainActor
    private func load() async {
        guard trending.isEmpty, !loading else { return }
        loading = true
        let r = await SearchEngine.shared.search("chill", includePreview: false)
        trending = Array(r.prefix(30))
        loading = false
    }
}
