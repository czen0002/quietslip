# JustHighlights 开发日志（DevLog）

---

## v1.0 开发总结（2026-12-07 ～ 2026-12-08）

### 一、项目概览与交付成果

**JustHighlights** 是一款本地优先、轻量级的原生 macOS 阅读高亮与笔记软件（目标平台 macOS 14.0 Sonoma+，非沙盒独立分发，面向先自用、后开源）。

* **架构形态**：5 层单向依赖的纯 SwiftPM 工程 + 薄 `@main` 入口
  * `JustHighlightsApp` → `JustHighlightsUI` → `CaptureCoordinator` →（`CaptureEngine`、`Storage`）→ `CoreModel`（仅依赖 `Foundation`）
* **代码规模**：30 个 Swift 业务源文件、9 个 Swift Testing 测试文件、1 个本地化 MIT 依赖包（`Packages/KeyboardShortcuts`）、应用打包脚本与 `Info.plist`
* **最终验证状态（`main` 分支 `7d482c6`）**：
  * 全套 `swift test`（`-Xswiftc -strict-concurrency=complete`）：**99 / 99 全部通过**（`CoreModelTests` 19、`StorageTests` 23、`CaptureEngineTests` 22、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 17），**零项目 Swift 编译警告**。
  * 应用打包：`./scripts/bundle-app.sh` 产出 `build/JustHighlights.app`，包含全部 SwiftPM 资源包并通过 `codesign --verify --deep --strict`。
  * 真机实测：已在 macOS 本机完成 Chrome / Safari / Firefox 划词捕获、来源归并、主窗口与看板交互验证。

---

### 二、需求探索与设计演进

1. **技术路线确定**：
   * 评估了 macOS 跨应用划词截取的三种机制（Accessibility API、模拟 `⌘+C` + 剪贴板备份还原、`NSServices`）。因采用非 Mac App Store 独立分发路线，无需受 App Sandbox 限制，最终选择 **AX 优先 + `.maskCommand` 隔离模拟 `⌘+C` 兜底 + 无痕剪贴板还原** 的最佳实践。
   * 对比了「原生 Swift 三栏主窗口 + 菜单栏常驻」「Tauri + 原生桥接」「纯 Spotlight 式浮窗」3 套方案，选定 **原生 Swift + SwiftUI + AppKit + SQLite（GRDB + FTS5）**。
2. **核心交互与特色功能**：
   * **双模式快捷捕获**：`⌥⇧H` 静默快存 + 右上角 2.5 秒不抢焦点 Toast（悬停暂停，提供「添加批注」和「撤销」）；`⌥⇧N` 捕获并弹出批注/标签浮窗（`⌘+Enter` 保存、`Esc` 保留正文关闭）。
   * **原生三栏主窗口（`NavigationSplitView`）**：左栏按来源（网页/PDF）聚合 + 全部时间流/无批注/标签；中栏卡片流 + 实时中英文全文搜索 + `Export MD`；右栏可折叠详情编辑区（支持 `Copy Markdown`、`Open Source`、`Reveal in Finder`）。
   * **聚焦看板模式（`⌘2`）**：设计阶段新增的高频阅读整理交互——一键自动折叠左右栏、切换为多列自适应卡片网格，支持**同来源卡片拖拽叠放合并**（以空行 `\n\n` 衔接、合并批注与标签并集）并接入原生 `UndoManager` 实现 `⌘Z` / `⇧⌘Z` 事务级无损撤销，双击卡片就地编辑。
   * **本地优先存储与导出**：`~/Library/Application Support/JustHighlights/library.sqlite`（WAL + 外键 + FTS5 `trigram` + `<3` 字 `LIKE` 回退），支持单条 Markdown 引用复制与带 YAML Frontmatter 的整来源/全量 `.md` 文件导出。
3. **沉淀的设计与计划文档**：
   * 设计规格书：`docs/superpowers/specs/2026-12-07-justhighlights-v1-design.md`
   * 实现计划（11 个可独立测试的 Task）：`docs/superpowers/plans/2026-12-07-justhighlights-v1.md`

---

### 三、开发流程与工程治理

为保证代码质量与上下文清晰，开发前制定了项目级流程规范（`.agents/rules/rules.md`）并全程严格执行：

1. **隔离开发**：创建隔离 worktree `.worktrees/v1-implementation` 与独立分支 `feat/v1-implementation`，不直接在 `main` 上写实现代码。
2. **严格串行（Task 1 → 11）**：禁止并行开发，按依赖层级自底向上逐个 Task 推进，每完成并审查通过一个 Task 即暂停汇报、确认后再进入下一个。
3. **单 Task 双独立 Subagent 闭环**：
   * 每个 Task 由全新 **Implementer**（`inherit`）按 TDD 编写代码与测试并提交；
   * 打包完整 diff 后，由全新 **Task Reviewer**（`inherit`）独立核验「规格符合度」与「代码质量」；
   * 发现问题打回原 Implementer 修复，再由独立 **Re-Reviewer** 复核。
4. **双模型交叉全局审查**：11 个 Task 全部完工后，先后由 **`inherit`（Gemini 4 Neon High）** 与 **`pro`** 两个独立审查者对整条分支做盲审交叉检查，合并全部高优问题进入一次性修复波次并独立复核，最后快进合并回 `main`、主目录全量复测并清理临时 worktree。

---

### 四、实现里程碑与提交时间线

| 阶段 | Commit | 时间 | 内容摘要 | 测试累计 |
| :--- | :--- | :--- | :--- | :---: |
| 仓库与文档 | `94d6929` `378ca30` `a011b45` `47547f2` | 12-07 17:34–21:06 | 初始化仓库、提交 v1 设计规格书、实现计划与 `.gitignore`（含 `.worktrees/`） | — |
| **Task 1** (`CoreModel`) | `795ccb6` | 12-07 21:17 | 搭建 SwiftPM 脚手架、核心领域实体、`PDFTextCleaner`（CRLF/连字符/中英文混排换行清洗）、`URLNormalizer` | 9 |
| **Task 2** (`CoreModel`) | `e99a281` | 12-07 21:55 | 实现 `HighlightMerger`（拖拽定向 & 多选时间序合并）与 `MarkdownExporter`（单条引用、YAML Frontmatter、APFS 安全防重名） | 18 |
| **Task 3** (`Storage`) | `e66fdd4` | 12-07 22:13 | 接入 `GRDB.swift` 6.29.3，实现 WAL/外键 5 表迁移、同 `canonicalKey` 来源自动归并、`HighlightRepository` CRUD 与同事务 FTS 同步 | 24 |
| **Task 4** (`Storage`) | `63118a4` | 12-07 22:26 | 实现 `SearchQueryBuilder`：FTS5 `trigram` 安全引号转义 + `<3` 字符 `LIKE` 回退 | 32 |
| **Task 5** (`Storage`) | `02c36d0` | 12-07 22:40 | 实现单事务合并、FK 安全无损快照 Undo 还原与 `ExportService` 磁盘批量导出 | 39 |
| **Task 6** (`CaptureEngine`) | `c27666e` | 12-07 22:52 | 实现 `AccessibilityClient`、`PasteboardClient`、`KeyEventPoster` 与双通道 `TextExtractor`（AX 优先 + `.maskCommand` 隔离模拟复制 + `defer` 无痕剪贴板还原） | 48 |
| **Task 7** (`CaptureEngine`) | `ff67066` `7a72f2b` | 12-07 23:12–23:16 | 本地化精简引入 `KeyboardShortcuts` 2.4.0；实现 Safari / Chromium 系 / Firefox / PDF 阅读器 / 通用来源适配器、`SourceResolver` 与 `HotkeyService` | 59 |
| **Task 8** (`CaptureCoordinator`) | `5c4deaf` | 12-07 23:28 | 实现 `CaptureCoordinator`（权限拦截、PDF 清洗联动、3 秒防重、撤销清理）与 `AppSettings` | 75 |
| **Task 9** (`JustHighlightsUI`) | `5d082c3` `02cdb1d` | 12-07 23:43–23:51 | 实现 `AppState`、不抢焦点 Toast、快捷批注浮窗、菜单栏、设置页、2 步权限引导与 `JustHighlightsApp`；第 1 轮审查修复 3 个运行时问题 | 75 |
| **Task 10** (`JustHighlightsUI`) | `8e9b499` `0d66490` | 12-08 09:16–09:23 | 实现三栏 `NavigationSplitView` 主窗口、列表模式、右侧详情编辑区与 `LibraryViewModel`；第 1 轮审查修复 `MainWindowSession` `@StateObject` 生命周期分裂 | 87 |
| **Task 11** (`Board & Bundle`) | `8c71353` | 12-08 09:33 | 实现聚焦看板 `BoardGridView`、拖拽合并与 `UndoManager`、双击编辑 Sheet、`Info.plist`、`scripts/bundle-app.sh` 与 `README.md` | 89 |
| **全局审查修复波次** | `2224a1e` | 12-08 10:11 | 一次性修复双模型（`inherit` + `pro`）盲审发现的 1 Critical + 7 Important + 2 项润色，经独立 Re-Reviewer 10/10 复核通过 | 96 |
| **真机实测迭代** | `7d482c6` | 12-08 13:32 | 统一浏览器来源展示为 `"Web Browser"`（兼容旧库记录），强化 Firefox URL 提取（`AXWebArea.AXURL` + 三级优先窗口 BFS + 无协议头 URL 识别） | 99 |

---

### 五、关键技术裁定与环境踩坑记录

本机仅安装 **Apple Command Line Tools（Swift 6.4.2，无 `Xcode.app`）**，开发过程中解决了 3 个极具参考价值的纯 CLT 工具链坑：

1. **Swift Testing 宏插件查找（Task 1）**：CLT 6.4.2 下 `swiftbuild` 编译 `import Testing` 目标时未自动传递 `TestingMacros` 插件目录。在 `Package.swift` 中为测试目标加入带条件守卫的 `testSwiftSettings`（仅在非 Xcode `.app` 的 CLT 环境下启用 `-plugin-path /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing`），不影响库产物与 Xcode 打开工程。
2. **CLT 默认 `MacOSX27.2.sdk` 缺少 `SwiftUIMacros`（Task 7）**：`MacOSX27.2.sdk` 将 SwiftUI `@State` 改为依赖未随 CLT 分发的 `SwiftUIMacros.StateMacro`。改用同目录自带的 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` 后 SwiftUI 全量目标编译通过，并已写入 `scripts/bundle-app.sh` 自动检测逻辑。
3. **`KeyboardShortcuts` 2.4.0 的 `#Preview` 宏依赖（Task 7 — Ruling 4）**：上游 `Recorder.swift:172-185` 的 3 处 `#Preview` 依赖 Xcode 专属的 `PreviewsMacros` 插件。采取最小改动方案：将 MIT 协议的 `KeyboardShortcuts` 2.4.0（约 168 KB，保留完整 `license`）精简本地化到 `Packages/KeyboardShortcuts/`，仅移除该 3 处 `#Preview` 并对齐 `swift-tools-version: 5.10`。同时在 `scripts/bundle-app.sh` 中将 `GRDB_GRDB.bundle` 与 `KeyboardShortcuts_KeyboardShortcuts.bundle` 复制到 `JustHighlights.app/Contents/Resources/`，确保打包运行 `Bundle.module` 零崩溃。

---

### 六、审查与真机实测捕获的高价值问题回顾

双独立审查机制与真机实测总共提前拦截了 **13 个真实运行时/体验缺陷**：

* **单 Task 审查阶段（4 项）**：
  * 引导窗 `orderOut` 未解绑 `contentView` 且无 `windowWillClose` 代理，导致 1 秒 `AXIsProcessTrusted()` 轮询任务关闭后仍永久泄漏；
  * `QuickNotePanel` 在 `performKeyEquivalent` 无条件截获 `Esc`，导致中文输入法候选窗按 `Esc` 时直接关窗丢弃笔记；
  * `MenuBarItemButtonStyle` 直接在 `ButtonStyle` 上声明 `@State` 导致悬停高亮失效与运行时警告；
  * `MainWindowView` 的 `LibraryRevisionBridge` 与 `@StateObject` 实例分裂导致冗余刷新。
* **双模型（`inherit` + `pro`）盲审交叉全局审查阶段（8 项）**：
  * **[Critical]** `CaptureCoordinator` Swift Actor 在 `await textExtractor` 轮询剪贴板（最长 250ms）期间可重入，快速连按快捷键可能将临时文本当原剪贴板覆盖备份；已加 `isCapturing` 保护与并发回归单测。
  * **[Important]** `WindowGroup(id: "main")` 每次点「打开主窗口」/ `⌘0` 都新建重复窗口 → 改为单实例 `Window("JustHighlights", id: "main")`。
  * **[Important]** `LibraryViewModel` 注册 `UndoManager` 闭包强捕获 `undoManager` 造成引用循环 → 改为 `[weak undoManager]` 并补充筛选状态下的选区裁剪。
  * **[Important]** `HighlightInspectorView` 外部删除后 flush 弹错误提示、清空正文自动保存空串、`Copy Markdown` 复制到防抖前旧内容、改回原值未取消防抖 → 全部修复。
  * **[Important]** `LiveAppleScriptRunner` 持有 `OSAllocatedUnfairLock` 跨阻塞 IPC + Safari/Chromium `missing value` 触发 `-1700` 错误 → 改用 `NSLock` 并在 AppleScript 内先判空再拼接。
  * **[Important]** 多词混搜含 1–2 字词（如 `"Go concurrency"`、`"系统 设计"`）退化为精确连续短语导致 0 命中 → 拆分为 `>=3` 字 FTS5 + `<3` 字 `LIKE` 联合匹配。
  * **[Important]** Toast 点「撤销」删掉新来源唯一高亮后残留 `(0)` 条幽灵来源 → 新增 `deleteHighlightAndPruneEmptySource(id:)` 仅在 Toast 撤销时清理空来源。
  * **[Important]** `Packages/KeyboardShortcuts/Package.swift` 声明 `6.1` 与 `README.md` 的 `5.10+` 冲突 → 统一对齐为 `Swift 5.10+`。
* **首次真机实测阶段（2 项）**：
  * **网页来源展示去具体浏览器化**：同一网页在 Chrome 与 Safari 捕获归并后显示首次建源的 `"Google Chrome"` 造成困惑；根据用户反馈将所有网页来源统一展示与导出为 `"Web Browser"`（PDF 与桌面应用保留原应用名）。
  * **Firefox URL 提取失败**：因跳过 `AXWebArea`、默认隐藏 `https://` 前缀及标签页过多耗尽 BFS 配额导致降级分源；升级为优先回溯 `AXWebArea.AXURL` + 三级优先窗口 BFS + 无协议头域名补全，并兼容 Firefox 正式版 / Developer Edition / Nightly。

---

### 七、后续演进候选（Backlog）

以下低优先级优化与增强已记录，留待 v1.1 / v2 按需推进：

1. **体验与代码润色**：
   * 抽取 4 处视图共用的 `"yyyy-MM-dd HH:mm"` `DateFormatter` 为单一内部工具；
   * Firefox 嵌套 `<iframe>` 场景下，Path 1 `AXWebArea` 回溯取最外层而非首个 `AXWebArea` URL；Path 2 工具栏中优先 `urlbar-input` 再降级普通工具栏输入框；
   * `MainWindowView` 中 `bannerNotice` 改用结构化 `(message, isError)` 替代字符串前缀判断；
   * 补充自定义应用图标（`.icns`）与看板悬浮反馈区分同源/跨源状态。
2. **分发与长期使用**：
   * 在本机钥匙串配置固定自签名证书（`CODESIGN_IDENTITY="JustHighlights Dev" ./scripts/bundle-app.sh`），避免后续重编反复重新勾选辅助功能权限；
   * 开源发布阶段接入 GitHub Releases、Homebrew Cask 及（可选）Apple Developer ID 公证（Notarization）。
3. **推送远程**：当前本地 `main` 领先 `origin/main` 17 个提交，待确认后即可 `git push origin main`。

---

## v1.0.1 修复记录（2026-12-09）

### 修复：关闭主窗口后点击 Dock 图标无法唤醒主窗口（`8c62a00`）

* **问题现象**：通过主窗口左上角红色关闭按钮关闭窗口后，应用因 `MenuBarExtra` 保持后台运行（Dock 图标仍带运行圆点），但再次点击 Dock 图标无法重新弹出主窗口。
* **根因**：主窗口使用单实例 SwiftUI `Window("JustHighlights", id: "main")`，SwiftUI 内置 `AppDelegate` 在收到 `kAEReopenApplication` 事件时仅自动重开 `WindowGroup` / `DocumentGroup`，不会自动重开已关闭的单实例 `Window`；且 `JustHighlightsAppDelegate` 此前未实现 `applicationShouldHandleReopen(_:hasVisibleWindows:)`。
* **修复方案**：
  * `Sources/JustHighlightsUI/AppState.swift`：新增 `onOpenMainWindow` 回调与 `handleApplicationReopen(hasVisibleWindows:)` 协调方法——当无可见窗口且已注册回调时触发主窗口唤醒并返回 `false`，已有可见窗口或未注册回调时返回 `true` 沿用系统默认行为。
  * `Sources/JustHighlightsApp/JustHighlightsApp.swift`：在 `JustHighlightsAppDelegate` 实现 `applicationShouldHandleReopen(_:hasVisibleWindows:)` 委托给 `AppState`，并在 `Window` / `MenuBarExtra` / `Settings` 场景的 `.onAppear` 注册统一的 `NSApp?.activate(ignoringOtherApps: true)` + `openWindow(id: "main")` 唤醒处理器（同时复用于 `⌘0` 菜单项）。
  * `Tests/JustHighlightsUITests/AppStateReopenTests.swift`：新增 3 条 TDD 回归单测覆盖无可见窗口唤醒、已有可见窗口跳过及未注册回调回退三条分支。
* **验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`fix/dock-reopen`）经 TDD 实现与独立 Reviewer 审查通过，并完成本机真机实测后快进合入 `main`。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**102 / 102 全部通过**，零项目编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app` 并通过 `codesign --verify --deep --strict`。

---

## v1.0.2 修复记录（2026-12-09）

### 修复：主窗口左中右三栏边界在非全屏与全屏模式下未对齐（`5833eb1`、`809195e`、`ec158cf`）

* **问题现象**：
  * 主窗口顶部标题栏区域，中栏白色标题栏色块向左突出覆盖左–中分割线约 `2–3pt`、右侧提前截断与中–右分割线之间露出约 `3pt` 竖缝，且右栏顶部未显示一致的标题栏背景；进入全屏模式后同样在顶部工具栏出现三栏错位白条。
  * 选中高亮时，中栏 `headerBar` 与右栏 `actionToolbar` 下方的水平 `Divider()` 存在高度差，未能连成一条直线。
* **根因**：
  * SwiftPM（`swiftbuild`）打包 `JustHighlightsApp` 时在 Mach-O `LC_BUILD_VERSION` 中写入了 `minos 14.0, sdk 14.0`（而非实际构建 SDK 版本 `26.5`），导致 macOS 27.2.1 以旧版兼容模式渲染 `NavigationSplitView(...).inspector(...)`：兼容层下 `NSSplitDividerView` 宽 `4pt`（可视 1pt 竖线位于右缘），而 `NSTitlebarView` 仍按旧逻辑将中栏 `NSTitlebarBackgroundView` 整体左偏 `3pt`；在全屏模式下 `NSToolbarFullScreenWindow` 会忽略 `titlebarAppearsTransparent = true` 重新绘制不透明标题栏，使该兼容层偏移再次暴露。
  * 中栏 `headerBar`（双行标题 + 垂直 padding，约 `50pt`）与右栏 `actionToolbar`（单行按钮 + 垂直 padding，约 `39pt`）未统一高度，导致下方分割线错位。
* **修复方案**：
  * `Sources/JustHighlightsUI/Views/MainWindowView.swift`：在 `NavigationSplitView(...).inspector(...)` 容器添加 `.toolbarBackground(.hidden, for: .windowToolbar)`（保持 `.inspector` 挂在 `NavigationSplitView` 上，窗口标题限定在中栏）；新增共享常量 `MainWindowLayout.paneHeaderHeight = 52` 并固定 `headerBar` 高度。
  * `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift`：将 `actionToolbar(for:)` 同步固定为 `MainWindowLayout.paneHeaderHeight`，使中/右栏水平 `Divider()` 精确对齐。
  * `scripts/bundle-app.sh`：动态从 `AppSupport/Info.plist` 读取 `LSMinimumSystemVersion` 与当前活跃 SDK 的 `Version`（支持 `SDKSettings.json` / `SDKSettings.plist` / `xcrun --show-sdk-version`），链接时显式传入 `-Xlinker -platform_version -Xlinker macos -Xlinker <minos> -Xlinker <sdk>` 并在 `codesign` 前以 `otool -l` 强校验 `LC_BUILD_VERSION`（同时支持 `--print-platform-version` 供单测校验）。
  * `AppSupport/Info.plist`：版本号升级为 `1.0.2`（`CFBundleVersion` 升至 `3`）。
  * `Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`：新增 4 条 TDD 回归测试，覆盖窗口工具栏透明背景修饰、中/右栏水平分割线对齐、双行标题防裁切以及 `bundle-app.sh` SDK 版本解析。
* **验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`fix/splitview-toolbar-alignment`）完成两轮 TDD 实现与全新独立 Reviewer 审查通过，经本机浅色/深色、非全屏与全屏真机实测验收后快进合入 `main`，并已清理临时 worktree 与修复分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**106 / 106 全部通过**，零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.0.2` build `3`，`LC_BUILD_VERSION: minos 14.0, sdk 26.5`），并通过 `codesign --verify --deep --strict`。

---

## v1.0.3 修复记录（2026-12-10）

### 修复：PDF 来源（PDF Expert 等）划词捕获无法提取本地文件路径（`ec5dde4`、`e331f43`）

* **问题现象**：在 PDF Expert 中划词捕获高亮时，来源虽正确识别为 `pdf` 且右侧出现「本地文件」一栏，但文件路径为空、`canonical_key` 退化为 `app:com.readdle.PDFExpert-Mac:<title>`，导致无法使用「Open Source」与「Reveal in Finder」。
* **根因**：
  * `PDFReaderAdapter` 此前仅通过 `LiveAccessibilityClient.focusedWindowDocumentPath(pid:)` 读取 `kAXFocusedWindowAttribute` 上的 `kAXDocumentAttribute`（且仅按 `String` 解析）。
  * 本机实测证实 `PDF Expert 3.13.6` 未使用标准 `NSDocument` / `NSWindow.representedURL` / `accessibilityDocument`，也不提供 AppleScript 字典（同类问题亦见于 Zotero、Adobe Acrobat 等多标签 PDF 阅读器），因此 `AXDocument` 恒为 `nil`。
* **修复方案**：
  * `Sources/CaptureEngine/AccessibilityClient.swift`：加固 `focusedWindowDocumentPath(pid:)`，保持 `AXDocument` 第一优先级，在 `kAXFocusedWindowAttribute` 未命中时回退检查 `kAXMainWindowAttribute`（`CFEqual` 去重），并改用 `urlAttribute` 同时兼容 `CFString` 与 `CFURL`。
  * `Sources/CaptureEngine/ProcessOpenFileInspector.swift`：新增 `ProcessOpenFileInspecting` 协议与基于 Darwin `libproc`（`PROC_PIDLISTFDS` + `PROC_PIDFDVNODEPATHINFO` 以及带安全边界的 `PROC_PIDREGIONPATHINFO` 内存映射遍历）的 `LiveProcessOpenFileInspector`，过滤 `/System/`、`.app/Contents/`、`/Library/Caches/` 等非文档路径，完整保留 `~/Library/Mobile Documents/` 等用户云文档路径。
  * `Sources/CaptureEngine/PDFAndGenericAdapters.swift`、`SourceAdapter.swift`、`SourceResolver.swift`：当 `AXDocument` 返回 `nil` 时回退查询进程打开的 `.pdf` 文件，结合清理后的窗口标题按三层消歧规则（Unicode NFC 规范化 + 大小写不敏感）匹配：精确匹配文件名/去 `.pdf` stem（同名冲突保守返回 `nil`）→ 带页码/状态分隔符后缀的最长唯一前缀匹配 → 唯一打开 PDF 兜底。
  * `Tests/CaptureEngineTests/SourceResolverTests.swift`：新增 10 条 TDD 回归测试，覆盖 iCloud `Mobile Documents` 路径、多标签消歧、后缀匹配、Unicode NFD/NFC、同名冲突保守降级、`AXDocument` 优先跳过检测与 `libproc` 实测。
  * `AppSupport/Info.plist`：版本号升级为 `1.0.3`（`CFBundleVersion` 升至 `4`）。
* **验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`fix/pdf-file-path`）完成 TDD 实现与全新独立 Reviewer 审查（`APPROVE`，0 Critical / 0 Important），经本机 PDF Expert 真机实测验收通过后快进合入 `main`，并已清理临时 worktree 与修复分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**116 / 116 全部通过**，零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.0.3` build `4`），并通过 `codesign --verify --deep --strict`。

---

## v1.1.0 功能迭代记录（2026-12-10）

### 新增：本地 PDF 移动/重命名同盘自动追踪、删除提示与手动重新定位（`1ad8d84`、`41d08ba`、`d7fe85d`、`ace344a`、`9a578df`、`c1573bd`、`5380527`、`bc5ea19`、`f6cd146`）

* **背景与目标**：当本地 PDF 在 Finder 中被移动、重命名或删除/移入废纸篓时，保障已有高亮与批注永不丢失，同时实现同盘移动/改名自动跟随与再捕获防分裂、删除/废纸篓明确反馈以及一键「重新定位…」，且全程保持原来源标题不变、零后台常驻监控与零新增系统权限。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-10-pdf-file-tracking-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-10-pdf-file-tracking.md`
* **实现摘要**：
  * **Task 1（`CoreModel` & `Storage` 基础层，`d7fe85d`）**：`Source` 新增可空 `fileBookmark: Data?`；GRDB 新增无损迁移 `v2_source_file_bookmark`（`sources.file_bookmark BLOB`）；新增 `Sources/Storage/LocalFileTracker.swift`（`LocalFileTracking` / `LiveLocalFileTracker`），支持 `.minimalBookmark` 创建与 `[.withoutUI, .withoutMounting]` 解析、`FileManager.getRelationship(..., of: .trashDirectory, ...)` + `.Trash`/`.Trashes` 废纸篓判定以及基于 `fileResourceIdentifierKey` 与软链展开的 `isSameFile` 比对。
  * **Task 2（`Storage` 仓库层，`ace344a`、`9a578df`）**：扩展 `HighlightRepository`（`LocalFileResolution`、`StorageError.duplicateSourceCanonicalKey` / `.invalidLocalFilePath`、`resolveLocalFile`、`relocateSourceFile`）；在 `SQLiteHighlightRepository` 实现捕获时惰性补建 Bookmark 与移动/改名自动归并（保留原标题）、按需 `resolveLocalFile` 路径优先（兼容原子保存并刷新失效 Bookmark）+ Bookmark 自愈（冲突不抛错），以及手动重定位/编辑路径时的唯一键冲突保护；经独立 Reviewer 审查将文件与 Bookmark I/O 移出 SQLite 独占写锁并加乐观并发校验。
  * **Task 3（`JustHighlightsUI` 展示与交互层，`c1573bd`、`5380527`、`bc5ea19`）**：`LibraryViewModel` 新增 `SourceLocalFileStatus` 状态缓存、点击即时校验打开/定位、`relocateSourceFile` 与 `reloadAfterExternalChange()` 外部捕获状态刷新；`HighlightInspectorView` 在缺失态展示橙色「文件不存在」标识、「重新定位…」`NSOpenPanel` 与说明（无路径 PDF 提供「关联文件…」），支持保存冲突时自动回滚草稿并保留冲突提示；`MainWindowView` 将「已更新…」识别为非错误轻提示。
  * **版本升级（`f6cd146`）**：`AppSupport/Info.plist` 版本号升级为 `1.1.0`（`CFBundleVersion` 升至 `5`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-pdf-file-tracking`，分支 `feat/pdf-file-tracking`）串行完成 Task 1 → 3 双独立 Subagent（TDD Implementer + 独立 Reviewer）闭环与最终整分支 `inherit` **Global Reviewer** 端到端审查（累计提前拦截 5 个 Important 并发/状态同步边界问题并全部回归补测，最终给出 **`APPROVE`**）。
  * 经本机 PDF Expert + Finder 真机实测（同盘移动改名自动跟随、移动后再捕获不分裂、移入废纸篓提示与重新定位/冲突保护）全部通过后快进合入 `main`，并已清理临时 worktree 与特性分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**138 / 138 全部通过**（`CoreModelTests` 19、`StorageTests` 37、`CaptureEngineTests` 32、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 32），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.1.0` build `5`），并通过 `codesign --verify --deep --strict`。


