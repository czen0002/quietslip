# JustHighlights 可自定义快捷键与冲突检测设计规格

- **日期**：2026-12-25
- **状态**：已确认设计，待用户规格复核
- **目标范围**：
  1. 开放应用内全部 **8 项非系统标准快捷键** 的自定义、清空（禁用）与一键恢复默认；
  2. 提供统一的冲突检测引擎（实时扫描 + 录制拦截），覆盖**本机 macOS 系统快捷键**、**应用内 8 项互撞**及**主菜单保留系统键**；
  3. 全应用菜单命令、浮窗按键拦截与所有界面提示角标/Tooltip 实时响应自定义变更，覆盖 `en` / `zh-Hans` / `zh-Hant` 三语。

---

## 1. 背景与目标

### 1.1 冲突审计结论

对 JustHighlights 现有快捷键按作用域与冲突风险排查结果如下：

| 快捷键 | 作用域 | 功能 | 潜在冲突来源 | 现状 |
| --- | --- | --- | --- | --- |
| `⌥⇧H` | 全局 | 静默快存 | 全局拦截前台应用；US 键盘默认输入 `Ó`；编辑器插件、设计软件、窗口管理工具常占 `⌥⇧` | 已支持自定义，但缺应用内互撞检测与状态提示 |
| `⌥⇧N` | 全局 | 捕获并批注 | 全局拦截前台应用；US 键盘默认死键 `˜`；笔记/待办应用全局快速新建 | 已支持自定义，但缺应用内互撞检测与状态提示 |
| `⌘⌥S`（本次默认调整为 `⌘1`） | 应用内 | 显示 / 隐藏侧边栏 | 原 `⌘⌥S` 易被截图/划词/启动器等全局热键抢占，且与编辑器「全部保存」冲突；改为默认 `⌘1` 与 `⌘0`（主窗口）、`⌘2`（看板）形成连续数字序列 | 硬编码，不可自定义 |
| `⌘0` | 应用内 | 打开主窗口 | 与窗口管理/启动器工具或「重置缩放 100%」习惯冲突 | 硬编码，不可自定义 |
| `⌘2` | 应用内 | 切换列表 / 聚焦看板 | 易被全局工作区/窗口切换热键或标签页切换习惯冲突 | 硬编码，不可自定义 |
| `⇧⌘↩` | 浮窗内 | 快速批注：保存并查看 | 浮窗位于其他应用之上，易与全局效率工具或输入法扩展冲突 | 硬编码，不可自定义 |
| `⌘F` | 应用内 | 聚焦主窗口搜索框 | 偶发与全局搜索工具冲突，或在编辑区截获原生查找 | 硬编码，不可自定义 |
| `⌘↩` | 弹窗 / 浮窗 | 快速批注 / 快速编辑：保存 | 偶发与部分输入法或全局 AI 快捷工具冲突 | 硬编码，不可自定义 |

### 1.2 核心目标

1. **严格的作用域隔离（严防全局劫持）**：
   - 项目 vendored 的 `Packages/KeyboardShortcuts` 在调用 `setShortcut` 时会直接通过 Carbon `RegisterEventHotKey` 注册全局热键。
   - 因此，仅 2 项 `.global` 快捷键继续同步至 `KeyboardShortcuts`；其余 6 项 `.appWindow` / `.modalPanel` 快捷键**严禁**调用 Carbon 全局注册，仅在应用内菜单或浮窗中生效。
2. **统一数据流与统一录制体验**：
   - 全应用通过单一 `AppShortcutStore` 读写全部 8 项快捷键，设置页与引导页统一使用 Sage Archive 风格的 `SageShortcutRecorder`。
3. **主动冲突感知 + 录制护栏**：
   - 设置页实时扫描并标记本机 macOS 系统快捷键冲突及内部冲突；录制新快捷键时即时拦截非法组合、应用内互撞与主菜单保留项，对本机系统热键提供软警告并允许用户选择「仍要使用」。
4. **向后兼容与零迁移风险**：
   - 老用户已自定义的全局快捷键（`KeyboardShortcuts_captureSilent` / `KeyboardShortcuts_captureWithNote`）无缝保留；未自定义项自动使用现有默认键位。

---

## 2. 非目标

