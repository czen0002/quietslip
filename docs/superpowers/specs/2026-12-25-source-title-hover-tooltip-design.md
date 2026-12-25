# JustHighlights 来源全名悬停悬浮气泡设计规格

- **日期**：2026-12-25
- **状态**：已确认设计，待用户规格复核
- **目标范围**：
  1. 左侧栏来源列表（`SidebarView` 中的 `SidebarSourceRow`）：当来源名称因栏宽不足被截断出现省略号时，鼠标悬停在来源行主区域，在行右侧弹出 Sage Archive 风格悬浮气泡显示完整来源名称；
  2. 中栏列表顶部标题栏（`HighlightListView` 中的 `streamSubheader`）：当当前选中单个来源（`vm.activeSourceSummary != nil`，含同时叠加批注或标签筛选）且来源名在顶部标题中被截断时，鼠标悬停在标题文字上，在标题正下方弹出同样风格的悬浮气泡显示该来源的完整名称。

---

## 1. 背景与目标

### 1.1 现状问题

1. **左侧栏来源名称经常被截断**：
   - 左侧栏固定宽度为 `MainWindowLayout.sidebarWidth = 256pt`，单条 `SidebarSourceRow` 内还需容纳来源类型图标、摘录计数及右侧悬停操作菜单（`···`）占位，导致论文 PDF 文件名、长网页标题或中文长标题几乎总是被尾部截断（`.lineLimit(1).truncationMode(.tail)`），用户在侧栏中难以区分前缀相近的不同来源。
2. **中栏顶部单来源标题在窄栏下同样截断**：
   - 在 `HighlightListView.streamSubheader` 中，`Text(vm.headerTitle(language: language))` 与摘录数量、`⌘ 多选` 提示共享一行，且处于 `HSplitView` 左侧可缩放栏内（最小 `320pt`）。当来源名称较长或中栏调窄时，即使已选中单个来源，中栏顶部仍无法看全完整名称。

### 1.2 核心目标

1. **按需静默出现（仅截断时触发）**：短名称已完整展示时绝不弹出打扰；仅当来源名称实际被截断出现省略号时，悬停短延迟后弹出完整名称。
2. **纸感克制、与 Sage Archive 视觉统一**：采用与现有 `ToastPanelController` 一致的非激活悬浮 `NSPanel` 架构，使用纸感底色 + 高亮选中源同色（`SageColors.primary`）`1pt` 描边，浅/深色实时跟随宿主窗口。
3. **非侵入交互与零残留**：气泡完全穿透鼠标事件、绝不抢焦点、不被 `ScrollView` / `HSplitView` / 窗口边缘裁剪，且在移出、点击、滚动、窗口失焦或布局变化导致不再截断时立刻收起。

---

## 2. 非目标

- 不为左侧栏固定导航项（全部摘录、有批注、无批注）、标签 chip、或顶部工具栏筛选 chip（`SageActiveFilterChip` / `SageFilterChip`）添加该悬浮气泡（本需求聚焦左侧栏来源与中栏顶部单来源标题两处）。
- 不为看板模式（`BoardGridView`）标题或高亮卡片内部来源小标题添加悬浮气泡。
- 不支持鼠标移入悬浮气泡进行复制、点击跳转或查看 URL/文件路径等交互（保持纯文本轻量展示，不拦截鼠标事件）。
- 不提供反相深色（`inverseSurface`）变体或用户偏好开关。
- 不修改左侧栏固定宽度（`256pt`）、中栏最小宽度（`320pt`）或任何既有筛选/多选/右键菜单行为。

---

## 3. 视觉规格与定位策略

### 3.1 悬浮气泡视觉规格

延续 Sage Archive 的纸感卡片语言与焦点描边语义（参考 `SageArchiveTheme.swift` 与 `ToastPanelController.swift`）：

