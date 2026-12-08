import Foundation
import AVFoundation
import MediaPlayer

@MainActor
final class PlayerEngine: ObservableObject {
    static let shared = PlayerEngine()

    @Published var current: Song?
    @Published var queue: [Song] = []
    @Published var index: Int = 0
    @Published var isPlaying = false
    @Published var isLoading = false
    @Published var error: String?
    @Published var progress: Double = 0
    @Published var duration: Double = 0
    @Published var repeatAll = true
    @Published var shuffle = false

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObs: NSObjectProtocol?
    private var statusObs: NSKeyValueObservation?
    private var controlObs: NSKeyValueObservation?
    private var loadGuard: Task<Void, Never>?

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        player.actionAtItemEnd = .pause
        addPeriodicObserver()
        endObs = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.next(auto: true) }
        }
        controlObs = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            Task { @MainActor in
                guard let self else { return }
                if p.timeControlStatus == .playing { self.isLoading = false }
            }
        }
        RemoteCommands.provider = self
    }

    private func addPeriodicObserver() {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main
        ) { [weak self] t in
            Task { @MainActor in
                guard let self else { return }
                self.progress = t.seconds.isFinite ? t.seconds : 0
                if let d = self.player.currentItem?.duration.seconds, d.isFinite, d > 0 {
                    self.duration = d
                }
                self.updateNowPlayingInfo()
            }
        }
    }

    // MARK: 播放
    func play(_ song: Song, in list: [Song]? = nil) async {
        if let list, !list.isEmpty {
            queue = list
            index = list.firstIndex(of: song) ?? 0
        } else if queue.isEmpty || !queue.contains(where: { $0.uid == song.uid }) {
            queue = [song]
            index = 0
        }

        current = song
        error = nil
        isLoading = true
        isPlaying = true

        loadGuard?.cancel()
        loadGuard = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 9 * 1_000_000_000)
            guard let self, self.isLoading else { return }
            self.isLoading = false
            if self.error == nil { self.error = "音源 9 秒未响应，已跳过" }
            // 自动换下一首，避免卡死在坏链上
            if !self.queue.isEmpty && self.queue.count > 1 {
                self.next(auto: true)
            }
        }

        guard let url = await SearchEngine.shared.resolve(song) else {
            isLoading = false
            error = song.previewOnly ? "该曲目只有试听片段，未找到完整音源" : "未找到可播放地址"
            return
        }
        start(url: url, song: song)
        warmNext()
    }

    private func start(url: URL, song: Song) {
        var headers: [String: String] = [:]
        if !song.headers.isEmpty { headers = song.headers }
        let options: [String: Any] = headers.isEmpty ? [:] : ["AVURLAssetHTTPHeaderFieldsKey": headers]
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 3
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = true

        statusObs = item.observe(\.status, options: [.new, .initial]) { [weak self] it, _ in
            Task { @MainActor in
                guard let self else { return }
                switch it.status {
                case .readyToPlay:
                    self.isLoading = false
                    if self.error != nil { self.error = nil }
                case .failed:
                    self.isLoading = false
                    self.error = it.error?.localizedDescription ?? "无法加载该音源"
                default:
                    break
                }
            }
        }

        player.replaceCurrentItem(with: item)
        player.play()
        AudioSession.activate()
        updateNowPlayingInfo()
    }

    private func warmNext() {
        guard queue.count > 1 else { return }
        let nextIdx = (index + 1) % queue.count
        let upcoming = queue[nextIdx]
        Task.detached(priority: .utility) {
            await SearchEngine.shared.prefetch(upcoming)
        }
    }

    func toggle() { isPlaying ? pause() : resume() }

    func pause() {
        player.pause()
        isPlaying = false
        MPNowPlayingInfoCenter.default().playbackState = .paused
    }

    func resume() {
        if player.currentItem == nil, let s = current {
            Task { await play(s) }
            return
        }
        player.play()
        isPlaying = true
        AudioSession.activate()
        updateNowPlayingInfo()
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        var target = index + 1
        if shuffle, queue.count > 1 {
            var guardCount = 0
            repeat { target = Int.random(in: 0..<queue.count); guardCount += 1 } while target == index && guardCount < 8
        }
        if target >= queue.count {
            if repeatAll || auto { target = 0 } else { pause(); return }
        }
        index = target
        let s = queue[target]
        Task { await play(s) }
    }

    func previous() {
        guard !queue.isEmpty else { return }
        index = index > 0 ? index - 1 : queue.count - 1
        let s = queue[index]
        Task { await play(s) }
    }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }

    private func updateNowPlayingInfo() {
        guard let s = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: s.title,
            MPMediaItemPropertyArtist: s.artist,
            MPMediaItemPropertyAlbumTitle: s.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

@MainActor
enum RemoteCommands {
    static var provider: PlayerEngine?

    static func attach() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { _ in
            Task { @MainActor in RemoteCommands.provider?.resume() }; return .success
        }
        c.pauseCommand.addTarget { _ in
            Task { @MainActor in RemoteCommands.provider?.pause() }; return .success
        }
        c.togglePlayPauseCommand.addTarget { _ in
            Task { @MainActor in RemoteCommands.provider?.toggle() }; return .success
        }
        c.nextTrackCommand.addTarget { _ in
            Task { @MainActor in RemoteCommands.provider?.next() }; return .success
        }
        c.previousTrackCommand.addTarget { _ in
            Task { @MainActor in RemoteCommands.provider?.previous() }; return .success
        }
        c.changePlaybackPositionCommand.addTarget { e in
            guard let ev = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in RemoteCommands.provider?.seek(to: ev.positionTime) }
            return .success
        }
    }
}