- 不允许自定义 macOS 系统基础标准快捷键：`⌘,`（设置）、`⌘Q`（退出）、`⌘Z` / `⇧⌘Z`（撤销/重做）、`Esc`（取消/关闭弹窗）、`↩`（输入框提交/确认对话框）以及 `⌘`/`⇧` + 鼠标点击多选。
- 不将 `openMainWindow`（默认 `⌘0`）变更为系统级全局热键，保持其应用内窗口命令定位。
- 不修改 vendored `Packages/KeyboardShortcuts` 源码（保持依赖干净，通过上层适配层与直接调用 Carbon `CopySymbolicHotKeys` 实现所需能力）。
- 不尝试扫描或读取第三方其他应用未公开的私有热键配置（macOS 无公开系统 API 枚举所有第三方 App 的私有全局热键；系统热键以公开 Carbon `CopySymbolicHotKeys` 为准）。
- 不为单条快捷键额外提供独立的逐行「重置」图标按钮（使用清空 `×` + 区域级「恢复默认」按钮保持界面克制整洁）。

---

## 3. 模块架构与数据模型

### 3.1 `AppShortcutAction` 与 `AppShortcutScope`

置于 `CaptureCoordinator` 模块（文件 `Sources/CaptureCoordinator/AppShortcuts.swift`，并在 `Package.swift` 中为 `CaptureCoordinator` target 补充 `"KeyboardShortcuts"` 依赖），供 `CaptureCoordinator`、`JustHighlightsUI`、`JustHighlightsApp` 共同访问：

```swift
public enum AppShortcutScope: String, Codable, Sendable, CaseIterable {
    case global      // 系统级全局热键（同步至 KeyboardShortcuts）
    case appWindow   // 主窗口 / 主菜单快捷键（仅应用前台生效）
    case modalPanel  // QuickNote 浮窗 / QuickEdit 弹窗快捷键
}

public enum AppShortcutAction: String, CaseIterable, Identifiable, Hashable, Sendable {
    // Global (2)
    case captureSilent
    case captureWithNote

    // App Window (4)
    case openMainWindow
    case toggleSidebar
    case toggleBoardMode
    case focusSearch

    // Modal / Panel (2)
    case quickSave
    case quickSaveAndView

    public var id: String { rawValue }
    public var scope: AppShortcutScope { ... }
    public var defaultCombo: ShortcutKeyCombo { ... }
}
```

默认值映射：

| `AppShortcutAction` | `scope` | 默认键位 |
| --- | --- | --- |
| `.captureSilent` | `.global` | `⌥⇧H` |
| `.captureWithNote` | `.global` | `⌥⇧N` |
| `.openMainWindow` | `.appWindow` | `⌘0` |
| `.toggleSidebar` | `.appWindow` | `⌘1`（原 `⌘⌥S`） |
| `.toggleBoardMode` | `.appWindow` | `⌘2` |
| `.focusSearch` | `.appWindow` | `⌘F` |
| `.quickSave` | `.modalPanel` | `⌘↩` |
| `.quickSaveAndView` | `.modalPanel` | `⇧⌘↩` |

### 3.2 `ShortcutKeyCombo`

`Hashable, Codable, Sendable` 值类型：

- 存储字段：
  - `carbonKeyCode: Int`
  - `carbonModifiers: Int`（初始化时归一化，仅保留 `.command`、`.option`、`.control`、`.shift` 四个有效修饰键，剔除 `.capsLock`、`.numericPad`、`.function` 等瞬态位）