| 属性 | 规格值 |
| --- | --- |
| 背景表面 | `SageColors.surface`（浅色 `#F9FAF6`，深色 `#111412`） |
| 描边颜色 | `SageColors.primary`（与侧栏选中来源背景同色：浅色 `#1F6B48`，深色 `#A1D1B4`） |
| 描边粗细 | `SageBorder.hairline`（`1pt`） |
| 圆角半径 | `SageRadius.md`（`8pt`，`.continuous`） |
| 阴影 | AppKit 面板原生柔和阴影（`panel.hasShadow = true`），无三角指向箭头 |
| 文字排版 | `SageTextStyle.bodySm`（`Proza Libre 13pt`，行高 `19pt`），颜色 `SageColors.onSurface` |
| 文本折行 | 左对齐多行自动换行（含无空格超长文件名/URL 标题），无多余装饰图标或副标题 |
| 内边距 | 水平 `10pt`，垂直 `6pt` |
| 尺寸上限 | 宽度自适应内容，`maxWidth = 360pt`；高度自适应内容，`maxHeight = 200pt`（极端超长文本安全封顶并尾部省略，避免遮蔽大面积屏幕） |
| 外观同步 | 面板 `appearance` 实时同步宿主窗口 `effectiveAppearance`，切换系统/应用浅深色即时更新 |

### 3.2 定位与屏幕边界避让（`TooltipGeometry`）

使用锚点 `NSView` 经 `view.convert(view.bounds, to: nil)` 与 `window.convertToScreen(_:)` 换算得到的屏幕坐标系 `NSRect`（macOS 屏幕坐标原点位于左下角，`Y` 轴向上），并以锚点所在屏幕（优先匹配 `anchorScreenRect` 所在 `NSScreen`，回落 `NSScreen.main` / `NSScreen.screens.first`）的 `visibleFrame` 做边界约束：

- **常量**：
  - 锚点间距：`gap = 6pt`
  - 屏幕边缘安全留白：`screenMargin = 8pt`
- **左侧栏来源行（首选 `.trailing`）**：
  - 首选位置：位于该行外框**右侧**（`origin.x = anchorRect.maxX + 6`），垂直与该行居中对齐（`origin.y = anchorRect.midY - bubbleSize.height / 2`），避免遮挡上下相邻来源行。
  - 越界回落（确定性顺序）：
    1. 若右侧放不下（`anchorRect.maxX + 6 + bubbleSize.width > visibleFrame.maxX - 8`），回落至该行**下方**左对齐（`origin.x = anchorRect.minX`，`origin.y = anchorRect.minY - 6 - bubbleSize.height`）；
    2. 若下方也放不下（`origin.y < visibleFrame.minY + 8`），翻转至该行**上方**左对齐（`origin.x = anchorRect.minX`，`origin.y = anchorRect.maxY + 6`）。
  - 最终夹紧：无论采用上述哪条分支，均将 `origin.x` 与 `origin.y` 夹紧在 `[visibleFrame.min + 8, visibleFrame.max - size - 8]` 内（当气泡比可用范围更宽/更高时，锚定至安全边界不越界）。
- **中栏顶部单来源标题（首选 `.below`）**：
  - 首选位置：位于标题 `Text` **正下方**（`origin.x = anchorRect.minX`，`origin.y = anchorRect.minY - 6 - bubbleSize.height`），避免遮挡上方顶栏命令区与窗口标题栏。
  - 越界回落：若屏幕底部放不下（`origin.y < visibleFrame.minY + 8`），自动翻转到标题**正上方**（`origin.y = anchorRect.maxY + 6`）；水平方向夹紧在 `visibleFrame` 安全边距内。

---

## 4. 交互生命周期与防抖逻辑

### 4.1 触发区域与前置条件

| 位置 | 悬停触发区域 | 截断测量对象 | 定位锚点 | 气泡展示文本 | 启用前置条件 |
| --- | --- | --- | --- | --- | --- |
| 左侧栏来源行 | `SidebarSourceRow` 主点击按钮（图标 + 来源名 + 数量），**不含**右侧 `···` 按钮 | `Text(summary.source.title)` | 整行 `SidebarSourceRow` 外框 | `summary.source.title` | 该来源标题实际被截断且非空 |
| 中栏顶部标题 | `streamSubheader` 标题 `Text` 本身（不含数量与快捷提示） | `Text(vm.headerTitle(language: language))` | 标题 `Text` 外框 | `activeSourceSummary.source.title` | `vm.activeSourceSummary != nil`（单来源筛选，含叠加批注/标签）且来源名实际被截断 |

