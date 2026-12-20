import SwiftUI

/// 設定頁最下面的測試區。Debug 和 TestFlight 才有，App Store 下載的整區不出現。
struct UpdateNoticeTestSection: View {
    let model: UpdateNoticeModel
    let style: UpdateNoticeStyle

    var body: some View {
        if TestBuild.isTestBuild {
            Section {
                // 產品更新關著就不該跳提示，模擬的也一樣。
                row("模擬有新版本", action: model.simulateNewVersion)
                    .disabled(!model.isEnabled)
                row("模擬剛更新完", action: model.simulateJustUpdated)
                row("清除更新提示紀錄", action: model.clearRecords)
            } header: {
                Text("測試")
            }
            .listRowBackground(style.colors.surface)
        }
    }

    private func row(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(style.fonts.body)
            .tint(style.colors.link)
            .frame(minHeight: style.metrics.minTap)
    }
}
