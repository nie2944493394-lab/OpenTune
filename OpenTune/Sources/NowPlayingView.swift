import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var lib: LibraryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            BackgroundBlur(url: player.current?.artwork)
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 8)
                CachedArtwork(url: player.current?.artwork, size: 285, radius: 22)
                    .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                    .scaleEffect(player.isPlaying ? 1 : 0.92)
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: player.isPlaying)
                    .overlay {
                        if player.isLoading {
                            ZStack {
                                RoundedRectangle(cornerRadius: 22).fill(.black.opacity(0.35))
                                VStack(spacing: 8) {
                                    ProgressView().tint(.white)
                                    Text("缓冲中…").font(.system(size: 11)).foregroundColor(.white)
                                }
                            }
                        }
                    }
                Spacer(minLength: 8)
                titleBlock
                progressBlock
                if let err = player.error {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                        .padding(.top, 6)
                }
                controls
                QueueList().padding(.top, 14)
                Spacer(minLength: 12)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.system(size: 18, weight: .semibold))
            }
            Spacer()
            Text(player.current?.provider.uppercased() ?? "正在播放")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
            Spacer()
            Button {
                if let s = player.current { lib.toggleFavorite(s) }
            } label: {
                Image(systemName: player.current.map { lib.isFavorite($0) } == true ? "heart.fill" : "heart")
                    .foregroundColor(.pink)
            }
        }
        .padding(.horizontal, 22).padding(.top, 12)
    }

    private var titleBlock: some View {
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
    }

    private var progressBlock: some View {
        VStack(spacing: 2) {
            Slider(value: Binding(
                get: { min(player.progress, max(player.duration, 1)) },
                set: { v in player.seek(to: v) }
            ), in: 0...max(player.duration, 1))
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
    }

    private var controls: some View {
        HStack(spacing: 34) {
            Button { player.shuffle.toggle() } label: {
                Image(systemName: "shuffle").foregroundColor(player.shuffle ? .pink : .secondary)
            }
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 26))
            }
            Button { player.toggle() } label: {
                if player.isLoading {
                    ProgressView().scaleEffect(1.4).frame(width: 68, height: 68)
                } else {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 68))
                        .foregroundColor(.primary)
                }
            }
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 26))
            }
            Button { player.repeatAll.toggle() } label: {
                Image(systemName: "repeat").foregroundColor(player.repeatAll ? .pink : .secondary)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 18)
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
        if player.queue.count > 1 {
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
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.black
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: g.size.width, height: g.size.height)
                        .blur(radius: 60)
                        .opacity(0.45)
                }
                LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0.85)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .task(id: url) {
            guard let url, image == nil else { return }
            if let c = ImageCache.shared.get(url) { image = c; return }
            if let (d, _) = try? await HTTP.session.data(from: url), let img = UIImage(data: d) {
                ImageCache.shared.put(url, img)
                image = img
            }
        }
    }
}
