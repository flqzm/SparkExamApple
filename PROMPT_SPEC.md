# 薪火备考（SparkExam Apple）原生重构与跨平台开发提示词规范

> 本文档由用户原始需求结合云盘最新《薪火备考》源码协议（`ExamHostBridge.kt`、`AiGradingEngine.kt`、`ExamDataModel.kt`、`SparkExamStorage.kt`、`AiSettingsDialog.kt`）以及 Apple macOS 26 / iOS 26 官方系统 SDK 实测签名深度优化生成，作为全量构建原生 Apple 版本的唯一权威工程规范。

---

## 一、核心定位与平台目标

将 Android 端《薪火备考》（v2.3.2+，2026-12 最新架构）全面重构为 **100% 遵循 Apple 人机交互指南与底层原生框架** 的跨平台应用（**macOS 26 Tahoe 主打包交付 + iOS 26 同源工程生成**）：
- **项目目录**：`/Users/ldr/.gemini/antigravity/scratch/SparkExamApple`
- **构建与打包**：
  - 使用 Swift Package Manager（`Package.swift`）+ 系统 Swift 6.3.3 编译器直接编译原生 macOS 26 `.app` 并签名为可分发 `.dmg`（`dist/SparkExamApple.app`、`dist/SparkExamApple-macOS.dmg`）。
  - 同时通过 `XcodeGen`（`project.yml`）生成含 `SparkExamMac`（macOS 26.0）与 `SparkExamIOS`（iOS 26.0）双 Target 的 `SparkExamApple.xcodeproj`，所有平台差异严格采用 `#if os(macOS)` / `#if os(iOS)` 条件编译。

---

## 二、Apple 官方原生技术栈映射（严禁使用 Android 替代方案或第三方跨端壳）

| 原 Android 模块 | Apple 官方原生替代框架 | 关键设计要点与已核实 SDK API |
| :--- | :--- | :--- |
| AGSL `drawBackdrop` 液态玻璃 | **SwiftUI Official Liquid Glass**（macOS 26 / iOS 26） | `.glassEffect(.regular.interactive(), in: ...)`、`GlassEffectContainer(spacing:)`、`.glassEffectID(_:in:)`、`.buttonStyle(.glass)`、`.buttonStyle(.glassProminent)`；保留「液态玻璃」全局开关；仅应用于浮动导航胶囊、工具条、操作按钮、悬浮卡片，不在长列表正文内部嵌套 glass-on-glass。 |
| 彩色 Emoji / Material Icons | **SF Symbols + `SparkBadgeIcon`** | 全端零 Unicode 彩色 Emoji。卡片标题统一使用 `26pt` 圆角微底托（`accentColor.opacity(0.14)`）+ `14pt` 细线 SF Symbol；纯文本通知/标题严禁出现 Emoji。 |
| Android `WebView` + `@JavascriptInterface` | **WebKit (`WKWebView` + `WKUserContentController`)** | 通过 `WKScriptMessageHandler` + `WKUserScript(.atDocumentStart)` 注入完整 `window.ExamHost` JS Shim，无缝兼容 `语文.html` / `数火.html` / `英语火.html` 与本地导入 HTML 试卷；通过 `evaluateJavaScript` 回调 `window.onExamCommand(...)`。 |
| 自研手写画板 / `androidx.ink` | **Apple `PaperKit` + `PencilKit`** | 使用官方 `PaperMarkupViewController` + `MarkupToolbarViewController` + `PaperMarkup`（`FeatureSet.latest`）+ `PencilKit`（`PKInkingTool` / `PKEraserTool` / `PKDrawing`），实现与 Apple「备忘录 / 无边记」一致的矢量墨迹、形状插入、文本框、图片贴入与缩放；以 `.paperkit` 二进制文件持久化。 |
| RapidOcr / FormulaOCR / 扫描件识别 | **Apple `Vision` + `VisionKit`** | 1) 本地离线高精度 OCR：`VNRecognizeTextRequest`（`.accurate`、`["zh-Hans", "zh-Hant", "en-US"]`、开启语言纠错）；<br>2) 实况文本交互：`VisionKit.ImageAnalyzer` + `ImageAnalysisOverlayView` 实现跨图直接划选复制文字；<br>3) 手写画布一键转文本/公式并支持本地数学表达式求值；<br>4) 可选调用视觉大模型进行复杂 LaTeX 题干解析。 |
| Sherpa-ONNX / Kokoro TTS | **Apple `AVFoundation` (`AVSpeechSynthesizer`)** | 自动优选系统增强型中/英文音色，支持语速调节（0.6x–1.6x）、数学符号中文口语化清洗，兼容 `ExamHost.speak` / `stopSpeak`。 |
| `AlarmManagerHelper` | **Apple `UserNotifications` (`UNUserNotificationCenter`)** | 每日备考定时提醒与测试通知发送（需做 `.app` Bundle 环境防御，避免非 Bundle 直接运行时报错）。 |
| OkHttp / `HttpURLConnection` SSE | **Swift `URLSession.shared.bytes(for:)`** | 原生异步流式读取 SSE 分片，实现主观题 AI 批改（客户端二次算总分防呆）、变式题流式生成（`variantStream` + `variantResult`）与 1 秒无思考防错快检。 |

---

## 三、ExamHost JS 桥接协议（与云盘原版 100% 兼容）