- 当鼠标移入 `SidebarSourceRow` 右侧的 `···` 菜单按钮时，主动收起正在显示或待弹出的来源名气泡，避免遮挡操作菜单或与 `···` 的系统 `.help(actionsHelp)` 冲突。

### 4.2 延迟与连续浏览（Warm-hover 状态机）

- **首次悬停延迟（`coldDelay`）**：`0.30s`（`300ms`），防止鼠标划过侧栏或标题区时误触发闪烁。
- **连续切换延迟（`warmDelay`）**：`0.06s`（`60ms`）。当气泡当前处于可见态，或在最近一次收起后的 **`warmWindow = 0.25s`（`250ms`）** 窗口内移入另一个被截断的目标时，使用 `warmDelay` 快速切换，保证上下扫读多个长来源名顺滑无卡顿。
- **显隐动效**：
  - 首次弹出时使用轻量淡入（`NSAnimationContext` `alphaValue` `0 -> 1`，时长 `0.12s`，与 `SageMotion.stateChange` 对齐）；
  - 已在可见态切换至相邻目标时直接平滑更新内容与帧位置（无重复闪烁）；
  - 收起立即执行（`orderOut(nil)`），干脆利落。

### 4.3 立即收起条件（零残留保障）

以下任一事件发生时，立即取消待执行延迟任务并隐藏面板：

1. 鼠标离开当前悬停目标（`onHover(false)`）；
2. 用户点击来源行（单击、⌘/⇧ 多选）、进入 `···` 按钮区域，或任意菜单打开（控制器监听 `NSMenu.didBeginTrackingNotification`，统一覆盖 `···` 菜单与右键 `.contextMenu`）；
3. 目标视图卸载（`onDisappear`：侧栏收起、切换至看板模式、搜索过滤隐藏该行、来源被删除）；
4. 目标状态更新导致不再满足展示条件（例如拖动分栏加宽后不再截断、取消单来源筛选、或来源重命名为短名称）；
5. 锚点所在 `NSScrollView` 发生滚动（监听 `contentView` 的 `NSView.boundsDidChangeNotification`，确保 `postsBoundsChangedNotifications = true`）；
6. 宿主窗口失焦（`NSWindow.didResignKeyNotification`）、移动（`NSWindow.didMoveNotification`）、缩放（`NSWindow.didResizeNotification`）、进入全屏/关闭（`NSWindow.willCloseNotification`），或应用退居后台（`NSApplication.didResignActiveNotification`）。

### 4.4 非侵入与单实例约束

- 全局共享单个可复用的 `NonActivatingTooltipPanel`（测试支持独立构造控制器实例以隔离状态）。
- 面板配置：
  - `styleMask: [.borderless, .nonactivatingPanel]`
  - `level = .floating`
  - `isOpaque = false`、`backgroundColor = .clear`、`hasShadow = true`
  - `ignoresMouseEvents = true`、`isMovable = false`、`isFloatingPanel = true`、`hidesOnDeactivate = true`
  - `collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]`
  - `canBecomeKey = false`、`canBecomeMain = false`
- 同一时刻至多存在一个可见悬浮气泡，绝不重叠、绝不抢占窗口焦点或拦截点击/滚动/拖拽事件。

---

## 5. 截断检测机制

### 5.1 双宽度实测原理

由于项目使用自定义打包字体 `Proza Libre` 搭配系统 CJK 回退字体（PingFang SC）与 `.tracking`，手算字宽易与实际排版出现偏差。因此直接在 SwiftUI 渲染树内采用**同样式双 `GeometryReader` 实测**：

1. **实际可用宽度 `renderedWidth`**：通过挂载在显示 `Text` 上的 `.background(GeometryReader)` 读取当前实际分配到的渲染框宽度。
2. **自然单行宽度 `intrinsicWidth`**：在同一个 `.background` 内放置一个不参与布局占位的隐藏副本：
   `Text(measuredText).sageText(style).lineLimit(1).fixedSize(horizontal: true, vertical: false).hidden()`
   并用 `GeometryReader` 读取其完整展开不换行的真实排版宽度。
3. **纯函数判定（`TextTruncationEvaluator`）**：
   - 容差常量：`defaultTolerance: CGFloat = 0.5`（避免 Retina 亚像素浮点舍入导致未截断文本误判）。
   - 标准单行判定：
     ```swift
     intrinsicWidth > renderedWidth + tolerance
     ```
   - 仅当 `renderedWidth > 0` 且 `intrinsicWidth > 0` 且满足上述不等式时返回 `true`。

