import Foundation

/// 2026-12-09 米：保留原聲整理出來覺得不夠，在那一篇裡用改得更多的那一種再整理一次。
/// 2026-11-08 拿掉過「重新潤飾」，因為它從口語稿重來，會把改好的字整篇蓋掉。這次從現在的文字稿出發：
/// 手改過的字、補錄插進去的位置都留著當底，而且換掉之前一定留一版。
extension Transcript {
    /// 這篇還能換成哪一種改得更多的潤飾。沒有文字稿、文字稿是空的、沒記當初用哪一種
    /// （2026-11-08 以前的篇、自己打的、改寫來的）、已經是改最多的那一種，都回 nil。
    var strongerPolishStyle: PolishStyle? {
        guard let draftText, !Self.isBlank(draftText) else {
            return nil
        }
        return polishStyle.flatMap(PolishStyle.init(rawValue:))?.stronger
    }

    /// 換成再整理好的那份。原本的文字稿先留一版：沒手改過的也留，
    /// 因為「AI 剛整理好的那一版」接下來會換成新的這份，舊的那份沒有別的地方回得去。
    mutating func applyRepolish(
        _ draft: String,
        model: String,
        style: PolishStyle,
        now: Date = Date()
    ) {
        keepReplacedDraft(now: now)
        applyPolish(draft, model: model, style: style)
    }

    /// 整篇要換成新整理的之前叫：現在這份一定留一版，跟 AI 剛整理好的那份一樣也留（`keepVersion` 不留那種）。
    mutating func keepReplacedDraft(now: Date = Date()) {
        if let text = draftText, !Self.isBlank(text), text != versions?.last?.text {
            let kept = (versions ?? []) + [DraftVersion(savedAt: now, text: text)]
            versions = Self.prunedVersions(kept)
        }
    }
}
