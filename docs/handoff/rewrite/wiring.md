# 給 Claude Code 的接線說明：改寫提示詞換新、加 SEO 文章

> 2026-12-20。這份只說怎麼接，研究在 `research.md`，提示詞全文在 `prompts/`。這次只放文件，沒有改任何程式。

## 先讀這段

- **程式在哪：** iPhone 原生版 `ios-native/`。改寫功能的程式在 `ios-native/MiSay/Polishing/RewriteKind.swift`（提示詞全文寫死在這裡）和 `Polisher.rewrite`。畫面在 `RewritesSheet*.swift`、`TranscriptDetailView+Rewrite.swift`。
- **分支：** 2026-12-20 時，最新的 app 程式在 `game-ux`（18:58 UTC 有新 commit），上一版送 TestFlight 的是 `support-chat`（0.3.3）。開工前 `git fetch --all`，從最新的那條開新分支，不要在 `main` 改。這個資料夾放在 `main`，切過去看不到就 `git checkout origin/main -- docs/handoff`。
- **多米的規矩：** 繁體中文溝通；一次做完再交給他測；同一時間只做一個 app；做完照 repo 流程送 TestFlight（commit 訊息帶 `[testflight]`），回報 build 號。

## 要做的事

### 1. 換掉共同部分（`prompts/00-shared.md`）

- `intro` 換新版。
- 新增 `private static let process`，`prompt` 改成：
  `Self.intro + "\n\n" + Self.process + "\n\n" + instructions + "\n\n" + Self.sharedRules`
- `sharedRules`、`plainVoiceRule` 換新版。`plainVoiceRule` 名字不要改，`ReviewKind` 也引用它。
- `structureRules` 不動。

### 2. 換掉五種的 `instructions`、加第六種

| case | rawValue | title | summary | 提示詞 |
|---|---|---|---|---|
| article | article | 知識文章 | 照你的推演重排段落，給認識你的讀者讀 | `prompts/01-article.md` |
| **seo（新增）** | seo | SEO 文章 | 第一段先回答問題，給從搜尋來的人 | `prompts/02-seo.md` |
| videoScript | videoScript | YouTube 口播稿 | 句子短、念得順，對著鏡頭講 | `prompts/03-video-script.md` |
| threads | threads | Threads 串文 | 挑一個觀點，拆成幾篇短的 | `prompts/04-threads.md` |
| newsletter | newsletter | 電子報 | 像寫信給讀者，一封講一件事 | `prompts/05-newsletter.md` |
| outline | outline | 重點與金句 | 大綱、你講過的原話和例子，之後備料用 | `prompts/06-outline.md` |

- `seo` 放在 `article` 後面，選單順序跟著 `allCases`。
- summary 有改的三個（article、newsletter、outline）是建議，畫面放不下就沿用舊的。
- 程式碼區塊裡的 `\(Self.structureRules)`、`\(plainVoiceRule)` 是 Swift 字串插值，照現在的寫法接。

### 3. 「上架用」「寄送用」那段

SEO 文章和電子報的輸出最後會有：

```
---
## 上架用（不用貼進正文）      ← 電子報是「## 寄送用（不用貼進正文）」
- 搜尋問題（我猜的，請自己搜一次確認）：…
- 標題備選：…
- 描述：…
```

最少做法：不改畫面，整份存起來，多米自己複製。建議做法（由你判斷要不要這輪做）：顯示時偵測最後一個「---」後面接「## 上架用」或「## 寄送用」，把那段拆成正文下面另一張卡，「複製」按鈕只複製正文。不要用模型再呼叫一次來拆。

### 4. 輸入與輸出（不變的地方）

- **輸入：** 照舊從畫面上的文字稿出發，整篇放在 user 那則，包 `<transcript>`（`RewriteKind.userContent`）。補錄的段落已經在文字稿裡，不用另外標。
- **補充要求：** W2 那格照舊接在 system 最後（`RewriteKind.appending`），新版共同規則裡「不准補文字稿沒講的事實」那句還在，`appending` 裡引用的字串不用改。
- **輸出：** 純文字／Markdown，存成 `Transcript.rewrites` 裡的一份，原文不動。Threads 照舊用「1/」「2/」，`ThreadsParts` 不用改。
- **上限：** `maxSourceCharacters = 6000`、`requestTimeoutSeconds = 300`、`Polisher.writingModel`（Sonnet）、`effort = "low"`、`maxTokens = 16000` 都不動。提示詞變長大約 1,500 字，在上限內。
- **「這份稿子還缺：……」那一行：** 稿子太短時模型會在最後加這一行。存起來照樣顯示就好；Threads 的話它會併進最後一篇。

### 5. 測試要改的

- `RewriteTests.test五種提示詞都有不准補內容和不要AI腔`：
  - 名字改成六種（或不改名，內容跟著 `allCases` 走就好）。
  - 那五個檢查字串新版都還在，不用改。
  - 「結構準則只進知識文章、電子報」那段改成 `kind == .article || kind == .seo || kind == .newsletter`。
  - 加一行：`RewriteKind.title(forStored: "seo") == "SEO 文章"`。
- 加一個測試：每種的 `prompt` 都含 `"處理補錄"` 和 `"能用他的原句就用原句"`。
- SwiftLint：多行字串照 repo 現在的寫法（`"""` 區塊、太長的行用 `\` 接），跑過 CI 再交。

## 驗收

- [ ] 改寫選單出現六種，SEO 文章在知識文章下面
- [ ] 每份提示詞照 `prompts/` 的檔案換好，字一個不差（用 diff 對）
- [ ] CI 綠
- [ ] 送 TestFlight，回報 build 號
- [ ] 回報裡附一句請多米用同一份真的稿子把六種各跑一次，對照 `research.md` 第五部的出師檢核表

## 之後可以做的（這輪不做，列出來給多米選）

1. **聲音範例：** 研究結論是附上作者自己 3 到 5 篇不同主題的舊文當範例，比任何風格形容詞都有效（`research.md` 公理 4）。可以在設定裡加一格「我的範文」，改寫時接在 system 後面，用 `<example>` 包起來，並寫明「只學句子怎麼寫，不要沿用範文裡的例子和觀點」。
2. **改寫完自動核對：** 再呼叫一次便宜的模型，列出成品裡原稿沒有的事實、數字、人名，有就在那份改寫上標一個提醒。
3. **從「重點與金句」出發改寫：** 長稿超過 6000 字時，先做重點與金句，再從它改寫成其他格式。