- 核心能力：
  1. `init(key: KeyboardShortcuts.Key, modifiers: NSEvent.ModifierFlags)` / `init?(event: NSEvent)` / `init(shortcut: KeyboardShortcuts.Shortcut)` / `var keyboardShortcutValue: KeyboardShortcuts.Shortcut`
  2. `@MainActor var displayString: String`：委托 `KeyboardShortcuts.Shortcut.description` 生成符合当前键盘布局的符号串（如 `⌘1`、`⇧⌘↩`）。
  3. `@MainActor var swiftUIKeyboardShortcut: SwiftUI.KeyboardShortcut?`：用于 SwiftUI `Commands` 与按钮 `.keyboardShortcut(...)`。支持字母/数字键及特殊键（`Return`、`Escape`、`Delete`、`Tab`、`Space`、方向键、`F1–F20` 等；无法映射到 `SwiftUI.KeyEquivalent` 的小键盘专用键返回 `nil` 并在录制器中进行拦截或归一化）。
  4. `func matches(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags) -> Bool`：
     - 对 `modifierFlags` 做同样的 4 键交集归一化；
     - 特别地，当组合键的 `carbonKeyCode == kVK_Return (36)` 时，自动同时匹配 `keyCode == 36`（主键盘 Return）与 `keyCode == 76`（小键盘 Enter），完全保留 `QuickNoteSaveAndViewTests` 的既有兼容行为。
  5. `var isValidCustomShortcut: Bool`：校验合法性——必须至少包含 `.command`、`.option`、`.control` 之一，或者键位为功能键 `F1–F20`（拒绝无修饰字母、纯 `⇧+字母`、`Esc`、`Tab`、单独 `⌫`/`⌦`）。

### 3.3 `GlobalShortcutBacking` 与 `AppShortcutStore`

为保证严格隔离与单元测试无副作用，定义全局热键存储适配协议：

```swift
@MainActor
public protocol GlobalShortcutBacking: AnyObject {
    func shortcut(for action: AppShortcutAction) -> ShortcutKeyCombo?
    func setShortcut(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction)
    func reset(_ action: AppShortcutAction)
    func isDefault(_ action: AppShortcutAction) -> Bool
}
```

- **线上实现 `LiveGlobalShortcutBacking`**：
  - 仅允许传入 `action.scope == .global`（否则直接忽略并触发 `assertionFailure`）；
  - 映射 `.captureSilent` ↔ `KeyboardShortcuts.Name.captureSilent`，`.captureWithNote` ↔ `KeyboardShortcuts.Name.captureWithNote`；
  - 读写直接走 `KeyboardShortcuts.getShortcut(for:)`、`KeyboardShortcuts.setShortcut(_:for:)` 与 `KeyboardShortcuts.reset(...)`，从而完整保留已有 Carbon 热键注册/注销机制和老用户本地配置。
- **应用内/弹窗 6 项持久化（`UserDefaults`）**：
  - 键名：`justhighlights.shortcuts.<action.rawValue>`；
  - 显式三态存储：
    - 键不存在 → 使用 `action.defaultCombo`；
    - 存有 `"disabled"` 字符串哨兵 → 显式禁用（返回 `nil`，应用重启后仍保持禁用，不会退回默认）；
    - 存有 `ShortcutKeyCombo` JSON 数据 → 自定义组合键；若反序列化失败则静默回退 `action.defaultCombo`。
- **`AppShortcutStore`（`@MainActor public final class AppShortcutStore: ObservableObject`）**：
  - 持有：`defaults: UserDefaults`、`globalBacking: any GlobalShortcutBacking`、`conflictDetector: ShortcutConflictDetector`；
  - 发布状态：
    - `@Published public private(set) var bindings: [AppShortcutAction: ShortcutKeyCombo?]`
    - `@Published public private(set) var conflicts: [AppShortcutAction: [ShortcutConflict]]`
  - 核心方法：
    - `combo(for action: AppShortcutAction) -> ShortcutKeyCombo?`
    - `displayString(for action: AppShortcutAction) -> String?`（已禁用返回 `nil`）
    - `swiftUIShortcut(for action: AppShortcutAction) -> SwiftUI.KeyboardShortcut?`
    - `hasCustomOrDisabledBindings: Bool`（控制「恢复默认」按钮是否可用）
    - `validate(_ combo: ShortcutKeyCombo, for action: AppShortcutAction) -> ShortcutValidationResult`
    - `set(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction)`（写存储 → 更新 `bindings` → `refreshConflicts()`）
    - `reset(_ action: AppShortcutAction)` / `resetAll()`
    - `refreshConflicts()`
  - 监听 `KeyboardShortcuts_shortcutByNameDidChange`（防外部变更不同步），并在 `AppState` 初始化时作为 `public let shortcutStore: AppShortcutStore` 统一注入（默认使用 `AppSettings` 同源的 `UserDefaults`）。

---

## 4. 冲突检测引擎（`ShortcutConflictDetector`）