---

## v1.2.0 功能迭代记录（2026-12-11）

### 变更：单条高亮复制改为原样纯文本 `Copy Text`（`811f63d`、`6be1a60`、`315c0af`、`d54234e`、`2b9ffa2`）

* **背景与目标**：此前点击单条高亮的 `Copy Markdown` 会附加 `>` 引用符号、`批注：...`、标签与来源尾注，实际单条复制场景只需要高亮正文纯文本本身；本次将单条复制改为原样复制 `highlight.quote`，同时完整保留单来源 / 全库「导出为 Markdown」文件导出功能。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-11-copy-highlight-text-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-11-copy-highlight-text.md`
* **实现摘要**：
  * **`JustHighlightsUI`（`315c0af`）**：`LibraryViewModel.copySingleMarkdown(id:)` 替换为 `copyHighlightText(id:)`，原样返回并写入 `detail.highlight.quote`（保留内存查找 → 仓库回退及缺失 ID 返回 `nil` 且不写剪贴板行为）；详情栏工具条（保留 `flushPendingEdits()` 与 1.5 秒 `已复制` 反馈）、中间列表右键菜单与看板卡片右键菜单 3 处文案统一改为 **`Copy Text`**。
  * **`CoreModel`（`315c0af`）**：移除已无调用方的 `MarkdownExporter.formatSingle(_:)` 及 4 个仅服务于它的私有链接格式化辅助方法，完整保留 `formatSource`、`safeFileName` 与 `ExportService`。
  * **测试与文档（`315c0af`、`d54234e`）**：在 `LibraryViewModelAndBoardTests` 新增 `copyHighlightTextReturnsPlainQuote` 覆盖多段落原文复制、筛选回退查找与缺失 ID；在 `HighlightMergerAndMarkdownTests` 移除旧 `formatSingle` 用例并在 `sourceExportEdgeCases` 保留 `blockquote(_:)` 的 `\r\n` / `\r` / 空行覆盖；根据全分支全局审查意见同步更新 `README.md` 中的两处旧 `Copy Markdown` 说明。
  * **版本升级（`2b9ffa2`）**：`AppSupport/Info.plist` 版本号升级为 `1.2.0`（`CFBundleVersion` 升至 `6`）。
* **审查与验证状态**：
  * 按项目规范在独立 worktree（`.worktrees/feat-copy-highlight-text`，分支 `feat/copy-highlight-text`）完成 Task 1 TDD 双独立 Subagent（Implementer + Task Reviewer）闭环与最终整分支 **Global Reviewer** 审查（捕获 `README.md` 2 处遗留旧文案并经修复波次独立 Re-Reviewer 复核通过）。
  * 经本机真机实测通过后快进合入 `main`，并已清理临时 worktree 与特性分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**136 / 136 全部通过**（`CoreModelTests` 17、`StorageTests` 37、`CaptureEngineTests` 32、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 32），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.2.0` build `6`），并通过 `codesign --verify --deep --strict`。


---

## v1.3.0 功能迭代记录（2026-12-11）

### 变更：多选批量删除高亮与右键删除防误删确认（`ee88900`、`f887328`、`1b6b542`、`b4957f2`、`12bba67`、`9bca171`）

* **背景与目标**：此前在中间列表多选多条高亮后，右键菜单与右侧多选详情栏均仅支持「合并所选高亮」（且跨来源禁用），缺少批量删除入口；同时列表右键与看板右键的单条「删除高亮」会直接删除而无二次确认。本次新增跨视图/跨来源可用的「删除所选高亮」操作，并为所有右键与多选删除入口统一接入防误删确认弹窗。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-11-batch-delete-highlights-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-11-batch-delete-highlights.md`
* **实现摘要**：
  * **`Storage`（`b4957f2`）**：在 `HighlightRepository` 新增 `deleteHighlights(ids: Set<UUID>) throws`；在 `SQLiteHighlightRepository` 实现单次 `dbWriter.write` 事务内 500 条分块删除 `highlights` 与 `highlights_fts` 记录并统一执行一次 `cleanupOrphanTags(db)`（保留来源记录，空集与不存在 UUID 幂等），现有 `deleteHighlight(id:)` 直接委托复用；同步补齐 `CaptureCoordinatorTests` 中 `FailingSaveRepository` 转发。
  * **`JustHighlightsUI`（`12bba67`）**：
    * `LibraryViewModel` 新增 `deleteHighlights(ids: Set<UUID>)`，单次事务删除、一次性清理 `selectedHighlightIDs`、触发单次 `reload()`（孤立标签被删空时自动将 `.tag` 筛选回退到 `.all`）与单次 `onMutation?()`，`deleteHighlight(id:)` 委托复用；
    * `HighlightListView` 多选右键菜单新增破坏性「删除所选高亮」（不限是否同来源），单选「删除高亮」与多选「删除所选高亮」均在点击瞬间快照待删 ID 集合，并通过外层 `Group` 确认弹窗提示条数并防误删；
    * `BoardGridView` 看板卡片右键「删除高亮」接入单条确认弹窗；
    * `HighlightInspectorView` 右侧多选详情栏无论是否同来源均展示「删除所选高亮」按钮，并在外层 `Group` 挂载批量删除确认弹窗。
  * **测试覆盖（`b4957f2`、`12bba67`）**：在 `StorageCRUDTests` 新增 `batchDeleteHighlightsTransactionsFTSAndOrphanTags` 与 `batchDeleteHighlightsChunksOver500IDs`（覆盖同源/跨源删除、FTS5 同步、孤立/共享标签、空源保留、空集/缺失 UUID 幂等及 >500 条分块）；在 `LibraryViewModelAndBoardTests` 新增 3 个用例覆盖跨来源批量删、单次 `onMutation`、标签删空回退 `.all`、空集忽略及失败错误提示。
  * **版本升级（`9bca171`）**：`AppSupport/Info.plist` 版本号升级为 `1.3.0`（`CFBundleVersion` 升至 `7`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-batch-delete-highlights`，分支 `feat/batch-delete-highlights`）串行完成 Task 1 → Task 2 双独立 Subagent（TDD Implementer + Task Reviewer）闭环与最终整分支独立 **Final Branch Reviewer** 端到端审查（Critical / Important 均为 0，Ready to merge: Yes）。
  * 快进合入 `main`，并已清理 `.worktrees/feat-batch-delete-highlights` 与 `feat/batch-delete-highlights` 分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**141 / 141 全部通过**（`CoreModelTests` 17、`StorageTests` 39、`CaptureEngineTests` 32、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 35），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.3.0` build `7`），并通过 `codesign --verify --deep --strict`。


---

## v1.3.1 修复记录（2026-12-13）

### 修复：截取新高亮时中栏高亮列表顶部新卡片被挤压重叠（`0e6ac6d`、`6021baf`）

* **问题现象**：主窗口打开并展示已有高亮时，截取一条新高亮（按 `created_at DESC` 插入中栏列表第 0 行），新卡片会被裁切挤压在约 `24pt` 高度内，下方原有第 1 条卡片直接覆盖在新卡片正文之上。
* **根因**：在 macOS 27.2.1（`MacOSX26.5.sdk`）下，位于 `NavigationSplitView` 详情列中的 SwiftUI `List`（底层 `SwiftUIOutlineListView` / `NSOutlineView`，`usesAutomaticRowHeights = true`，默认估算行高 `rowHeight = 24.0pt`）在非空列表头部单条前插时，未刷新第 0 行的行高缓存：虽然第 0 行的 `NSTableCellView` / `CellHostingView` 已正确测出真实高度（单行约 `67pt`、多行 `86–171pt`），但 `rect(ofRow: 0).height` 与 `NSTableRowView.frame.height` 仍停留在 `24.0pt`，导致第 1 行从 `y = 24.0pt` 开始排布并与第 0 行重叠（且手动调用 `window.layoutIfNeeded()` 亦无法恢复）。
* **修复方案**：
  * `Sources/JustHighlightsUI/Views/HighlightListView.swift`：完整保留原生 SwiftUI `List`（不破坏原生多选、键盘导航、焦点、滚动位置与 `.contextMenu(forSelectionType: UUID.self)`）；在 `List` 背景挂载隐藏的零尺寸 `HighlightListRowHeightRefresher`（`NSViewRepresentable`），通过 `@MainActor` `Coordinator` 追踪 `vm.highlights` 的 ID 增量插入（跳过首次挂载并合并同一 runloop tick 内的连续插入），在下一主线程异步回合中以 `NSSplitView` 为边界精确定位中栏 `NSTableView`（绝不跨栏影响左侧 `SidebarView`），将新增 ID 映射至最新行索引并裁剪到 `0..<numberOfRows`，在零时长无隐式动画的 `NSAnimationContext` 中调用 `noteHeightOfRows(withIndexesChanged:)` 刷新行高缓存。
  * `Tests/JustHighlightsUITests/HighlightListRowHeightTests.swift`：新增 4 条 TDD 回归测试（修复前在默认 `swift test` 与 `sdk=26.5` 下均稳定复现 `24.0pt` 挤压），覆盖真实 `MainWindowView` / `MainWindowContentView` 宿主下的单行前插、连续多行前插无重叠与选区保留，以及索引合并裁剪和 `NSSplitView` 边界隔离单元测试。
  * `AppSupport/Info.plist`：版本号升级为 `1.3.1`（`CFBundleVersion` 升至 `8`）。
* **验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-highlight-list-row-height`，分支 `fix/highlight-list-row-height`）完成 TDD 实现与全新独立 Reviewer 审查（**`APPROVE`**，0 Critical / 0 Important），经本机真机实测通过后快进合入 `main`，并已清理临时 worktree 与修复分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**145 / 145 全部通过**（`CoreModelTests` 17、`StorageTests` 39、`CaptureEngineTests` 32、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 39），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.3.1` build `8`），并通过 `codesign --verify --deep --strict`。

---

## v1.3.2 修复记录（2026-12-13）

### 修复：Opera 浏览器截取高亮无法识别为 `Web Browser` 且缺失网页 URL（`3c0ddfc`、`b2bd0f4`）

* **问题现象**：在 Opera 浏览器中划词截取高亮时，来源未识别为 `Web Browser`（而是被归类为普通应用 `Opera`），且缺少网页 URL，无法通过 `Open Source` 打开原网页或与其他浏览器同网页高亮自动归并。
* **根因**：`ChromiumAdapter.supportedBundleIDs`（`Sources/CaptureEngine/BrowserAdapters.swift`）此前未包含 Opera 的 Bundle ID（`com.operasoftware.Opera` 等），导致 `SourceResolver` 落入通用 `GenericWindowAdapter`，生成 `kind = .app`、`url = nil`、`appName = "Opera"`、`canonicalKey = "app:com.operasoftware.Opera:<title>"`。经本机核验 `/Applications/Opera.app/Contents/Info.plist` 与 `scripting.sdef`，Opera 完整支持 Chromium AppleScript 对象模型（`window` → `active tab` → `URL` / `title`），且多语言 `InfoPlist.strings` 均保持应用名 `"Opera"`。
* **修复方案**：
  * `Sources/CaptureEngine/BrowserAdapters.swift`：在 `ChromiumAdapter.supportedBundleIDs` 中加入 Opera 四个通道 Bundle ID（`com.operasoftware.Opera`、`com.operasoftware.OperaGX`、`com.operasoftware.OperaNext`、`com.operasoftware.OperaDeveloper`）。
  * `Tests/CaptureEngineTests/SourceResolverTests.swift`：新增 TDD 回归测试 `operaChannelsRoutingUnificationAndFallback()`，覆盖 4 个 Opera 通道路由、AppleScript URL/标题提取与 `missing value` 防护、跨浏览器（Opera / Chrome / Safari）`canonicalKey` 统一归并，以及 AppleScript 被拒时的 AX 标题清洗降级。
  * `README.md`：支持浏览器列表补充 `Opera`。
  * `AppSupport/Info.plist`：版本号升级为 `1.3.2`（`CFBundleVersion` 升至 `9`）。
* **验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-opera-browser-source`，分支 `fix/opera-browser-source`）完成 TDD 实现与全新独立 Reviewer 审查（**`APPROVE`**，0 Critical / 0 Important / 0 Minor），经本机 Opera 真机实测通过后快进合入 `main`，并已清理临时 worktree 与修复分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**146 / 146 全部通过**（`CoreModelTests` 17、`StorageTests` 39、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 39），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.3.2` build `9`），并通过 `codesign --verify --deep --strict`。


---

## v1.4.0 功能迭代记录（2026-12-13）

### 新增：静默快存浮窗点击打开主窗口并聚焦选中新高亮（`406d990`、`c551c30`、`7061373`、`502d63f`、`e5023c9`、`9815698`）

* **背景与目标**：此前使用 `⌥⇧H` 静默快存后，右上角弹出的保存成功浮窗（`ToastSavedView`）仅支持「撤销」和「添加批注」两个按钮，点击浮窗卡片本身无响应。本次新增整卡点击直达能力：点击浮窗卡片（除「撤销」「添加批注」按钮外的任意区域）后自动关闭浮窗、打开或前置主窗口，统一切换至该条高亮所属来源视图、清空搜索、退出看板模式、展开右侧详情栏（不自动聚焦编辑框），并滚动定位且选中该条新高亮。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-13-toast-click-focus-highlight-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-13-toast-click-focus-highlight.md`
* **实现摘要**：
  * **Task 1 — 浮窗点击与 `AppState` 挂起聚焦队列（`7061373`、`502d63f`）**：
    * `Sources/JustHighlightsUI/Panels/ToastPanelController.swift`：`showSaved` 新增 `onOpen` 回调与内部单次防重动作槽（`performOpenAction()` / `performAnnotateAction()` / `performUndoAction()`，执行前先 `dismiss()` 清理状态），新增 `NSApp != nil` 无头测试保护；`ToastSavedView` 改为底层全卡原生 `Button`（`ToastCardButtonStyle` 提供 hover 边框微亮与按压反馈，`.help("点击在主窗口中查看该高亮")`）+ 上层内容 `.allowsHitTesting(false)` 透传 + 独立「撤销」「添加批注」按钮；根据 Task 1 独立审查意见，在 `NonActivatingToastPanel.init` 开启 `allowsToolTipsWhenApplicationIsInactive = true`，确保后台静默快存时 tooltip 正常显示。
    * `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`：`present` 补齐 `guard NSApp != nil else { return }` 无头测试保护。
    * `Sources/JustHighlightsUI/AppState.swift`：新增 `HighlightFocusRequest`、`pendingHighlightFocus`、`openAndFocusHighlight(id:)` 与按请求 ID 精确匹配的 `consumePendingHighlightFocus(id:)`，并在 `.saved(_, mode: .silent)` 接线 `onOpen`。
  * **Task 2 — 主窗口消费、`LibraryViewModel` 聚焦与列表滚动定位（`e5023c9`）**：
    * `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift`：新增 `HighlightScrollRequest`、`scrollRequest`、`consumeScrollRequest(id:)` 与 `focusHighlight(id:)`——查库校验存在并读取最新来源、退出看板模式、强制展开右侧详情栏、清空 `searchQuery` 并切换 `filter = .source(detail.source.id)`、`reload()` 后设置 `selectedHighlightIDs = [detail.id]`、按需刷新 PDF/本地文件状态并发出 `scrollRequest`；目标缺失或查库异常时返回 `false` 且不篡改原视图状态（异常时写入 `"定位高亮失败：..."` 提示）。
    * `Sources/JustHighlightsUI/Views/MainWindowView.swift`：在 `.onAppear`（覆盖主窗口已关闭重新打开）与 `.onChange(of: appState.pendingHighlightFocus)`（覆盖主窗口已打开）双入口消费挂起聚焦请求。
    * `Sources/JustHighlightsUI/Views/HighlightListView.swift`：用 `ScrollViewReader` 包裹中间 `List`、标注 `.id(detail.id)`，并在 `.onAppear` 与 `.onChange(of: vm.scrollRequest)` 异步执行 `scrollTo(highlightID, anchor: .center)`，同时完整保留 `HighlightListRowHeightRefresher` 挂载结构。
  * **测试覆盖（`7061373`、`e5023c9`）**：新增 `Tests/JustHighlightsUITests/AppStateToastFocusTests.swift`（3 项用例覆盖请求队列/ID 精确消费、浮窗单次防重/提示清理及「撤销」「添加批注」隔离）；在 `Tests/JustHighlightsUITests/LibraryViewModelAndBoardTests.swift` 新增 4 项 `focusHighlight` 用例及 `FailingFetchHighlightRepository`。
  * **版本升级（`9815698`）**：`AppSupport/Info.plist` 版本号升级为 `1.4.0`（`CFBundleVersion` 升至 `10`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-toast-click-focus-highlight`，分支 `feat/toast-click-focus-highlight`）串行完成 Task 1 → Task 2 双独立 Subagent（TDD Implementer + Task Reviewer）闭环（Task 1 审查捕获非激活浮窗 tooltip 抑制问题并经修复复核通过；Task 2 一次通过）与最终整分支独立 **Final Branch Reviewer** 端到端审查（Critical / Important 均为 0，Ready to merge: Yes）。
  * 快进合入 `main`，并清理 `.worktrees/feat-toast-click-focus-highlight` 与 `feat/toast-click-focus-highlight` 分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**153 / 153 全部通过**（`CoreModelTests` 17、`StorageTests` 39、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 46），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.4.0` build `10`），并通过 `codesign --verify --deep --strict`。


---

## v1.5.0 功能迭代记录（2026-12-13）

### 变更：导出 Markdown 移除每条高亮附带的时间戳（`6a951b8`、`336d090`、`7327429`、`0114140`）

* **背景与目标**：此前导出的 `.md` 文件在每条高亮块末尾均会输出创建时间（无标签时单独输出一行 `yyyy-MM-dd HH:mm`，有标签时在标签后拼接 ` · yyyy-MM-dd HH:mm`），在阅读与归档场景下显得冗余。本次调整移除单条高亮时间戳，保持文档顶部 YAML frontmatter（含 `exported_at`）、一级标题、正文引用块、批注、标签、排序规则、`---` 分隔线及文件名规则不变。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-13-export-markdown-remove-timestamp-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-13-export-markdown-remove-timestamp.md`
* **实现摘要**：
  * **Task 1 — 移除 `MarkdownExporter.formatSource` 单条高亮时间戳（`7327429`）**：
    * `Sources/CoreModel/MarkdownExporter.swift`：移除 `formatSource(_:highlights:exportedAt:)` 内的 `timestampFormatter` 与单条时间戳拼接逻辑；当高亮存在非空标签时仅输出 `` `#tag` ``（不含 ` · ` 与时间），无标签时不追加元数据行；保留 frontmatter 的 `exported_at`、按 `createdAt` 升序排列及 `\n\n---\n\n` 分隔线。单来源导出（`ExportService.exportSource`）与全量导出（`ExportService.exportAllSources`）统一复用该函数同步生效，同时消除了本地时区格式化差异。
    * `Tests/CoreModelTests/HighlightMergerAndMarkdownTests.swift`：新增 `sourceExportOmitsPerHighlightTimestamps()` 整篇精确相等断言，覆盖无批注无标签、空白标签、仅批注、多标签、批注+标签 5 种高亮组合及乱序输入排序与 frontmatter `exported_at` 保留。
    * `Tests/StorageTests/StorageMergeAndExportTests.swift`：在 `exportSingleSourceAndMissingSource()` 补充磁盘导出断言，验证保留 `exported_at` 且不含 ` · ` 与单条时间戳。
  * **版本升级（`0114140`）**：`AppSupport/Info.plist` 版本号升级为 `1.5.0`（`CFBundleVersion` 升至 `11`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-export-markdown-remove-timestamp`，分支 `feat/export-markdown-remove-timestamp`）完成 Task 1 双独立 Subagent（TDD Implementer + Task Reviewer，一次通过，0 Critical / 0 Important）与最终整分支独立 **Final Branch Reviewer** 端到端审查（0 Critical / 0 Important，Ready to merge: Yes）。
  * 合入 `main` 前完成版本号与 `DEVLOG.md` 更新，随后快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**154 / 154 全部通过**（`CoreModelTests` 18、`StorageTests` 39、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 46），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.5.0` build `11`），并通过 `codesign --verify --deep --strict`。


---

## v1.6.0 功能迭代记录（2026-12-14）

### 新增：导出 Markdown 后点击右上角提示浮窗直接打开导出文件或文件夹（`4d6c7fc`、`3bf9ab0`、`e6fc3ac`、`0aec184`、`405a177`）

* **背景与目标**：此前在主窗口（工具栏「Export MD」或侧边栏来源右键）导出 Markdown 后，右上角仅弹出静态提示浮窗（2.5 秒后自动消失，点击无响应）。本次新增导出提示浮窗整卡点击直达能力：单来源导出或批量导出仅 1 个文件时，点击浮窗直接调用 macOS 系统默认关联的 `.md` 应用打开导出的 Markdown 文件；批量导出 2 个及以上文件时，点击浮窗在 Finder 中打开目标导出文件夹。导出提示浮窗采用 3.5 秒自动消失时长，主文案下方显示浅灰色副标题提示（`点击打开文件` / `点击打开文件夹`，右侧不加小箭头），悬停边框微亮并暂停倒计时。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-14-export-toast-open-file-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-14-export-toast-open-file.md`
* **实现摘要**：
  * **Task 1 — 扩展 `ToastPanelController` 支持可点击通知、副标题与自定义停留时长（`e6fc3ac`）**：
    * `Sources/JustHighlightsUI/Panels/ToastPanelController.swift`：新增 `exportNoticeAutoDismissDuration = 3.5` 与 `activeAutoDismissDuration`；向后兼容扩展 `showNotice(_:isError:subtitle:autoDismissDuration:onTap:)`；可点击通知复用 `ToastCardButtonStyle` + `ZStack` 双层布局与单次幂等 `performOpenAction()`（点击即关闭并清空闭包防重复拉起，悬停离开后保持当前浮窗对应时长重新计时，且后续普通通知 / `showSaved` 自动恢复 2.5 秒默认时长与清空旧回调）。
    * `Tests/JustHighlightsUITests/ExportToastOpenTests.swift`：新增浮窗层单测，覆盖 3.5s/2.5s 时长隔离、单次触发防重、`dismiss()` / 覆盖清空旧回调及普通通知无副作用。
  * **Task 2 — `LibraryViewModel` 结构化导出通知、目标校验与 `MainWindowView` 转发接入（`0aec184`）**：
    * `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift`：新增 `ExportOpenTarget`（`.file(URL)` / `.directory(URL)`）、`LibraryBannerNotice`（含唯一 `id: UUID`，确保连续导出同名文件可靠触发）、`@Published pendingNotice`、`consumePendingNotice(id:)` 与 `openExportedTarget(_:)`，并保留 `bannerNotice: String?` 读写兼容；单来源导出及批量导出 1 个文件指向 `.file(...)`（副标题 `点击打开文件`），批量导出 ≥2 个文件指向 `.directory(...)`（副标题 `点击打开文件夹`），打开前通过 `FileManager` 校验文件/目录存在性与类型，缺失或类型不匹配时给出明确错误提示（`无法打开导出文件：文件不存在` / `无法打开导出文件夹：文件夹不存在`）。
    * `Sources/JustHighlightsUI/Views/MainWindowView.swift`：切换监听 `vm.pendingNotice`，按 `id` 消费并通过 `forwardNotice(_:to:onOpenTarget:)` 将副标题、3.5 秒时长与打开回调转发至 `ToastPanelController`，同时保留 `isErrorNotice(_:)` 兼容既有测试。
    * `Tests/JustHighlightsUITests/ExportToastOpenTests.swift`：补充单来源导出、批量 0/1/多文件与失败分支、文件/目录缺失与类型不匹配保护、连续同名导出与 `MainWindowContentView.forwardNotice` 端到端转发单测。
  * **版本升级（`405a177`）**：`AppSupport/Info.plist` 版本号升级为 `1.6.0`（`CFBundleVersion` 升至 `12`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-export-toast-open-file`，分支 `feat/export-toast-open-file`）串行完成 Task 1 → Task 2 双独立 Subagent（TDD Implementer + Task Reviewer，均一次通过，0 Critical / 0 Important）与最终整分支独立 **Final Whole-Branch Reviewer** 端到端审查（0 Critical / 0 Important，Ready to merge: Yes）。
  * 合入 `main` 前完成版本号（`1.6.0` build `12`）与 `DEVLOG.md` 更新，随后快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**161 / 161 全部通过**（`CoreModelTests` 18、`StorageTests` 39、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 53），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.6.0` build `12`），并通过 `codesign --verify --deep --strict`。



---

## v1.7.0 功能迭代记录（2026-12-14）

### 新增：左侧边栏支持原生多选来源（联合浏览/搜索与批量删除、合并、导出 Markdown）（`a1a5444`、`c2e5caf`、`634ea9d`、`ba96eb9`、`a754d0b`、`02b395a`）

* **背景与目标**：此前主窗口左侧边栏（`SidebarView`）与 `HighlightFilter` 仅支持单选来源，用户无法同时选中多个来源进行跨来源联合查看、搜索或在看板整理，也无法批量删除、批量合并或仅导出选定的多个来源。本次将侧边栏升级为原生多选（`⌘` 跳选 / `⇧` 连选）多个 `SOURCES`：中栏列表/看板与全文搜索实时合并展示所选来源的高亮并集并自动展示各高亮所属来源标签；侧边栏右键与顶部 `Export MD` 按钮支持批量删除、多来源合并为其中选定的 1 个目标来源，以及批量导出为多个独立 `.md` 文件（无缝复用 v1.6.0 可点击导出浮窗）。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-14-sidebar-multi-select-sources-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-14-sidebar-multi-select-sources.md`
* **实现摘要**：
  * **Task 1 — 存储与导出层多来源支持（`634ea9d`）**：
    * `Sources/Storage/HighlightRepository.swift`：在 `HighlightFilter` 保留 `.source(UUID)` 向后兼容的基础上新增 `.sources(Set<UUID>)`、规范化工厂 `forSources(_:)` 与 `selectedSourceIDs`，并在 `HighlightRepository` 协议新增批量 `mergeSources(from: Set<UUID>, into:)` 与 `deleteSources(ids:)`。
    * `Sources/Storage/SQLiteHighlightRepository.swift`：支持 `.sources` 多来源联合查询与 FTS5/LIKE 搜索叠加；实现单事务多来源合并（先验目标与全部待迁出来源存在保证部分缺失时原子回滚，按 500 分块迁移高亮与删除原来源并刷新目标 FTS5 索引）及单事务批量删除（500 分块清理 FTS5 与来源记录并执行一次 `cleanupOrphanTags`），单来源接口统一委托复用。
    * `Sources/Storage/ExportService.swift`：提取共享 `exportSummaries` 逻辑并新增 `exportSources(_:from:to:exportedAt:)`，支持子集导出、空集合/无效 ID 不建空目录及同名安全文件名去重。
    * `Tests/StorageTests/StorageCRUDTests.swift`、`StorageMergeAndExportTests.swift` 与协议测试桩：补齐多源查询、>500 分块删除、合并原子回滚与 FTS5 校验、子集去重导出等 5 项单元测试。
  * **Task 2 — `SidebarSelectionResolver` 与 `LibraryViewModel` 多来源状态及批量操作（`ba96eb9`）**：
    * `Sources/JustHighlightsUI/ViewModels/SidebarSelectionResolver.swift`（新建）：定义 `SidebarSelectionItem` 与纯函数选区归一器 `SidebarSelectionResolver`（`items(for:)`、`resolve(previous:next:)`、`contextMenuSourceIDs(for:)`、`defaultMergeTargetID(for:)`），保证仅 `SOURCES` 允许多选、跨分组点击自动收敛、非来源 `⇧` 连选稳定以及默认合并目标按高亮数最高且平局取侧边栏排最前（最近更新）。
    * `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift`：新增 `selectedSourceSummaries`、`已选 N 个来源` 标题、`reload()` 外部删除裁剪、单次刷新通知的批量 `mergeSources(from:into:)` / `deleteSources(ids:)`、`exportSources(_:to:)`（复用 v1.6.0 可点击导出提示浮窗）与 `LibraryExportPanels.exportSources(_:using:)`。
    * `Tests/JustHighlightsUITests/SidebarMultiSelectTests.swift`（新建）：新增 8 项单元测试覆盖选区归一、默认合并目标、联合筛选搜索、外部删除裁剪、批量合并/删除/失败回滚与可点击导出通知。
  * **Task 3 — `SidebarView` 与 `MainWindowView` 多选 UI、批量菜单、合并弹窗与工具栏导出分流（`a754d0b`）**：
    * `Sources/JustHighlightsUI/Views/SidebarView.swift`：升级 `List(selection:)` 为 `Binding<Set<SidebarSelectionItem>>`，采用列表级 `.contextMenu(forSelectionType: SidebarSelectionItem.self)`（非来源行无右键菜单、单来源维持既有 4 项、多来源展示批量合并/导出/删除），新增 `MergeMultipleSourcesSheet` 与快照保护的统一单/多来源删除确认框。
    * `Sources/JustHighlightsUI/Views/MainWindowView.swift`：新增 `ToolbarExportMode`、`toolbarExportMode(for:)` 与 `toolbarExportHelpText(for:)`，顶部 `Export MD` 按钮与 tooltip 自动按单来源 / 多选来源 / 其他视图分流。
    * `Tests/JustHighlightsUITests/SidebarMultiSelectTests.swift`：补充 `mainWindowExportModeAndHelpTextMatchActiveFilter` 验证全部 5 种筛选模式分流、tooltip 与多选态 `SidebarView` 构造。
  * **版本升级（`02b395a`）**：`AppSupport/Info.plist` 版本号升级为 `1.7.0`（`CFBundleVersion` 升至 `13`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-sidebar-multi-select-sources`，分支 `feat/sidebar-multi-select-sources`）串行完成 Task 1 → Task 2 → Task 3 双独立 Subagent（TDD Implementer + Task Reviewer，均一次通过，0 Critical / 0 Important）与最终整分支独立 **Final Whole-Branch Reviewer** 端到端审查（0 Critical / 0 Important，`APPROVED`）。
  * 合入 `main` 前完成版本号（`1.7.0` build `13`）与 `DEVLOG.md` 更新，随后快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**175 / 175 全部通过**（`CoreModelTests` 18、`StorageTests` 44、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 18、`JustHighlightsUITests` 62），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.7.0` build `13`），并通过 `codesign --verify --deep --strict`。

