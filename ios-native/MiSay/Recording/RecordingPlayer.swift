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
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ticking: Task<Void, Never>?
    /// 這個播放器開過聲音，停的時候才需要還；沒播過的離開那一頁什麼都不動。
    @ObservationIgnored private var hasUsedAudioSession = false

    func isPlaying(_ url: URL) -> Bool {
        playingURL == url
    }

    /// 放不出來回 false。用回傳值，不記成狀態：同一段連續兩次放不出來，狀態沒變，畫面第二次收不到。
    func toggle(_ url: URL) -> Bool {
        if isPlaying(url) {
            player?.pause()
            playingURL = nil
            ticking?.cancel()
            return true
        }
        guard let player = loadedPlayer(for: url), player.play() else {
            stop()
            return false
        }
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
        return true
    }

    /// 停下來，並把聲音還給別的 App：播之前正在放的音樂才會接回去。
    func stop() {
        unload()
        if hasUsedAudioSession {
            hasUsedAudioSession = false
            RecordingAudioSession.deactivateAfterPlayback()
        }
    }

    private func unload() {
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
        unload()
        hasUsedAudioSession = true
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
