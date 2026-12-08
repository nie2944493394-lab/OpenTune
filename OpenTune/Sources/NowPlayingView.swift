import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var lib: LibraryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            BackgroundBlur(url: player.current?.artwork)
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 18, weight: .semibold))
                    }
                    Spacer()
                    Text("正在播放").font(.system(size: 12, weight: .medium)).foregroundColor(.secondary)
                    Spacer()
                    Button {
                        if let s = player.current { lib.toggleFavorite(s) }
                    } label: {
                        Image(systemName: player.current.map { lib.isFavorite($0) } == true ? "heart.fill" : "heart")
                            .foregroundColor(.pink)
                    }
                }
                .padding(.horizontal, 22).padding(.top, 12)

                Spacer(minLength: 8)

                ArtworkView(url: player.current?.artwork, size: 290, radius: 22)
                    .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                    .scaleEffect(player.isPlaying ? 1 : 0.92)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: player.isPlaying)

                Spacer(minLength: 8)

                VStack(spacing: 4) {
                    Text(player.current?.title ?? "未在播放")
                        .font(.system(size: 21, weight: .bold))
                        .lineLimit(1)
                    Text(player.current?.artist ?? "")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 26)

                // 进度条
                VStack(spacing: 2) {
                    Slider(value: Binding(
                        get: { player.progress },
                        set: { v in player.seek(to: v) }
                    ), in: 0...max(player.duration, 1)) { editing in
                        if !editing { player.seek(to: player.progress) }
                    }
                    .accentColor(.pink)

                    HStack {
                        Text(fmt(player.progress))
                        Spacer()
                        Text(fmt(player.duration))
                    }
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, 26)
                .padding(.top, 10)

                // 控制键
                HStack(spacing: 34) {
                    Button { player.shuffle.toggle() } label: {
                        Image(systemName: "shuffle")
                            .foregroundColor(player.shuffle ? .pink : .secondary)
                    }
                    Button { player.previous() } label: {
                        Image(systemName: "backward.fill").font(.system(size: 26))
                    }
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 68))
                            .foregroundColor(.primary)
                    }
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 26))
                    }
                    Button { player.repeatAll.toggle() } label: {
                        Image(systemName: "repeat")
                            .foregroundColor(player.repeatAll ? .pink : .secondary)
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 18)

                QueueList()
                    .padding(.top, 14)

                Spacer(minLength: 12)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func fmt(_ t: Double) -> String {
        guard t.isFinite, t > 0 else { return "0:00" }
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct QueueList: View {
    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        if !player.queue.isEmpty {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(player.queue.indices), id: \.self) { i in
                        let s = player.queue[i]
                        HStack(spacing: 10) {
                            Text(String(i + 1))
                                .font(.system(size: 11))
                                .foregroundColor(i == player.index ? .pink : .secondary)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.title).font(.system(size: 13)).lineLimit(1)
                                Text(s.artist).font(.system(size: 10)).foregroundColor(.secondary).lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 26).padding(.vertical, 7)
                        .background(i == player.index ? Color.pink.opacity(0.12) : Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task { await player.play(s, in: player.queue) }
                        }
                    }
                }
            }
            .frame(maxHeight: 190)
        }
    }
}

struct BackgroundBlur: View {
    let url: URL?

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.black
                if let url {
                    AsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                            .frame(width: g.size.width, height: g.size.height)
                            .blur(radius: 60)
                            .opacity(0.45)
                    } placeholder: { Color.black }
                }
                LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0.85)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
    }
}