---

## v1.7.1 Bug 修复记录（2026-12-14）

### 修复：「捕获并批注（`⌥⇧N`）」在弹出窗口选择取消时仍将高亮保存至应用（`f947553`、`ea736fe`、`ce5640f`）

* **问题与根因**：
  * 此前 `CaptureCoordinator.handleCapture(mode: .withNote)` 在弹出快捷批注浮窗前就立即调用 `repository.saveCaptured(...)` 落盘并写入 3 秒防重记录 `lastCapture`，而 `QuickNotePanelController` 点击「取消」、按 `Esc` 或点击窗口关闭按钮时仅隐藏浮窗，导致用户取消「捕获并批注」后高亮仍残留于数据库，且同时推进了已有来源的 `updated_at` 与 3 秒防重窗口。
* **修复方案（延迟入库）**：
  * **核心延迟入库与状态一致性（`f947553`、`ea736fe`）**：
    * `Sources/CaptureCoordinator/CaptureCoordinator.swift`：`CaptureEvent` 新增 `.pendingNote(CapturedPayload)`；`handleCapture(mode: .withNote)` 完成权限、选区提取、PDF 断行清理、空选区与 3 秒防重校验后不再提前落盘或写入 `lastCapture`，直接返回 `.pendingNote(payload)`；新增 `commitPendingCapture(_:sourceTitle:note:tagNames:didEditSourceTitle:)` 与 `PendingCaptureCommitError`，仅在用户确认保存时落盘并立即更新 `lastCapture`，在 `saveCaptured` 成功但 `renameSource` 失败时抛出 `.sourceRenameFailed` 保持状态一致。
    * `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`：保留 `present(for detail:...)` 供静默快存 Toast「添加批注」使用，新增 `presentPendingCapture(_:initialSourceTitle:availableTags:onSave:)` 展示未入库捕获草稿；取消 / `Esc` / 关窗（`windowWillClose`）或被新草稿覆盖均不触发保存回调。
    * `Sources/JustHighlightsUI/AppState.swift` & `ToastPanelController.swift`：`.pendingNote` 不提前刷新库状态，按 `canonicalKey` 预填已有来源标题，仅在确认保存后通过串行化任务落盘并刷新库（`renameSource` 失败时仍刷新库并弹出错误 Toast，`saveCaptured` 失败时不误增 `libraryRevision`）；通过 `⌥⇧H` 静默快存后点击 Toast「添加批注」再取消仍保留已静默保存的高亮。
    * 同步更新 `Sources/JustHighlightsUI/Views/OnboardingView.swift` 与 `README.md` 中关于「捕获并批注」取消行为的描述。
  * **回归测试覆盖（`f947553`、`ea736fe`）**：
    * `Tests/CaptureCoordinatorTests/CaptureCoordinatorTests.swift` 与 `Tests/JustHighlightsUITests/QuickNoteCancelTests.swift`（新建）：覆盖 `.withNote` 取消 / 关窗不入库、不改已有来源 `updatedAt`、取消后不被 3 秒防重误拦、保存入库与来源标题预填/重命名、重触发覆盖旧草稿、静默 Toast「添加批注」取消保留高亮，以及 `saveCaptured` / `renameSource` 失败路径。
  * **版本升级（`ce5640f`）**：`AppSupport/Info.plist` 版本号升级为 `1.7.1`（`CFBundleVersion` 升至 `14`）。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复规范在独立 worktree（`.worktrees/fix-cancel-capture-with-note`，分支 `fix/cancel-capture-with-note`）完成 TDD Implementer + 独立 Reviewer 两轮审查（首轮捕获并修复 `renameSource` 失败状态一致性与失败路径测试缺失，复核 `APPROVED`，0 Critical / 0 Important）。
  * 合入 `main` 前完成版本号（`1.7.1` build `14`）与 `DEVLOG.md` 更新，随后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**188 / 188 全部通过**（`CoreModelTests` 18、`StorageTests` 44、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 22、`JustHighlightsUITests` 71），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.7.1` build `14`），并通过 `codesign --verify --deep --strict`。

---

## v1.8.0 功能迭代记录（2026-12-14）

### 新增：快速批注弹窗支持「保存并查看」一键保存并打开主窗口聚焦选中新高亮（`334eb93`、`70477b8`、`f79f963`、`fe71407`、`04b7008`）

* **背景与目标**：此前通过「捕获并批注（`⌥⇧N`）」或从静默快存浮窗点击「添加批注」打开快速批注弹窗后，仅提供「取消」和「保存」，保存后弹窗关闭但无法直接跳转至主窗口查看刚保存的高亮及其来源上下文。本次在快速批注弹窗中统一新增「保存并查看」按钮及快捷键 `⇧⌘↩`，保存后立即关闭弹窗、唤起主窗口并复用既有 `openAndFocusHighlight(id:)` 管线自动切至所属来源、退出看板模式（如有）、展开右侧详情栏、滚动定位并选中该条高亮。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-14-quick-note-save-and-view-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-14-quick-note-save-and-view.md`
* **实现摘要**：
  * **Task 1 — 批注弹窗「保存并查看」交互、快捷键与 `AppState` 聚焦联动（`f79f963`、`fe71407`）**：
    * `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`：新增 `QuickNoteSaveMode`（`.saveOnly` / `.saveAndOpen`）与纯函数快捷键解析 `resolveKeyAction(keyCode:modifierFlags:hasMarkedText:)`；在 `QuickNotePanel.performKeyEquivalent` 中接入 `⇧⌘↩`（支持主回车 `36` 与小键盘回车 `76`）并保留中文输入法 `hasMarkedText` 下的 `Esc` 短路保护；统一经 `commitSave(mode:)` 防重入落盘并关闭弹窗；面板宽度放宽至 `460 × 280`，底栏更新为 `Esc 取消 · ⌘↩ 保存 · ⇧⌘↩ 查看` 与 `取消` → `保存并查看`（次要边框样式，提示 `保存并在主窗口查看该高亮 (⇧⌘↩)`）→ `保存`（主按钮）。
    * `Sources/JustHighlightsUI/AppState.swift`：`openQuickNote(for:)` 与 `openQuickNote(forPendingCapture:)` 统一透传 `openAfterSave: mode == .saveAndOpen`；高亮保存/更新成功后调用 `openAndFocusHighlight(id:)`；入库/更新本身失败时不刷新库、不打开主窗口仅弹出错误 Toast，入库/更新成功但来源重命名失败时仍刷新库、打开聚焦该高亮并弹出错误 Toast。
    * `Tests/JustHighlightsUITests/QuickNoteSaveAndViewTests.swift`（新建）：新增 8 个 TDD 单元测试覆盖快捷键解析与 IME 保护、捕获并批注保存聚焦与幂等防重入、取消/关窗/普通保存隔离、静默 Toast 添加批注入口、重触发覆盖旧草稿、保存失败隔离、双入口来源重命名失败后聚焦，以及与 `LibraryViewModel.focusHighlight(id:)` 的端到端联动。
  * **版本升级（`04b7008`）**：`AppSupport/Info.plist` 版本号升级为 `1.8.0`（`CFBundleVersion` 升至 `15`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-quick-note-save-and-view`，分支 `feat/quick-note-save-and-view`）完成 Task 1 双独立 Subagent（TDD Implementer + Task Reviewer，Spec Compliance ✅ / Approved，0 Critical / 0 Important），随后按用户要求补齐 2 条 Minor 建议（`fe71407`），并通过最终整分支独立 **Final Whole-Branch Reviewer** 端到端审查（0 Critical / 0 Important / 0 Minor，Ready to merge: Yes）。
  * 合入 `main` 前完成版本号（`1.8.0` build `15`）与 `DEVLOG.md` 更新，随后快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**196 / 196 全部通过**（`CoreModelTests` 18、`StorageTests` 44、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 22、`JustHighlightsUITests` 79），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.8.0` build `15`），并通过 `codesign --verify --deep --strict`。

---

## v1.9.0 功能迭代记录（2026-12-15）

### 变更：右侧详情栏「Open Source」改造为站内定位「Go to Source」，本地文件「Reveal in Finder」替换为「打开文件」（`7b6029f`、`6630d52`、`1026ac6`、`3222ae4`）

* **背景与目标**：此前右侧详情栏顶部 `Open Source` 按钮用于外部打开原网页或本地 PDF 文件；而在「全部高亮」「无批注」「标签分组」「多选来源分组」或搜索筛选视图中浏览单条高亮时，用户缺少一键跳回该高亮所属唯一来源分组的快捷入口。同时下方「来源信息」卡片中网页来源已有「打开链接」，而本地 PDF 仅有 `Reveal in Finder`。本次将顶部按钮改造为 `Go to Source`，点击后落盘草稿、切至唯一来源分组、清空搜索词、保持当前高亮选中并同步居中滚动中间列表与左侧栏；同时将本地文件行的 `Reveal in Finder` 替换为 `打开文件`，保留直接打开本地 PDF 的能力并与网页「打开链接」保持对称。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-15-inspector-go-to-source-design.md`
  * 串行实现计划：`docs/superpowers/plans/2026-12-15-inspector-go-to-source.md`
* **实现摘要**：
  * **Task 1 — `Go to Source` 站内导航、左侧栏同步滚动与本地文件「打开文件」（`1026ac6`）**：
    * `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift`：新增 `SidebarScrollRequest`、`sidebarScrollRequest` 与按 ID 精确匹配的 `consumeSidebarScrollRequest(id:)`；新增 `canGoToSource(sourceID:)`（仅当 `filter.selectedSourceIDs == [sourceID]` 且去除首尾空白后的 `searchQuery` 为空时返回 `false`，与 `SearchQueryBuilder` 对齐）；在 `focusHighlight(id:)` 成功路径中同步发出 `sidebarScrollRequest`，使 Toast 点击、QuickNote「保存并查看」与详情栏「Go to Source」三条定位路径均支持左侧栏同步滚动；保持 `openLocalFile(for:)` 与 `revealLocalFileInFinder(for:)` 公开 API 兼容不变。
    * `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift`：顶部工具栏将 `Open Source`（`arrow.up.right.square`）替换为 `Go to Source`（`arrow.right.circle`、`.help("跳转到所属来源分组")`、`.disabled(!vm.canGoToSource(sourceID: detail.source.id))`），点击经静态可测辅助方法 `performGoToSource` 先 `flushPendingEdits()` 再调用 `vm.focusHighlight(id: detail.id)`；移除不再使用的 `canOpenSource(_:)` 与 `openSource(_:)`；下方「来源信息」卡片本地文件行将 `Reveal in Finder` 替换为 `打开文件` 并改调 `vm.openLocalFile(for: latestSource.id)`，保留网页 `打开链接`、文件缺失 `重新定位…` 与未关联 `关联文件…`。
    * `Sources/JustHighlightsUI/Views/SidebarView.swift`：使用 `ScrollViewReader` 包裹侧边栏 `List`，为 `SOURCES` 行补充 `.id(SidebarSelectionItem.source(summary.id))`，在 `.onAppear` 与 `.onChange(of: vm.sidebarScrollRequest)` 中消费请求并异步居中滚动至目标来源行。
    * `Tests/JustHighlightsUITests/InspectorGoToSourceTests.swift`（新建）：新增 7 个 TDD 测试用例，覆盖 `canGoToSource` 全筛选与空白/非空搜索组合、`focusHighlight` 跨多选来源/无批注/搜索态及 `sidebarScrollRequest` 消费与失败保护、无批注视图中先落盘批注再跳转及来源保存失败中止、宿主 `NSWindow` 下 `Go to Source` 按钮文案/禁用联动/真实点击、本地文件 `打开文件` 替代 `Reveal in Finder`（调用 `onOpenURL` 而非 `onRevealFile`）与网页 `打开链接` 保留，以及 `SidebarView` 在出现与变更时消费 `sidebarScrollRequest`。
  * **版本升级（`3222ae4`）**：`AppSupport/Info.plist` 版本号升级为 `1.9.0`（`CFBundleVersion` 升至 `16`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/feat-inspector-go-to-source`，分支 `feat/inspector-go-to-source`）完成 Task 1 双独立 Subagent（TDD Implementer + Task Reviewer，Spec Compliance ✅ / Approved，0 Critical / 0 Important），并通过最终整分支独立 **Final Whole-Branch Reviewer** 端到端审查（0 Critical / 0 Important，Ready to merge: Yes，且实测验证 macOS 长侧边栏滚动偏移生效）。
  * 快进合入 `main` 并清理临时 worktree 与功能分支后，在 `main` 上完成版本号（`1.9.0` build `16`）与 `DEVLOG.md` 更新。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**203 / 203 全部通过**（`CoreModelTests` 18、`StorageTests` 44、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 22、`JustHighlightsUITests` 86），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.9.0` build `16`），并通过 `codesign --verify --deep --strict`。

---

## v1.9.1 Bug 修复记录（2026-12-17）

### 修复：同一 PDF 或网页重复截取相同高亮无法识别（`d1a5cde`、`d9d8b99`、`858bfa2`）

* **问题根因**：
  * 此前 `CaptureCoordinator` 仅在内存中保存最近一条捕获记录 `lastCapture` 并设置 3 秒防误触窗口（`duplicateWindowSeconds = 3.0`），从未查询 SQLite 数据库中同来源的历史高亮。
  * 导致同一 PDF 或网页中重复截取已保存高亮时，一旦超过 3 秒、中间截取过其他内容（A → B → A）、重启应用，或本地 PDF 移动/改名导致 `canonical_key` 变化，应用都无法识别重复而再次落盘；反之若用户在主窗口删除刚截取的高亮，3 秒内残留的内存状态还会误报重复。
* **修复方案（持久化同源判重）**：
  * **Storage 层（`d1a5cde`）**：
    * `Sources/Storage/HighlightRepository.swift` & `Sources/Storage/SQLiteHighlightRepository.swift`：新增严格只读查询方法 `hasDuplicateHighlight(for source: CapturedSource, quote: String) throws -> Bool`。先按 `sources.canonical_key` 精确匹配来源并检查 `highlights` 是否存在同正文记录（保持与 `upsertSource` 一致的优先顺序）；若为 `.pdf` 且未命中 `canonical_key`，在 SQLite 锁外复用 `file_bookmark` + `isSameFile` 只读逻辑匹配移动/改名后的同一 PDF 来源再查重。
  * **CaptureCoordinator 层（`d1a5cde`）**：
    * `Sources/CaptureCoordinator/CaptureCoordinator.swift`：移除内存 `lastCapture` 与 3 秒窗口，在 `handleCapture(mode:)`（同时覆盖 `⌥⇧H` 静默快存与 `⌥⇧N` 捕获并批注）完成文本清洗后直接调用 `repository.hasDuplicateHighlight(for:quote:)`；命中即返回 `.duplicateSkipped(quotePreview:)` 并保持现有「该高亮已保存」Toast 提示且跳过写入，查询异常则映射为 `.failure`。
  * **回归测试覆盖（`d1a5cde`、`d9d8b99`）**：
    * `Tests/StorageTests/StorageCRUDTests.swift`、`StorageLocalFileTrackingTests.swift` 与 `Tests/CaptureCoordinatorTests/CaptureCoordinatorTests.swift`：补充覆盖同源同文查重与删后可重截、移动 PDF 经 Bookmark 只读无锁查重及 `canonical_key` 优先顺序、超过 3 秒重复截取、A → B → A 交错重复、跨 Coordinator 实例重启、直接删库后立即可重截以及查重报错映射；同时消除严格并发下测试重启闭包捕获警告（`d9d8b99`）。
  * **版本升级（`858bfa2`）**：`AppSupport/Info.plist` 版本号升级为 `1.9.1`（`CFBundleVersion` 升至 `17`）。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复规范在独立 worktree（`.worktrees/fix-duplicate-highlight-detection`，分支 `fix/duplicate-highlight-detection`）完成 TDD Implementer + 独立 Reviewer 审查（`APPROVED`，0 Critical / 0 Important），经真机实测确认后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**210 / 210 全部通过**（`CoreModelTests` 18、`StorageTests` 47、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 26、`JustHighlightsUITests` 86），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.9.1` build `17`），并通过 `codesign --verify --deep --strict`。

---

## v1.10.0 功能迭代记录（2026-12-17 ～ 2026-12-18）

### 变更：全应用三语本地化（简体中文 / 繁體中文 / English）与即时语言切换（`e227c4d`、`f8b1849`、`0c1d9fd`、`d95bf21`、`2b3cf2b`、`31b6132`、`d6266e6`、`5a2ed13`、`1058b62`）

* **背景与目标**：此前应用 UI 文案直接硬编码在视图与模型代码中，存在明显的中英文混用（如 `Export MD` / `SOURCES` / `TAGS` / `Copy Text` / `Go to Source` / `Add tag` / `Reveal in Finder` 与中文按钮并存），且缺少语言切换能力。本次引入可扩展的标准 `.lproj/Localizable.strings` 本地化架构，完整支持 **简体中文（`zh-Hans`）**、**繁體中文（`zh-Hant`）** 与 **English（`en`）** 三种界面语言，默认「跟随系统」，提供偏好设置与首次引导页双切换入口、全应用即时刷新（含 `KeyboardShortcuts` 控件）、可选安全重启以及 macOS `.app` 顶层本地化资源打包；同时保持导出 Markdown 格式（YAML 键名、`**Note:**`、`Untitled`）英文不变以确保与笔记工具兼容。
* **设计与规划文档**：
  * 设计规格书：`docs/superpowers/specs/2026-12-17-app-localization-design.md`
  * 串行实现计划（5 个 Task）：`docs/superpowers/plans/2026-12-17-app-localization.md`
* **实现摘要**：
  * **Task 1 — `AppLocalization` 基础模块与三语资源包（`0c1d9fd`）**：
    * `Package.swift` 声明 `defaultLocalization: "en"` 并新增零依赖库 `AppLocalization` 与 `AppLocalizationTests`。
    * 新增 `AppLanguagePreference`（`.system` / `.zhHans` / `.zhHant` / `.en`，显式语言采用固定原生名）、`ResolvedLanguage`（读取 `UserDefaults.globalDomain` 优先解析真实 macOS 系统语言，非中文回退英文）、锁保护的 `AppLocalization` 运行时语言与 `.lproj` 子包缓存、17 个强类型 `L10n` 命名空间，以及三语各 **214 个 key** 的 `Localizable.strings`（繁中遵循 macOS 台湾正体习惯），配套三语 key 完整性与占位符签名一致性单测。
  * **Task 2 — `AppSettings`、`StorageError`、`CaptureCoordinator` 与 `KeyboardShortcuts` 运行时适配（`d95bf21`）**：
    * `AppSettings` 新增 `languagePreference` 持久化、`AppleLanguages` 同步/清除、`launchResolvedLanguage` 与 `needsRestartForSystemChrome` 判定，以及写后触发的 `languagePreferenceDidChange` 发布者。
    * `StorageError.errorDescription` 全量接入 `L10n.StorageError`；`LiveFrontmostAppProvider` 兜底应用名接入 `L10n.Capture.unknownApp()`。
    * 本地 `Packages/KeyboardShortcuts` 新增线程安全的 `localizationLanguageCode: String?` 与 `.lproj` 子包缓存（支持 `en` / `zh-Hans` / `zh-TW` 即时切换）。
  * **Task 3 — `AppState` 实时联动、安全重启、`LibraryViewModel` 与 AppKit 浮窗（`2b3cf2b`）**：
    * 新增 `EnvironmentValues.appLanguage` 与 `Notification.Name.justHighlightsFlushPendingEdits`；`AppState` 订阅 `languagePreferenceDidChange` 同步刷新 `resolvedLanguage`、`AppLocalization`、`KeyboardShortcuts` 与引导窗口标题，新增 `relaunchApplication()` 在重启前先刷盘未保存编辑再拉起 `.app` 新实例。
    * `LibraryViewModel` 所有内部通知改用显式 `setNotice(_:isError:)`（消除此前依赖中文前缀判断报错的缺陷），完整本地化标题、通知、Undo 动作名与导出/选 PDF 面板；`ToastPanelController` 与 `QuickNotePanelController`（宽度调至 `490 × 280`）全量本地化。
  * **Task 4 — `JustHighlightsApp` 与全部 9 个 SwiftUI 视图本地化及切换入口（`31b6132`、`d6266e6`）**：
    * `JustHighlightsApp` 通过 `LocalizedSceneRoot` 与 `WindowOpenCommands` 实时向主窗口、菜单栏弹窗、设置页及窗口命令注入 `\.appLanguage`（保持 `MainWindowSession` 状态不重置）。
    * `SettingsView` 将「捕获与外观」更名为「通用与外观 / 一般與外觀 / General & Appearance」，新增界面语言选择器、条件重启提示与可选「重新启动」按钮、`KeyboardShortcuts.Recorder` `.id` 即时刷新与 `500 × 470` 窗口尺寸；`OnboardingView` 右上角新增地球图标语言切换菜单，步骤说明与试抓示例文本实时切换；其余 7 个视图全量收归 `L10n` 并由 `HighlightInspectorView` 监听 `.justHighlightsFlushPendingEdits`；补充视图渲染测试并隔离异步 run-loop 与同步 `.body` 反射竞态（`d6266e6`）。
  * **Task 5 — `.app` 打包本地化与验证（`5a2ed13`）**：
    * `AppSupport/Info.plist` 新增 `CFBundleLocalizations`（`en`、`zh-Hans`、`zh-Hant`）；新增三语 `AppSupport/Localizations/{en,zh-Hans,zh-Hant}.lproj/InfoPlist.strings`（本地化 `NSAppleEventsUsageDescription`）；`scripts/bundle-app.sh` 复制顶层 `.lproj` 至 `Contents/Resources/` 并在签名前校验 `JustHighlights_AppLocalization.bundle` 与三份 `InfoPlist.strings`。
  * **版本升级（`1058b62`）**：`AppSupport/Info.plist` 版本号升级为 `1.10.0`（`CFBundleVersion` 升至 `18`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/app-localization`，分支 `feat/app-localization`）串行完成 Task 1 → Task 5 双独立 Subagent（TDD Implementer + Task Reviewer）闭环审查，并通过最终整分支独立 **Final Global Reviewer** 端到端审查（`APPROVE`，0 Critical / 0 Important，214 个 key 零缺失/零孤儿，201 个 `L10n` 方法全量引用，`Sources/` 零残留中英文混用 UI 文案，`CoreModel`/`MarkdownExporter` 零改动）。
  * 快进合入 `main`、升级版本号至 `1.10.0`（build `18`）后，在 `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**229 / 229 全部通过**（`CoreModelTests` 18、`StorageTests` 48、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 92、`AppLocalizationTests` 7），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.10.0` build `18`），并通过 `codesign --verify --deep --strict`。

---

## v1.11.0 功能迭代记录（2026-12-19 ～ 2026-12-20）

### 变更：全应用 Stitch「Sage Archive」原生 UI 视觉重构、内置编辑排版字体与主窗可折叠架构（`eeb2234`、`6bebb36`、`ce0bd67`、`ade2f7e`、`a8287cf`、`14c681f`、`5771a46`、`6d3a0b1`、`fd74092`、`fcaf3fb`、`b7bc66a`、`703a29e`、`08e5609`、`10f5e88`、`90b29ab`）

* **背景与目标**：将 JustHighlights 全部 10 个界面（主窗口展开/收起双态、看板展开/收起双态、二级来源操作 Sheet、快捷编辑弹窗、全局捕获 Toast、快捷批注浮窗、菜单栏弹窗、首次引导页、偏好设置页）以 100% 原生 SwiftUI + AppKit 重构为 **Sage Archive** 编辑档案美学（完整支持 Light / Dark 自适应），零 WebView/CSS 运行时开销，并完整保留既有全部捕获、编辑防抖落盘、PDF 文件追踪、多选来源、拖拽合并 Undo、IME 保护与三语即时切换能力（`CoreModel`、`Storage`、`MarkdownExporter`、`CaptureEngine`、`CaptureCoordinator` 零改动）。
* **实现摘要**：
  * **Task 1 — 设计系统基础层、内置字体与三语术语对齐（`eeb2234`、`6bebb36`）**：
    * 新增 `Sources/JustHighlightsUI/Theme/`（`SageArchiveTheme.swift` 34 个动态明暗 `NSColor` 语义色与间距/圆角/动效规范、`SageArchiveTypography.swift` CoreText 字体注册与 12 套排版样式、`SageArchiveComponents.swift` 按钮/筛选胶囊/搜索框/流式标签布局/快捷键徽章/开关样式）。
    * 在 `Sources/JustHighlightsUI/Resources/Fonts/` 内置 7 个 OFL 字体文件（`Newsreader`、`Proza Libre`、`Red Hat Mono` 及 `OFL.txt`），启动时经 `CTFontManagerRegisterFontsForURL` 幂等注册，CJK 自动回退系统字体；同步更新 `Package.swift` 与 `scripts/bundle-app.sh` 资源打包及校验；`AppLocalization` 补齐三语新增键与术语对齐，新增 `SageArchiveThemeTests`。
  * **Task 2 — `LibraryViewModel` 侧栏状态与 `MainWindowView` 可折叠外壳及统一顶栏（`ce0bd67`、`ade2f7e`）**：
    * 主窗口从三栏 `NavigationSplitView + .inspector` 重构为自定义可折叠左侧栏（`256pt`）+ 统一顶栏命令条 + 原生 `HSplitView` 5:7 阅读画布（Home）与全宽看板（Board），采用 `.windowStyle(.hiddenTitleBar)` 并为红绿灯留出安全区；新增 `⌘⌥S` 切换侧栏与 `⌘F` 聚焦搜索，侧栏收起态顶栏无缝切换为 4 项筛选条（全部、无批注、可搜索来源 Popover、标签 Popover），且切换 List / Board 时保持折叠与筛选状态；移除遗留 `Color.justHighlightsAmber`。
  * **Task 3 — `SidebarView` 与来源管理 Sheet（`a8287cf`、`14c681f`）**：
    * 重构 `256pt` 侧边栏（顶部快捷筛选、可折叠来源列表含悬停 `...` 菜单与 `⌘`/`⇧` 多选、可折叠流式标签胶囊与底部收起栏）及 `RenameSourceSheet`、`MergeSourceSheet`、`MergeMultipleSourcesSheet`，保持 `LazyVStack` 虚拟化与长列表滚动定位，新增 `SidebarRedesignTests`。
  * **Task 4 — `HighlightListView` 档案卡片流与 `HighlightInspectorView` 阅读编辑画布（`5771a46`、`6d3a0b1`）**：
    * 重构中栏 `56pt` 子顶栏与档案卡片（统一 `1.5pt` `SageColors.primary` 选中描边，保持原生 `List` 虚拟化与 `HighlightListRowHeightRefresher`、空库/空搜索状态）；重构右侧 `max-w-prose` 阅读编辑画布、`56pt` 工具栏、来源元数据卡片与多选批量操作栏，保留 `.justHighlightsFlushPendingEdits` 刷盘、Go to Source 与 PDF 追踪能力。
  * **Task 5 — `BoardGridView` 与 `QuickEditHighlightSheet`（`fd74092`）**：
    * 重构看板模式子顶栏（含 `Undo ⌘Z` 按钮）、多列自适应档案卡片与 `2pt` 虚线 `SageColors.primary` 拖拽合并落点状态，以及 `560pt` Sage Archive 快捷编辑弹窗，新增 `BoardAndQuickEditViewTests`。
  * **Task 6 — `ToastPanelController` 与 `QuickNotePanelController`（`fcaf3fb`、`b7bc66a`）**：
    * 重构 `380pt` 不抢焦点实底 Toast 卡片（Saved 撤销/添加批注与 Notice/Export `Reveal` 动作、悬停暂停与首次点击直达）及 `512pt` 动态高度快捷批注浮窗（支持「展开全文 / 收起」引文预览、`NSScreen.visibleFrame` 屏幕边界钳位、`Esc` / `⌘↩` / `⇧⌘↩` 与中文 IME 保护），新增 `FloatingPanelsRedesignTests`。
  * **Task 7 — `MenuBarView`、`OnboardingView`、`SettingsView` 与遗留清理（`703a29e`、`08e5609`）**：
    * 重构 `360pt` 菜单栏弹窗（新增可取消的复制反馈计时任务）、`576×520` 双步引导窗（保留真实 `KeyboardShortcuts.Recorder` 与 `Newsreader` `SelectableSampleTextView`，三语无裁切无需滚动且结构化保护头尾）及 `600×580` 偏好设置页（移除 `.formStyle(.grouped)`，实现 Stitch 顶栏 `Back to Library` + 4 张分组 Sage 卡片并配置 `.windowResizability(.contentSize)`）；全量清零遗留橙/绿/琥珀色与 `just-highlights` 拼写，新增 `SecondaryViewsRedesignTests`。
  * **全局审查后打磨与版本升级（`10f5e88`、`90b29ab`）**：
    * 结合最终全局审查 Minor 提示与真机实测体验：将主窗最小宽度提升至 `1000pt`（避免 `998pt` 展开态突跳）、为 `⌘⌥S` / `⌘F` 补充主窗 keyWindow 与 `attachedSheet == nil` 守卫及三语动词菜单文案（`Toggle Sidebar` / `Search Highlights…`）、将 `SageTextStyle.lineSpacing` 改为基于 `NSFont` 自然行高计算（`max(0, lineHeight - naturalLineHeight)`）消除多行正文偏松问题。
    * `AppSupport/Info.plist` 版本号升级为 `1.11.0`（`CFBundleVersion` 升至 `19`）。
* **审查与验证状态**：
  * 严格按项目规范在独立 worktree（`.worktrees/stitch-redesign`，分支 `ui/stitch-redesign`）串行完成 Task 1 → Task 7 双独立 Subagent（TDD Implementer + Task Reviewer）闭环审查；随后由全新独立 **Final Global Reviewer** 对整条分支完成端到端全局审查（`PASS WITH MINOR NOTES`，0 Critical / 0 Important），按用户确认修复其中 3 项 Minor 并经独立 Reviewer 复核 `PASS`。
  * 经真机实测 `build/JustHighlights.app` 确认后，版本号升级至 `1.11.0`（build `19`）并快进合入 `main`。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**276 / 276 全部通过**（`CoreModelTests` 18、`StorageTests` 48、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 138、`AppLocalizationTests` 8），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.11.0` build `19`），`JustHighlights_JustHighlightsUI.bundle` 内 7 个字体 `.ttf` 与三语资源完整，并通过 `codesign --verify --deep --strict`。