### 4.1 冲突模型与检测优先级

```swift
public enum ShortcutConflict: Equatable, Sendable {
    case appShortcut(AppShortcutAction)       // 与本应用另一项自定义快捷键重复（硬冲突）
    case reservedMenuItem(title: String)      // 与主菜单固定系统项冲突，如 ⌘Q / ⌘, / ⌘Z（硬冲突）
    case systemShortcut                       // 与本机 macOS 系统快捷键冲突（软警告）
}

public enum ShortcutValidationResult: Equatable, Sendable {
    case valid
    case invalidCombination                   // 非法组合（无有效修饰键、小键盘不可映射菜单键等）
    case blocked(ShortcutConflict)            // 硬冲突，禁止保存
    case systemWarning                        // 软警告，允许用户确认“仍要使用”
}
```

### 4.2 三类检测规则

1. **应用内 8 项互撞（`.appShortcut`，硬冲突）**：
   - 遍历 `AppShortcutAction.allCases` 中除当前 `action` 外所有已启用项；若 `otherCombo == candidate`，即判定为 `.blocked(.appShortcut(otherAction))`。
   - 8 项两两均禁止重复（包含 `.appWindow` ↔ `.modalPanel`），避免弹窗打开时主菜单截获同键位导致失效或歧义。
2. **主菜单固定保留项（`.reservedMenuItem`，硬冲突）**：
   - 通过可注入的 `MainMenuShortcutProvider` 扫描 `NSApp.mainMenu` 全部菜单项（递归子菜单）；
   - **自身动态菜单项排除机制**：`JustHighlightsApp.WindowOpenCommands` 中由 `AppShortcutStore` 管理的 4 个菜单项（打开主窗口、显示/隐藏侧边栏、切换列表/看板模式、聚焦搜索）统一通过标识符/排除集合过滤，不视为固定保留项（它们已由规则 1 精确检测，防止重录自身或交换键位时误报）。
   - 同时保留静态保底集合（即使在无主菜单的测试环境或菜单尚未构建时，仍可靠拦截核心系统键或由注入 provider 控制）。
   - 命中时返回 `.blocked(.reservedMenuItem(title:))`。
3. **本机 macOS 系统快捷键（`.systemShortcut`，软警告）**：
   - 通过可注入的 `SystemShortcutProvider`（线上调用 Carbon `CopySymbolicHotKeys`，仅取 `kHISymbolicHotKeyEnabled == true` 的有效条目，并遵循 `KeyboardShortcuts` 惯例排除无修饰键的 `F12`）获取本机已启用的系统热键列表。
   - 若候选键命中，录制时返回 `.systemWarning`（弹窗提供「重新录制」与「仍要使用」）；设置页实时扫描时记入 `store.conflicts[action]`，在对应行下显示琥珀色警示提示。

### 4.3 按键合法性补充规则

- 对 `.appWindow` 与 `.modalPanel` 的按钮快捷绑定：若录制的键无法转换为 `SwiftUI.KeyboardShortcut`（例如某些独立小键盘专属键码），归类为 `.invalidCombination` 拒绝，确保录进去的每一个键都能真实触发且显示正确。
- 录制态按下 `kVK_ANSI_KeypadEnter (76)` 时，自动归一化为 `kVK_Return (36)`（与现有 `⌘↩` / `⇧⌘↩` 一致，且 `QuickNotePanel` 同时兼容两种 Return/Enter 键码）。

---

## 5. 统一录制控件（`SageShortcutRecorder`）

位于 `Sources/JustHighlightsUI/Views/SageShortcutRecorder.swift`（`NSViewRepresentable` 封装内部 `RecorderFieldView: NSView`）：

### 5.1 交互状态机

- **空闲态（Idle）**：
  - 有绑定值：居中展示等宽字体键位符号（如 `⌘1`），右侧展示 `×` 清除按钮；
  - 已清空（`nil`）：居中展示占位提示（`点击录制` / `Record Shortcut`），隐藏 `×` 按钮；
  - 若当前动作存在冲突（`!conflicts.isEmpty`）：空闲态边框使用警示描边或柔和提示，与行下琥珀色警示条呼应。
