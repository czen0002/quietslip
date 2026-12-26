# JustHighlights Board View 动态标题、子顶栏对齐与底部提示栏设计规格

- **日期**：2026-12-27
- **状态**：待用户规格复核
- **目标范围**：
  1. 将看板模式（`BoardGridView`）顶部标题由静态 `"Board View"` 改为与列表模式（`HighlightListView`）完全一致的动态筛选标题（`vm.headerTitle(language:)`）、单行尾部截断及单来源截断悬停完整来源名气泡；
  2. 将 `BoardGridView` 子顶栏（`boardSubheader`）高度统一为 `MainWindowLayout.paneHeaderHeight`（`56pt`），扣除固定宽度的卡片数（`N cards`）与右侧 `Undo ⌘Z` 徽章后，剩余水平空间全部由动态标题占有；
  3. 在 `BoardGridView` 底部新增与左侧栏底部栏（`SidebarView.footerBar`）严格等高且顶部分割线齐平的常驻底部栏（`boardFooterBar`，背景色 `SageColors.surface`），将原位于子顶栏的 `Drag same-source cards to merge · Double-click to quick edit` 提示文案移至底部栏居右展示；
  4. 清理不再被任何 UI 引用的 `L10n.Board.title` / `"board.title"` 本地化键与对应断言。

---

## 1. 背景与目标

### 1.1 现状问题

1. **Board View 标题写死且缺少筛选上下文**：
   - [BoardGridView.swift](../../../Sources/JustHighlightsUI/Views/BoardGridView.swift) 的 `boardSubheader` 当前固定渲染 `Text(L10n.Board.title(language: language)).fixedSize()`（`"Board View"` / `"看板视图"` / `"看板檢視"`），无论用户当前查看全部摘录还是选中了某个来源、批注范围或标签，看板顶部都只显示「看板视图」，既与 `HighlightListView` 的动态标题行为不一致，也浪费了主内容区最醒目的标题位。
   - 同时，原实现没有复用单来源标题截断时的悬浮完整来源名气泡（`FloatingTooltipPanelController`）。
2. **Board View 子顶栏高度与列表/检查器栏不齐平**：
   - `HighlightListView.streamSubheader` 与 `HighlightInspectorView` 顶部工具栏均固定为 `MainWindowLayout.paneHeaderHeight`（`56pt`），而 `BoardGridView.boardSubheader` 使用 `.padding(.vertical, SageSpacing.gutterMD)` 自适应高度（约 `48pt`），在 List ↔ Board 切换时子顶栏分割线发生纵向跳动。
3. **拖拽提示文案与长标题在子顶栏争夺水平空间**：
   - `L10n.Board.dragHintShort`（英文 60 字符：`"Drag same-source cards to merge · Double-click to quick edit"`）此前放在 `boardSubheader` 右侧，与左侧标题共享一行。若改为动态长来源标题，两者会在同一行互相挤压。

### 1.2 核心目标

1. **List View 与 Board View 标题行为 100% 一致**：抽取单一共享标题组件 `LibraryHeaderTitleView`，确保两个视图在动态筛选文案、尾部省略截断、单来源截断精确判定及悬浮完整来源名气泡生命周期上同源同步，不再漂移。
2. **子顶栏高度齐平且标题空间最大化**：`boardSubheader` 统一为 `56pt` 固定高度；将拖拽提示移至底部栏后，子顶栏仅保留左侧动态标题 + 固定宽度 `N cards` 与最右侧固定宽度 `Undo ⌘Z`，扣除两处固定元素后的全部水平空间均归动态标题占有。
3. **新增与左侧栏等高齐平的 Board 底部提示栏**：通过共享常量 `MainWindowLayout.paneFooterHeight`（`36pt`）约束 `SidebarView.footerBar` 与 `BoardGridView.boardFooterBar`，使两栏顶部 `1pt` 水平分割线跨过侧栏垂直分割线像素级对齐；`boardFooterBar` 采用 `SageColors.surface` 保持左右工作区色阶分区，并在有卡片和三种空态下均常驻显示。

---

## 2. 非目标