1. **注入对象 `window.ExamHost`**（所有方法均转发到 `WKScriptMessageHandler` `"examHost"`）：
   - `reportStudy(jsonStr)`：自动完成当日学习打卡并更新连胜记录。
   - `reportWrong(jsonStr)`：自动收录或更新错题笔记（`sourceType = "WRONG"`），同时触发当日学习打卡。
   - `toggleStar(jsonStr)`：切换题目星标收藏状态并同步至笔记本（`sourceType = "STAR"`）。
   - `reportScore(jsonStr)`：自动更新对应学科（语文/数学/英语）的 `currentScore`，持久化并实时刷新首页大盘。
   - `gradeSubjective(requestId, payloadJson)`：异步调用通道 A（默认 `qwen3.7-flash`，`temperature = 0.1`，`max_tokens = 400`，支持自动剥离 `<think>` 与 `thinking` 字段 400 自动重试），按采分点客户端二次累加扣分并计算总分，记录真实 Token 流水，回调 `window.onExamCommand({ type: 'gradeResult', requestId, qId, ok, result/error })`。
   - `generateVariant(requestId, payloadJson)`：异步调用通道 B 流式生成同考点变式题，边收边节流（120ms）推送 `window.onExamCommand({ type: 'variantStream', requestId, chunkText, accumulatedText })`，完成后执行 1 秒防错快检（`valid` / `reason`），最终回调 `window.onExamCommand({ type: 'variantResult', requestId, ok, question, check })`。
   - `speak(text, lang)` / `stopSpeak()`：调用 Apple `AVSpeechSynthesizer` 朗读或停止朗读。
   - `openScratchpad(qId)`：从做题页一键呼出悬浮 `PaperKit` 原生草稿本。
2. **主题与跳题指令**：App 端可通过 `window.onExamCommand({ type: 'setTheme', theme })` 与 `{ type: 'jumpTo', qId }` 反向驱动 HTML 试卷切换暗色模式或直接跳转到错题原题。

---

## 四、四大核心页面与控制中心功能规格

1. **首页看板（HomeTabView）**：
   - 实时时钟横条、全真题库与模考书架（内置最新版《语文》《数学》《英语》全真试卷 + 导入本地自定义 HTML 试卷）、连胜天数卡片、考试倒计时卡片（支持自定义考试名与日期）、今日打卡状态、语数英成绩与目标差距大盘、重点笔记速览。
2. **备考攻略（AdviceTabView）**：
   - 考纲冲刺建议、高职高考 / 各科复习策略、以及内置云盘最新《全学科通用扫描件转题库提示词》摘要与一键复制。
3. **苹果原生记事本与跨图识字（NotesTabView）**：
   - 左侧/顶部筛选栏（全部笔记、错题本、星标重点、回收站 30 天自动清理）、搜索与学科过滤。
   - 支持纯文本笔记、错题原题跳转回刷、**Apple `PaperKit` 原生画布编辑**（手写笔迹、荧光笔、橡皮擦、插入几何图形/文本框/箭头/图片、自由缩放与撤销）、**`PaperMarkup` 一键保存为 `.paperkit` 文件**。
   - **苹果原生跨图识别与手写 OCR**：支持直接对当前 PaperKit 画布渲染截图或导入任意图片/扫描件，使用 `Vision`（`VNRecognizeTextRequest`）+ `VisionKit`（`ImageAnalyzer` 实况文本叠加层）识别文字与数学公式，支持 Apple 风格**数学公式实时求值**，并支持将识别结果一键写入笔记正文或调用视觉大模型解析。
4. **自律打卡与 Token 统计（StreakAnalyticsTabView）**：
   - 连续打卡日历、每日提醒开关与时间设置。
   - **Token 消耗与预估费用看板**：累计题数、累计输入/输出万 Tokens、预估总费用、SwiftUI `Charts` / `Canvas` 原生圆环占比图 + 近 7 日消耗趋势折线图、按模型汇总、按学科过滤单题明细（最近 300 条）、清空二次确认。
5. **控制中心设置（SettingsSheetView）**：
   - 主题色板（7 种纯净中文色名，无 Emoji）、深浅模式、**Apple 官方液态玻璃实时开关**、考试目标编辑。
   - **AI 双通道配置**：阿里云百炼（默认首推 `qwen3.7-flash`）、智谱 AI、火山方舟、Kimi、DeepSeek、硅基流动、自定义端点；支持「一键复用批改配置」、拉取 `/models`、连通性极简测速（`只回复OK`）、全平台模型价格与 1 元可改次数对比表弹窗。
   - Apple `AVSpeechSynthesizer` 音色与语速试听配置、JSON 全量备份与恢复、联系作者与赞助支持（展示云盘真实二维码）。

---

## 五、PaperKit 与 Liquid Glass 编码红线（防踩坑铁律）

1. `PaperKit` 在 macOS 26 SDK 中：`PaperMarkupViewController` 继承自 `NSViewController`，编辑开关为 `paperVC.isEditable`（**禁止**写 `isUserInteractionEnabled`）；工具栏由 `MarkupToolbarViewController(supportedFeatureSet: .latest)` 提供，`toolbarVC.delegate = paperVC`；数据序列化使用 `try await markup.dataRepresentation()` 与 `try PaperMarkup(dataRepresentation: data)`；离屏导出图片使用 `await markup.draw(in: cgContext, frame: rect, options: RenderingOptions())`。
2. `SwiftUI` 在 macOS 26 SDK 中：`.glassEffect(_:in:)` 与 `GlassEffectContainer` 需标注 `@available(macOS 26.0, iOS 26.0, *)`（本工程最低部署版本直接设为 macOS 26.0 / iOS 26.0）；同时必须保留 `isLiquidGlassEnabled == false` 时的纯色半透明材质优雅降级样式。
3. `Package.swift` 中使用 `.macOS("26.0")`（或在 swift-tools-version 6.2/6.3 下验证可用的平台声明）并显式链接系统 Frameworks，确保 `swift build -c release` 零警告零报错通过。