- **录制态（Recording）**：
  - 点击控件获取第一响应者（`makeFirstResponder`），边框高亮为 `SageColors.primary`，文字切为占位提示（`请按快捷键…` / `Press Shortcut…`）；
  - 立刻通过引用计数暂停协调器临时将 `KeyboardShortcuts.isEnabled` 置为 `false`（暂停全局热键响应，避免修改 vendored 包的 `internal isPaused`），并启动 `NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseUp, .rightMouseUp])`：
    - 由于本地事件监视器先于 `NSMenu.performKeyEquivalent` 与 SwiftUI `.keyboardShortcut` 执行，录制 `⌘F`、`⌘0`、`⌘1`、`⌘2`、`⌘↩`、`⇧⌘↩` 时**完全不会触发应用自身功能**；
    - 按 `Esc`（无修饰键）：退出录制态，不修改当前绑定；
    - 按 `Tab`（无修饰键）：退出录制态并放行事件以切换焦点；
    - 按 `⌫` / `⌦`（无修饰键）：清空绑定（`store.set(nil, for: action)`）并退出录制态；
    - 点击控件外任意区域：退出录制态并放行鼠标事件；
    - 按下其他按键：构造 `ShortcutKeyCombo` 并调用 `store.validate(combo, for: action)`：
      - `.invalidCombination`：`NSSound.beep()`，保持录制态；
      - `.blocked(conflict)`：暂停监视器 → 以 `NSAlert` 附着在当前窗口告知具体冲突对象 → 确认后恢复录制态方便重录；
      - `.systemWarning`：暂停监视器 → `NSAlert` 提供「重新录制」与「仍要使用」→ 选择「仍要使用」则保存并退出录制，否则恢复录制态；
      - `.valid`：调用 `store.set(combo, for: action)` 并退出录制态。
- **生命周期清理保证**：
  - 监听 `NSWindow.didResignKeyNotification`、`viewDidMoveToWindow`（离开窗口）与 `deinit`，确保任何情况下退出都会移除 `eventMonitor` 并恢复 `KeyboardShortcuts.isEnabled` 到录制前状态，绝不遗留泄漏或导致全局热键永久暂停。

### 5.2 视觉规格

遵循 `SageArchiveTheme`：
- 固定尺寸：宽 `140pt`、高 `28pt`（足以舒适容纳 4 键组合如 `⌃⌥⇧⌘↩` 与右侧 `×` 按钮）；
- 圆角 `SageRadius.defaultRadius`（`6pt`）、边框 `SageBorder.hairline`（`1pt`）；
- 底色 `SageColors.surfaceContainerLowest`，文字 `SageTypography.font(for: .monoSm)`（与全应用 `SageShortcutBadge` 风格统一）；
- 悬停态边框微亮，录制态边框切换为 `SageColors.primary`。

---

## 6. 设置页布局与全应用动态绑定

### 6.1 设置页（`SettingsView`）

保留 `SettingsView.windowSize = 600 × 580` 与垂直 `ScrollView`，将原「全局快捷键」升级为「快捷键」区块：

- 区块标题行：左侧 `SageSectionHeader("快捷键", systemImage: "keyboard")`，右侧「恢复默认」次按钮（`SageSecondaryButtonStyle(compact: true)`，当 `!shortcutStore.hasCustomOrDisabledBindings` 时 `.disabled(true)`）。
- 三个分组子卡片（复用 `groupedCard` 样式，视觉层次清晰）：
  1. **全局快捷键**（副标题说明：在任何应用中选中文本均可触发）：
     - 静默快存（默认 `⌥⇧H`）
     - 捕获并批注（默认 `⌥⇧N`）
  2. **主窗口与导航**（副标题说明：仅在 JustHighlights 主窗口生效）：
     - 打开主窗口（默认 `⌘0`）
     - 显示 / 隐藏侧边栏（默认 `⌘1`）
     - 切换列表 / 聚焦看板（默认 `⌘2`）
     - 聚焦搜索框（默认 `⌘F`）
  3. **浮窗与弹窗**（副标题说明：在快速批注浮窗与快速编辑弹窗中生效）：
     - 保存（默认 `⌘↩`）
     - 保存并查看（默认 `⇧⌘↩`）