- 不修改 `MainWindowView` 顶栏命令条（`unifiedTopCommandBar`）的视图切换按钮文案（其使用独立的 `L10n.MainWindow.boardMode` / `"main_window.view_mode.board"`，保持不变）。
- 不修改 `BoardGridView` 的背景色体系（`boardSubheader`、画布与 `boardFooterBar` 均保持 `SageColors.surface`，卡片保持 `SageColors.surfaceContainerLowest`）。
- 不修改 `BoardGridView` 的卡片网格布局、拖拽合并、双击快速编辑、右键菜单、`Undo ⌘Z` 徽章文案或三态空视图按钮逻辑。
- 不修改 `HighlightListView` 的 `streamSubheader` 视觉外观、高度、卡片数量文案（`L10n.MainWindow.highlightCount`）或右侧侧栏快捷键提示。
- 不修改 `SidebarView.footerBar` 的内容、文案、快捷设置按钮交互或 `SageColors.surfaceContainerLow` 背景色（仅将垂直内边距收敛为确定性高度 `MainWindowLayout.paneFooterHeight = 36pt`）。
- 不为 `BoardCardView` 内部来源小标题或 `boardFooterBar` 拖拽提示文本添加悬浮气泡。

---

## 3. 详细设计

### 3.1 共享动态标题组件：`LibraryHeaderTitleView`

新建文件 `Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift`，集中定义共享的标题渲染与单来源截断悬浮气泡逻辑：

1. **共享类型与静态辅助方法**：
   - 将原位于 `HighlightListView.swift` 的 `internal struct SingleSourceHeaderTooltipContext` 迁移至 `LibraryHeaderTitleView.swift`（模块内可见性保持 `internal` 不变）。
   - 在 `LibraryHeaderTitleView` 上提供共享静态方法：
     - `static func singleSourceHeaderTooltipContext(for vm: LibraryViewModel, language: ResolvedLanguage?) -> SingleSourceHeaderTooltipContext?`
     - `static func syncHeaderTooltip(targetID: String, isHovered: Bool, isTruncated: Bool, context: SingleSourceHeaderTooltipContext?, anchorView: NSView?, controller: FloatingTooltipPanelController)`
   - **向后兼容既有测试入口**：`HighlightListView` 保留原有 `internal static let headerSourceTooltipTargetID = "highlightList.header.source"`、`singleSourceHeaderTooltipContext(for:language:)` 和 `syncHeaderTooltip(isHovered:isTruncated:context:anchorView:controller:)`，内部直接转发至 `LibraryHeaderTitleView` 的同名方法（默认传入 `Self.headerSourceTooltipTargetID`）。
   - `BoardGridView` 声明自身独立的 `internal static let headerSourceTooltipTargetID = "boardGrid.header.source"`，确保 List ↔ Board 切换时两个视图的 Tooltip target 互不冲突。
2. **组件视图实现**：
   ```swift
   internal struct LibraryHeaderTitleView: View {
       @ObservedObject private var vm: LibraryViewModel
       private let tooltipTargetID: String

       @Environment(\.appLanguage) private var language
       @Environment(\.floatingTooltipControllerOverride) private var tooltipControllerOverride

       @StateObject private var headerAnchorBox = TooltipAnchorBox()
       @State private var isHeaderSourceTruncated: Bool = false
       @State private var isHeaderHovered: Bool = false

       private var tooltipController: FloatingTooltipPanelController {
           tooltipControllerOverride ?? .shared
       }

       @MainActor
       init(vm: LibraryViewModel, tooltipTargetID: String) {
           self.vm = vm
           self.tooltipTargetID = tooltipTargetID
       }

       var body: some View {
           let headerTitle = vm.headerTitle(language: language)
           let tooltipContext = Self.singleSourceHeaderTooltipContext(for: vm, language: language)

           Text(headerTitle)
               .sageText(.titleLg, color: SageColors.onSurface)
               .lineLimit(1)
               .truncationMode(.tail)
               .background(TooltipAnchorView(anchorBox: headerAnchorBox))
               .observeSingleLineTruncation(
                   text: tooltipContext?.displayedHeaderTitle ?? headerTitle,
                   style: .titleLg,
                   prefixText: tooltipContext?.sourcePrefixTitle,
                   hasTrailingSegments: tooltipContext?.hasTrailingSegments ?? false
               ) { truncated in
                   isHeaderSourceTruncated = truncated
               }
               .onHover { hovering in
                   isHeaderHovered = hovering
                   Self.syncHeaderTooltip(
                       targetID: tooltipTargetID,
                       isHovered: hovering,
                       isTruncated: isHeaderSourceTruncated,
                       context: tooltipContext,
                       anchorView: headerAnchorBox.view,
                       controller: tooltipController
                   )
               }
               .onChange(of: isHeaderSourceTruncated) { _, newValue in
                   Self.syncHeaderTooltip(
                       targetID: tooltipTargetID,
                       isHovered: isHeaderHovered,
                       isTruncated: newValue,
                       context: tooltipContext,
                       anchorView: headerAnchorBox.view,
                       controller: tooltipController
                   )
               }
               .onChange(of: tooltipContext) { _, newContext in
                   Self.syncHeaderTooltip(
                       targetID: tooltipTargetID,
                       isHovered: isHeaderHovered,
                       isTruncated: isHeaderSourceTruncated,
                       context: newContext,
                       anchorView: headerAnchorBox.view,
                       controller: tooltipController
                   )
               }
               .onChange(of: vm.isSidebarCollapsed) { _, _ in
                   tooltipController.dismiss(targetID: tooltipTargetID)
               }
               .onDisappear {
                   isHeaderHovered = false
                   tooltipController.dismiss(targetID: tooltipTargetID)
               }
       }
   }
   ```
