import Foundation

/// 2026-12-09 米：文字稿裡按一下，用改得更多的那一種潤飾再整理一次（`Transcript+Repolish`）。
/// 從現在的文字稿出發，照樣切塊送。全部塊都好了才換掉文字稿；中間哪一塊失敗，這篇一個字都不動。
extension TranscriptionQueue {
    /// 這篇已經在整理、重新轉錄就回 nil，不同時花兩次錢；沒有更強的潤飾可換也回 nil。
    func repolish(_ transcript: Transcript) async -> Outcome? {
        let name = transcript.id.uuidString
        guard !inFlight.contains(name) else {
            return nil
        }
        // 手上那份可能是舊的。存檔一時讀不到就不送：拿舊的去整理會白花錢，也可能蓋掉新的。
        let current: Transcript
        do {
            current = try latest(of: transcript)
        } catch {
            DiagnosticLog.shared.record("再整理先不送，存檔一時讀不到：\(type(of: error))")
            return .storageFailed
        }
        guard let style = current.strongerPolishStyle, let source = current.draftText else {
            return nil
        }
        activity = .polishing(recording: name)
        inFlight.insert(name)
        // 編輯頁先鎖著（跟重新轉錄共用同一份名單）：整篇等一下會換掉，離開再回來也不給改。
        retranscribing.insert(current.id)
        defer {
            retranscribing.remove(current.id)
            resetActivity(ifShowing: name)
            finishInFlight(name)
        }
        guard polisher.currentRoute == .ownKey else {
            return await repolishOnServer(current, source: source, style: style)
        }
        let model = settings.polishModel
        switch await polishInChunks(source, model: model, style: style, label: "再整理") {
        case let .success(draft):
            let usedModel = ModelCatalog().usable(model)
            return replaceStored(current) {
                $0.applyRepolish(draft, model: usedModel, style: style)
            }
        case let .failure(failure):
            return .polishFailed(current, failure)
        }
    }

    /// 再整理做好的塊不另外存：這篇本來就有文字稿，半篇新半篇舊沒辦法給人看。失敗了下次整篇重送。
    /// 走芋音伺服器的會存（`repolishOnServer`），重送會再扣一次。
    /// 有文字稿的篇從錄音重新轉錄也走這裡（`+Retranscribe`）：`kept` 是上次做好的開頭幾塊，不再送；
    /// 每做好一塊叫一次 `onDraft`，記進進度檔。`label` 只寫進診斷紀錄。
    func polishInChunks(
        _ text: String,
        model: String,
        style: PolishStyle,
        label: String,
        kept: [String] = [],
        onDraft: ([String]) -> Void = { _ in }
    ) async -> Result<String, OpenAIClient.Failure> {
        let chunks = PolishChunks.split(text)
        var drafts = kept
        for index in kept.count ..< chunks.count {
            let part = "\(label) \(model) \(style.rawValue) 第 \(index + 1)/\(chunks.count) 塊"
            switch await polishChunk(chunks[index], model: model, style: style, label: part) {
            case let .success(draft):
                drafts.append(draft)
                onDraft(drafts)
            case let .failure(failure):
                return .failure(failure)
            }
        }
        return .success(PolishChunks.join(drafts))
    }

    /// 照存檔裡最新的那份換：整理的這段時間人可能改了標題、標籤，換之前留的那一版也要照最新的留。
    /// 不走 `saveKeepingUserFields`：它的版本一律拿存檔裡的，沒手改過的那份會留不到。
    /// 這段時間被丟進垃圾桶的，換垃圾桶裡那份，不放回清單。
    /// 一次寫完整篇：寫成功之前存檔還是舊的那份，中途失敗、App 被殺都不會留下半套。
    func replaceStored(
        _ current: Transcript,
        with change: (inout Transcript) -> Void
    ) -> Outcome {
        do {
            if var stored = try store.load(id: current.id) {
                change(&stored)
                try store.save(stored)
                return .finished(stored)
            }
            guard var trashed = try store.loadFromTrash(id: current.id) else {
                return .draftNotSaved(current)
            }
            change(&trashed)
            try store.saveInTrash(trashed)
            return .finished(trashed)
        } catch {
            DiagnosticLog.shared.record("整理好了但存不進去：\(type(of: error))")
            return .draftNotSaved(current)
        }
    }
}
