/// 錄音頁推進去的清單。兩種錄音不混在一起：留下了在等整理的，和還沒決定要不要留的。
enum HomeRoute: Hashable {
    case pending
    case undecided
}