### 5.2 中栏叠加筛选的精确截断判定

当选中单个来源同时叠加批注或标签筛选时，`LibraryViewModel.headerTitle(language:)` 按固定顺序拼接为：

`[批注范围]? · <来源名称> · [标签摘要]?`

为了避免出现「来源名本身很短（如 `Apple Notes`），仅末尾长标签被截断（如 `有批注 · Apple Notes · #very-long-tag...`）却误弹 `Apple Notes` 气泡」的情况：

- 在 `HighlightListView` 构造单来源提示上下文 `SingleSourceHeaderTooltipContext`（仅在 `vm.activeSourceSummary != nil` 且标题非空时返回非空值；若处于全库、多选来源或 `activeSourceSummary == nil` 的短暂重载态均返回 `nil`）：
  - `fullSourceTitle`: `activeSourceSummary.source.title`（气泡中实际显示的纯文本）
  - `displayedHeaderTitle`: `vm.headerTitle(language: language)`（中栏顶部实际显示的文字）
  - `sourcePrefixTitle`: 从标题开头到 `<来源名称>` 末尾的前缀（无批注筛选时即 `fullSourceTitle`；有批注筛选时为 `"\(annotationSegment) · \(fullSourceTitle)"`）
  - `hasTrailingSegments`: `!vm.filter.tagIDs.isEmpty`
- 判定规则（`TextTruncationEvaluator.isSingleSourceHeaderTruncated`）：
  1. 若整条 `displayedHeaderTitle` 未被截断（`fullHeaderIntrinsicWidth <= renderedWidth + tolerance`）→ 返回 `false`；
  2. 若无尾部标签段（`!hasTrailingSegments`）→ 来源名位于最末尾，整条标题截断即意味着来源名必然截断 → 返回 `true`；
  3. 若有尾部标签段（`hasTrailingSegments`）→ 只有当 `sourcePrefixIntrinsicWidth + ellipsisReserve > renderedWidth - tolerance`（`ellipsisReserve = 12pt`，覆盖尾部省略号及分隔符安全余量，避免来源末尾被省略号吃掉）时才返回 `true`；若来源名已完整露在省略号左侧则不误弹。

### 5.3 动态更新处理

- 当用户拖动 `HSplitView` 分隔线、缩放窗口、切换筛选或重命名来源时，`renderedWidth` 或 `intrinsicWidth` 变化会实时重算 `isTruncated`。
- 若当前目标正处于激活/待展示状态：
  - 变为不再截断 → 立即调用控制器收起气泡；
  - 仍为截断且来源文本更新（如完成重命名）→ 同步刷新展示文本与定位。

---

## 6. 模块拆分与接口契约

### 6.1 新增文件