- **实时冲突展示**：
  - `SettingsView` 在 `.onAppear` 及宿主窗口 `NSWindow.didBecomeKeyNotification` 时调用 `appState.shortcutStore.refreshConflicts()`；
  - 若某动作存在冲突，在该行内部下方展示紧凑琥珀色提示条（`exclamationmark.triangle.fill` + 具体冲突文案，使用 `SageColors.secondaryContainer` / `SageColors.onSecondaryContainer` 语义色，完美适配浅深色模式）。

### 6.2 全应用动态绑定清单

> **依赖传递与测试兼容约定**：`AppState` 持有单一 `public let shortcutStore: AppShortcutStore`。`MainWindowView`、`MenuBarView`、`SettingsView`、`OnboardingView` 直接读取 `appState.shortcutStore`；子视图（`SidebarView`、`HighlightListView`、`BoardGridView`、`QuickEditHighlightSheet`）以及控制器（`QuickNotePanelController`、`ToastPanelController`）通过显式 `shortcutStore` 参数接收（并提供无副作用的默认工厂 `AppShortcutStore.makeEphemeralDefault()` 作为参数默认值，确保既有单元测试直接构造子视图或控制器时零破坏且不污染 `UserDefaults.standard`）。

| 模块 / 文件 | 改动内容 | 清空（`nil`）时的明确行为 |
| --- | --- | --- |
| `JustHighlightsApp.swift` (`WindowOpenCommands`) | 观察 `appState.shortcutStore`，4 项 `.appWindow` 命令统一动态绑定 `.keyboardShortcut(store.swiftUIShortcut(for:))`；新增 `toggleBoardMode` 菜单项（发送 `.justHighlightsToggleBoardMode` 通知） | 菜单项保留但无快捷键，不触发 |
| `MainWindowView.swift` | 监听 `.justHighlightsToggleBoardMode`（经 `shouldHandleWindowCommand` 守卫）；移除按钮上硬编码的 `.keyboardShortcut("2", modifiers: .command)`；搜索提示、`⌘2` 角标与 tooltip、展开侧边栏 tooltip 全部读取 `shortcutStore.displayString(for:)` | 隐藏对应角标，tooltip 不附带括号快捷键 |
| `SidebarView.swift` | 收起侧边栏 tooltip 与底部捕获快捷键提示改为从 `shortcutStore` 读取，移除旧 `KeyboardShortcuts_shortcutByNameDidChange` 手动监听 | 底部左侧捕获快捷键提示直接隐藏（右侧 `⌘,` 保持右对齐）；收起 tooltip 不附带括号 |
| `HighlightListView.swift` | 子标题栏右侧侧边栏提示、空状态描述与底部两个快捷键胶囊改为动态读取 `shortcutStore` | 侧边栏提示隐藏；空状态仅渲染未清空的胶囊（两项均清空时隐藏胶囊行，描述切换为通用无键位引导文案） |
| `BoardGridView.swift` | 空状态「返回列表模式」按钮文案动态读取 `.toggleBoardMode` | 仅显示「返回列表模式」，不带括号快捷键 |
| `MenuBarView.swift` | 「打开主窗口」右侧快捷键文本与空状态捕获提示动态读取 `shortcutStore` | 打开主窗口行右侧留空；空状态切换为通用无键位引导文案 |
| `ToastPanelController.swift` | 读取 `shortcutStore.displayString(for: .captureSilent)` | 隐藏快捷键徽章 |
| `QuickNotePanelController.swift` | `QuickNotePanel.performKeyEquivalent` 从 `shortcutStore` 动态读取 `.quickSave` 与 `.quickSaveAndView` 组合键并匹配（保留 `Esc` + IME `hasMarkedText` 守卫）；头部徽章、底部按钮角标与 tooltip 动态读取 `shortcutStore` | 禁用对应快捷键，隐藏对应按钮内的快捷键文字与 tooltip 括号 |
| `QuickEditHighlightSheet.swift` | 保存按钮改用 `.keyboardShortcut(store.swiftUIShortcut(for: .quickSave))`；底部提示文案动态反映 `.quickSave` | 保存按钮不绑定快捷键；底部仅显示 `Esc 取消` |
| `OnboardingView.swift` | 第 2 步 2 项全局快捷键改用 `SageShortcutRecorder`；示例引导文案中的默认键提示同步动态化 | 与设置页保持一致；示例文案对已清空项省略括号默认键 |