---

## v1.11.1 修复与打磨记录（2026-12-20）

### 变更：List 视图移除系统选中高亮底色并提亮亮色模式主色（`1657f13`、`5e92375`、`1582beb`）

* **问题根因**：
  * `HighlightListView` 中栏卡片流使用原生 SwiftUI `List(vm.highlights, selection: $vm.selectedHighlightIDs)`，尽管已配置 `.listRowBackground(Color.clear)`，macOS 底层 `NSTableView`（`SwiftUIOutlineListView`）默认的 `selectionHighlightStyle = .regular` 仍会在亮色与暗色模式下由 `NSTableRowView` 绘制系统整行选中底色。
  * 亮色模式下 `SageNSColors.primary` 原值 `#14422D` 明度过低，与未选中 `onSurfaceVariant`（`#414943`）在 12pt 细笔画来源标题与 13pt 图标上对比偏暗，肉眼难以分辨选中绿色反馈。
* **修复与调整**：
  * **`HighlightListView` 底层表格选中态配置（`1657f13`、`5e92375`）**：
    * 扩展既有 `HighlightListRowHeightRefresher`（引入 `AnchorView.viewDidMoveToWindow()` 与合并异步校验 `Coordinator.update(rowIDs:anchorView:)`、`flushPendingRefresh`），经 `HighlightListRowHeightHelper.locateEnclosingTableView(from:)`（保持 `NSSplitView` 边界隔离）将中栏 `NSTableView` 及已物化 `NSTableRowView` 的 `selectionHighlightStyle` 设为 `.none`，彻底移除亮/暗色系统行选中背景色，完整保留原生单击、多选（`⌘` / `⇧`）、键盘导航与右键 `contextMenu(forSelectionType:)`，仅呈现卡片自身的 `1.5pt` `SageColors.primary` 描边与左上角来源图标/标题高亮。
  * **亮色模式全局主色提亮（`1582beb`）**：
    * 将 `Sources/JustHighlightsUI/Theme/SageArchiveTheme.swift` 中 `SageNSColors.primary` 亮色值由 `0x14422D` 更新为 `0x1F6B48`（暗色 `0xA1D1B4` 及其他全部暗色/亮色 token 保持不变；`#FFFFFF` 在 `#1F6B48` 上对比度 `6.45:1`，全界面满足 WCAG AA），并同步更新 `SageArchiveThemeTests` 与 `HighlightListSelectionStyleTests`。
  * **回归测试覆盖（`1657f13`、`5e92375`、`1582beb`）**：
    * 新增 `Tests/JustHighlightsUITests/HighlightListSelectionStyleTests.swift`（5 项测试），覆盖亮色（`.aqua`）与暗色（`.darkAqua`）模式下非活动态与活动高亮态（`isEmphasized = true`、`interiorBackgroundStyle == .normal`）、外边距透明像素与卡片内部不透明阳性对照、单选/多选同步、空列表转非空挂载、已挂载列表前插新项并选中，以及明暗主题色值契约。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复规范在独立 worktree（`.worktrees/fix-list-selection-bg`，分支 `fix/list-selection-bg`）完成 TDD Implementer + 独立 Reviewer 双轮闭环审查（列表选中修复经 2 项 Important 打回修改后复核 `APPROVE`；亮色主色替换由全新独立 Reviewer 审核 `APPROVE`，0 Critical / 0 Important），经真机实测确认后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**281 / 281 全部通过**（`CoreModelTests` 18、`StorageTests` 48、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 143、`AppLocalizationTests` 8），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.11.1` build `20`），并通过 `codesign --verify --deep --strict`。

---

## v1.11.2 修复与图标接入记录（2026-12-21）

### 修复：解决中文摘录在 Newsreader 摘录容器中首行顶部被裁切（`baa6dcd`）

* **问题根因**：
  * 摘录正文样式 `SageTextStyle.quoteLg`（`19pt`）与 `SageTextStyle.quoteMd`（`15pt`）采用内嵌西文衬线字体 `Newsreader16pt-Regular`，其 `ascender` 较小（`19pt` 下 `13.97pt`，`15pt` 下 `11.03pt`）；当摘录内容含中文时，CoreText 自动回退到系统字体 `PingFangSC-Regular`（`ascender` 分别为 `20.14pt` 与 `15.90pt`，高出 `+6.18pt` / `+4.88pt`）。
  * TextKit 2（SwiftUI `TextEditor` 与 AppKit `NSTextView`）仍按主字体 `ascender` 计算首行基线，导致中文首行绘制溢出至负 Y 坐标（`renderingSurfaceBounds.minY` 约 `-7pt` / `-5pt`），被默认 `textContainerInset.height = 0` 的 `NSClipView` 或 SwiftUI `ScrollView` 在 `y = 0` 处硬裁切。
* **修复与调整**：
  * **动态中文顶部溢出度量（`Sources/JustHighlightsUI/Theme/SageArchiveTypography.swift`）**：新增 `SageTextStyle.cjkTopOverflowInset`，基于 CoreText 实际回退字体（`CTFontCreateForString` 查询 `"汉"`）与主字体 `ascender` 差值计算安全内边距（`overflow > 0 ? ceil(overflow) + 1 : 0`，`.quoteLg` 为 `8pt`、`.quoteMd` 为 `6pt`），保留全部既有西文字体与行高 token 不变。
  * **精确隔离的 `TextEditor` 垂直内边距修饰器（`Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift`）**：新增 `SageTextEditorInsetHelper` 与 `View.sageTextEditorVerticalInset(_:)`，按窗口坐标（`2pt` 容差）仅定位当前 `TextEditor` 的底层 `NSTextView` 设置 `textContainerInset.height`，不误改同级批注 `TextEditor`、保留水平内边距、避免触发 TextKit 1 回退且不拦截点击事件。
  * **统一覆盖 4 处同源裁剪/滚动摘录容器**：
    * `HighlightInspectorView.quoteSection` 与 `QuickEditHighlightSheet.quoteSection`：分别应用 `.quoteLg` / `.quoteMd` 安全内边距，并等量扣减外层垂直 padding、微调 `minHeight`/`maxHeight` 以保持卡片视觉高度一致。
    * `QuickNotePanelController.capturedPassageSection`：展开全文 `ScrollView` 内为 `Text(expandedQuote)` 补充 `.padding(.top, SageTextStyle.quoteMd.cjkTopOverflowInset)`。
    * `OnboardingView.SelectableSampleTextView`：`textContainerInset.height` 由 `2pt` 提升至 `SageTextStyle.quoteMd.cjkTopOverflowInset` 并在 `updateNSView` 保持同步。
  * **回归测试覆盖（`Tests/JustHighlightsUITests/CJKQuoteTopClippingTests.swift`）**：新增 6 项回归测试，覆盖 `cjkTopOverflowInset` 度量、多编辑器同级隔离，以及托管窗口下 4 处容器的 TextKit 2 首行 `topRenderY >= 0` 与 `ScrollView` 顶边像素无裁切校验。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复规范在独立 worktree（`.worktrees/fix-cjk-quote-top-clipping`，分支 `fix/cjk-quote-top-clipping`）完成 TDD Implementer + 独立 Reviewer 闭环审查（`APPROVED`，0 Critical / 0 Important / 0 Minor），经真机实测确认后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**287 / 287 全部通过**（`CoreModelTests` 18、`StorageTests` 48、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 149、`AppLocalizationTests` 8），零项目 Swift 编译警告。
  * `./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`，并通过 `codesign --verify --deep --strict`。


### 变更：接入 macOS 品牌应用图标 `AppIcon.icns`（`42e5b22`、`27405b9`、`fbc0350`、`5906ebe`、`2a70c6a`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-21-macos-app-icon-design.md`、`docs/superpowers/plans/2026-12-21-macos-app-icon.md`
  * 采用单一明亮版满幅 `1024 × 1024` 原稿，零 Xcode / 零第三方依赖、纯 Command Line Tools 预生成提交方案，统一覆盖 Finder、Dock、Spotlight、`Cmd+Tab` 与关于窗口（菜单栏继续保持单色模板 SF Symbol `highlighter`，应用内现有 UI 不变）。
* **核心实现**：
  * **Task 1 — 源素材、CLT 生成脚本与预生成 `AppIcon.icns`（`fbc0350`）**：
    * 入库 `AppSupport/AppIconSource.png`（`1024 × 1024` 满幅明亮版 PNG）并编写零外部依赖脚本 `scripts/generate-app-icon.sh`（基于 macOS 原生 Swift `CoreGraphics`/`QuartzCore`/`ImageIO` + `/usr/bin/iconutil`），按 Apple macOS HIG 网格渲染 `1024 × 1024` sRGB 透明底画布（`824 × 824` 居中连续圆角超椭圆、`100 px` 安全边距、`185 px` 连续圆角半径、向下投影）并下采样生成全部 10 档 `.iconset` 分辨率，产出 `AppSupport/AppIcon.icns`（`590,007` 字节，含全部 10 档 Apple 标准块与 `info` 元数据块）。
    * 新增 `Tests/AppLocalizationTests/AppIconPackagingTests.swift`（4 项测试），覆盖源图规格、`.icns` 透明边距、含空格路径、向下投影方向及异常输入/非法参数拦截。
  * **Task 2 — `Info.plist` 与 `bundle-app.sh` 接入（`5906ebe`）**：
    * `AppSupport/Info.plist` 新增 `CFBundleIconFile = AppIcon`。
    * `scripts/bundle-app.sh` 新增构建前 `AppSupport/AppIcon.icns` 存在校验、组装阶段复制至 `Contents/Resources/AppIcon.icns`，以及 `codesign` 前的产物校验。
    * `AppIconPackagingTests.swift` 补齐 `Info.plist` 声明与 `bundle-app.sh` 复制/校验顺序断言（共 6 项测试）。
  * **全局审查 Minor 打磨（`2a70c6a`）**：
    * `scripts/generate-app-icon.sh` 改为先将 `.icns` 输出到临时目录 `${TMP_DIR}/AppIcon.icns`，打包成功后再创建目标父目录并原子移动至目标路径；在 `iconutil` 触发沙盒回退时向 stderr 输出明确警告。
  * **版本升级**：`AppSupport/Info.plist` 版本号升级至 `1.11.2`（`CFBundleVersion` 升至 `21`）。
* **审查与验证状态**：
  * 按项目规范在独立 worktree（`.worktrees/macos-app-icon`，分支 `feat/macos-app-icon`）串行完成 Task 1 → Task 2 双独立 Subagent（Implementer + Task Reviewer）闭环审查；随后经全新独立 **Final Global Reviewer** 端到端像素与二进制核验（`Ready to merge: Yes`，0 Critical / 0 Important），修复 2 项 Minor 并经定向复核 `Approved` 后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**293 / 293 全部通过**（`CoreModelTests` 18、`StorageTests` 48、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 149、`AppLocalizationTests` 14），零项目 Swift 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.11.2` build `21`），确认 `CFBundleIconFile = AppIcon`、`Contents/Resources/AppIcon.icns` 与源产物逐字节一致，并通过 `codesign --verify --deep --strict`。


---

## v1.12.0 三维度正交组合筛选记录（2026-12-22）

### 变更：支持批注范围 × 来源 × 标签三维度正交组合筛选（`4c2ceee`、`77ca8d4`、`04f7899`、`96261b3`、`2796e2a`、`ba565d0`、`93aaf9b`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-22-orthogonal-filters-design.md`、`docs/superpowers/plans/2026-12-22-orthogonal-filters.md`
  * 将原有互斥的 `HighlightFilter` 演进为「批注范围（`AnnotationScope`）× 来源（`sourceIDs`）× 标签（`tagIDs`）」三维度正交组合筛选模型（来源组内 OR、标签组内 AND 交集、三维度与搜索词之间 AND 交集），并预留 `AnnotationScope` 未来扩展「已批注（`.annotated`）」的自然扩展点；侧边栏与收起态弹窗计数保持全库总数，Markdown 导出仍按来源粒度执行，无需修改数据库 Schema。
* **核心实现**：
  * **Task 1 — 三语本地化文案与 `L10n` 接口（`04f7899`）**：
    * 在 `en` / `zh-Hans` / `zh-Hant` 三份 `Localizable.strings` 同步新增 7 个 Key（多标签回退标题单复数、顶栏「清除」、移除单个筛选无障碍标签、筛选空态标题/描述/清除按钮），并在 `Sources/AppLocalization/L10n.swift` 补齐 6 个对应静态方法及 `AppLocalizationTests` 校验。
  * **Task 2 — `HighlightFilter` 三维度结构体与 SQLite 组合查询（`96261b3`）**：
    * `Sources/Storage/HighlightRepository.swift` 新增 `AnnotationScope` 枚举并将 `HighlightFilter` 重构为不可变结构体，保留 `.all` / `.unannotated` / `.source(_:)` / `.sources(_:)` / `.forSources(_:)` / `.tag(_:)` / `.tags(_:)` 静态构造器，并新增 `togglingUnannotated()`、`clearingAnnotationScope()`、`settingSources(_:)`、`clearingSources()`、`togglingTag(_:)`、`clearingTags()` 纯函数变换（同时将 `.sources([])` 语义统一收敛为 `.all`）。
    * `Sources/Storage/SQLiteHighlightRepository.swift` 的 `fetchHighlights(filter:searchQuery:)` 改为按批注范围、来源（单选 `=` / 多选排序 `IN`）、多标签 AND（按排序 `tagID` 逐个生成 `EXISTS` 子查询）与 FTS5 / LIKE 搜索独立拼接 `AND` 条件。
    * `StorageCRUDTests` 补齐纯函数变换及三维度交集叠加英文/中文 FTS5 与 2 字中文 LIKE 搜索的回归测试。
  * **Task 3 — 视图模型状态收敛与侧边栏正交交互（`2796e2a`）**：
    * `LibraryViewModel` 新增 `selectedTagSummaries`、支持三维度 `" · "` 拼接的 `headerTitle(language:)`、`reload()` 对删源与孤立标签的独立维度裁剪、`mergeSources` / `deleteSources` 仅收敛 `sourceIDs` 而保留批注与标签维度，以及 `canGoToSource(sourceID:)` 纯单源判定（单源叠加标签或未批注时仍可一键跳回纯单源视图）。
    * `SidebarSelectionResolver.items(for:)` 支持同时映射三维度并移除旧互斥 `resolve(previous:next:)` 分支。
    * `SidebarView` 与 `SidebarSourceClickResolver` 在单击 / `⌘`-多选 / `⇧`-连选来源时始终保留批注与标签维度，且再次单击唯一已选来源可取消来源筛选；「未批注」单击切换开关；标签芯片直接单击多选/取消（无需按 `⌘`）；「全部高亮」一键清空三维度。
  * **Task 4 & 细节打磨 — 展开态可逐项关闭筛选胶囊条、收起态多标签弹窗与三态空态（`ba565d0`、`93aaf9b`）**：
    * `SageArchiveComponents.swift` 新增 `SageActiveFilterChip` 组件（`.standard` / `.tag` 双样式、悬停反馈、无障碍移除标签）并抽离共享的非贪婪 `MaxWidthCapLayout`。
    * `MainWindowView.swift` 在侧边栏展开且有筛选时展示横向可滚动的 `activeFilterChipsBar`（按 `[未批注, 单来源或聚合多来源, 各独立 #tag]` 顺序呈现、幂等 `.removeTag`、固定结果数、`≥ 2` 胶囊时展示「清除」）；收起态四按钮按各自维度独立高亮，多标签标题显示 `#tag +N`，标签弹窗单击多选保持打开，「全部来源 / 全部标签」仅清除各自维度。
    * `HighlightListView.swift` 与 `BoardGridView.swift` 接入共享 `LibraryEmptyStateKind` 三态空态（`.emptyLibrary` / `.emptyFiltered` / `.emptySearch(hasActiveFilters:)`），搜索与筛选支持独立清除且互不干扰。
  * **版本升级**：`AppSupport/Info.plist` 版本号升级至 `1.12.0`（`CFBundleVersion` 升至 `22`）。
* **审查与验证状态**：
  * 按项目规范在独立 worktree（`.worktrees/orthogonal-filters`，分支 `feat/orthogonal-filters`）严格串行完成 Task 1 → Task 4 双独立 Subagent（Implementer + Task Reviewer）闭环审查及 Minor 细节打磨；随后经全新独立 **Final Whole-Branch Reviewer** 对整条分支（`77ca8d4..93aaf9b`）做端到端审查通过（`APPROVED`，0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**300 / 300 全部通过**（`CoreModelTests` 18、`StorageTests` 49、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 154、`AppLocalizationTests` 15），零项目 Swift 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.12.0` build `22`），并通过 `codesign --verify --deep --strict`。


---

## v1.13.0 左侧栏「已批注」资料库筛选记录（2026-12-23）

### 变更：新增「已批注」资料库入口并支持三维度正交交集筛选（`b1c2d84`、`359259f`、`1033339`、`c653581`、`149d932`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-23-annotated-library-filter-design.md`、`docs/superpowers/plans/2026-12-23-annotated-library-filter.md`
  * 在三维度正交组合筛选（`AnnotationScope × Sources × Tags`）基础上新增「已批注（`.annotated`）」资料库筛选项，与「未批注（`.unannotated`）」按批注正文 `note` 去除空白字符后非空/为空严格互补，可与多来源（OR）、多标签（AND）及关键词搜索（FTS5 / LIKE）全维度叠加；同步统一中文「未批注 / 未批註」文案并更新展开态与收起态顶栏，无需修改数据库 Schema。
* **核心实现**：
  * **Task 1 — 三语本地化新增与文案统一（`1033339`）**：
    * 在 `Sources/AppLocalization/L10n.swift` 新增 `L10n.Sidebar.annotated(language:)`，并在 `en` / `zh-Hans` / `zh-Hant` 三份 `Localizable.strings` 同步新增 `sidebar.annotated`（`Annotated` / `已批注` / `已批註`），将原有 `sidebar.unannotated` 从「无批注 / 無批註」统一为「未批注 / 未批註」，并将 `highlight_list.empty.filtered_description` 泛化为「批注筛选条件」，补齐 `AppLocalizationTests` 校验。
  * **Task 2 — `LibraryCounts` 原子计数契约与 SQLite `.annotated` 查询（`c653581`）**：
    * `Sources/Storage/HighlightRepository.swift` 新增 `LibraryCounts` 结构体（`all`、`annotated`、`unannotated`、`.zero`）、`AnnotationScope.annotated`、`HighlightFilter.annotated` 与正交纯函数 `togglingAnnotated()`，更新 `HighlightRepository.fetchCounts() throws -> LibraryCounts` 协议签名及 `LibraryViewModel.counts` / 测试代理实现。
    * `Sources/Storage/SQLiteHighlightRepository.swift` 抽离共享 `trimmedNoteExpression(column:)`，使 `fetchHighlights(filter:searchQuery:)` 的 `.annotated` / `.unannotated` 过滤与单次 `SELECT` 原子统计 `fetchCounts()` 保持绝对一致（纯空白 `note` 与仅打标签高亮恒归入 `unannotated`，满足 `annotated + unannotated == all`）。
    * `StorageCRUDTests` 与 `StorageSearchTests` 补齐空白字符/标签语义、`annotated ↔ unannotated` 直切及 `.annotated + 多来源(OR) + 多标签(AND) + FTS5/LIKE 搜索` 三维度交集测试。
  * **Task 3 — 侧边栏、展开态/收起态顶栏接入与 UI 集成测试（`149d932`）**：
    * `LibraryViewModel.headerTitle(language:)` 与 `SidebarSelectionResolver.items(for:)` 改为穷尽 `switch filter.annotationScope` 支持 `.annotated` 及三维度 `" · "` 拼接。
    * `SidebarView.librarySection` 按 **`全部高亮 (tray)` → `已批注 (note.text)` → `未批注 (note)`** 顺序渲染；`MainWindowView` 展开态 `expandedActiveFilterChips` 同步支持 `annotation.annotated`（`note.text`）与 `annotation.unannotated`（`note`）胶囊并可逐项清除；收起态 `collapsedFilterBar` 新增 `.annotated` 独立胶囊（共 5 胶囊按序排列并在 `1000pt` 最小宽度下保持完整不压缩）。
    * 补齐 `SidebarRedesignTests`、`SidebarMultiSelectTests`、`MainWindowLayoutAlignmentTests`、`LibraryViewModelAndBoardTests`、`InspectorGoToSourceTests` 与 `AppLocalizationIntegrationTests`。
  * **版本升级**：`AppSupport/Info.plist` 版本号升级至 `1.13.0`（`CFBundleVersion` 升至 `23`）。
* **审查与验证状态**：
  * 按项目规范在独立 worktree（`.worktrees/annotated-library-filter`，分支 `feat/annotated-library-filter`）严格串行完成 Task 1 → Task 3 双独立 Subagent（Implementer + Task Reviewer）闭环审查；随后经全新独立 **Final Whole-Branch Reviewer** 对整条分支（`359259f..149d932`）做端到端审查通过（`APPROVED_FOR_INTEGRATION`，0 Critical / 0 Important / 0 Minor），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**304 / 304 全部通过**（`CoreModelTests` 18、`StorageTests` 51、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 156、`AppLocalizationTests` 15），零项目 Swift 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.13.0` build `23`），并通过 `codesign --verify --deep --strict`。


---

## v1.14.0 列表视图分栏宽度与右侧详情栏自适应布局记录（2026-12-24）

### 变更：解除列表视图中栏宽度上限并重构右侧详情栏全宽与 5:3:2 纵向自适应布局（`64ecd59`、`e7bdd26`、`5f6a792`、`068511c`、`529e984`、`747c8b8`、`d09c709`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-24-list-splitview-and-inspector-layout-design.md`、`docs/superpowers/plans/2026-12-24-list-splitview-and-inspector-layout.md`
  * 解决列表视图中栏受 `maxWidth: 560` 锁死导致的大屏比例失衡与分割线无法向右拖动问题，同时移除右侧详情栏 `maxWidth: 640` 宽度限制，并将右侧纵向空间重构为「来源卡片固有高度实时测量 + 上方摘录/批注/标签 `400pt` 保底 `5:3:2` 严格比例自适应 + 矮窗无缝退化为整页一体滚动」。
