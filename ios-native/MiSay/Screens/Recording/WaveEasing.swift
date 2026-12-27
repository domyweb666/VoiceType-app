import Foundation

/// 波高往現在的音量靠：比較稿每 1/60 秒靠近 18%，這裡照經過的時間換算，一秒畫幾次都一樣快。
/// 音量一秒只來 20 次，中間照時間補，線才不會一頓一頓。
/// 用 class、在畫的時候才更新：改它不會叫 SwiftUI 重算畫面，一秒只照時間軸畫那幾次。
final class WaveEasing {
    private var start = 0.0
    private var target = 0.0
    private var startedAt = Date.distantPast

    /// 音量換了，就從線現在的高度出發重新靠過去。回傳這一刻要畫多高。
    func value(toward loudness: Double, at date: Date) -> Double {
        if loudness != target {
            start = value(at: date)
            target = loudness
            startedAt = date
        }
        return value(at: date)
    }

    private func value(at date: Date) -> Double {
        let wave = Token.Waveform.self
        let frames = max(0, date.timeIntervalSince(startedAt)) * wave.easingFrameRate
        return target + (start - target) * pow(1 - wave.easingPerFrame, frames)
    }
}

/// 錄音的音量換成畫多高。首頁的細弧與半頁面板的聲波共用。
extension WaveEasing {
    /// 現在的音量（0～1）：最近幾格各自扣掉底噪、開次方，越舊的多乘幾次 `release`，取最大。
    /// 衝上去馬上到，退下來慢慢退。
    static func loudness(of levels: [Double]) -> Double {
        var loudness = 0.0
        var weight = 1.0
        for level in levels.suffix(Token.Waveform.loudnessWindow).reversed() {
            loudness = max(loudness, displayLevel(level) * weight)
            weight *= Token.Waveform.release
        }
        return loudness
    }

    /// 小於底噪當沒聲音，再開次方：講話大多落在 0.1～0.5，直接畫太矮。
    private static func displayLevel(_ level: Double) -> Double {
        let gate = Token.Waveform.noiseGate
        let aboveNoise = max(0, (level - gate) / (1 - gate))
        return pow(aboveNoise, Token.Waveform.loudnessCurve)
    }
}