### 6.3 三语本地化（`AppLocalization`）

在 `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings` 与 `L10n.swift` 中：
- 新增：快捷键分组标题与副标题、新增 6 项功能名与说明、录制器占位文本（`点击录制` / `请按快捷键…`）、恢复默认按钮文案、三类冲突警告与弹窗文案（应用内互撞、主菜单保留项、本机系统快捷键 + 「仍要使用」按钮）。
- 升级：将原有含硬编码快捷键的提示字符串参数化（例如 `sidebar.shortcut_hint`、`main_window.view_mode.toggle_help`、`quick_edit.footer.hint`、`quick_note.action.save_and_view_help`、`menubar.recent.empty`、`highlight_list.empty.description`、`board.empty.return_to_list`），保证当快捷键修改或清空时，中/繁/英三语展示均准确自然。

---

## 7. 容错与边界处理

1. **损坏的持久化数据**：`UserDefaults` 中若读到无效 JSON，回退 `action.defaultCombo`，不崩溃且不影响其他项。
2. **老用户配置无缝继承**：全局 2 项直接通过 `LiveGlobalShortcutBacking` 读取既有 `KeyboardShortcuts_*` 键，老用户自定义设置零丢失。
3. **录制时强退 / 切走窗口**：`didResignKeyNotification` 与 `viewDidMoveToWindow` 确保退出录制并恢复 `KeyboardShortcuts.isEnabled` 到录制前状态。
4. **中文输入法拼写态（IME）**：`QuickNotePanel` 按 `Esc` 时若 `hasMarkedText == true` 仍放行给输入法；录制器只响应包含合法修饰键或功能键的组合。
5. **窗口命令作用域守卫**：主窗口 4 项命令（含新增的 `toggleBoardMode`）在存在附加 Sheet（如 `QuickEditHighlightSheet`、重命名/合并来源弹窗）或设置窗口处于焦点时，不会误触发主窗口动作。

---

## 8. 测试策略与验收标准

采用严格 TDD（先写失败测试 RED → 最小实现 GREEN → 回归验证）：

1. **`CaptureCoordinatorTests`（纯逻辑与隔离测试）**：
   - `ShortcutKeyComboTests`：修饰键归一化、JSON 编解码往返、`Return (36)` / `KeypadEnter (76)` 兼容匹配、`isValidCustomShortcut` 边界、`swiftUIKeyboardShortcut` 转换。
   - `AppShortcutStoreTests`：8 项默认值验证、自定义写入与持久化恢复、显式清空（`nil`）重启不回退默认、单个/全部重置、`hasCustomOrDisabledBindings` 状态；**强断言：修改/清空/重置 6 项非 `.global` 快捷键时，`GlobalShortcutBacking` 调用次数恒为 0**。
   - `ShortcutConflictDetectorTests`：8 项内部互撞拦截、主菜单保留项拦截、自身 4 项动态菜单项正确排除、本机系统热键软警告、`F12` 无修饰白名单、设置页批量 `refreshConflicts()` 准确标记。
2. **`JustHighlightsUITests`（视图与交互回归测试）**：
   - `QuickNotePanelController`：验证修改 `.quickSave` / `.quickSaveAndView` 为自定义键位后 `resolveKeyAction` 按新键触发、旧键失效；清空后不触发且按钮不展示键位文字；`Esc` 与 IME `hasMarkedText` 守卫保持有效。
   - `SettingsView` & `OnboardingView`：验证 3 组 8 项快捷键全部渲染、窗口尺寸维持 `600 × 580` / `576 × 520`、存在冲突时显示警示条、点击恢复默认后还原全部 8 项。
   - 动态提示回归：`MenuBarView`、`MainWindowView`、`SidebarView`、`HighlightListView`、`BoardGridView`、`QuickEditHighlightSheet` 在修改和清空快捷键后文案/角标实时变化，并覆盖 `en` / `zh-Hans` / `zh-Hant` 三语。
3. **端到端构建与打包验证**：
   - 全量 `swift test` 全部通过；
   - `./scripts/bundle-app.sh` 打包成功。
