import Foundation

extension PlusStore {
    /// 這次還沒讀到點數才問。打開編輯頁用的，不為了每開一篇就問一次。
    func loadStatusIfNeeded() async {
        if !isStatusCurrent {
            await refreshStatus()
        }
    }
}
