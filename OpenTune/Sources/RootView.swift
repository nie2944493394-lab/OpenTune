import SwiftUI

struct RootView: View {
    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView {
                SearchView()
                    .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                DiscoveryView()
                    .tabItem { Label("发现", systemImage: "sparkles") }
                FavoritesView()
                    .tabItem { Label("收藏", systemImage: "heart.fill") }
                SettingsView()
                    .tabItem { Label("我的", systemImage: "person.crop.circle") }
            }
            .accentColor(.pink)

            if player.current != nil {
                MiniPlayer()
                    .padding(.bottom, 49)
                    .transition(.move(edge: .bottom))
            }
        }
    }
}

struct MiniPlayer: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var lib: LibraryStore
    @State private var showNowPlaying = false

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(url: player.current?.artwork, size: 42, radius: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.current?.title ?? "")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Text(player.current?.artist ?? "")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.primary)
            }
            .buttonStyle(.plain)
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 17))
                    .foregroundColor(.primary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            GeometryReader { g in
                Rectangle()
                    .fill(Color.pink)
                    .frame(width: g.size.width * CGFloat(min(1.0, max(0.0, player.duration > 0 ? player.progress / player.duration : 0))), height: 2)
            }
            .frame(height: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 8)
        .onTapGesture { showNowPlaying = true }
        .sheet(isPresented: $showNowPlaying) {
            NowPlayingView()
                .environmentObject(player)
                .environmentObject(lib)
        }
    }
}

struct ArtworkView: View {
    let url: URL?
    var size: CGFloat = 56
    var radius: CGFloat = 10

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img): img.resizable().scaledToFill()
                    default:
                        LinearGradient(colors: [.pink.opacity(0.5), .purple.opacity(0.4)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                            .overlay(Image(systemName: "music.note").foregroundColor(.white.opacity(0.7)))
                    }
                }
            } else {
                LinearGradient(colors: [.pink.opacity(0.5), .purple.opacity(0.4)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(Image(systemName: "music.note").foregroundColor(.white.opacity(0.7)))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
