import SwiftUI
import VeggieKit

/// 這一區自己的數值（Tokens.swift 沒有，也不屬於設計代號）。
private enum Metrics {
    /// 長按版本號複製好之後，那句「已複製版本資訊」留多久
    static let noticeSeconds: Double = 2
}

/// 設定頁最下面（蔬菜家族共用規格）：「關於」一區，加上頁尾。
/// 關於：蔬菜家族的其他 app（清單在 VeggieKit，不連網；一個都沒有就整列藏）、隱私（一定有）。
/// 2026-12-22 米：收回同意放「關於 → 隱私」；隱私權政策的連結跟著搬進那一頁（`PrivacySettingsView`）。
/// 沒有開源授權那列：程式只用自家的 VeggieKit，沒有要附授權全文的東西。
/// 頁尾取代原本的「版本」列：app 圖示、「米說 0.2.18（28）」、Made by DOMYWEB、官網臉書 IG；長按版本號複製版本資訊。
struct SettingsAboutSection: View {
    @State private var notice: String?

    private let config = VeggieConfig.misay

    var body: some View {
        Section {
            if !VeggieApp.others(excluding: config.slug).isEmpty {
                NavigationLink {
                    VeggieFamilyView(config: config)
                        .veggieStyle(.misay)
                } label: {
                    VeggieRow(icon: "square.grid.2x2", title: VeggieText.family)
                }
                .accessibilityIdentifier("about-family")
            }
            NavigationLink {
                PrivacySettingsView()
            } label: {
                VeggieRow(icon: "hand.raised", title: PrivacySettingsView.title)
            }
            .accessibilityIdentifier("about-privacy")
        } header: {
            Text(VeggieText.about)
                .foregroundStyle(Token.Horizon.groundSecondary)
        }
        .listRowBackground(Token.Colors.rowBackground)
        Section {
            VeggieFooter(config: config, logo: Image("AppLogo")) { text in
                notice = text
            }
            // 頁尾沒有白卡，字直接壓在淡紫上。
            .veggieStyle(.misayOnGround)
            .listRowInsets(EdgeInsets())
        } footer: {
            if let notice {
                Text(notice)
                    .font(Token.Fonts.footnote)
                    .foregroundStyle(Token.Horizon.groundSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .listRowBackground(Color.clear)
        .task(id: notice) { await clearNotice() }
    }

    private func clearNotice() async {
        guard notice != nil else {
            return
        }
        do {
            try await Task.sleep(for: .seconds(Metrics.noticeSeconds))
        } catch {
            // 離開這頁被取消：那句提示跟著畫面一起消失，不用再清。
            return
        }
        notice = nil
    }
}