* **核心实现**：
  * **Task 1 — 解除列表视图 `HSplitView` 中栏 `560pt` 宽度上限（`529e984`）**：
    * `Sources/JustHighlightsUI/Views/MainWindowView.swift` 将 `HighlightListView(vm: vm)` 的 `maxWidth` 从 `560` 调整为 `.infinity`，保留中栏 `minWidth: 320`、右栏 `minWidth: 420` 与最小窗口 `1000 × 600` 全部 `MainWindowLayout` 不变量；在 MacBook 小屏（`1440pt`）与外接大屏（`2560pt`）无论侧栏展开或收起均默认 `50% / 50%` 均衡分布且分割线支持左右双向自由拖动。
    * 新增 `Tests/JustHighlightsUITests/ListSplitViewAndInspectorLayoutTests.swift`（含 `UnconstrainedTestWindow` 消除宿主物理屏幕宽度对宽屏用例的截断），覆盖 `2560 × 780`、`1440 × 780`、`1000 × 600` 双向拖动极限与侧栏展开/收起切换回归测试。
  * **Task 2 & 审查修复 — 右侧详情栏全宽铺满与单一 `ScrollView` 5:3:2 纵向自适应（`747c8b8`、`d09c709`）**：
    * `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift` 新增 `InspectorVerticalSectionLayout`、`InspectorVerticalLayoutMetrics`（`baseSectionsTotalHeight = 400`、`5:3:2`、`scrollVerticalChrome = 160`）、`InspectorLayoutRegionID`、`InspectorLayoutRegionFramesKey` 及 `resolvedVerticalSectionLayout(availableViewportHeight:sourceCardHeight:)` 纯函数算法（含非有限值/负值归零防护与 `isCompactWholePageScroll` 双态判定）。
    * 移除 `maxWidth: 640` 限制，正文四区块以 `.padding(SageSpacing.section)`（`32pt`）横向铺满右栏并与顶栏 `actionToolbar` 左右对齐；采用单一 `ScrollView` + `.background(GeometryReader)` 实时测量视口高度与 `sourceMetadataCard` 真实固有高度（纯应用 `~58pt` / 普通网页或 PDF `~108pt` / PDF 缺失警告态 `~175pt`，`> 0.5pt` 防抖），跨阈值调整窗口大小时不重建视图树、不丢失编辑焦点。
    * 摘录与批注移除旧 `240pt` / `180pt` 上限并铺满各自分配高度（继续保留摘录 CJK 顶部防裁剪与批注 `0` 隔离）；标签区保持标题固定、内容区包裹在 `.scrollBounceBehavior(.basedOnSize)` 纵向 `ScrollView` 内实现三区各自区域内滚动；高度不足时无缝退化为整页一体滚动。
    * 审查阶段捕获并修复了 `+ 添加标签` 按钮误加 `.focusable(false)` 导致的键盘无障碍焦点回归，并将 `Tests/JustHighlightsUITests/InspectorGoToSourceTests.swift` 的 `hostedToolbarButtonViews(in:)` 修正为窗口顶下坐标系判定；同步补齐同窗来源切换重算与标签溢出内部滚动断言。
  * **版本升级**：`AppSupport/Info.plist` 版本号升级至 `1.14.0`（`CFBundleVersion` 升至 `24`）。
* **审查与验证状态**：
  * 按项目规范在独立 worktree（`.worktrees/list-splitview-inspector-layout`，分支 `feat/list-splitview-inspector-layout`）严格串行完成 Task 1 → Task 2 双独立 Subagent（Implementer + Task Reviewer）闭环审查；随后经全新独立 **Final Branch Reviewer** 对整条分支（`068511c..d09c709`）做端到端审查通过（`APPROVED`，0 Critical / 0 Important / 0 Minor），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**310 / 310 全部通过**（`CoreModelTests` 18、`StorageTests` 51、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 162、`AppLocalizationTests` 15），零项目 Swift 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.14.0` build `24`），并通过 `codesign --verify --deep --strict`。


---

## v1.14.1 主窗口隐藏标题栏全高拖拽与双击缩放修复记录（2026-12-24）

### 修复：隐藏标题栏下双击无法最大化与顶栏下半区/筛选态拖拽失效（`883cf41`、`b20a878`）

* **根因定位（`systematic-debugging` 运行时实测）**：
  * 主窗口在 `JustHighlightsApp.swift` 使用 `.windowStyle(.hiddenTitleBar)`（无 `NSToolbar`，即 `.fullSizeContentView` + `titlebarAppearsTransparent = true` + `titleVisibility = .hidden`）且 `MainWindowContentView` 使用 `.ignoresSafeArea(.container, edges: .top)` 绘制 `56pt` 自定义顶栏。
  * **双击无法最大化**：透明隐藏标题栏下 `NSTitlebarContainerView` 会将红绿灯外点击穿透至 `AppKitWindowHostingView`，AppKit 侧 `_shouldZoomInDragRegionAtLocation:` 在顶栏区域恒为 `false`，且 SwiftUI 宿主视图不转发双击缩放。
  * **拖动时常失败**：无 `NSToolbar` 时原生标题栏拖拽区仅高 `32pt`（距顶 `0–32pt`），视觉 `56pt` 顶栏的下半区（`32–56pt`，占比 43%）完全落出原生标题栏之外；同时 `activeFilterChipsBar` 与 `collapsedFilterBar` 的横向 `ScrollView(.horizontal)` 会贪婪撑满 Chips 右侧空白区域，非交互的 `activeFilterStatusPill`、筛选计数文本与侧栏 `brandIdentityRow` 也会拦截背景命中。
* **核心实现（纯公开 AppKit / SwiftUI API）**：
  * **统一顶栏交互组件（`883cf41`、`b20a878`）**：
    * 新增 `Sources/JustHighlightsUI/Views/WindowTitlebarInteractionView.swift`（`WindowTitlebarDoubleClickAction`、`WindowTitlebarActionResolver`、`WindowTitlebarInteractionNSView`、`WindowTitlebarInteractionView`），挂载于 `unifiedTopCommandBar` 全 `56pt` 背景与 `SidebarView` 顶部标题区（`topWindowChromeRow` + `brandIdentityRow`）。
    * 拖拽支持 `acceptsFirstMouse = true`（非活跃窗口一次拖走）、`2.5pt` 拖拽防抖阈值（避免高 DPI 鼠标/触控板双击时微抖误入模态拖拽），达阈值后以原始 `leftMouseDown` 调用原生 `window.performDrag(with:)`（保留 macOS 贴边分屏与 Modal Sheet 挂载时拖动窗口体验，并受 `isMovable` 与非全屏守卫）。
    * 双击遵循系统偏好 `AppleActionOnDoubleClick`（`"None"` 忽略、`"Minimize"` 调用 `performMiniaturize`、`"Maximize"` / `"Fill"` / 默认调用 `performZoom`），引入同视图 `down(1) → down(2)` 状态机与 `viewWillMove(toWindow:)` 自动重置（防止连点消失型顶栏控件如筛选 Chip `×`、`Clear`、侧栏折叠按钮时误触发缩放），并增加 `window.attachedSheet == nil` 与非全屏守卫。
  * **释放顶栏死区与单实例非贪婪横向滚动（`883cf41`、`b20a878`）**：
    * 在 `MainWindowView.swift` 为 `activeFilterStatusPill` 与筛选计数 `Text`、在 `SidebarView.swift` 为 `brandIdentityRow` 与红绿灯占位 `Color.clear` 添加 `.allowsHitTesting(false)`。
    * 新增单实例 `NonGreedyHorizontalScrollView`（`GeometryReader` + `HorizontalScrollContentWidthKey` 测量内容固有宽度并约束 `.frame(maxWidth:)`），替代 `activeFilterChipsBar` 与 `collapsedFilterBar` 中的贪婪 `ScrollView(.horizontal)`；未溢出时完整释放 Chips 右侧空白供拖拽与双击，溢出时正常横向滚动，同时确保 Sources / Tags Popover 与 `CollapsedTopbarChipFramesKey` 始终单实例挂载不抖动。
  * **回归测试与版本升级**：
    * 新增 `Tests/JustHighlightsUITests/MainWindowTitlebarInteractionTests.swift`（12 项测试），覆盖系统双击偏好映射、状态机防误触、Modal Sheet / 全屏 / `isMovable == false` / `2.5pt` 拖拽防抖守卫、真窗口 `isZoomed` 切换及端到端 `NSThemeFrame.hitTest` 命中验证。
    * `AppSupport/Info.plist` 版本号升级至 `1.14.1`（`CFBundleVersion` 升至 `25`）。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-titlebar-drag-zoom`，分支 `fix/titlebar-drag-zoom`）完成 TDD 实现与独立 Reviewer 两轮审查（首轮捕获消失型控件双击误触与 Modal Sheet 守卫 2 项 Important 问题，回原 Implementer 修复并补齐回归测试后复核 `APPROVE`），经本机真机实测确认后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**322 / 322 全部通过**（`CoreModelTests` 18、`StorageTests` 51、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 174、`AppLocalizationTests` 15），零项目 Swift 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.14.1` build `25`），并通过 `codesign --verify --deep --strict`。


---

## v1.15.0 来源全名悬停悬浮气泡记录（2026-12-25）

### 变更：左侧栏来源行与中栏单来源顶部标题新增截断态悬停悬浮气泡（`b641ba8`、`69dc3fa`、`0f2ae74`、`21f517e`、`f452e55`、`a21b4a4`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-25-source-title-hover-tooltip-design.md`、`docs/superpowers/plans/2026-12-25-source-title-hover-tooltip.md`
  * 解决左侧栏（固定 `256pt`）和中栏顶部单来源标题（窄分栏或叠加筛选时）因空间不足被尾部截断导致无法辨识完整来源名称的问题：仅当来源名称实际被截断出现省略号时，鼠标悬停短延迟后弹出 Sage Archive 纸感悬浮气泡（`SageColors.surface` 背景 + `1pt` `SageColors.primary` 选中源同色描边 + `8pt` 圆角 + 原生柔和阴影，无尖角、支持自动换行与浅/深色实时跟随），不抢焦点且完全穿透鼠标事件。
* **核心实现**：
  * **Task 1 — 悬浮气泡核心逻辑与非激活 `NSPanel` 控制器（`0f2ae74`）**：
    * 新增 `Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift`，分离纯逻辑组件（`TooltipPlacement`、`TooltipGeometry`、`TextTruncationEvaluator`、`TooltipHoverTimings`、`TooltipHoverDelayPolicy`）与 AppKit 呈现层（单实例复用 `NonActivatingTooltipPanel`、`FloatingTooltipBubbleView` + 非贪婪 `CappedTooltipBubbleLayout` 及 `FloatingTooltipPanelController`）。
    * 定位支持 `.trailing`（右侧 `6pt` → 下方左对齐 → 上方左对齐 → 多屏 `visibleFrame` `8pt` 安全夹紧）与 `.below`（下方 `6pt` → 上方左对齐 → 安全夹紧）；悬停采用 `300ms` 首次延迟 + `250ms` warm-hover 窗口内 `60ms` 快速切换 + `120ms` 淡入；监听宿主窗口失焦/移动/缩放/关闭、应用失活、菜单追踪（`NSMenu.didBeginTrackingNotification`）及外层 `NSScrollView` 滚动（`NSView.boundsDidChangeNotification`）自动立即收起。
  * **Task 2 — SwiftUI 透明锚点、双宽度截断监测与左侧栏接入（`21f517e`）**：
    * 新增 `Sources/JustHighlightsUI/Views/TruncatedTextTooltipSupport.swift`，提供 Swift 6 安全的环境控制器注入键（`floatingTooltipControllerOverride`）、弱引用 `TooltipAnchorBox` + `hitTest(_:) == nil` 透明穿透锚点 `TooltipAnchorView`，以及同样式双 `GeometryReader` 实测 `SingleLineTruncationObserver`（`0.5pt` 容差，消除 `Proza Libre` + CJK 回退字距估算偏差）。
    * 在 `Sources/JustHighlightsUI/Views/SidebarView.swift` 的 `SidebarSourceRow` 中接入名称截断监测、整行锚点（`.trailing`）、主按钮悬停/点击/卸载同步及右侧 `···` 按钮悬停立即收起，完整保留行高亮、⌘/⇧ 多选、右键菜单与 `···` 提示。
  * **Task 3 — 中栏单来源顶部标题接入与叠加筛选精准判定（`f452e55`）**：
    * 在 `Sources/JustHighlightsUI/Views/HighlightListView.swift` 新增 `SingleSourceHeaderTooltipContext`、`singleSourceHeaderTooltipContext(for:language:)` 与 `syncHeaderTooltip(...)`，只要当前选中单个来源（`vm.activeSourceSummary != nil`，含叠加已批注/未批注/标签筛选），悬停标题文本且来源名自身被截断（通过前缀测量排除“短来源名 + 仅末尾长标签截断”误触发）时，在标题正下方（`.below`）显示该来源的完整名称，并保持 `56pt` 顶栏高度与既有对齐不变。
  * **全局审查加固与版本升级（`a21b4a4`）**：
    * 为 `FloatingTooltipPanelController` 新增宿主窗口资格守卫 `defaultCanPresentInWindow`（要求 `NSApp.isActive && window.isKeyWindow && window.attachedSheet == nil`）、`NSWindow.willBeginSheetNotification` 自动收起、活跃态改用 `orderFront(nil)`（避免气泡浮出在 Modal Sheet、Settings 或其他前景应用之上），以及中栏监听 `vm.isSidebarCollapsed` 防止 `⌥⌘S` 切换侧栏后位置错位，并收紧测试边界断言。
    * 新增 `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`（12 项单元测试与宿主 `NSWindow`/`NSHostingView` 实测）。
    * `AppSupport/Info.plist` 版本号升级至 `1.15.0`（`CFBundleVersion` 升至 `26`）。
* **审查与验证状态**：
  * 按项目规范在独立 worktree（`.worktrees/source-title-hover-tooltip`，分支 `feat/source-title-hover-tooltip`）严格串行完成 Task 1 → Task 3 双独立 Subagent（Implementer + Task Reviewer）闭环审查；随后经全新独立 **Final Whole-Branch Reviewer** 整支审查捕获 1 项后台/Sheet 窗口浮出 Important 问题，派发单轮修复子代理解决并经定向复核全部 `ADDRESSED`（0 新问题）后，快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test`：**334 / 334 全部通过**（`CoreModelTests` 18、`StorageTests` 51、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 186、`AppLocalizationTests` 15），覆盖全部 40 个测试套件。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.15.0` build `26`），并通过 `codesign --verify --deep --strict`。


---

## v1.15.1 快捷批注浮窗闪退修复记录（2026-12-25）

### 变更：修复 Capture with note 与 Toast「Add note」在 macOS 26/27 SDK 下触发无限布局循环闪退（`720668e`）

* **问题现象与根因定位**：
  * 使用「Capture with note」快捷键，或在「Quick Save」后点击右上角 Toast 弹窗的「Add note」按钮弹出快捷批注浮窗时，打包版 `JustHighlights.app` 立即意外退出（`NSGenericException` → `+[NSApplication _crashOnException:]` / `SIGTRAP`）。
  * 结合系统崩溃报告（`JustHighlightsApp-*.ips`）与独立复现二分实验定位根因：`QuickNotePanel` 沿用旧版 `styleMask: [.titled, .closable, .fullSizeContentView]`，且 `presentDraft` 直接将设置了 `hostingView.safeAreaRegions = []` 的 `NSHostingView` 赋给 `panel.contentView`。当应用经 `./scripts/bundle-app.sh` 以 macOS 26.5 SDK（`-platform_version macos 14.0 26.5`）链接运行在 macOS 26/27 上时，`NSHostingView.windowDidLayout()` → `updateAnimatedWindowSize(_:)` 会在每次布局周期将 `32pt` 标题栏高度叠加回窗口高度（`448 → 480 → 512 → ...`），引发无限 `updateConstraints` 循环直至 AppKit 抛出异常强杀进程。
* **核心实现**：
  * **无边框悬浮卡片面板（`720668e`）**：
    * 在 `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift` 中，将 `QuickNotePanel.init(contentRect:)` 的 `styleMask` 改为 `[.borderless]`（与同项目 `NonActivatingToastPanel`、`NonActivatingTooltipPanel` 保持一致），移除 `.titled` 专属的标题栏与交通灯隐藏配置，并在 `presentDraft` 中移除 `hostingView.safeAreaRegions = []`。
    * 完整保留 `canBecomeKey = true`、`canBecomeMain = false`、`isMovableByWindowBackground = true`、透明圆角阴影、`Esc` / `⌘↩` / `⇧⌘↩` 快捷键、中文输入法 `Esc` 守卫与动态高度夹紧/展开收起行为。
  * **回归测试与版本升级**：
    * 在 `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift` 新增回归测试 `liveQuickNotePanelUsesBorderlessStyleMaskAndStaysHeightStableAcrossLayoutCycles`，验证 `.borderless` 样式、零标题栏高度差、零安全区内边距、焦点/拖动能力及多轮布局显示周期内窗口高度稳定。
    * `AppSupport/Info.plist` 版本号升级至 `1.15.1`（`CFBundleVersion` 升至 `27`）。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-quick-note-panel-crash`，分支 `fix/quick-note-panel-crash`）完成 TDD 实现（先 RED 后 GREEN）与 SDK 26.5 运行时冒烟验证，经全新独立 Reviewer 审查一次 `APPROVED`（0 Critical / 0 Important），并经本机真机实测「Capture with note」与「Quick Save → Add note」双路径确认后快进合入 `main`，清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test`：**335 / 335 全部通过**（`CoreModelTests` 18、`StorageTests` 51、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 187、`AppLocalizationTests` 15），覆盖全部 40 个测试套件。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.15.1` build `27`），并通过 `codesign --verify --deep --strict`。


---

## v1.16.0 快捷批注与快速编辑弹窗顶栏精简记录（2026-12-25）

### 变更：精简 `QuickNotePanel` 与 `QuickEditHighlightSheet` 顶栏（`939c5de`、`a6a11b2`、`92eaa29`、`3c6c097`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-25-modal-header-cleanup-design.md`、`docs/superpowers/plans/2026-12-25-modal-header-cleanup.md`
  * 移除两个编辑弹窗顶栏中与底部「取消」按钮功能重合的右上角 `×` 关闭按钮，使两个窗口的取消交互统一收敛为「底部取消按钮 + `Esc` 键」（均保持无 `⌘W` 关闭）；同步优化 `QuickNotePanel` 顶栏左右视觉平衡，并移除 `QuickEditHighlightSheet` 顶栏中非必要的时间信息以释放长来源标题展示宽度。
* **核心实现**：
  * **Task 1 — `QuickNotePanel` 顶栏精简与快捷键徽章右对齐（`92eaa29`）**：
    * 修改 `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift` 中 `QuickNoteContentView.headerSection`（暴露为 `internal` 供结构测试校验）：移除 `closeShape` 与右上角 `×` 按钮，将 `SageShortcutBadge(shortcutText)` 移至 `Spacer` 之后（右对齐，与 `ToastSavedView.headerRow` 视觉风格一致），保留动态快捷键刷新、动态高度夹紧、`Esc`（含输入法组词守卫）及底栏取消/保存交互。
    * 更新 `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`：补充三语顶栏结构断言（无按钮、顺序 `[titleText, spacer, shortcutBadge]`）与 live panel 顶栏无关闭按钮、左下角 `Cancel` 关闭及展开/收起与 `460pt` 紧凑屏幕防裁剪验证，并清理未用的 `hostedTopRightActionProxy`。
  * **Task 2 — `QuickEditHighlightSheet` 顶栏精简与时间戳清理（`3c6c097`）**：
    * 修改 `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift`：移除顶栏右上角 `×` 按钮与副标题行 `· yyyy-MM-dd HH:mm` 时间信息，副标题仅保留单行尾部截断的 `detail.source.title` 并以 `Spacer(minLength: 0)` 占满右侧剩余宽度；同步删除不再使用的私有 `dateFormatter` 与 `formatTimestamp(_:)` 辅助代码，保留 `L10n.App.close` 公共本地化键不变。
    * 更新 `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`：补充三语无时间戳负向断言，并新增 `quickEditHighlightSheetHasNoHeaderCloseButtonAndFooterActionsRemainInteractive` 验证顶栏无交互按钮且底栏 Cancel / Save Changes 交互正常。
  * **版本升级**：
    * `AppSupport/Info.plist` 版本号升级至 `1.16.0`（`CFBundleVersion` 升至 `28`）。
* **审查与验证状态**：
  * 按项目完整特性流程（`brainstorming → writing-plans → 隔离 worktree 严格串行 Task 1 → Task 2`）在 `.worktrees/modal-header-cleanup`（分支 `feat/modal-header-cleanup`）完成双独立 Subagent（Implementer + Task Reviewer）闭环审查；全任务完工后经全新独立 **Final Whole-Branch Reviewer** 整支审查一次 `APPROVED`（0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test`：**336 / 336 全部通过**（`CoreModelTests` 18、`StorageTests` 51、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 31、`JustHighlightsUITests` 188、`AppLocalizationTests` 15），覆盖全部 40 个测试套件。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.16.0` build `28`），并通过 `codesign --verify --deep --strict`。


---

## v1.17.0 全应用可自定义快捷键与冲突检测记录（2026-12-26）

### 变更：开放 8 项快捷键自定义、冲突检测与全应用动态同步（`e92f5f1`、`30358c4`、`2716356`、`e432241`、`57fc2ba`、`a70fe58`、`9b5e2c9`、`e9535e8`、`c0a4993`、`a10ac33`、`943eaa3`、`2f3be82`、`29f9517`、`6d4ee8a`、`5cc068b`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-25-customizable-shortcuts-design.md`、`docs/superpowers/plans/2026-12-25-customizable-shortcuts.md`
  * 全面审计应用现有快捷键与 macOS 系统及其他第三方应用的冲突风险，开放全部 8 项非系统标准快捷键的自定义、显式清空禁用与一键恢复默认；同时将「显示 / 隐藏侧边栏」默认键位由易冲突的 `⌘⌥S` 调整为 `⌘1`（与 `⌘0` 打开主窗口、`⌘2` 切换列表/看板形成连续数字序列），保留 `⌘,`、`⌘Q`、`⌘Z`/`⇧⌘Z`、`⌘W`、`Esc`、`↩` 等系统标准键位不可篡改。
* **核心实现**：
  * **Task 1 — 统一快捷键模型、作用域隔离存储与冲突检测引擎（`57fc2ba`、`a70fe58`）**：
    * 新增 `Sources/CaptureCoordinator/AppShortcuts.swift`（`Package.swift` 为 `CaptureCoordinator` 增加 `KeyboardShortcuts` 依赖，零改动 vendored `Packages/KeyboardShortcuts/`）：实现 `AppShortcutScope` / `AppShortcutAction`（8 项）、`ShortcutKeyCombo`（修饰键归一化、Return/KeypadEnter 等价匹配、越界 `carbonKeyCode` 安全防护、`SwiftUI.KeyboardShortcut` 转换）、严格隔离的 `AppShortcutStore`（仅 2 项 `.global` 同步至 Carbon `KeyboardShortcuts`，其余 6 项仅存于 `UserDefaults` 三态持久化且绝不注册全局热键）与 `ShortcutConflictDetector`（应用内 8 项互撞、主菜单 12 项静态保底与动态扫描保留项、Carbon `CopySymbolicHotKeys` 本机系统热键软警告）。
  * **Task 2 — 三语本地化与参数化动态提示（`9b5e2c9`）**：
    * 在 `Sources/AppLocalization/L10n.swift` 及 `en` / `zh-Hans` / `zh-Hant` `Localizable.strings` 补齐 3 组快捷键标题说明、录制器占位文本、冲突提示及恢复默认文案，并将全应用所有快捷键提示参数化（清空为 `nil` 时自然回退，零残留 `()` / `（）`）。
  * **Task 3 — 统一 `SageShortcutRecorder` 录制控件与 `AppState` 接入（`e9535e8`、`c0a4993`）**：
    * 新增 `Sources/JustHighlightsUI/Views/SageShortcutRecorder.swift`：实现 `140 × 28pt` Sage Archive 风格 AppKit/SwiftUI 录制控件、本地事件拦截、基于公开 `KeyboardShortcuts.isEnabled` 的引用计数 `ShortcutRecordingPauseCoordinator`、窗口附着 sheet 冲突弹窗、隐藏后重开窗口初始焦点防误录保护及窗口失焦/卸载/`deinit` 可靠清理；`AppState` 注入单一 `shortcutStore` 并在 `LocalizationEnvironment.swift` 新增 `.justHighlightsToggleBoardMode`。
  * **Task 4 — 设置页三组 8 项快捷键管理与引导页迁移（`a10ac33`）**：
    * 升级 `SettingsView`（维持 `600 × 580`）为全局 / 主窗口与导航 / 浮窗与弹窗 3 组卡片共 8 个 `SageShortcutRecorder`、一键恢复默认按钮、行内琥珀色冲突警示条及 `.onAppear` / 窗口激活自动重扫；`OnboardingView` 第 2 步迁移至 `SageShortcutRecorder` 并动态渲染练习示例文案。
  * **Task 5 — 主菜单、主窗口与菜单栏全动态绑定（`943eaa3`、`2f3be82`）**：
    * `JustHighlightsApp.WindowOpenCommands` 动态绑定全部 4 项 `.appWindow` 菜单命令；`AppState` 统一注册全部三语受管菜单标题集合以消除运行时语言切换误报冲突；`MainWindowView`、`SidebarView`、`HighlightListView`、`BoardGridView`、`MenuBarView` 全部移除硬编码快捷键并实时响应自定义与清空态。
  * **Task 6 — 浮窗与快速编辑弹窗动态快捷键与跨模块收口（`29f9517`、`6d4ee8a`、`5cc068b`）**：
    * `AppState` 将共享 `shortcutStore` 注入 `ToastPanelController` 与 `QuickNotePanelController`；`QuickNotePanel` 通过共享 `handleShortcutKeyDown` 同时接入 `performKeyEquivalent` 与 `sendEvent`（支持非 `⌘` 合法自定义键如 `⌥↩`、`⌃S`、`F5` 与小键盘 Enter，并保留 `.borderless`、零安全区、`internal headerSection` 与 IME `Esc` 守卫）；`QuickEditHighlightSheet` 接入窗口级 `QuickEditSaveShortcutMonitor` 拦截所有 `.quickSave` 组合并保持 0 顶栏按钮 / 2 底栏按钮不变量。
  * **版本升级**：
    * `AppSupport/Info.plist` 版本号升级至 `1.17.0`（`CFBundleVersion` 升至 `29`）。
* **审查与验证状态**：
  * 按项目完整特性流程在隔离 worktree（`.worktrees/customizable-shortcuts`，分支 `feat/customizable-shortcuts`）严格串行完成 Task 1 → Task 6 双独立 Subagent（Implementer + Task Reviewer）闭环审查，随后由全新独立 **Final Whole-Branch Reviewer** 整支端到端审查并复核修复后最终 `APPROVED`（0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test`：**367 / 367 全部通过**（`CoreModelTests` 18、`StorageTests` 51、`CaptureEngineTests` 33、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 213、`AppLocalizationTests` 17），覆盖全部 45 个测试套件；`Packages/KeyboardShortcuts` 零改动。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.17.0` build `29`），并通过 `codesign --verify --deep --strict`。


---

## v1.18.0 通用本地文档与浏览器来源识别升级记录（2026-12-26）

### 变更：能力驱动的通用来源识别管线、全本地文件追踪泛化与内容载体统一展示（`9386943`、`94298b1`、`1604c35`、`9975e1e`、`9d6206d`、`0413dac`、`5d39842`、`5424fd4`、`e56970c`、`996b95e`）

* **设计规格与计划**：
  * `docs/superpowers/specs/2026-12-25-generic-source-recognition-design.md`、`docs/superpowers/plans/2026-12-25-generic-source-recognition.md`
  * 基于本机 7 款本地应用（Sublime Text、MacDown 3000、TextEdit、Readest、Obsidian、IntelliJ IDEA、Books）与 4 款浏览器（Safari、Chrome、Opera、Firefox）实测及纯 AX 原型对照实验，落地增强版方案 A + Safari A1，将来源识别从“少数主流浏览器 + 6 个硬编码 PDF 应用”升级为能力驱动的通用架构，同时按内容载体（网页 / 常用文本文件格式 / 纯应用）统一全应用图标与格式标签。