3. **`HighlightListView` 接入**：
   - `HighlightListView.streamSubheader` 直接使用 `LibraryHeaderTitleView(vm: vm, tooltipTargetID: Self.headerSourceTooltipTargetID)`，移除 `HighlightListView` 中已下沉到共享组件的 `@StateObject headerAnchorBox`、`@State isHeaderSourceTruncated`、`@State isHeaderHovered`、`@Environment(\.floatingTooltipControllerOverride)` 与 `tooltipController` 属性。

### 3.2 `BoardGridView.boardSubheader` 重构

修改 `Sources/JustHighlightsUI/Views/BoardGridView.swift`：

1. 将 `boardSubheader` 调整为固定 `56pt` 高度（`MainWindowLayout.paneHeaderHeight`），移除 `L10n.Board.dragHintShort`（移入底部栏），保留左侧动态标题 + 固定卡片数与右侧固定 `Undo ⌘Z` 徽章：
   ```swift
   private var boardSubheader: some View {
       HStack(spacing: SageSpacing.gutterMD) {
           HStack(alignment: .firstTextBaseline, spacing: SageSpacing.gutterSM) {
               LibraryHeaderTitleView(
                   vm: vm,
                   tooltipTargetID: Self.headerSourceTooltipTargetID
               )

               Text(L10n.Board.cardCount(vm.highlights.count, language: language))
                   .sageText(.monoSm, color: SageColors.onSurfaceVariant, tabularNums: true)
                   .lineLimit(1)
                   .fixedSize()
           }

           Spacer(minLength: SageSpacing.gutterSM)

           SageShortcutBadge(L10n.Board.undoBadge(language: language))
               .fixedSize()
       }
       .padding(.horizontal, SageSpacing.pageMargin)
       .frame(height: MainWindowLayout.paneHeaderHeight)
       .background(SageColors.surface)
   }
   ```
2. **水平空间分配机制**：
   - `Text(L10n.Board.cardCount(...))` 与 `SageShortcutBadge(L10n.Board.undoBadge(...))` 均带 `.fixedSize()`，宽度固定且永不被压缩。
   - `LibraryHeaderTitleView` 是整行唯一的弹性文本视图：标题较短时紧贴卡片数呈现，中间由 `Spacer(minLength: SageSpacing.gutterSM)` 撑开；标题较长时，扣除两处固定元素、`Spacer` 最小间距（`8pt`）、组内间距及左右 `24pt` 内边距后，**剩余全部水平宽度由标题占有**；超出剩余宽度时尾部省略（`…`）并自动激活单来源截断悬停气泡。

### 3.3 `BoardGridView.boardFooterBar` 与 `SidebarView.footerBar` 等高对齐

1. **新增共享底部栏高度常量**（`Sources/JustHighlightsUI/Views/MainWindowView.swift`）：
   - 在 `MainWindowLayout` 中新增：
     ```swift
     static let paneFooterHeight: CGFloat = 36
     ```
   - 该数值与现有 `SidebarView.footerBar` 内容区的自然高度一致（`.monoSm` `16pt` 行高 + 按钮上下各 `2pt` 内边距 = `20pt`，再加原先上下各 `8pt` 的 `gutterSM` 内边距 = `36pt`）。
2. **收敛 `SidebarView.footerBar` 高度**（`Sources/JustHighlightsUI/Views/SidebarView.swift`）：
   - 保留顶部 `1pt` `SageColors.outlineVariant` 分割线与原有 `HStack` 内容（捕获快捷键提示 + `Spacer` + `⚙ ⌘,` 按钮）。
   - 将外层 `HStack` 的 `.padding(.vertical, SageSpacing.gutterSM)` 替换为 `.frame(height: MainWindowLayout.paneFooterHeight)`（`36pt`），确保无论快捷键值是否存在或字体微调，底部栏高度恒定为 `36pt`（含顶部 `1pt` 分割线总高 `37pt`）。
