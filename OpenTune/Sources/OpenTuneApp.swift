import SwiftUI
import AVFoundation
import MediaPlayer

@main
struct OpenTuneApp: App {
    @StateObject private var lib = LibraryStore.shared
    @StateObject private var player = PlayerEngine.shared
    @StateObject private var cfg = SourceConfig.shared

    init() {
        AudioSession.activate()
        RemoteCommands.attach()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(lib)
                .environmentObject(player)
                .environmentObject(cfg)
                .preferredColorScheme(.dark)
        }
    }
}

enum AudioSession {
    static func activate() {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try s.setActive(true)
        } catch {
            NSLog("audio session: " + error.localizedDescription)
        }
    }
}