* **核心实现**：
  * **Task 1 — `CoreModel` 文本格式映射、统一展示属性与 `URLNormalizer` 泛化（`9975e1e`）**：
    * 新增 `Sources/CoreModel/LocalDocumentFormat.swift`（`SourceDisplayCategory`、62 项常用文本/文档扩展名大写标签表、21 项高置信度进程扫描文档扩展名子集及辅助函数）；`Source` 与 `CapturedSource` 共用统一的 `localDocumentFormatLabel`、`displayCategory`、`displayAppName`（网页统一 `Web Browser`，常用文本/文档文件显示大写格式名如 `PDF`/`TXT`/`EPUB`/`MD`/`TEX`，其余纯应用显示实际应用名）；`URLNormalizer.canonicalKey` 对带 `filePath` 的 `.app` 来源同样生成 `file:<standardizedPath>` 归并键，零数据库迁移。
  * **Task 2 — `CaptureEngine` 窗口标题清洗增强、通用浏览器 AX 与浏览器适配器（`9d6206d`、`0413dac`）**：
    * `AccessibilityClient` 新增 `BrowserAXPageInfo` 与 `browserAXPageInfo(pid:)`（含向后兼容默认协议扩展）、`AXDocument` 现有目录过滤及严格的 `node.inToolbar || isBrowserURLBar` 作用域限制；`SourceAdapterUtilities` 补齐头部应用名（如 `Readest - 血月`）、版本号后缀（如 `- Obsidian 1.16.2`）与浏览器专用多 Profile 后缀（如 `- Google Chrome – czen0002`）清洗；新增线程安全且带单调时钟 TTL 缓存的 `LiveBrowserAppRegistry`（LaunchServices 发现）、Safari A1（AX 优先零自动化弹窗，失败兜底 AppleScript）、Chromium 拒权降级 AX 与 `GenericBrowserAdapter`（无 URL 时返回 `nil` 落空，避免误判 Velja 等非浏览器 `https` 工具）。
  * **Task 3 — `CaptureEngine` 泛化进程打开文件扫描与统一 `GenericLocalSourceAdapter`（`5d39842`）**：
    * `ProcessOpenFileInspector` 泛化为 `openDocumentFilePaths(pid:)` 与 `filterCandidateDocumentPaths(_:allowedExtensions:)`，过滤系统/应用包/缓存/应用内部库与 `.log`/`.json` 噪声并保留 iCloud `Mobile Documents`；以统一的 `GenericLocalSourceAdapter`（L1 `AXDocument` → L2 窗口标题显式路径 → L3 泛化打开文件 3 级匹配）取代割裂的 `PDFReaderAdapter` + `GenericWindowAdapter`，严格按 `.pdf` 扩展名（或旧 6 款 PDF 阅读器无路径兜底）界定 `kind == .pdf`，保护 `.txt`/`.md`/`.tex` 与 Preview 打开的 `.png` 不触发 PDF 断行清洗。
  * **Task 4 — `Storage` 全本地文件书签追踪与跨编辑器归并泛化（`5424fd4`）**：
    * 解除 `SQLiteHighlightRepository` 中 `hasDuplicateHighlight`、`upsertSource`、`resolveLocalFile`、`updateSourceMetadata` 的 `kind == .pdf` 门控（改为 `kind != .web`），零数据库迁移实现任意本地文件（`.txt`/`.md`/`.tex`/`.epub`/`.pdf` 等）的 `fileBookmark` 创建、同盘移动/重命名自愈、跨编辑器再次捕获归并防重（保持原标题不变）与元数据路径同步。
  * **Task 5 — `AppLocalization` & `JustHighlightsUI` 全应用三类图标统一与通用重定位面板（`e56970c`）**：
    * 补齐三语 `panels.choose_local_file.title` 与 `L10n.Panels.chooseLocalFileTitle`；以 `SourceDisplayCategory.symbolName`（`globe` / `doc.text` / `app`）与 `displaySymbolName` 统一全部视图及悬浮面板（`HighlightInspectorView`、`SidebarView`、`MainWindowView`、`HighlightListView`、`BoardGridView`、`QuickEditHighlightSheet`、`ToastPanelController`、`QuickNotePanelController`）；将 `LibraryFilePanels` 升级为 `chooseLocalFile(initialPath:restrictToPDF:)` 放开非 PDF 本地文件重定位，并完整保留 `v1.15.1–v1.17.0` 全部新不变量。
  * **最终全局审查修复波次（`996b95e`）**：
    * 修复 `HighlightInspectorView` 在非 PDF 本地文档路径框中清空文本准备粘贴新路径时中途卸载输入框的问题（重命名 `showsLocalFileRow` 并保持聚焦/持久化路径挂载）；修复 `AccessibilityClient.webAreaPageInfoFromFocusedElement` 改为取最外层有效 HTTP/HTTPS `AXWebArea`（避免 Safari A1 在嵌套 `<iframe>` 网页误记 iframe 地址）；强化 `ProcessOpenFileInspector` 排除所有隐藏点目录并清理已废弃的 `SourceKind.sidebarSymbolName`。
  * **版本升级**：
    * `AppSupport/Info.plist` 版本号升级至 `1.18.0`（`CFBundleVersion` 升至 `30`）。
* **审查与验证状态**：
  * 按项目完整特性流程在隔离 worktree（`.worktrees/feat-generic-source-recognition`，分支 `feat/generic-source-recognition`）严格串行完成 Task 1 → Task 5 双独立 Subagent（Implementer + Task Reviewer）闭环审查，随后由全新独立 **Final Whole-Branch Reviewer** 整支端到端审查并复核修复波次后最终 `Ready to merge: Yes`（0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与功能分支。
  * `main` 主目录复跑全量 `swift test`（`-Xswiftc -strict-concurrency=complete`）：**392 / 392 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 218、`AppLocalizationTests` 18），覆盖全部 45 个测试套件，所有改动文件 0 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建 `build/JustHighlights.app`（`1.18.0` build `30`），通过 `codesign --verify --deep --strict` 并安装至 `/Applications/JustHighlights.app`。


---

## v1.18.1 来源悬停悬浮气泡闪退修复记录（2026-12-26）

### 变更：修复 Retina 屏下来源标题悬浮气泡 `NonActivatingTooltipPanel` 触发无限布局循环闪退（`4e5d4a6`）

* **问题现象与根因定位**：
  * 测试 `v1.18.0`（及此前 `v1.16.0`）时，在主窗口悬停被截断的来源标题弹出悬浮气泡后，打包版 `JustHighlights.app` 意外退出（`NSGenericException` → `+[NSApplication _crashOnException:]` / `SIGTRAP`）。
  * 结合系统崩溃报告（`JustHighlightsApp-*.ips`）、macOS Unified Log（明确指向 `<JustHighlightsUI.NonActivatingTooltipPanel>` 触发 `Update Constraints in Window` `limit: 2, count: 8`）与独立 macOS 26.5 SDK `SwiftUI.App` 最小复现和逐变量二分实验定位根因：
    1. `FloatingTooltipPanelController.show(...)` 在未挂载到屏幕（`displayScale = 1.0`）时测出整数 `fittingSize`，随后将 `NSHostingView(rootView: FloatingTooltipBubbleView(text: text))` 直接赋给 `targetPanel.contentView`；
    2. 挂载到 Retina（`2x`）屏幕后，`Text` 按 `0.5pt` 精度测量，`CappedTooltipBubbleLayout.sizeThatFits` 原样返回 `.5pt` 小数宽度（如 `173.5`）；
    3. 在 macOS 26.5 SDK 链接下，`NSHostingView.windowDidLayout()` → `updateAnimatedWindowSize(_:)` 将小数宽度向下取整回写到 `panel.setFrame`（`174.0 → 173.0`），即使清空 `sizingOptions = []` 只要 `NSHostingView` 直接作为 `window.contentView` 仍会触发；
    4. 窗口变窄 `0.5pt` 后 `.truncationMode(.tail)` 文本截断一个字符并再次测得更小的小数宽度（`171.5 → 171.0 → 163.5 → 163.0 → 159.5 → 159.0`），在单次 `NSDisplayCycle` 内反复触发 `Layout Window ↔ Update Constraints` 直至超过 2 视图窗口上限崩溃。
* **核心实现（双层防线，`4e5d4a6`）**：
  * **布局层向上取整与边界防护（`Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift`）**：将 `CappedTooltipBubbleLayout` 设为 `internal` 并在 `sizeThatFits(proposal:subviews:cache:)` 中过滤非有限/负值后对宽高执行 `ceil` 整数化再按 `maxWidth` / `maxHeight` 夹紧，消除气泡自身返回 `.5pt` 小数尺寸的负反馈路径。
  * **容器层隔离 `NSHostingView` 窗口尺寸接管（`Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift`）**：在 `FloatingTooltipPanelController.show(...)` 中先以 `hostingView.sizingOptions = [.intrinsicContentSize]` 测量并计算 `bubbleSize` 与 `targetFrame`，随后清空 `hostingView.sizingOptions = []` 并用透明纯 `NSView` 容器包裹 `hostingView`（`autoresizingMask = [.width, .height]`，尺寸匹配 `targetFrame.size`）再赋给 `targetPanel.contentView`，彻底切断 `NSHostingView` 反向改框，同时完整保留透明圆角、原生阴影、明暗外观同步、淡入动画与单面板复用。
  * **回归测试与版本升级**：
    * 在 `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift` 新增 3 条回归测试（`cappedTooltipBubbleLayoutCeilsSanitizesAndCapsSizes`、`tooltipBubbleViewReturnsIntegralCeiledSizesUnderRetinaScaleWithoutShrinking`、`panelControllerIsolatesHostingViewInContainerAndStaysStableAcrossLayoutCycles`），先红测稳定复现（10 项断言失败），修复后覆盖 Retina `2x` 多语种零收缩、纯 `NSView` 容器隔离、8 轮布局/渲染周期稳定性、多形态快速切换与窄屏夹紧。
    * `AppSupport/Info.plist` 版本号升级至 `1.18.1`（`CFBundleVersion` 升至 `31`）。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-tooltip-layout-cycle`，分支 `fix/tooltip-layout-cycle`）完成 TDD 实现（先 RED 后 GREEN）与独立 macOS 26.5 SDK `SwiftUI.App` 实测（修复前 `exit=133` 必现崩溃，修复后 `exit=0` 且 `setFrame` 仅 1 次），经全新独立 Reviewer 审查一次 `APPROVE`（0 Critical / 0 Important），并经本机真机实测通过后快进合入 `main`，已清理临时 worktree 与修复分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**395 / 395 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 221、`AppLocalizationTests` 18），覆盖全部 45 个测试套件，所有改动文件 0 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建主目录 `build/JustHighlights.app`（`1.18.1` build `31`，`LC_BUILD_VERSION: minos 14.0, sdk 26.5`），并通过 `codesign --verify --deep --strict`。


---

## v1.18.2 展开态顶栏筛选条冗余计数清理记录（2026-12-26）

### 变更：移除三栏展开态顶部栏筛选胶囊右侧的冗余高亮条数（`e4324a3`、`525b46c`）

* **背景与问题**：
  * 侧边栏展开且存在活动筛选条件时，主窗口顶部栏 `MainWindowContentView.activeFilterChipsBar` 在筛选胶囊列表右侧额外渲染了独立的 `Text("\(vm.highlights.count)")`。
  * 由于下方中栏列表副标题（`HighlightListView.streamSubheader`）及看板副标题（`BoardGridView.boardSubheader`）已展示当前高亮/卡片条数，该顶栏独立计数属于重复信息。
* **核心实现**：
  * **移除顶栏冗余计数（`Sources/JustHighlightsUI/Views/MainWindowView.swift`，`e4324a3`、`525b46c`）**：
    * 删除 `activeFilterChipsBar` 中 `NonGreedyHorizontalScrollView` 右侧的独立 `Text("\(vm.highlights.count)")`，保留筛选胶囊、`chips.count >= 2` 时的「清除」按钮以及标题栏拖拽/双击穿透布局；
    * 保持「全部高亮」状态胶囊（`activeFilterStatusPill`）内部计数、侧边栏收起态顶部 5 个筛选芯片计数徽标及中栏/看板副标题计数不变；仅将 `unifiedTopCommandBar` 放宽为 `internal` 供测试端到端校验。
  * **TDD 回归测试与版本升级（`Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`、`AppSupport/Info.plist`）**：
    * 新增 `expandedTopbarActiveFilterChipsOmitCountWhileStatusPillRetainsIt`（先 RED 复现 4 处失败，修复后 GREEN 通过），直接检查 `unifiedTopCommandBar` 在单筛选（`.source` / `.unannotated`）、多筛选（`.list` 与 `.board`）及 `.all` 状态下的渲染结果；并将 `LocalizedStringKey` 插值解析改为纯 Swift 格式占位符替换（消除 `String(format:arguments:)` 可变参数安全隐患）。
    * `AppSupport/Info.plist` 版本号升级至 `1.18.2`（`CFBundleVersion` 升至 `32`）。
* **审查与验证状态**：
  * 按项目轻量修复流程在独立 worktree（`.worktrees/fix-topbar-filter-count`，分支 `fix/topbar-filter-count`）完成 TDD 实现与双独立 Subagent 闭环审查（初审指出 `String(format:arguments:)` 风险与 `unifiedTopCommandBar` 端到端覆盖建议，打回原 Implementer 修复后复核 `APPROVED`，0 Critical / 0 Important / 0 Minor），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**396 / 396 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 222、`AppLocalizationTests` 18），覆盖全部 45 个测试套件，零项目 Swift 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建主目录 `build/JustHighlights.app`（`1.18.2` build `32`），并通过 `codesign --verify --deep --strict`。


---

## v1.19.0 设置窗口冗余返回按钮清理记录（2026-12-26）

### 变更：移除独立设置窗口顶栏的冗余 `Back to Library` 按钮（`1238fc6`）

* **背景与问题**：
  * `SettingsView` 顶栏右侧的 `← Back to Library / 返回资料库` 按钮系从单页 Stitch 设计稿迁移遗留；而 macOS 端的偏好设置页采用独立 `Settings` 窗口场景，点击该按钮仅唤起/聚焦主窗口且不关闭设置窗，与原生 macOS 多窗口交互习惯冲突且入口冗余。
* **核心实现**：
  * **移除设置窗顶栏按钮与死代码（`Sources/JustHighlightsUI/Views/SettingsView.swift`，`1238fc6`）**：
    * 移除 `headerSection` 中的 `Back to Library` 按钮，保留 `Spacer(minLength: 0)` 以维持 `600×580` 全宽顶栏布局（图标、标题与副标题样式不变）；
    * 删除不再使用的 `openLibrary()` 辅助方法及 `@Environment(\.openWindow)`；保留 `JustHighlightsApp.swift` 中的 `registerOpenMainWindowHandler`，确保全局快捷键、菜单栏与重新激活主窗口链路不受影响。
  * **三语本地化与回归测试清理（`Sources/AppLocalization/`、`Tests/`、`AppSupport/Info.plist`）**：
    * 同步移除 `L10n.Settings.backToLibrary(language:)` 及 `en` / `zh-Hans` / `zh-Hant` 三份 `Localizable.strings` 中的 `settings.header.back_to_library`（三语保持 309 个 Key 严格对齐，零残留引用）。
    * 更新 `AppLocalizationTests.swift`、`AppLocalizationViewTests.swift` 与 `SecondaryViewsRedesignTests.swift`：移除旧按钮断言及无用测试辅助方法 `hostedTopRightActionProxy(in:)`，补充三语文本负向断言与宿主 `NSWindow` 顶栏零操作按钮回归校验。
    * `AppSupport/Info.plist` 版本号升级至 `1.19.0`（`CFBundleVersion` 升至 `33`）。
* **审查与验证状态**：
  * 按项目轻量修复流程在独立 worktree（`.worktrees/fix-remove-settings-back-button`，分支 `fix/remove-settings-back-button`）完成双独立 Subagent（Implementer + Reviewer）闭环审查（一次 `APPROVED`，0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete`：**396 / 396 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 222、`AppLocalizationTests` 18），覆盖全部 45 个测试套件，所有改动文件 0 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建主目录 `build/JustHighlights.app`（`1.19.0` build `33`），并通过 `codesign --verify --deep --strict`。


---

## v1.20.0 Board View 动态标题、子顶栏对齐与底部提示栏记录（2026-12-27）

### 变更：统一 Board View 与 List View 标题行为、对齐 `56pt` 子顶栏并新增 `36pt` 底部提示栏（`c68cc7e`、`d5daf1d`、`9ed1703`）

* **背景与问题**：
  * `BoardGridView.boardSubheader` 此前写死静态文案 `L10n.Board.title`（`Board View` / `看板视图` / `看板檢視`）并固定 `.fixedSize()`，无法随当前筛选范围动态变化，也缺少单来源标题截断时的完整来源名悬浮气泡；
  * `boardSubheader` 使用自适应垂直内边距（约 `48pt`），与 `HighlightListView.streamSubheader` / `HighlightInspectorView` 的 `56pt`（`MainWindowLayout.paneHeaderHeight`）不齐平，List ↔ Board 切换时顶部分割线发生纵向跳动；
  * 较长的 `dragHintShort` 操作提示原位于子顶栏右侧，与长来源标题竞争同一行水平空间。
* **核心实现**：
  * **抽取共享动态标题组件（`Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift`、`HighlightListView.swift`，`c68cc7e`）**：
    * 新增 `LibraryHeaderTitleView`，统一封装 `vm.headerTitle(language:)` 单行尾部截断、单来源截断精确观测（`SingleSourceHeaderTooltipContext` + `observeSingleLineTruncation`）以及按 `tooltipTargetID` 隔离的悬浮完整来源名气泡生命周期；
    * `HighlightListView.streamSubheader` 接入 `LibraryHeaderTitleView`（`targetID = "highlightList.header.source"`），并保留既有 `internal static` 转发入口以兼容既有测试。
  * **Board View 接入动态标题与清理无用文案键（`BoardGridView.swift`、`Sources/AppLocalization/`，`d5daf1d`）**：
    * `BoardGridView` 声明独立 `headerSourceTooltipTargetID = "boardGrid.header.source"`，在 `boardSubheader` 中改用 `LibraryHeaderTitleView`，使 Board View 的动态筛选标题、尾部截断及单来源截断悬浮气泡行为与 List View 完全一致；
    * 移除不再有任何 UI 引用的 `L10n.Board.title(language:)` 与 `en` / `zh-Hans` / `zh-Hant` 三份 `Localizable.strings` 中的 `"board.title"`（三语保持 308 个 Key 严格对齐，零残留引用；顶部模式切换按钮所用的 `L10n.MainWindow.boardMode` 保持不变）。
  * **对齐 `56pt` 子顶栏与新增 `36pt` 齐平底部提示栏（`MainWindowView.swift`、`SidebarView.swift`、`BoardGridView.swift`、`HighlightListView.swift`，`9ed1703`）**：
    * 在 `MainWindowLayout` 新增 `paneFooterHeight: CGFloat = 36`，同时约束 `SidebarView.footerBar`（保持 `SageColors.surfaceContainerLow`）与 `BoardGridView.boardFooterBar`（`SageColors.surface`，顶部 `1pt` `outlineVariant` 分割线），确保两栏等高且顶部分割线跨侧栏像素级齐平（即使清空快捷捕获快捷键或处于三种空态亦保持对齐常驻）；
    * `BoardGridView.boardSubheader` 固定为 `MainWindowLayout.paneHeaderHeight`（`56pt`），移除 `dragHintShort` 仅保留左侧动态标题 + `.fixedSize()` 卡片数与右侧 `.fixedSize()` `Undo ⌘Z`，扣除两处固定元素后的全部水平宽度由动态标题占有；
    * 将 `L10n.Board.dragHintShort` 移至 `boardFooterBar` 居右单行尾部截断展示；扩展 `WorkspacePaneHeaderID` 6 处几何探测点以支持宿主窗口对齐自动化回归。
  * **沉淀文档与版本号升级（`docs/superpowers/`、`AppSupport/Info.plist`）**：
    * 设计规格：`docs/superpowers/specs/2026-12-27-board-view-header-and-footer-design.md`（`32f3d91`）；实现计划：`docs/superpowers/plans/2026-12-27-board-view-header-and-footer.md`（`6b25339`）；
    * `AppSupport/Info.plist` 版本号升级至 `1.20.0`（`CFBundleVersion` 升至 `34`）。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/board-view-header-and-footer`，分支 `feat/board-view-header-and-footer`）逐 Task（Task 1 → Task 2 → Task 3）完成 TDD 实现与双独立 Subagent 审查，全任务完成后经独立高能力模型做整条分支端到端全局审查（`APPROVED FOR MERGE`，0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete --no-parallel`：**400 / 400 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 226、`AppLocalizationTests` 18），覆盖全部 45 个测试套件，所有改动文件 0 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建主目录 `build/JustHighlights.app`（`1.20.0` build `34`），并通过 `codesign --verify --deep --strict`。


---

## v1.21.0 UI 冗余快捷键提示清理与本地化收口记录（2026-12-27）

### 变更：移除 5 处非必要 UI 快捷键提示、清理废弃文案并保留全部真实快捷键功能（`ce4369c`、`417765f`、`0c29fce`、`59f45e6`）

* **背景与目标**：
  * 侧边栏底栏、列表视图子标题栏、保存成功 Toast、快速批注/快速编辑弹窗与菜单栏下拉浮窗中常驻较多快捷键徽章及按键提示（如 `捕获 ⌥⇧H`、`⌘,`、`侧边栏：⌘1`、`Esc`、`⌘↩`、`⇧⌘↩`、`⌘Q`），造成日常浏览时的视觉噪点；
  * 目标为清理这 5 处常驻提示及对应悬停 `.help()` 中的快捷键后缀，同步删除已无调用的视图辅助代码与三语死文案，同时完整保留所有全局/窗口/弹窗快捷键响应，以及主窗口顶部工具栏（搜索 `⌘F`、看板/列表切换 `⌘B`）与看板子标题栏（`撤销 ⌘Z`）的高频快捷键提示。
* **核心实现**：
  * **主窗口面板与菜单栏下拉浮窗清理（`SidebarView.swift`、`HighlightListView.swift`、`MenuBarView.swift`，`ce4369c`）**：
    * `SidebarView.footerBar` 移除左侧快捷捕获提示与设置旁 `⌘,`，保留 `36pt` 底栏（`MainWindowLayout.paneFooterHeight`）及与看板底栏水平对齐的几何锚点，设置入口改为左对齐 `⚙️ 偏好设置`（`L10n.MenuBar.settings`，`.labelMd`），悬停 `.help()` 去掉 `(⌘,)`；
    * `HighlightListView.streamSubheader` 移除右侧 `侧边栏：…` 提示，保留左侧动态标题与高亮计数；
    * `MenuBarView.actionsSection` 移除「打开资料库 / 偏好设置 / 退出」3 个操作行右侧的快捷键提示及 `actionRow` 无用 `shortcut:` 参数（保留空资料库提示文案中的快捷捕获指引）。
  * **浮窗与弹窗清理（`ToastPanelController.swift`、`AppState.swift`、`QuickNotePanelController.swift`、`QuickEditHighlightSheet.swift`，`417765f`）**：
    * `ToastSavedView` 移除头部右侧 `SageShortcutBadge` 及 `shortcutText` 属性，`ToastPanelController` 清理仅为此徽章存在的 `lastSavedShortcutText` 与 `shortcutStore` 依赖；
    * `QuickNoteContentView` 移除标题栏快捷键徽章、底部按钮中的 `Esc` / `⇧⌘↩` / `⌘↩`、`保存并查看` tooltip 中的快捷键后缀及无用的 `shortcutStore` 观察依赖，同时完整保留 `QuickNotePanelController.shortcutStore` 与实时键盘事件拦截；
    * `QuickEditHighlightSheet` 移除底部左侧 `Esc 取消 · ⌘↩ 保存` 提示，保持右侧「取消 / 保存更改」按钮与 `QuickEditSaveShortcutMonitor` 实时快捷键响应不变。
  * **本地化死文案清理与全局审查润色（`Sources/AppLocalization/`、`59f45e6`、`0c29fce`）**：
    * 删除 4 个已无调用的 `L10n` 接口（`Sidebar.shortcutHint`、`Sidebar.footerCaptureShortcut`、`QuickEdit.footerHint`、`QuickNote.footerHint`），简化 `L10n.QuickNote.saveAndViewHelp(language:)`，并在 `en` / `zh-Hans` / `zh-Hant` 三份 `Localizable.strings` 中对称删除 10 个废弃 Key（三语保持 298 个 Key 严格一致，新增 `removedShortcutHintKeysAreAbsentFromAllTables()` 回归保护）；
    * 根据全分支终审 Minor 建议打入独立润色提交（`59f45e6`）：移除 `ToastPanelController.swift` 中不再使用的 `CaptureCoordinator` / `CaptureEngine` 导入、将 `QuickEditHighlightSheet.shortcutStore` 由 `@ObservedObject private var` 改为 `private let`，并精简测试冗余断言与更新旧测试函数名。
  * **沉淀文档与版本号升级（`docs/superpowers/`、`AppSupport/Info.plist`）**：
    * 设计规格：`docs/superpowers/specs/2026-12-27-remove-unnecessary-shortcut-hints-design.md`（`c3ccc28`）；实现计划：`docs/superpowers/plans/2026-12-27-remove-unnecessary-shortcut-hints.md`（`e690889`）；
    * `AppSupport/Info.plist` 版本号升级至 `1.21.0`（`CFBundleVersion` 升至 `35`）。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/remove-unnecessary-shortcut-hints`，分支 `feat/remove-unnecessary-shortcut-hints`）逐 Task（Task 1 → Task 2 → Task 3）完成 TDD 实现与双独立 Subagent 审查，全任务完成后经独立高能力模型做整条分支端到端全局审查（`Ready to merge: Yes`，0 Critical / 0 Important），随后完成 4 项 Minor 润色与独立范围复核（0 Critical / 0 Important / 0 Minor），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete --no-parallel`：**401 / 401 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 226、`AppLocalizationTests` 19），覆盖全部 45 个测试套件，所有改动文件 0 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建主目录 `build/JustHighlights.app`（`1.21.0` build `35`），并通过 `codesign --verify --deep --strict`。


---

## v1.21.1 中栏/看板顶栏超长来源名悬停气泡修复记录（2026-12-27）

### 变更：调整 `LibraryHeaderTitleView` 修饰符顺序以恢复单来源截断宽度观测（`9da6fed`）

* **背景与根因**：
  * 当选中名称过长的单个高亮源时，左侧栏 `SidebarSourceRow` 悬停可正常弹出完整来源名气泡，但中栏顶栏（`HighlightListView.streamSubheader`）与共用组件的看板顶栏（`BoardGridView.boardSubheader`）悬停后不再弹出。
  * 根因在于 `LibraryHeaderTitleView` 中 `.background(TooltipAnchorView(anchorBox: headerAnchorBox))`（底层为 `NSViewRepresentable`）位于 `.observeSingleLineTruncation(...)` 之前；在当前 macOS SwiftUI 下，外层继续链式挂载的 `.background(GeometryReader { .preference(...) })` 发出的 3 项宽度 `PreferenceKey` 被静默吞掉并恒停留在默认值 `0`，导致 `isHeaderSourceTruncated` 永远为 `false`。
* **核心实现**：
  * **修复修饰符顺序（`Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift`，`9da6fed`）**：
    * 将 `.background(TooltipAnchorView(anchorBox: headerAnchorBox))` 移至 `.observeSingleLineTruncation(...)`、`.contentShape(Rectangle())` 与 `.onHover { ... }` 之后，与 `SidebarSourceRow` 保持一致的安全顺序，同步修复列表视图中栏顶栏与看板顶栏；
    * 为 `LibraryHeaderTitleView.init` 增加默认 `nil` 的内部 `onTruncationStateChanged: ((Bool) -> Void)?` 观测钩子，零改动兼容所有既有调用方。
  * **TDD 回归测试与版本号升级（`Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`、`AppSupport/Info.plist`）**：
    * 新增 `hostedLibraryHeaderTitleViewDetectsLiveTruncationWithTooltipAnchor`，在宿主 `NSWindow` 中渲染包含 `TooltipAnchorView` 的真实 `LibraryHeaderTitleView`（先 RED 复现 3 处截断判定恒为 `false` 的失败，修复后 GREEN 通过），覆盖 `.all`、长/短单来源、短来源+长标签、长来源+批注+标签、容器拉宽/缩窄及 `PassThroughAnchorNSView` 附着与点击穿透；
    * `AppSupport/Info.plist` 版本号升级至 `1.21.1`（`CFBundleVersion` 升至 `36`）。