3. **新增 `BoardGridView.boardFooterBar`**（`Sources/JustHighlightsUI/Views/BoardGridView.swift`）：
   - 在 `BoardGridView.body` 的主 `VStack(spacing: 0)` 中，紧跟 `Group { emptyStateView / boardGridScrollView }` 之后挂载 `boardFooterBar`，使其在有卡片和全部三种空态下均常驻在窗口最底部：
     ```swift
     private var boardFooterBar: some View {
         VStack(spacing: 0) {
             Rectangle()
                 .fill(SageColors.outlineVariant)
                 .frame(height: SageBorder.hairline)
                 .reportWorkspacePaneHeaderFrame(.boardFooterDivider)

             HStack(spacing: SageSpacing.gutterSM) {
                 Spacer(minLength: 0)

                 Text(L10n.Board.dragHintShort(language: language))
                     .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                     .lineLimit(1)
                     .truncationMode(.tail)
             }
             .padding(.horizontal, SageSpacing.pageMargin)
             .frame(height: MainWindowLayout.paneFooterHeight)
             .background(SageColors.surface)
             .reportWorkspacePaneHeaderFrame(.boardFooterBar)
         }
     }
     ```
   - **视觉与对齐结果**：
     - 顶部 `1pt` 分割线颜色与粗细同侧栏底部栏完全一致（`SageColors.outlineVariant` / `SageBorder.hairline`），且因二者均贴底并拥有相同的 `36pt` 内容高度，分割线在窗口纵向上像素级齐平。
     - 内容区底色为 `SageColors.surface`，与 Board 画布、Board 子顶栏一致，维持左侧栏（`surfaceContainerLow`）与右侧 Board 工作区（`surface`）在明亮与暗黑模式下的色阶分区。
     - 拖拽提示文本使用原 `.sageText(.bodySm, color: SageColors.onSurfaceVariant)` 样式居右对齐，水平边距采用 `SageSpacing.pageMargin`（`24pt`）与子顶栏右侧 `Undo ⌘Z` 及卡片网格右边距齐平。

### 3.4 本地化清理

- 删除 [Sources/AppLocalization/L10n.swift](../../../Sources/AppLocalization/L10n.swift) 中不再使用的 `L10n.Board.title(language:)`。
- 同步从以下 3 个语言资源文件删除 `"board.title"` 键：
  - `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
  - `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
  - `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- 同步移除 `Tests/AppLocalizationTests/AppLocalizationTests.swift` 中对 `L10n.Board.title` 的 3 行断言。
- 保留 `L10n.MainWindow.boardMode`（`"main_window.view_mode.board"`），用于顶部命令栏的视图模式切换按钮。

### 3.5 布局几何探测扩展

在 `WorkspacePaneHeaderID`（[HighlightListView.swift](../../../Sources/JustHighlightsUI/Views/HighlightListView.swift)）中新增以下 case，供布局对齐测试读取真实宿主窗口中的 SwiftUI 全局 frame：

- `.boardSubheader`、`.boardSubheaderDivider`（挂载于 `BoardGridView` 的 `boardSubheader` 与其下方 `1pt` 分割线）
- `.boardFooterDivider`、`.boardFooterBar`（挂载于 `BoardGridView.boardFooterBar` 的顶部 `1pt` 分割线与内容行）
- `.sidebarFooterDivider`、`.sidebarFooterBar`（挂载于 `SidebarView.footerBar` 的顶部 `1pt` 分割线与内容行）

---

## 4. 数据流与边界条件

1. **全筛选态文案一致性**：
   - `vm.filter.isAll`（含空库、仅搜索、清空筛选后）→ `All Highlights` / `全部高亮` / `全部重點`。
   - 批注范围 / 单来源 / 多来源 / 单标签 / 多标签及任意正交组合 → 由 `vm.headerTitle(language:)` 统一生成，Board View 与 List View 逐字相同。
2. **单来源悬浮气泡防误弹与自动收起**：
   - 全库、仅批注、仅标签、多选来源及 `activeSourceSummary == nil` 的短暂重载态均返回 `nil`，不触发气泡。
   - 单来源叠加长标签（如 `Annotated · Apple Notes · #very-long-tag...`）时，沿用 `TextTruncationEvaluator.isSingleSourceHeaderTruncated` 的前缀宽度判定，仅当来源名本身被截断时弹出完整来源名。
   - 窗口加宽不再截断、筛选变更、来源重命名、侧栏折叠/展开（`⌥⌘S`）、切换回 List View（`⌘2`，触发 `onDisappear`）、窗口失焦/缩放或打开右键菜单时，立即收起对应 `targetID` 的气泡。
