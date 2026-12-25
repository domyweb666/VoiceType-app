import Foundation

extension PlusStore {
    /// 每次打開芋音、從「管理訂閱」回來、Apple 說訂閱狀態變了都叫：訂閱、會不會續訂、提醒、點數全部對一次。
    func refreshAll() async {
        guard route == .server else {
            return
        }
        if await refresh() {
            await refreshDetails()
        }
        await refreshStatus()
    }

    /// 這次還沒讀到點數才問。打開編輯頁用的，不為了每開一篇就問一次。
    func loadStatusIfNeeded() async {
        if !isStatusCurrent {
            await refreshStatus()
        }
    }
}