* **审查与验证状态**：
  * 按项目轻量修复流程在独立 worktree（`.worktrees/fix-header-source-tooltip`，分支 `fix/header-source-tooltip`）完成 TDD 实现与双独立 Subagent 闭环审查（独立 Reviewer 结论 `APPROVED`，0 Critical / 0 Important / 0 Minor），经真机实测确认后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `swift test -Xswiftc -strict-concurrency=complete --no-parallel`：**402 / 402 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 227、`AppLocalizationTests` 19），覆盖全部 45 个测试套件，所有改动文件 0 编译警告。
  * `plutil -lint AppSupport/Info.plist` 通过；`./scripts/bundle-app.sh` 重建主目录 `build/JustHighlights.app`（`1.21.1` build `36`），并通过 `codesign --verify --deep --strict`。


---

## 右侧详情栏内容自适应高度与 5:3:2 封顶布局记录（2026-12-31）

### 变更：将右侧详情栏三区块改为固定初始最小高度、内容自适应增高与 5:3:2 比例封顶内滚，保持来源元数据卡片沉底（`847f7b2`、`6decbf2`、`26d702e`、`99d0477`）

* **背景与问题**：
  * 在大屏窗口下，列表模式右侧详情栏（`HighlightInspectorView`）此前将扣除来源卡片与固定间距后的全部净高度无条件按 `5 : 3 : 2` 强制撑满给「捕获摘录」「批注」「标签」三个区块；当摘录/批注/标签内容较短时（尤其是占 `20%` 的标签区），区块被拉得过高并产生大面积空白。
* **核心实现**：
  * **只读 `TextEditor` 内容高度观察器（`Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift`，`847f7b2`、`6decbf2`）**：
    * 新增 `@MainActor internal enum SageTextEditorContentHeightHelper.measureContentHeight(of:)`，兼容 TextKit 2（`NSTextLayoutManager`）与 TextKit 1（`NSLayoutManager`），准确计算包含 CJK 混排、尾随换行空行与 `textContainerInset.height * 2` 的真实文档排版高度，严格只读且不修改 `NSTextView` 任何属性；
    * 新增 `.sageTextEditorContentHeightObserver(resetID:text:onContentHeightChange:)`，复用 `SageTextEditorInsetHelper.locateMatchingTextView(for:)` 隔离同窗多编辑器，在窗口挂载、`text`/`resetID` 变化、横向宽度变化（`> 0.5pt`）及 KVO 监听到 `\.textContainerInset` 变化时重测，忽略单纯纵高变化杜绝振荡环路，并通过单调 `reportGeneration` 防止快速切换时的异步回调竞态。
  * **内容驱动区间钳位与单 `ScrollView` 来源卡片沉底（`Sources/JustHighlightsUI/Views/HighlightInspectorView.swift`，`26d702e`、`99d0477`）**：
    * 保留 `5 : 3 : 2` 比例与 `400pt` 保底总高作为三区块最大封顶上限（`quoteCapHeight / noteCapHeight / tagsCapHeight`），统一 `18pt` 区块标题行（含 `8pt` 间距 = `26pt` 头部开销），并为三区块设定固定初始最小高度：捕获摘录 3 行 `.quoteLg`（`152pt`）、批注 3 行 `.bodyMd`（`113pt`）、标签 1 行胶囊（`52pt`）；
    * 三区块实际高度按 `clamp(实测内容高度, 初始最小高度, 比例上限)` 计算：短内容维持紧凑初始高度，长内容随实际文本或标签/建议行自然增高，超出比例上限后启用区块内部滚动；
    * 单一 `ScrollView` 内通过 `Spacer(minLength: 32)` + `minHeight: measuredViewportHeight` 使 `sourceMetadataCard` 保持固有高度并在视口有余量时稳居底部（距底边 `32pt`），在矮窗或内容超限时无缝退化为整页一体滚动；使用 `InspectorTextMeasurementResetID(highlightID:epoch:)` 与 `InspectorTagsContentHeightMeasurement(highlightID:epoch:height:)`（叠加 `editingHighlightID == detail.id` 校验）保证同高高亮切换与空选恢复时准确重测且零陈旧值闪烁。
  * **沉淀文档与自动化测试（`docs/superpowers/`、`Tests/JustHighlightsUITests/`）**：
    * 设计规格：`docs/superpowers/specs/2026-12-31-inspector-content-driven-section-heights-design.md`（`74105ab`）；实现计划：`docs/superpowers/plans/2026-12-31-inspector-content-driven-section-heights.md`（`1e95b17`）；
    * 新增 `Tests/JustHighlightsUITests/TextEditorContentHeightObserverTests.swift`（5 项单测与宿主窗口测试）并全面更新 `ListSplitViewAndInspectorLayoutTests.swift`（覆盖纯函数钳位、短/中/超长内容、同高高亮切换、空选重选、长→短回缩、横向缩窄重折行、紧凑矮窗整页滚动与 PDF 缺失警告动态重算）。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/inspector-content-driven-heights`，分支 `feat/inspector-content-driven-heights`）逐 Task（Task 1 → Task 2）完成 TDD 实现与双独立 Subagent 闭环审查（Task 1 初审补齐 `textContainerInset` KVO 与 `reportGeneration` 后复核 `APPROVED`；Task 2 初审补齐 `measurementEpoch` 与 `editingHighlightID` 同步后复核 `APPROVED`），全任务完成后经独立高能力模型端到端全局审查 `APPROVED`（0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量测试（`SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`）：**407 / 407 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 232、`AppLocalizationTests` 19），覆盖全部 46 个测试套件。
  * `./scripts/bundle-app.sh` 重建主目录 `build/JustHighlights.app`，并通过 `codesign --verify --deep --strict`。


---

## GitHub Actions CI 与 Tag 自动发布 Workflow 记录（2027-01-01）

### 变更：新增 `main` 分支 CI、Tag 驱动 Draft Release 流水线与本地发布打包验证套件（`eb128be`、`49deb55`、`f944624`）

* **背景与目标**：
  * 为仓库补齐自动化持续集成与版本发布流水线：在向 `main` 直接 `push`、合并 PR 或发起指向 `main` 的 `pull_request` 时自动运行全量测试与 Release `.app` 打包校验；在推送 SemVer 版本 tag（`v*.*.*`）时自动完成版本一致性校验、测试、Apple Silicon（`arm64`）打包封装并创建 **Draft（草稿）** GitHub Release 上传发布产物。
* **核心实现**：
  * **独立发布打包与版本校验脚本（`scripts/package-release.sh`，`eb128be`）**：
    * 严格校验 tag 符合 `^v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z.-]+)?$`，并通过 `plutil` 验证主版本号与 `AppSupport/Info.plist` 的 `CFBundleShortVersionString` 一致（支持 `--verify-tag-only` 快速失败）；
    * 委托 `BUILD_CONFIG=release CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}" ./scripts/bundle-app.sh` 构建并执行 `codesign --verify --deep --strict` 与 `lipo -archs`（校验包含 `arm64`）；
    * 使用 macOS 原生工具生成并校验三类发布文件：`JustHighlights-<tag>-macos-arm64.zip`（`ditto`）、标准简洁版 `JustHighlights-<tag>-macos-arm64.dmg`（`hdiutil create` + `Applications -> /Applications` 软链接 + `hdiutil verify`）、`SHA256SUMS.txt`（纯文件名 + `shasum -a 256 -c` 回验），全流程兼容 macOS Bash 3.2 `set -euo pipefail` 与含空格路径，并通过 `trap` 清理临时目录且不删除输出目录中无关文件。
  * **`main` 分支 CI Workflow（`.github/workflows/ci.yml`，`49deb55`）**：
    * 触发器覆盖 `push`（`branches: [main]`）、`pull_request`（`branches: [main]`）与 `workflow_dispatch`；最小权限 `contents: read`；PR 并发自动取消旧运行而 `main` 分支 `push` 不取消；
    * 在 `macos-15` runner 上显式导出 `DEVELOPER_DIR="$(xcode-select -p)"`（防止误触 `Package.swift` 的 CLT 测试插件回退），以 `xcodebuild -version` + `swift --version` 12 位 SHA256 指纹与 `Package.resolved` 哈希缓存 `.build`，顺序执行 `swift test`、`BUILD_CONFIG=release CODESIGN_IDENTITY="-" ./scripts/bundle-app.sh` 与 `codesign --verify --deep --strict build/JustHighlights.app`。
  * **Tag 驱动 Draft Release Workflow（`.github/workflows/release.yml`，`f944624`）**：
    * 监听 `push.tags: ['v[0-9]*.[0-9]*.[0-9]*']`，最小权限 `contents: write`，并发不取消；按序执行 `--verify-tag-only`（fail-fast）→ `DEVELOPER_DIR` 与 `.build` 缓存 → `swift test` → `./scripts/package-release.sh` → 使用预装官方 `gh` CLI 创建/更新 Draft Release；
    * 预发布 tag（含 `-`）自动附加 `--prerelease`，结合 `--notes-file` 与 `--generate-notes` 自动输出系统要求、安装步骤、`xattr -cr /Applications/JustHighlights.app` Gatekeeper 提示与 `shasum -a 256 -c SHA256SUMS.txt` 校验指令；支持对已有 Draft Release 幂等执行 `gh release upload --clobber`，对已正式发布的同名 Release 拒绝覆盖并报错，网络/鉴权异常透明中止。
  * **沉淀文档与本地自动化测试套件（`docs/superpowers/`、`scripts/test-release-workflow.sh`）**：
    * 设计规格：`docs/superpowers/specs/2027-01-01-github-workflows-ci-release-design.md`（`377c1d5`）；实现计划：`docs/superpowers/plans/2027-01-01-github-workflows-ci-release.md`（`de280e9`）；
    * 新增 `scripts/test-release-workflow.sh`（8 项自动化测试），覆盖打包脚本全部正/负路径、两个 workflow 的 Ruby `YAML.safe_load` 契约与 `/bin/bash -n` 语法检查，以及直接提取 `release.yml` 真实 `publish-release` 脚本在 mock `gh` 下的全部 5 种发布分支行为验证。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/github-workflows`，分支 `feat/github-workflows`）逐 Task（Task 1 → Task 2 → Task 3）完成 TDD 实现与双独立 Subagent 闭环审查（3 个 Task 均一次 `APPROVED`，0 Critical / 0 Important），全任务完成后经独立最终全局审查 `Ready to merge: Yes`（0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑 `./scripts/test-release-workflow.sh`：**8 / 8 全部通过**；复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**407 / 407 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`JustHighlightsUITests` 232、`AppLocalizationTests` 19），覆盖全部 46 个测试套件。
  * 完成本地端到端 `./scripts/package-release.sh --tag v1.21.1` 真机完整 Release 编译与打包实测，`.dmg`、`.zip` 与 `SHA256SUMS.txt` 全部生成并通过校验。


---

## 品牌更名与全链路切换为 Quietslip（静摘）记录（2027-01-01）

### 变更：将应用由 `JustHighlights`（`com.justhighlights.app`）完整更名为 `Quietslip`（`io.github.czen0002.quietslip`），系统内始终保持英文名，中文文档与宣传配称「静摘」（`9c502ef`、`dad4c8f`、`860f25a`、`db3a60c`）

* **背景与目标**：
  * 结合独立公证分发（官网 / GitHub Releases / Homebrew Cask）定位与撞名调研结果，在公开发布前将应用更名为零竞品冲突、贴合“静默无感捕获 + 卡片摘录”定位的 **Quietslip（静摘）**，并采用反向 GitHub 命名空间 `io.github.czen0002.quietslip` 作为永久 Bundle ID；同时不保留历史 `JustHighlights` 本地目录迁移逻辑，并保持过往 `DEVLOG.md` 与历史 `docs/superpowers/` 文档原貌不变。
* **核心实现**：
  * **Task 1 — SwiftPM 包、模块、存储路径与运行时标识符更名（`9c502ef`）**：
    * `Package.swift` 包名改为 `Quietslip`，产物与目标对应更名为 `QuietslipUI`、`QuietslipApp`、`QuietslipUITests`，并通过 `git mv` 迁移 `Sources/QuietslipUI`、`Sources/QuietslipApp/QuietslipApp.swift` 与 `Tests/QuietslipUITests`（保留完整 git 历史）；
    * `Sources/Storage/DatabaseManager.swift` 默认 SQLite 路径切换为 `~/Library/Application Support/Quietslip/library.sqlite`（无旧目录迁移）；
    * 全面更新 `AppSettings`（`quietslip.settings.*`）、`AppShortcuts`（`quietslip.shortcuts.*` 与临时套件 `io.github.czen0002.quietslip.shortcuts.ephemeral.*`）、`Notification.Name`（`quietslipFlushPendingEdits` / `quietslipToggleSidebar` / `quietslipToggleBoardMode` / `quietslipFocusSearch`）、`MainWindowView` 坐标空间与 `MenuBarView` / `SidebarView` 品牌标题及 35 个测试文件。
  * **Task 2 — App Bundle 身份与三语本地化切换（`dad4c8f`）**：
    * `AppSupport/Info.plist` 更新 `CFBundleDisplayName` / `CFBundleName` 为 `Quietslip`、`CFBundleExecutable` 为 `QuietslipApp`、`CFBundleIdentifier` 为 `io.github.czen0002.quietslip`；
    * 更新 `AppSupport/Localizations/{en,zh-Hans,zh-Hant}.lproj/InfoPlist.strings` 与 `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings` 全部应用名引用为 `Quietslip`，且在 `BundlePackagingTests.swift` 中显式断言 `InfoPlist.strings` 不含 `CFBundleDisplayName`/`CFBundleName` 覆写以锁死系统下始终显示英文 `Quietslip`，并在 `AppLocalizationTests.swift` 新增全表防回归校验测试。
  * **Task 3 — 构建/打包/发布脚本、GitHub Workflows 与 `README.md` 更新（`860f25a`）**：
    * 同步更新 `scripts/bundle-app.sh`、`scripts/generate-app-icon.sh`、`scripts/package-release.sh`、`scripts/test-release-workflow.sh`、`.github/workflows/ci.yml`、`.github/workflows/release.yml` 至 `Quietslip.app`、`QuietslipApp`、`Quietslip_AppLocalization.bundle`、`Quietslip_QuietslipUI.bundle`、`Quietslip-<tag>-macos-arm64.{dmg,zip}` 与 `xattr -cr /Applications/Quietslip.app`；
    * `README.md` 标题更新为 `# Quietslip（静摘）`，同步更新数据库路径、本地 `Quietslip Dev` 自签名证书说明及验收命令。
  * **最终全局审查修复波 — 杜绝增量/CI 缓存旧 `.bundle` 泄漏（`db3a60c`）**：
    * 最终审查发现 `scripts/bundle-app.sh` 此前使用 `"${BIN_DIR}"/*.bundle` 通配符拷贝会把增量或 CI 缓存 `.build` 目录中残留的约 1.5 MB 旧 `JustHighlights_*.bundle` 一并打进 `Quietslip.app`；
    * 将 `scripts/bundle-app.sh` 改为显式 4 项白名单（`Quietslip_AppLocalization.bundle`、`Quietslip_QuietslipUI.bundle`、`KeyboardShortcuts_KeyboardShortcuts.bundle`、`GRDB_GRDB.bundle`），在 `.github/workflows/{ci,release}.yml` 的 `.build` 缓存 `key` 与 `restore-keys` 均纳入 `hashFiles('Package.swift')`，同步补齐 `BundlePackagingTests.swift`、`scripts/test-release-workflow.sh` 回归断言，并将 `scripts/generate-app-icon.sh` 临时探测文件名更新为 `.quietslip-write-probe-$$`。
  * **沉淀文档（`docs/superpowers/`）**：
    * 设计规格：`docs/superpowers/specs/2027-01-01-rename-to-quietslip-design.md`（`ddabedd`）；实现计划：`docs/superpowers/plans/2027-01-01-rename-to-quietslip.md`（`ddabedd`）。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/rename-quietslip`，分支 `feat/rename-quietslip`）逐 Task（Task 1 → Task 2 → Task 3）完成实现与双独立 Subagent 闭环审查（3 个 Task 均一次 `Approved`），全分支最终独立审查检出并修复 1 项打包/缓存资源泄漏问题（`db3a60c`），经独立聚焦复核 `Approved (Ready to merge)` 后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**408 / 408 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 232、`AppLocalizationTests` 20），覆盖全部 46 个测试套件。
  * `main` 主目录复跑 `./scripts/test-release-workflow.sh`：**8 / 8 全部通过**；复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict`，确认 `Contents/Resources/` 仅含 4 个白名单 `.bundle` 且零旧 `JustHighlights_*.bundle` 残留。


---

## 品牌顶部多语言名称与真实应用 Logo 接入记录（2027-01-01）

### 变更：将左侧栏、菜单栏弹窗与首次引导顶部品牌名称改为随语言动态切换（`Quietslip` / `静摘` / `靜摘`），并将占位图标替换为真实应用 Logo（`b401f12`、`639dc44`、`2463694`）

* **背景与目标**：
  * 此前 `SidebarView`（`brandIdentityRow`）、`MenuBarView`（`headerSection`）与 `OnboardingView`（`headerSection`）硬编码英文 `"Quietslip"`（首次引导为 `"欢迎使用 Quietslip"` / `"歡迎使用 Quietslip"`）并渲染绿色圆角矩形配 `highlighter` SF Symbol 占位图标；
  * 目标在保留操作系统级英文身份（`Info.plist` / `InfoPlist.strings`、系统权限引导、状态栏单色 `highlighter` 图标）不变的前提下，使三处应用内品牌顶部随界面语言实时切换为 `Quietslip` / `静摘` / `靜摘`（首次引导标题同步为 `Welcome to Quietslip` / `欢迎使用静摘` / `歡迎使用靜摘`），并统一展示由 `AppSupport/AppIconSource.png` 派生的高清满幅应用 Logo。
* **核心实现**：
  * **Task 1 — 应用内品牌名与首次引导标题本地化（`b401f12`）**：
    * 在 `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings` 中新增 `app.display_name`（`Quietslip` / `静摘` / `靜摘`），并在 `Sources/AppLocalization/L10n.swift` 暴露 `L10n.App.displayName(language:)`；
    * 更新 `zh-Hans` / `zh-Hant` 的 `onboarding.window_title` 为 `"欢迎使用静摘"` / `"歡迎使用靜摘"`（`en` 保持 `"Welcome to Quietslip"`），同步更新 `AppLocalizationTests.swift` 与 `AppLocalizationViewTests.swift`。
  * **Task 2 — 满幅 `BrandLogo.png` 资产生成管道与打包签名前校验（`639dc44`）**：
    * 扩展 `scripts/generate-app-icon.sh` 支持 `--brand-logo-output <path>`，从 `AppSupport/AppIconSource.png` 经 CoreGraphics sRGB 高质量插值直接输出 `256×256` 满幅不透明 PNG 至 `Sources/QuietslipUI/Resources/BrandLogo.png`（`31,169` 字节，无 macOS HIG 透明边距与外投影，确保 `24pt`/`44pt` 小尺寸清晰饱满），并严格隔离显式参数避免互相覆盖默认产物；
    * 在 `scripts/bundle-app.sh` 签名前增加 `Quietslip_QuietslipUI.bundle/Contents/Resources/BrandLogo.png` 存在性校验；在 `Tests/AppLocalizationTests/AppIconPackagingTests.swift` 补齐 4 项资产规格、参数隔离、非法输入拒绝与打包脚本校验测试。
  * **Task 3 — 共享 `SageBrandLogo` 组件与三处顶部视图接入（`2463694`）**：
    * 新增 `Sources/QuietslipUI/Theme/SageBrandLogo.swift`：`SageBrandAssets` 从 `Bundle.module` 单次加载并缓存 `NSImage`；`SageBrandLogo(size:cornerRadius:imageOverride:usesBundledImage:)` 使用 `.interpolation(.high)` 与 `.continuous` 连续圆角裁切渲染并设置 `.accessibilityHidden(true)`，资源缺失时自动回退到等比绿色 `highlighter` 占位；
    * `SidebarView.brandIdentityRow`（`24×24`、`SageRadius.defaultRadius`，保留 `.allowsHitTesting(false)` 标题栏穿透交互）、`MenuBarView.headerSection`（`24×24`、`SageRadius.defaultRadius`）与 `OnboardingView.headerSection`（`44×44`、圆角 `10`）统一接入 `SageBrandLogo` 与本地化品牌文案；
    * 新增 `Tests/QuietslipUITests/BrandHeaderAndLogoTests.swift` 覆盖资源加载、正常/回退渲染、视图树组件校验与三视图三语实时切换，并更新 `SidebarRedesignTests.swift` 与 `SecondaryViewsRedesignTests.swift`。
  * **沉淀文档（`docs/superpowers/`）**：
    * 设计规格：`docs/superpowers/specs/2027-01-01-localized-brand-header-and-logo-design.md`（`2e1afbc`）；实现计划：`docs/superpowers/plans/2027-01-01-localized-brand-header-and-logo.md`（`806348e`）。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/localized-brand-header-and-logo`，分支 `feat/localized-brand-header-and-logo`）逐 Task（Task 1 → Task 2 → Task 3）完成 TDD 实现与双独立 Subagent 闭环审查（3 个 Task 及全分支最终独立审查均一次 `APPROVED`，0 Critical / 0 Important），快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**415 / 415 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 235、`AppLocalizationTests` 24），覆盖全部 47 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict --verbose=2`，确认 `Quietslip_QuietslipUI.bundle/Contents/Resources/BrandLogo.png`（`31,169` 字节）随包落位且签名完整。


---

## 快捷批注与快速编辑高亮窗口拖动修复记录（2027-01-01）

### 修复：恢复快捷批注窗口拖动并将看板快速编辑高亮由附着 `.sheet` 改为独立可拖动子面板（`1001af2`、`e057fad`）

* **问题现象与根因定位**：
  * **快捷批注窗口（`QuickNotePanel`）无法拖动**：为规避 macOS 26/27 标题栏布局循环闪退，此前已将 `QuickNotePanel` 调整为 `styleMask: [.borderless]`；直接承载 `NSHostingView` 时，`NSHostingView` 重写 `mouseDown(with:)` 并挂载 `FocusTapGestureRecognizer`，导致被动属性 `isMovableByWindowBackground = true` 无法触发拖动，且顶栏/底栏缺少显式 `window.performDrag(with:)` 拖拽层。
  * **快速编辑高亮窗口（`QuickEditHighlightSheet`）无法拖动**：`BoardGridView` 通过 SwiftUI `.sheet(item:)` 呈现编辑窗，macOS 底层创建的是绑定在父窗口上的 `SheetPresentationWindow`（`isSheet = true`、`styleMask = [.titled, .docModalWindow]`、`NSTitlebarContainerView` 高度 `0pt`、`isMovableByWindowBackground = false`），无法脱离主窗口独立移动。
* **核心实现**：
  * **复用并扩展拖拽层（`Sources/QuietslipUI/Views/WindowTitlebarInteractionView.swift`）**：为 `WindowTitlebarInteractionNSView` / `WindowTitlebarInteractionView` 新增 `allowsDoubleClickAction: Bool = true`（主窗口保持默认 `true` 不变；弹窗传 `false` 禁用双击缩放/最小化，并允许 `clickCount == 2` 快速连点后直接起拖）。
  * **快捷批注窗口显式拖拽（`Sources/QuietslipUI/Panels/QuickNotePanelController.swift`）**：在 `QuickNoteContentView.headerSection`（图标与标题设 `.allowsHitTesting(false)` 透传）和 `footerSection` 空白背景挂载 `WindowTitlebarInteractionView(allowsDoubleClickAction: false)`，保留 `.borderless`、零安全区、动态展开/收起锚点及全部快捷键与中文输入法 `Esc` 守卫。
  * **快速编辑高亮独立子面板（`Sources/QuietslipUI/Panels/QuickEditPanelController.swift`、`QuickEditHighlightSheet.swift`、`BoardGridView.swift`、`MainWindowView.swift`）**：
    * 新增 `QuickEditPanelController`（`.borderless` `NSPanel`、`level = .normal`、`hidesOnDeactivate = false`、圆角描边阴影、两阶段 `NSHostingView` 尺寸测量规避 macOS 26/27 布局循环、通过 `parentWindow.addChildWindow(..., ordered: .above)` 挂载并监听父窗口 `willCloseNotification` 自动关闭解绑）；
    * 为 `QuickEditHighlightSheet` 顶栏/底栏挂载 `WindowTitlebarInteractionView(allowsDoubleClickAction: false)`，新增可选 `onDismiss` 回调与内部 `.enablesCancelKeyboardShortcut(_:)` 修饰符（交由 `QuickEditPanel` 统一执行带中文输入法 `hasMarkedText()` 守卫的 `Esc` 取消，同时保留 `QuickEditSaveShortcutMonitor` 实时保存快捷键与既有 `.sheet` 调用兼容）；
    * `BoardGridView` 移除 `.sheet(item:)`，改用共享 `WindowAccessorView` 与 `QuickEditPanelController` 同步打开、切卡切换、复点重新聚焦、删卡关闭与离开看板清理。
  * **回归测试（`Tests/QuietslipUITests/DraggableQuickPanelsTests.swift`）**：新增 10 项 TDD 回归测试，覆盖 `allowsDoubleClickAction: false`、两弹窗顶/底栏命中与 `performDrag`、子窗口附着/解绑、父窗口关闭联动、切卡不误清状态、实时 `.quickSave` 快捷键与输入法 `Esc` 响应链守卫。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-draggable-quick-panels`，分支 `fix/draggable-quick-panels`）完成 TDD 实现与双独立 Subagent 闭环审查（首轮 Reviewer 检出主窗口关闭未联动解绑、`.cancelAction` 与 IME 守卫冲突及 `hidesOnDeactivate` 3 项重要问题与测试缺口，回原 Implementer 修复补测后复核 `APPROVE`，0 Critical / 0 Important / 0 Minor），经本机真机实测通过后快进合入 `main` 并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test -Xswiftc -strict-concurrency=complete --no-parallel`：**425 / 425 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 245、`AppLocalizationTests` 24），覆盖全部 48 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict --verbose=2`。


---

## 应用领域词汇表建立与全量文案统一记录（2027-01-01）

### 变更：建立根目录 `GLOSSARY.md` 并统一三语文案、系统权限说明、测试断言与 `README.md`（`06b150d`、`3b4304e`、`1ad7972`、`cfeda6a`、`9a26f64`）

* **背景与目标**：
  * 更名为 **Quietslip（静摘）** 后，应用内存在多处术语漂移（如整条记录混用「高亮 / 摘录 / 卡片」与 `Highlight / Quote / Card`，引用原文混用「正文 / 內文 / 捕获摘录 / `Captured Passage` / `Text`」，用户评论在英文混用 `Note / Annotation`，窗口与集合混用「主窗口 / 资料库」，视图模式混用「看板视图 / 聚焦看板 / 列表模式」，设置混用「偏好设置 / 设置 / `Preferences` / `Settings`」，引导文案中夹杂英文 `Toast` 及「试抓 / 抓取」等）；
  * 通过领域建模先确立唯一权威词汇表 `GLOSSARY.md`，并在严格不改动内部 Swift 类型名（如 `Highlight`、`L10n` 方法与 key）及 SQLite 表结构的前提下，统一全部用户可见文案、权限描述、文档与测试断言。
* **核心实现**：
  * **领域词汇表与计划文档（`06b150d`）**：
    * 新增根目录 `GLOSSARY.md`（17 项核心与界面术语规范：`Slip / 摘录 / 摘錄`、`Quote / 原文`、`Note / 批注 / 批註`、`Noted & Unnoted / 已批注 & 未批注`、`Source / 来源 / 來源`、`Tag / 标签 / 標籤`、`Capture / 捕获 / 擷取`、`Quick Save / 静默快存`、`Capture with Note / 捕获并批注`、`Quietslip` 品牌展示分层规则、`Library / 资料库` 与 `Main Window / 主窗口` 职责分工、`List View / 列表视图` & `Board View / 看板视图`、`Sidebar / 侧边栏` & `Inspector / 详情栏`、`Settings / 设置 / 設定`、`Toast / 轻提示 / 輕提示`）及实现计划 `docs/superpowers/plans/2027-01-01-unify-glossary.md`。
  * **Task 1 — 三语 `Localizable.strings` 全量统一与自动化合规守护测试（`3b4304e`）**：
    * 同步更新 `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings` 全部 299 个 key，保持 key 集合与 `printf`/位置占位符 100% 一致，简体统一使用量词 `条`、繁体统一使用量词 `則`；
    * 在 `Tests/AppLocalizationTests/AppLocalizationTests.swift` 更新文案抽查断言并新增零豁免全表守护测试 `allLocalizationTablesComplyWithGlossary()`，自动拦截旧术语回流。
  * **Task 2 — 下游测试断言对齐（`1ad7972`）**：
    * 同步更新 `Tests/StorageTests/`（`StorageLocalizationTests`、`StorageSearchTests`、`StorageLocalFileTrackingTests`）与 `Tests/QuietslipUITests/`（`AppLocalizationViewTests`、`LibraryViewModelAndBoardTests`、`PDFFileTrackingUITests`、`SageShortcutRecorderTests`）共 7 个测试文件的预期文案，并在 `AppLocalizationViewTests` 补齐旧术语反向断言。
  * **Task 3 — 系统权限文案、`README.md` 与应用打包对齐（`cfeda6a`）**：
    * 统一 `AppSupport/Info.plist` 与 `AppSupport/Localizations/{en,zh-Hans,zh-Hant}.lproj/InfoPlist.strings` 中的 `NSAppleEventsUsageDescription`（`reading slips` / `阅读摘录` / `閱讀摘錄`），保持 `CFBundleDisplayName` / `CFBundleName` 为 `Quietslip` 不变，同步更新 `BundlePackagingTests.swift` 与 `README.md`。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/unify-glossary`，分支 `feat/unify-glossary`）逐 Task（Task 1 → Task 2 → Task 3）完成 TDD 实现与双独立 Subagent 闭环审查（3 个 Task 均一次 `Approved`），并通过独立高能力模型全分支端到端最终审查（`Ready to merge`，0 Critical / 0 Important），无冲突合入 `main`（`9a26f64`）并清理临时 worktree 与分支。
  * `main` 主目录合入后复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**426 / 426 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 245、`AppLocalizationTests` 25），覆盖全部 48 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict --verbose=2`。


---

## 欢迎窗口头部精简与语言选择器修复记录（2027-01-01）

### 修复：移除欢迎窗口多余副标题并将被系统剥离样式的语言菜单替换为 Sage Archive 描边下拉按钮（`88d76d7`）

* **问题现象与根因定位**：
  * **欢迎窗口副标题多余**：`OnboardingView.headerSection` 在标题下方渲染了 `L10n.Onboarding.subtitle`，与紧随其后的两步步骤条信息重复，并将头部撑成 `alignment: .top` 的双行结构。
  * **语言选择器不明显**：原 `languageSwitcherMenu` 在 `Menu { ... } label: { ... }` 内编写了白底卡片、描边、内边距与 `chevron.up.chevron.down` 箭头，但搭配 `.menuStyle(.borderlessButton)` 与 `.menuIndicator(.hidden)` 后，macOS SwiftUI 底层将其桥接为无边框 `NSPopUpButton`（`isBordered=false`、`arrowPosition=0`），只提取第一个图标 `globe` 与文字，丢弃了背景、边框、内边距与下拉箭头，实际仅渲染出约 `15pt` 高的裸文本。
* **核心实现**：
  * **头部精简与居中对齐（`Sources/QuietslipUI/Views/OnboardingView.swift`、`Sources/AppLocalization/L10n.swift` 及三语 `Localizable.strings`）**：移除 `headerSection` 中的副标题渲染并将头部 `HStack` 改为 `alignment: .center` 单行居中（保持 `44pt` `SageBrandLogo` 与 `576×520` 窗口尺寸），同步清理不再使用的 `L10n.Onboarding.subtitle` 与三语 `onboarding.subtitle` 文案。
  * **方案 A 描边下拉按钮 + 原生 `NSMenu`（`Sources/QuietslipUI/Views/OnboardingView.swift`）**：替换为自定义 `.plain` SwiftUI 按钮，展示森林绿 `globe` 图标 + 当前语言名称（`.labelMd`）+ 显式 `chevron.up.chevron.down` 下拉箭头，配白底（`surfaceContainerLowest`）、描边（`outlineVariant`）、悬停态（`surfaceContainer` / `outline`）与微投影；底层挂载无拦截、无重复辅助功能节点的被动 `OnboardingLanguageMenuAnchorNSView`（`hitTest -> nil`、`isAccessibilityElement -> false`），点击时按坐标系方向在按钮正下方 `4pt` 弹出原生 `NSMenu`（带当前选中项勾选并实时更新 `settings.languagePreference`）。
  * **回归测试（`AppLocalizationTests.swift`、`SecondaryViewsRedesignTests.swift`、`AppLocalizationViewTests.swift`）**：补齐三语 `onboarding.subtitle` 移除校验、无裸 `NSPopUpButton` 且按钮高度 `≥ 24pt` 且在 `576×520` 边界内无裁切（覆盖 Step 1 最宽英文标签 `"Follow System"` 与 Step 2 三语布局）、锚点被动命中与坐标方向校验、以及原生 `NSMenu` 菜单项/勾选态/实时切换回归测试。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-onboarding-header-language`，分支 `fix/onboarding-header-language`）完成 TDD 实现与双独立 Subagent 闭环审查（独立 Reviewer 一次 `APPROVED`，0 Critical / 0 Important），快进合入 `main`（`88d76d7`）并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**428 / 428 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 35、`CaptureCoordinatorTests` 46、`QuietslipUITests` 246、`AppLocalizationTests` 26），覆盖全部 48 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并完成签名与资源校验。


