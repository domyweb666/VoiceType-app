# 改寫成其他格式：研究＋提示詞（2026-12-20）

多米 12-20 的需求：讓小呆瓜研究「錄音轉成的口述稿，怎麼改寫去貼合其他媒介」，再寫成提示詞和 skill 放進芋音，讓「改寫成其他格式」做得好。

**六種媒介：** 知識文章、SEO 文章（新增，從知識文章拆出來）、YouTube 口播稿、Threads 串文、電子報、重點與金句。前五種是芋音原本就有的（`ios-native/MiSay/Polishing/RewriteKind.swift`）。

| 檔案 | 給誰 | 內容 |
|---|---|---|
| `research.md` | 多米 | 研究全文：五部結構，每種媒介的原理、步驟、常見失敗，知識文章和 SEO 文章差在哪 |
| `prompts/00-shared.md` | Claude Code | 每種都帶的共同提示詞（新版 intro、process、sharedRules、plainVoiceRule） |
| `prompts/01`～`06` | Claude Code | 六種媒介各自的 instructions 全文、畫面文字、驗收 |
| `wiring.md` | Claude Code | 接線說明：改哪個檔、怎麼加 SEO、輸入輸出、測試要改什麼 |
| `skill/yuyin-rewrite/SKILL.md` | 多米 | 同一套提示詞做成 Claude skill，在 Claude chat 或 Claude Code 也能用；由 `prompts/` 組出來，改提示詞時一起改 |

研究的 Claude Doc 版（同內容，給多米讀）：https://claude.ai/artifact/4ZzHa5cWH6ULfQUV5MXGkd

這次只放文件，沒有改程式。