1. **`Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift`**
   - `internal enum TooltipPlacement: Equatable, Sendable { case trailing, below }`
   - `internal enum TooltipGeometry`:
     - `static let defaultGap: CGFloat = 6`
     - `static let defaultScreenMargin: CGFloat = 8`
     - `static func panelFrame(anchorScreenRect: CGRect, bubbleSize: CGSize, visibleScreenFrame: CGRect, placement: TooltipPlacement, gap: CGFloat = defaultGap, screenMargin: CGFloat = defaultScreenMargin) -> CGRect`
   - `internal enum TextTruncationEvaluator`:
     - `static let defaultTolerance: CGFloat = 0.5`
     - `static let trailingEllipsisReserve: CGFloat = 12`
     - `static func isTruncated(intrinsicWidth: CGFloat, renderedWidth: CGFloat, tolerance: CGFloat = defaultTolerance) -> Bool`
     - `static func isSingleSourceHeaderTruncated(fullHeaderIntrinsicWidth: CGFloat, sourcePrefixIntrinsicWidth: CGFloat, renderedWidth: CGFloat, hasTrailingSegments: Bool, tolerance: CGFloat = defaultTolerance, ellipsisReserve: CGFloat = trailingEllipsisReserve) -> Bool`
   - `internal struct TooltipHoverTimings: Equatable, Sendable`（`coldDelay: 0.30`, `warmDelay: 0.06`, `warmWindow: 0.25`）
   - `internal struct TooltipHoverScheduleDecision: Equatable, Sendable` + 纯状态机 `TooltipHoverDelayPolicy`（给定 `now`、`isCurrentlyVisible`、`lastDismissedAt`、`timings`，返回应使用的延迟时长）
   - `internal final class NonActivatingTooltipPanel: NSPanel`
   - `@MainActor internal final class FloatingTooltipPanelController`:
     - `static let shared = FloatingTooltipPanelController()`
     - 可测试初始化器（支持自定义 `timings` 与 `now` 时钟闭包）
     - `func hoverEntered(targetID: String, text: String, placement: TooltipPlacement, anchorView: NSView?)`
     - `func hoverExited(targetID: String)`
     - `func updateTargetIfActive(targetID: String, text: String, isTruncated: Bool, placement: TooltipPlacement, anchorView: NSView?)`
     - `func dismiss(targetID: String? = nil)`
     - 只读可测状态属性：`activeTargetID`、`pendingTargetID`、`displayedText`、`isVisible`
   - `internal struct FloatingTooltipBubbleView: View`:
     - `static let maxBubbleWidth: CGFloat = 360`
     - `static let maxBubbleHeight: CGFloat = 200`
     - `static let horizontalPadding: CGFloat = 10`
     - `static let verticalPadding: CGFloat = 6`
     - 纸感卡片外观：`SageColors.surface` + `1pt` `SageColors.primary` 描边 + `SageRadius.md` 圆角 + `.bodySm` 换行文本。

2. **`Sources/JustHighlightsUI/Views/TruncatedTextTooltipSupport.swift`**
   - `internal final class TooltipAnchorBox: ObservableObject`（弱引用持有一个 `NSView?`，不引起循环引用）
   - `internal struct TooltipAnchorView: NSViewRepresentable`（透明无交互 `NSView`，`hitTest` 返回 `nil` 绝不拦截任何鼠标事件，将自身回传给 `TooltipAnchorBox`）
   - `internal struct SingleLineTruncationObserver: ViewModifier`：接收 `measuredText`、`style` 与可选 `prefixText`、`hasTrailingSegments`，通过双 `GeometryReader` 测量并回调 `onTruncationChanged(Bool)`。

### 6.2 现有文件改动

1. **`Sources/JustHighlightsUI/Views/SidebarView.swift`**（`SidebarSourceRow`）：
   - 为 `SidebarSourceRow` 持有 `@StateObject private var rowAnchorBox = TooltipAnchorBox()` 与 `@State private var isTitleTruncated = false`；
   - 在行外框背景挂 `TooltipAnchorView(anchorBox: rowAnchorBox)`；
   - 在 `Text(summary.source.title)` 上挂 `SingleLineTruncationObserver` 更新 `isTitleTruncated`；
   - 保留最外层 `HStack` 现有的 `.onHover`（负责行高亮背景与 `···` 显隐不变），在来源主按钮上挂载气泡 `.onHover`：
     - 移入主按钮且 `isTitleTruncated` 为 `true` → `hoverEntered(targetID: "sidebar.source.\(summary.id.uuidString)", text: summary.source.title, placement: .trailing, anchorView: rowAnchorBox.view)`；
     - 移出主按钮 / 点击主按钮 / 移入右侧 `···` 按钮 / `onDisappear` → `hoverExited` 或 `dismiss(targetID:)`；
     - `isTitleTruncated` 或 `summary.source.title` 变更 → `updateTargetIfActive(...)`。
2. **`Sources/JustHighlightsUI/Views/HighlightListView.swift`**（`streamSubheader`）：
   - 新增可单测值类型 `internal struct SingleSourceHeaderTooltipContext: Equatable, Sendable` 与静态解析函数 `HighlightListView.singleSourceHeaderTooltipContext(for vm: LibraryViewModel, language: ResolvedLanguage?) -> SingleSourceHeaderTooltipContext?`；
   - 在 `streamSubheader` 的标题 `Text` 上持有 `@StateObject private var headerAnchorBox = TooltipAnchorBox()`、`@State private var isHeaderSourceTruncated = false`、`@State private var isHeaderHovered = false`；
   - 仅当 `tooltipContext != nil` 且 `isHeaderSourceTruncated` 且 `isHeaderHovered` 时驱动 `FloatingTooltipPanelController.shared`（`targetID: "highlightList.header.source"`, `placement: .below`）；
   - 当 `tooltipContext` 变为 `nil`、`isHeaderSourceTruncated` 变为 `false`、`tooltipContext.fullSourceTitle` 变化或 `onDisappear` 时立即刷新或收起。