3. **空态与极窄窗口稳定性**：
   - 空库、筛选无结果、搜索无结果三种空态下，`boardSubheader` 与 `boardFooterBar` 均保持常驻，高度固定（`56pt` / `36pt`），切换筛选不会引起顶栏或底栏分割线跳动。
   - 极窄窗口下，`boardFooterBar` 内的拖拽提示单行尾部截断（`.lineLimit(1).truncationMode(.tail)`），绝不折行撑破 `36pt` 高度；`boardSubheader` 中 `N cards` 与 `Undo ⌘Z` 不被压缩，动态标题按剩余空间截断并可悬停查看完整来源名。

---

## 5. 测试与验证策略

### 5.1 `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`

- 更新 `boardGridViewRendersLocalizedSubheaderAndCardsAcrossLanguages` 与 `boardGridViewRendersLocalizedEmptyStatesAcrossLanguages`：
  - 将原先对静态 `L10n.Board.title` 的断言替换为对 `vm.headerTitle(language: lang)` 的断言，并增加负向断言确认在 `.all` 状态下不渲染 `"Board View"` / `"看板视图"` / `"看板檢視"`；
  - 覆盖多种筛选组合（`.all`、单来源、多来源、批注 + 单来源 + 标签、3 种空态）在 `en` / `zh-Hans` / `zh-Hant` 三语下的动态标题渲染，同时验证卡片计数、`Undo ⌘Z` 徽章与底部栏 `dragHintShort` 完整渲染。

### 5.2 `Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`

- 新增 Board View 子顶栏与底部栏几何对齐回归测试（在真实 hosted `MainWindowContentView` 的 `.board` 模式下验证）：
  - `MainWindowLayout.paneFooterHeight == 36`；
  - `boardSubheader` 高度等于 `MainWindowLayout.paneHeaderHeight`（`56pt`，容差 `<= 1.5pt`），`boardSubheaderDivider` 紧贴其下；
  - `boardFooterBar` 与 `sidebarFooterBar` 高度均等于 `MainWindowLayout.paneFooterHeight`（`36pt`，容差 `<= 1.5pt`），且 `boardFooterDivider.minY` 与 `sidebarFooterDivider.minY` 齐平（容差 `<= 1.5pt`）；
  - 校验在有卡片态与空态下 `boardFooterBar` 均常驻且与侧栏底部栏齐平；
  - 校验子顶栏中 `Undo ⌘Z` 位于子顶栏区域右侧、拖拽提示位于底部栏区域且居右，且长标题在子顶栏占满扣除固定卡片数与 `Undo ⌘Z` 后的剩余水平空间。

### 5.3 `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`

- 新增 `BoardGridView` 标题单来源截断悬浮气泡集成测试：
  - 验证 `BoardGridView.headerSourceTooltipTargetID != HighlightListView.headerSourceTooltipTargetID`；
  - 在窄宽 hosted `BoardGridView` 窗口下（单来源 + 批注 + 标签组合），验证悬停显示完整来源名且位于标题锚点正下方；
  - 验证 `isTruncated` 变为 `false`（模拟加宽）、切换 `vm.filter = .all`、切换多来源、以及调用 `vm.toggleSidebar()` 时气泡均立即收起。

### 5.4 `Tests/AppLocalizationTests/AppLocalizationTests.swift` 与全量验收

- 移除已删除 `L10n.Board.title` 的 3 行断言，确认全量三语本地化一致性测试通过。
- 执行全量 `swift test`（在纯 CLT 环境下按 `scripts/bundle-app.sh` 同样方式配置 `SDKROOT`），确认所有测试套 100% 通过且零新增编译警告。
- 执行 `./scripts/bundle-app.sh` 并校验 `codesign --verify --deep --strict build/JustHighlights.app`。
- 真机目视验证：
  - 明亮与暗黑模式下 List ↔ Board 切换时，子顶栏高度与分割线齐平无跳动；
  - 侧栏底部栏与 Board 底部栏顶部 `1pt` 分割线无缝对齐，底色保持 `surfaceContainerLow` vs `surface` 分区，提示文案居右展示；
  - Board 模式下切换全部/批注/单来源/多来源/标签筛选，标题与 List View 完全一致；单来源长标题在窄宽下截断并悬停显示完整来源名气泡。