---

## 设置窗口头部精简与标题栏深浅色/失焦融色修复记录（2027-01-02）

### 修复：移除设置窗口多余副标题与系统标题栏文字，并修复失焦与暗黑模式下标题栏不透明问题（`2a32117`、`86c0d5b`、`99b1d0a`、`651428f`、`e42d18a`）

* **问题现象与根因定位**：
  * **头部副标题多余**：`SettingsView.headerSection` 在主标题（`设置` / `Settings` / `設定`）下方额外渲染了 `L10n.Settings.headerSubtitle`（`Quietslip · 设置` / `Quietslip · Settings` / `Quietslip · 設定`），与主标题及窗口上下文重复。
  * **系统标题栏文字冗余**：SwiftUI `Settings` 场景默认显示窗口标题（红黄绿三键右侧的「Quietslip 设置」），与下方 `SettingsView` 自带的 `[⚙️] 设置` 头部重复。
  * **失焦变不透明且暗黑模式未融色**：通过实测 SwiftUI `Settings` 窗口与 KVO 调用栈定位到，SwiftUI 内置的 `BarAppearanceBridge.updateWindowToolbarAppearance(...)` 在应用失焦切换至其他应用或切换亮/暗外观时，会主动将 `window.titlebarAppearsTransparent` 重置回 `false`（并可能重置 `titleVisibility` / `titlebarSeparatorStyle`）；同时 `Settings` 窗口默认启用 `.fullSizeContentView`，此前 `headerSection` 未向上延伸至顶部安全区。
* **核心实现**：
  * **头部精简与死键清理（`2a32117`）**：在 `Sources/QuietslipUI/Views/SettingsView.swift` 移除 `headerSubtitle` 文本及多余 `VStack`（保持 `600×580` 窗口尺寸与 `32×32` 齿轮图标居中对齐，保留快捷键分组说明）；同步移除 `Sources/AppLocalization/L10n.swift` 中的 `L10n.Settings.headerSubtitle` 与三语 `Localizable.strings` 的 `settings.header.subtitle` 键。
  * **隐藏标题栏文字与深浅色/失焦融色（`86c0d5b`、`99b1d0a`、`651428f`）**：
    * 在 `SettingsView` 根容器声明 `.toolbarBackground(.hidden, for: .windowToolbar)`，让 SwiftUI `BarAppearanceBridge` 自身保持标题栏透明无分隔线；
    * 将 `headerSection` 上边距收紧为 `SageSpacing.gutterXS`（`4pt`，下边距保持 `16pt`），背景改为 `.background(SageColors.surfaceContainerLow, ignoresSafeAreaEdges: .top)`，在亮/暗模式下无缝铺满顶部安全区；
    * 升级 `SettingsHostWindowBox`，对宿主 `NSWindow` 的 `titleVisibility`、`titlebarAppearsTransparent`、`titlebarSeparatorStyle` 挂载 KVO 监听（兼容 ObjC 枚举 `change.newValue == nil` 兜底，通过 `RunLoop.main.perform(inModes: [.common])` 合并重设避免 KVO 重入，并在 `attach(to: nil)` 时完整清理观察者与调度标志），同时保留 `window.title` 供系统窗口菜单与辅助功能识别。
  * **回归测试（`SecondaryViewsRedesignTests.swift`、`AppLocalizationTests.swift`）**：覆盖三语无副标题断言、`.titled` 与 `.fullSizeContentView` 两种宿主窗口的逐项及批量失焦 KVO 自动恢复校验，以及亮/暗模式下 `NSThemeFrame` 标题栏与头部 sRGB 像素一致性校验。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-settings-header-subtitle`，分支 `fix/settings-header-subtitle`）完成三轮 TDD 实现与独立 Reviewer 审查复核（终审 `APPROVED`，0 Critical / 0 Important / 0 Minor），经真机实测浅色、暗黑与切至其他应用失焦状态均通过后合入 `main`（`e42d18a`）并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**429 / 429 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 247、`AppLocalizationTests` 26），覆盖全部 48 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict --verbose=2`。


---

## 欢迎窗口标题栏去重与浅/深色透明融色修复记录（2027-01-02）

### 修复：隐藏欢迎窗口系统标题栏多余标题并将标题栏改为随浅/深色主题无缝透明融色（`eeb1c96`）

* **问题现象与根因定位**：
  * **标题栏文字重复**：`AppState.presentOnboarding()` 创建及复用 `onboardingWindow` 时保留了系统默认的 `titleVisibility = .visible`，在红灯关闭按钮右侧重复显示「欢迎使用静摘 / Welcome to Quietslip / 歡迎使用靜摘」，与下方 `OnboardingView.headerSection` 主标题重复。
  * **标题栏未透明且深浅色存在色差**：`onboardingWindow` 此前未启用 `titlebarAppearsTransparent = true` 与 `titlebarSeparatorStyle = .none`，且 `backgroundColor` 设为 `SageNSColors.surface`（浅色 `#F9FAF6` / 深色 `#111412`），与顶部 `headerSection` 使用的 `SageColors.surfaceContainerLow`（浅色 `#F3F4F0` / 深色 `#1A1C1A`）不一致，导致标题栏区域与头部在浅色和深色模式下均出现明显色差。
* **核心实现**：
  * **窗口与头部统一配置（`Sources/QuietslipUI/Views/OnboardingView.swift`、`Sources/QuietslipUI/AppState.swift`）**：
    * 新增 `@MainActor internal static func configureHostWindow(_ window: NSWindow)`，幂等设置 `titleVisibility = .hidden`、`titlebarAppearsTransparent = true`、`titlebarSeparatorStyle = .none` 与自适应 `backgroundColor = SageNSColors.surfaceContainerLow`（保留 `window.title` 供系统窗口菜单与辅助功能识别），并在 `AppState.presentOnboarding()` 的首次创建与复用分支统一调用；
    * 在 `OnboardingView` 声明 `.toolbarBackground(.hidden, for: .windowToolbar)`，将 `headerSection` 顶部内边距收紧为 `SageSpacing.gutterXS`（下边距保持 `SageSpacing.gutterMD`），背景改为 `.background(SageColors.surfaceContainerLow, ignoresSafeAreaEdges: .top)`；
    * 挂载被动不拦截点击与辅助功能的 `OnboardingWindowAccessor` / `OnboardingHostWindowBox`（`hitTest -> nil`、`isAccessibilityElement -> false`），对 `titleVisibility`、`titlebarAppearsTransparent`、`titlebarSeparatorStyle` 建立 KVO 防漂移自动恢复与 `didBecomeKeyNotification` 幂等校准，窗口移除时完整清理观察者。
  * **回归测试（`Tests/QuietslipUITests/SecondaryViewsRedesignTests.swift`）**：覆盖 `AppState.presentOnboarding()` 首开/复用/三语切换、直挂 `[.titled, .closable]` 与 `[.titled, .closable, .fullSizeContentView]` 两种宿主窗口的逐项与组合 KVO 防漂移及解绑校验，以及浅色（`.aqua`）与深色（`.darkAqua`）模式下 `NSThemeFrame` 标题栏与头部像素连续性校验（`maxDiff <= 0.01`）。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-onboarding-transparent-titlebar`，分支 `fix/onboarding-transparent-titlebar`）完成 TDD 实现与独立 Reviewer 闭环审查（一次 `APPROVED`，0 Critical / 0 Important），经真机实测浅色与深色模式均通过后快进合入 `main`（`eeb1c96`）并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**430 / 430 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 35、`CaptureCoordinatorTests` 46、`QuietslipUITests` 248、`AppLocalizationTests` 26），覆盖全部 48 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并完成签名与资源校验。


---

## 快捷批注窗口布局重构与只读字段收口记录（2027-01-02）

### 增强：快捷批注窗口对齐快速编辑尺寸、来源标题与原文统一只读视觉、补齐标签标题并按 5:3:2 分配三区高度（`a867eb3`、`f6c93d0`、`97c5454`、`28f7b14`）

* **设计目标与规格文档**：
  * 设计文档：`docs/superpowers/specs/2027-01-02-quick-note-layout-redesign-design.md`
  * 实施计划：`docs/superpowers/plans/2027-01-02-quick-note-layout-redesign.md`
  * 将快捷批注浮窗（`QuickNotePanelController`）的宽度与屏幕边距钳制规则对齐快速编辑摘录浮窗（`QuickEditPanelController`），把来源标题改为只读并停止快捷批注侧来源重命名；将原文区标题移到框外、移除「展开全文 / 收起」折叠态并改为与来源标题一致的只读浅灰底滚动框；为标签区补齐「标签」标题与内部滚动；按 `5 : 3 : 2` 严格分配原文、批注、标签三区高度。
* **分任务实现摘要**：
  * **Task 1 — 来源标题只读与保存链路收口（`a867eb3`）**：
    * 将 `QuickNoteDraft.sourceTitle` 改为不可变 `let`（移除 `originalSourceTitle` 与 `FocusField.sourceTitle`），`sourceTitleSection` 改为单行尾部截断只读展示（`SageColors.surfaceContainerLow` + `1pt` `SageColors.outlineVariant` 边框），`onSave` 回调收口为 `(note, tags, mode)`；
    * 在 `Sources/QuietslipUI/AppState.swift` 移除 `saveQuickNote` 的 `renameSource` 分支并在 `commitPendingQuickNote` 中固定传递 `didEditSourceTitle: false`（保持 `CaptureCoordinator.commitPendingCapture` 公共接口不变）；同步更新 5 个测试文件并新增无输入框、140 字符长标题不撑宽以及保存不触发 `renameSource` 的回归测试。
  * **Task 2 — 560pt 尺寸对齐、只读原文滚动框、标签标题与 5:3:2 比例布局（`f6c93d0`）**：
    * 将 `QuickNotePanelController.panelWidth` 调整为 `560pt` 并对齐 `QuickEditPanelController.clampedPanelFrame` 边距钳制策略（移除旧版 `420–580pt` 硬限与 `QuickNoteHeightReporterLayout` / `QuickNoteHeightTracker` 动态改高循环）；
    * 移除 `isQuoteExpanded` 及「展开全文 / 收起」切换按钮，将「原文」`SageSectionHeader` 移到容器外上方，内部采用 `ScrollView(.vertical, showsIndicators: true)` 展示保留段落换行的完整只读原文（`SageColors.surfaceContainerLow` 浅灰底与来源标题一致，区别于白底 `SageColors.surfaceContainerLowest` 可编辑批注框，并保留 `SageTextStyle.quoteMd.cjkTopOverflowInset` 中文首行防裁切）；
    * 在 `tagsSection` 顶部添加 `SageSectionHeader(L10n.Inspector.tagsTitle)` 并包裹内部垂直 `ScrollView`，通过 `QuickNoteProportionalSectionsLayout`（基线总高 `400pt` → `200 : 120 : 80`，小屏钳制时等比缩放）保证常规屏与 `460pt` 小屏下原文 / 批注 / 标签严格保持 `5 : 3 : 2` 高度比例；更新并扩充 `FloatingPanelsRedesignTests.swift` 与 `CJKQuoteTopClippingTests.swift`。
  * **Task 3 — 清理废弃快捷批注文案键与本地化测试（`97c5454`）**：
    * 移除不再使用的 `L10n.QuickNote.sourceTitlePlaceholder`、`quoteShowFull`、`quoteCollapse` 及三语 `Localizable.strings` 对应键（`quick_note.source_title_placeholder`、`quick_note.quote.show_full`、`quick_note.quote.collapse`），并在 `AppLocalizationTests.swift` 新增三语缺失回归测试 `removedQuickNoteLegacyKeysAreAbsentFromAllTables`。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/quick-note-layout-redesign`，分支 `feat/quick-note-layout-redesign`）逐 Task（Task 1 → Task 2 → Task 3）完成 TDD 实现与双独立 Subagent 闭环审查（3 个 Task 均一次 `Approved`），并通过独立高能力模型全分支端到端最终审查（`Ready to merge: Yes`，0 Critical / 0 Important），无冲突合入 `main`（`28f7b14`）并清理临时 worktree 与分支。
  * `main` 主目录合入后复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**430 / 430 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 247、`AppLocalizationTests` 27），覆盖全部 48 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict --verbose=2`。


---

## 全部摘录列表右键高亮框移除、取消选择增强与分栏跳宽修复记录（2027-01-02）

### 修复：迁移中栏列表为 `ScrollView` + `LazyVStack` 消除右键长方形高亮框，补齐 `Esc`/空白区取消选择，并修复切换详情态导致中栏跳宽（`27b8a5c`、`0124c66`、`bb9043e`、`90b33c4`、`02edc55`、`eb73970`）

* **问题现象与根因定位**：
  * **中栏右键出现长方形高亮框**：`HighlightListView.streamListView` 原先基于 SwiftUI `List`（底层 `SwiftUIOutlineListView` / `NSTableView`）。虽然 `selectionHighlightStyle = .none` 关闭了左键选中底色，但 AppKit 在右键弹出菜单时会动态插入私有覆盖视图 `NSMenuHighlightView`，绕过 `selectionHighlightStyle` 沿整行外框（含 `listRowInsets` 外留白）绘制一圈长方形高亮框，且公开 `NSTableView` API 无关闭项。
  * **调窄中栏后点击摘录导致中栏突然变宽**：`HighlightInspectorView.body` 根部此前使用透明容器 `Group` 包裹空选 / 单选 / 多选三态分支，SwiftUI 将条件分支身份直接透传给外层 `HSplitView`；当用户调窄中栏后触发三态切换时，`HSplitView` 销毁并重建右栏 `_NSSplitViewItemViewWrapper`，将其 `NSSplitView.PreferredSize.1` / `FallbackSize.1` 重置为 `100pt`，随后约束求解将右栏压回 `420pt` 最小宽度并将剩余宽度回流给中栏，造成中栏瞬间跳宽。
* **核心实现**：
  * **迁移中栏为 `ScrollView` + `LazyVStack`（`27b8a5c`、`0124c66`）**：
    * 在 `Sources/QuietslipUI/Views/HighlightListView.swift` 用 `ScrollViewReader` + `ScrollView` + `LazyVStack(spacing: 12)`（`16pt` 内边距）替换 `List`，彻底移除 `NSTableView`、`NSMenuHighlightView` 以及 `HighlightListRowHeightRefresher` / `HighlightListRowHeightHelper`；
    * 新增纯函数 `HighlightListInteractionResolver`，完整保留单击、`⌘`-多选、`⇧`-连选、`⌘+⇧`-并选、键盘 `↑`/`↓`（含 `.repeat` 长按连滚、放行 `⌘`/`⌥`/`⌃` 组合键与 `⇧` 扩选）、焦点隔离的 `⌘A` 全选及单卡/多选右键菜单语义，启用 `.focusEffectDisabled()` 与 `.isSelected` 无障碍特征，并将测试用 `HighlightListCardFramesKey` 收敛至内部 `\.reportHighlightListCardFrames` 开关（生产默认关闭，零 `GeometryReader` 滚动开销）。
  * **补齐 `Esc` 与空白区域取消选择（`bb9043e`、`90b33c4`）**：
    * 在 `HighlightListInteractionResolver` 新增 `.clearSelection`（`Esc` 仅在列表聚焦、非文本输入、有选中项、`.down` 且无修饰键时触发）与 `nextSelectionForEmptyAreaClick`；
    * 通过挂载在列表 `NSClipView` 上的离散主键手势识别器 `HighlightListClickGestureRecognizer`（保持 `.possible` 状态机、排除 `> 6pt` 拖拽、`NSScroller`、右键与 `Control + 左键`）配合被动 `HighlightListCardClickTargetView` 标记，实现卡片点击与空白区域（卡片下方空白、外围 `16pt` 留白、卡片间 `12pt` 缝隙）点击互斥，无修饰键点击空白区清空选中、按住 `⌘`/`⇧` 保留选中。
  * **稳定右栏 `HSplitView` 分栏项身份（`02edc55`）**：
    * 将 `Sources/QuietslipUI/Views/HighlightInspectorView.swift` 根部透明 `Group` 替换为具象容器 `ZStack`，跨空选 / 单选 / 多选切换时稳定复用同一右栏分栏容器与宽度约束，彻底消除中栏跳宽。
  * **回归测试（`HighlightListSelectionStyleTests.swift`、`HighlightListRowHeightTests.swift`、`ListSplitViewAndInspectorLayoutTests.swift`、`MainWindowLayoutAlignmentTests.swift`）**：
    * 补齐浅/深色零 `NSTableView`/零 `NSMenuHighlightView` 与实时 `NSMenu`（含 `Merge Selected` 启用态）及外留白像素校验、真实宿主窗口空白区/卡片/`Control + 左键`/超 `6pt` 拖拽点击测试、选区与键盘纯函数全分支测试、前插动态卡片无重叠与生产态零坐标上报测试，以及调窄中栏后 5 次详情三态切换与窗口微调的分栏身份/宽度守护测试。
* **审查与验证状态**：
  * 按项目轻量 Bug 修复流程在独立 worktree（`.worktrees/fix-highlight-list-context-menu-ring`，分支 `fix/highlight-list-context-menu-ring`）完成多轮 TDD 实现与独立 Reviewer 审查复核（三轮关键审查与终审均 `APPROVED`，0 Critical / 0 Important / 0 Minor），经真机实测全部通过后无冲突合入 `main`（`eb73970`）并清理临时 worktree 与分支。
  * `main` 主目录复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test -Xswiftc -strict-concurrency=complete --no-parallel`：**441 / 441 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 258、`AppLocalizationTests` 27），覆盖全部 48 个测试套件，项目源码 0 编译警告。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict --verbose=2`。


---

## 快速编辑摘录窗口布局对齐快捷批注记录（2027-01-02）

### 增强：快速编辑摘录窗口来源标题移入只读正文区、移除批注可选提示、胶囊标签框与 5:3:2 比例布局对齐快捷批注（`14132cc`、`d8cd6fd`、`f674159`）

* **设计目标与规格文档**：
  * 设计文档：`docs/superpowers/specs/2027-01-02-quick-edit-layout-alignment-design.md`
  * 实施计划：`docs/superpowers/plans/2027-01-02-quick-edit-layout-alignment.md`
  * 将快速编辑摘录浮窗（`QuickEditHighlightSheet` + `QuickEditPanelController`）的视觉排布、头部/底部 chrome、标签输入风格与三区垂直比例与刚重构好的快捷批注浮窗（`QuickNoteContentView` / `QuickNotePanelController`）全面对齐，仅保留“原文可编辑”这一行为差异。
* **分任务实现摘要**：
  * **Task 1 — 布局、胶囊标签框、5:3:2 比例与单次同步定高对齐（`14132cc`）**：
    * **Header 与只读来源标题**：将 `QuickEditHighlightSheet.headerSection` 精简为与快捷批注一致的 `28×28` `square.and.pencil` 图标 + 单行标题（`gutterMD` 垂直内边距，保留窗口拖拽与无关闭按钮）；将原先的来源标题副标题移至正文顶部独立 `sourceTitleSection`，采用只读浅灰底（`SageColors.surfaceContainerLow` + `1pt` `SageColors.outlineVariant` 边框、来源图标 + 单行尾部截断文本），不可编辑。
    * **批注区与标签区对齐**：移除 `noteSection` 标题右侧「可选 / Optional / 選填」提示；将 `tagsSection` 替换为垂直 `ScrollView` 包裹的流式标签芯片 + 行内胶囊 `TextField`（复用 `L10n.QuickNote.tagsPlaceholder`）与推荐标签行，标签溢出时内部滚动不再撑高窗口。
    * **严格 `5 : 3 : 2` 比例与可编辑原文保留**：直接复用 `QuickNoteProportionalSectionsLayout` 与 `QuickNoteLayoutMetrics`（`400pt` 基线高度，`5 : 3 : 2` 分配原文 / 批注 / 标签）；原文区保留白底可编辑 `TextEditor`（`SageColors.surfaceContainerLowest`、`.quoteMd`、`SageTextStyle.quoteMd.cjkTopOverflowInset` 防中文首行裁切、空原文保存守卫）；Footer 对齐为左「取消」、右「保存更改」（`gutterMD` 垂直内边距）。
    * **同步定高清理**：在 `QuickEditHighlightSheet` 与 `QuickEditPanelController` 中移除旧版 `QuickEditHeightReporterLayout`、`QuickEditHeightTracker`、`onPreferredHeightChange`、`presentationToken` 与 `resizePanel`，改为单次同步 `fittingSize` + `clampedPanelFrame` 定高，彻底消除输入标签时的窗口高度跳动（保留子窗口挂载、`QuickEditSaveShortcutMonitor` 与 IME `Esc` 防误关守卫）。
    * **UI 与布局测试**：更新并扩充 `BoardAndQuickEditViewTests.swift` 与 `DraggableQuickPanelsTests.swift`，覆盖标准/小屏（`460pt`）下 `5 : 3 : 2` 比例与垂直顺序、只读来源标题与 140 字符长标题截断、白底/浅灰底层级、精确可编辑控件数量（`2` 个 `NSTextView` + `1` 个标签 `NSTextField`）、左右 Footer 拖拽间隙及多标签溢出稳高校验；`CJKQuoteTopClippingTests` 与 `DynamicPanelShortcutsTests` 全量通过。
  * **Task 2 — 清理废弃本地化键值与同步测试（`d8cd6fd`）**：
    * 从 `Sources/AppLocalization/L10n.swift` 移除 `L10n.QuickEdit.noteOptional` 与 `L10n.QuickEdit.tagsPlaceholder`，并同步删除三语 `Localizable.strings`（`en`、`zh-Hans`、`zh-Hant`）中的 `quick_edit.note.optional` 与 `quick_edit.tags.placeholder`；在 `Tests/AppLocalizationTests/AppLocalizationTests.swift` 新增 `removedQuickEditLegacyKeysAreAbsentFromAllTables` 三语缺失回归测试。
* **审查与验证状态**：
  * 按项目严格串行规范在独立 worktree（`.worktrees/quick-edit-layout-alignment`，分支 `feat/quick-edit-layout-alignment`）逐 Task（Task 1 → Task 2）完成 TDD 实现与双独立 Subagent 闭环审查（2 个 Task 均一次 `Approved`），并通过独立高能力模型全分支端到端最终审查（`Ready to merge: Yes`，0 Critical / 0 Important），无冲突合入 `main`（`f674159`）并清理临时 worktree 与功能分支。
  * `main` 主目录合入后复跑全量 `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`：**443 / 443 全部通过**（`CoreModelTests` 20、`StorageTests` 55、`CaptureEngineTests` 46、`CaptureCoordinatorTests` 35、`QuietslipUITests` 259、`AppLocalizationTests` 28），覆盖全部 48 个测试套件。
  * `main` 主目录复跑 `./scripts/bundle-app.sh` 重建 `build/Quietslip.app` 并通过 `codesign --verify --deep --strict --verbose=2`。