---

## 7. 测试与验证策略

新增 **`Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`**，全面覆盖纯逻辑与宿主集成场景：

1. **`TooltipGeometry` 定位与边界避让测试**：
   - `.trailing` 正常贴右侧 `6pt` 并垂直居中；
   - `.trailing` 紧贴屏幕右缘时自动回落下方/左侧且不超出 `visibleFrame` 安全边距；
   - `.below` 正常贴下方 `6pt` 并左对齐；
   - `.below` 紧贴屏幕底缘时自动翻转上方；
   - 超宽气泡在窄屏或副屏（非零原点 `visibleFrame`）下仍严格夹紧在安全边距内。
2. **`TextTruncationEvaluator` 截断判定测试**：
   - 短文本（`intrinsic <= rendered`）与亚像素容差内（`intrinsic == rendered + 0.4`）返回 `false`；
   - 超过容差（`intrinsic == rendered + 1.0`）返回 `true`；
   - 中栏叠加筛选 4 组边界：
     - 纯单来源未截断 → `false`；
     - 纯单来源已截断 → `true`；
     - 单来源 + 标签，来源短仅末尾标签被截断 → `false`；
     - 单来源 + 批注 + 标签，来源名本身被截断 → `true`。
3. **`TooltipHoverDelayPolicy` 与 `FloatingTooltipPanelController` 生命周期测试**：
   - 首次悬停等待 `coldDelay (0.30s)` 才显示，延迟前移出则取消不显示；
   - 已显示时或收起 `0.25s` 内切换至另一目标，走 `warmDelay (0.06s)`；超过 `0.25s` 回到 `coldDelay`；
   - 切换目标时复用单个面板且覆盖 `activeTargetID` 与 `displayedText`；
   - 收到宿主窗口 `didResignKey` / `didMove` / `didResize` / `willClose`、应用 `didResignActive`、`NSScrollView` 滚动通知，以及 `updateTargetIfActive(..., isTruncated: false)` 时立即收起；
   - 验证面板属性：`ignoresMouseEvents == true`、`canBecomeKey == false`、`canBecomeMain == false`、`hasShadow == true`。
4. **单来源上下文解析与托管视图实测**：
   - `HighlightListView.singleSourceHeaderTooltipContext` 在 5 种筛选态（全部 / 纯单来源 / 单来源+批注 / 单来源+标签 / 多选来源）下的精确输出；
   - 在托管 `NSHostingView` 中实测短来源名（如 `"Apple Notes"`）与超长中英文来源名在 `256pt` 侧栏宽度及窄/宽中栏宽度下的截断检测结果，验证长名触发、短名不触发，以及拉宽中栏后自动变为不截断。
5. **全量回归与构建验证**：
   - 运行 `swift test` 确认全部测试目标通过、无任何现有测试回归；
   - 运行 `./scripts/bundle-app.sh` 确认应用打包成功。

---

## 8. 全局约束

- **Swift 6 严格并发**：所有纯值类型标注 `Sendable`，控制器、面板与测试宿主辅助均标注 `@MainActor`。
- **不破坏既有交互与布局不变量**：
  - 左侧栏 `SidebarSourceRow` 点击切换、⌘/⇧ 多选、右键菜单、`···` 菜单及 `.help` 提示行为保持完全一致；
  - `MainWindowLayout` 既有宽度/高度常量及 `MainWindowLayoutAlignmentTests` 顶栏对齐断言保持不变；
  - 透明锚点视图 `TooltipAnchorView` 必须返回 `hitTest(_) == nil`，避免阻断双击标题栏、点击按钮或列表拖拽。
- **浅/深色与多语言兼容**：全部颜色与圆角/边框复用 `SageColors`、`SageRadius`、`SageBorder`、`SageTextStyle`，文本直接取自 `Source.title` 与 `L10n` 动态结果，不硬编码任何色值或文案。
