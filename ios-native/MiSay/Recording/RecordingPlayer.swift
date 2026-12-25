import AVFoundation
import Observation

/// 還沒決定的錄音重播一下（2026-12-25）：一次只播一段，再按一次暫停，換一段就從頭。
/// 離開那一頁、按了任何一顆決定的鈕都要叫 `stop()`。
@MainActor
@Observable
final class RecordingPlayer {
    private static let tickMilliseconds = 100

    private(set) var playingURL: URL?
    /// 播到幾成，0 到 1；沒在播、播完了是 0。
    private(set) var progress: Double = 0
    /// 打不開的那一段。
    private(set) var failedURL: URL?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ticking: Task<Void, Never>?

    func isPlaying(_ url: URL) -> Bool {
        playingURL == url
    }

    func toggle(_ url: URL) {
        if isPlaying(url) {
            player?.pause()
            playingURL = nil
            ticking?.cancel()
            return
        }
        guard let player = loadedPlayer(for: url), player.play() else {
            failedURL = url
            return
        }
        failedURL = nil
        playingURL = url
        ticking?.cancel()
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(Self.tickMilliseconds))
                guard !Task.isCancelled, self?.update() == true else {
                    return
                }
            }
        }
    }

    func stop() {
        ticking?.cancel()
        ticking = nil
        player?.stop()
        player = nil
        playingURL = nil
        progress = 0
    }

    /// 還在播回 true；播完了收掉。
    private func update() -> Bool {
        guard let player, player.isPlaying else {
            stop()
            return false
        }
        progress = player.duration > 0 ? player.currentTime / player.duration : 0
        return true
    }

    /// 同一段暫停過就接著播。
    private func loadedPlayer(for url: URL) -> AVAudioPlayer? {
        if let player, player.url == url {
            return player
        }
        stop()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            let loaded = try AVAudioPlayer(contentsOf: url)
            player = loaded
            return loaded
        } catch {
            DiagnosticLog.shared.record("錄音重播打不開：\(type(of: error))")
            return nil
        }
    }
}
