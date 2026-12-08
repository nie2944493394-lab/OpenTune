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
    @Published var progress: Double = 0
    @Published var duration: Double = 0
    @Published var repeatAll = true
    @Published var shuffle = false

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObs: NSObjectProtocol?

    init() {
        addPeriodicObserver()
        endObs = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.next(auto: true) }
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

    // MARK: 播放控制
    func play(_ song: Song, in list: [Song]? = nil) async {
        let stream = await SearchEngine.shared.resolve(song)
        guard let stream else { return }
        if let list, !list.isEmpty {
            queue = list
            index = list.firstIndex(of: song) ?? 0
        } else if queue.isEmpty {
            queue = [song]; index = 0
        }
        var headers: [String: String] = [:]
        if !song.headers.isEmpty { headers = song.headers }
        let asset = AVURLAsset(url: stream, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        current = song
        isPlaying = true
        player.play()
        AudioSession.activate()
        updateNowPlayingInfo()
    }

    func toggle() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        player.pause(); isPlaying = false
        MPNowPlayingInfoCenter.default().playbackState = .paused
    }

    func resume() {
        player.play(); isPlaying = true
        MPNowPlayingInfoCenter.default().playbackState = .playing
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        var target = index + 1
        if shuffle, queue.count > 1 {
            repeat { target = Int.random(in: 0..<queue.count) } while target == index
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

    var currentIndexInQueue: Int? { queue.isEmpty ? nil : index }

    // MARK: 锁屏 / 控制中心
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

// MARK: - 远程控制（耳机线控 / 锁屏 / CarPlay）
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
