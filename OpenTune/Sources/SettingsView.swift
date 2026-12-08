import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var cfg: SourceConfig
    @EnvironmentObject var lib: LibraryStore

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("播放"), footer: Text("默认关闭：列表里只有能完整播放的歌。打开后才会混入 30 秒试听条目。")) {
                    Toggle("包含 30 秒试听源（Apple / Deezer）", isOn: $cfg.includePreview)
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

                Section(header: Text("Jamendo Client ID"), footer: Text("在 developer.jamendo.com 免费注册获取，填后可解锁完整曲库")) {
                    TextField("client_id", text: $cfg.jamendoClientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: cfg.jamendoClientID) { _ in cfg.save() }
                }

                Section(header: Text("自定义聚合源"),
                        footer: Text("支持任意返回 JSON 数组的接口，例如 Meting API: /api?server=netease&type=search&id=关键词")) {
                    Toggle("启用", isOn: $cfg.customEnabled)
                        .onChange(of: cfg.customEnabled) { _ in cfg.save() }
                    TextField("接口根地址 https://your.host", text: $cfg.customBase)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: cfg.customBase) { _ in cfg.save() }
                    TextField("搜索路径 /api?type=search&id=", text: $cfg.customSearchPath)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: cfg.customSearchPath) { _ in cfg.save() }
                    TextField("结果数组路径 如 subsonic-response.searchResult3.song", text: $cfg.customRootPath)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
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
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("音源引擎")
                        Spacer()
                        Text("Apple · Deezer · Audius · Jamendo · Archive").font(.system(size: 11))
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
                if loading {
                    ProgressView("加载热门…")
                } else {
                    List {
                        if !lib.history.isEmpty {
                            Section("最近播放") {
                                ForEach(lib.history.prefix(8)) { s in
                                    SongRow(song: s, list: Array(lib.history.prefix(8)))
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

    @MainActor private func load() async {
        guard trending.isEmpty else { return }
        loading = true
        let r = await SearchEngine.shared.search("trending hits", includePreview: true)
        await MainActor.run {
            trending = Array(r.prefix(20))
            loading = false
        }
    }
}
