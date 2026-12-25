# JustHighlights 快捷批注与快速编辑弹窗顶栏精简设计规格

- **日期**：2026-12-25
- **状态**：待评审
- **目标范围**：移除 `QuickNotePanel`（`QuickNoteContentView`）与 `QuickEditHighlightSheet` 顶栏中与底部「取消」按钮功能重合的右上角 `×` 关闭按钮；将 `QuickNotePanel` 顶栏快捷键徽章移至右侧对齐（与 `ToastSavedView` 顶栏一致）；同步移除 `QuickEditHighlightSheet` 顶栏中的时间信息（`· yyyy-MM-dd HH:mm`）及对应私有格式化代码。

---

## 1. 背景与目标

当前两个高频编辑浮窗/弹窗的顶栏存在以下冗余元素：
1. **`QuickNotePanel`（`QuickNoteContentView.headerSection`）**：左下角已有带 `Esc` 提示的「取消」按钮，右上角又重复放置了一个 `32×32` 的 `×` 关闭按钮；且因为 `×` 占据最右侧，快捷键徽章（如 `⌥⇧N`）被迫紧贴标题左侧，与 `ToastSavedView` 顶栏（左侧图标+标题、右侧快捷键徽章）的左右对称风格不统一。
2. **`QuickEditHighlightSheet`（`headerSection`）**：右下角已有绑定 `.cancelAction`（`Esc`）的「取消」按钮，右上角同样重复放置了 `32×32` 的 `×` 关闭按钮；同时副标题行拼接了 `· yyyy-MM-dd HH:mm` 创建时间，在编辑场景下属于非必要噪音并挤压长来源标题的展示宽度。

此外，在当前架构下两个窗口的 `⌘W` 均保持无效（`QuickNotePanel` 为无 `.closable` 的 `.borderless` 悬浮窗，`QuickEditHighlightSheet` 为 macOS 原生模态 `.sheet`），去掉右上角 `×` 后，两者的取消/关闭交互将完全收敛并统一为「底部取消按钮 + `Esc` 键」。

### 核心目标

- **`QuickNotePanel` 顶栏精简与右对齐**：
  - 移除右上角 `×` 关闭按钮。
  - 将 `SageShortcutBadge(shortcutText)` 移至 `Spacer` 之后（顶栏右对齐），与 `ToastSavedView.headerRow` 保持一致的左右视觉平衡。
  - 保留快捷键动态更新（`KeyboardShortcuts_shortcutByNameDidChange`）、窗口拖拽（`isMovableByWindowBackground = true`）、动态高度测量与夹紧、以及底栏「取消（`Esc`）」/「保存并查看（`⇧⌘↩`）」/「保存（`⌘↩`）」全部功能。
- **`QuickEditHighlightSheet` 顶栏精简**：
  - 移除右上角 `×` 关闭按钮。
  - 移除副标题行中的 `· yyyy-MM-dd HH:mm` 时间文本，副标题仅展示单行尾部截断的 `detail.source.title`，占满右侧剩余宽度。
  - 移除不再被调用的私有静态辅助成员 `dateFormatter` 与 `formatTimestamp(_:)`。
  - 保留 `560pt` 弹窗宽度、正文中文字体防顶裁 `sageTextEditorVerticalInset`、批注区、标签输入与推荐芯片、以及底栏快捷键提示 /「取消（`Esc`）」/「保存修改（`⌘↩`）」全部功能。

---

## 2. 非目标

- **不移除 `L10n.App.close`**：`AppLocalization` 中的 `L10n.App.close` 属于公共本地化键并已有 `AppLocalizationTests` 覆盖，保持不变。
- **不启用 `⌘W` 关闭**：`QuickNotePanel` 维持 `.borderless` 且不重写 `performClose(_:)`，`QuickEditHighlightSheet` 维持原生 `.sheet` 行为；两者的取消入口均保持为底部「取消」按钮与 `Esc`。
- **不改动其他窗口或视图**：不修改 `ToastPanelController`、`OnboardingView`、`SettingsView`、`SidebarView` 的来源重命名/合并弹窗，也不修改 `BoardCardView`、`HighlightListView`、`HighlightInspectorView` 中的时间显示逻辑。
- **不改动快捷键、存储层或捕获逻辑**：不涉及 `CaptureEngine`、`CaptureCoordinator`、`Storage` 或 `CoreModel`。

---

## 3. 详细设计

### 3.1 `QuickNoteContentView.headerSection`（`Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`）

修改 `QuickNoteContentView.headerSection`：

1. 删除局部变量 `closeShape` 以及右上角的 `Button(action: onCancel)`（含 `xmark` 图标、`SageIconButtonStyle(size: 32)`、背景/描边、`.help` 与 `.accessibilityLabel`）。
2. 将 `SageShortcutBadge(shortcutText)` 移动到 `Spacer(minLength: SageSpacing.gutterSM)` 之后，使顶栏结构变为：
   ```swift
   HStack(spacing: SageSpacing.gutterSM) {
       RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
           .fill(SageColors.primary)
           .frame(width: 28, height: 28)
           .overlay {
               Image(systemName: "square.and.pencil")
                   .font(.system(size: 14, weight: .medium))
                   .foregroundStyle(SageColors.onPrimary)
           }

       Text(L10n.QuickNote.windowTitle(language: language))
           .sageText(.titleMd, color: SageColors.onSurface)
           .lineLimit(1)

       Spacer(minLength: SageSpacing.gutterSM)

       SageShortcutBadge(shortcutText)
   }
   .padding(.horizontal, SageSpacing.gutterXL)
   .padding(.vertical, SageSpacing.gutterMD)
   .background(SageColors.surfaceContainerLow)
   ```
3. **尺寸与动态高度行为**：
   - 顶栏高度由 `28pt` 图标 + 上下各 `12pt` 内边距决定（`52pt`，较原先 `32pt` 按钮撑起的 `56pt` 紧凑 `4pt`）。
   - `QuickNoteHeightReporterLayout` 与 `QuickNoteHeightTracker` 仍动态测量 `header` / `body` / `footer` 高度，`QuickNotePanelController` 仍保持 `panelWidth = 512`、`defaultPanelHeight = 448`、`minPanelHeight = 420`、`maxPanelHeight = 580` 及 `clampedPanelFrame` 逻辑不变。
4. **取消/关闭路径**：
   - 底栏左下角 `Button(action: onCancel)`（「取消 Esc」）与 `QuickNotePanel.performKeyEquivalent` / `cancelOperation` 中的 `Esc`（含中文输入法 `hasMarkedText` 守卫）继续调用 `controller.dismiss()`。

### 3.2 `QuickEditHighlightSheet.headerSection`（`Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift`）

修改 `QuickEditHighlightSheet`：

1. 在 `headerSection` 中：
   - 删除局部变量 `closeShape` 以及右上角的 `Button { dismiss() }`（含 `xmark` 图标、`SageIconButtonStyle(size: 32)`、背景/描边、`.help` 与 `.accessibilityLabel`）。
   - 将原副标题 `HStack`（`detail.source.title` + `· formatTimestamp(detail.highlight.createdAt)`）简化为单一 `Text(detail.source.title)`。
   - 保留 `Spacer(minLength: 0)` 以确保内容左对齐且来源标题可延展至顶栏右侧内边距。
   - 调整后的顶栏结构：
     ```swift
     HStack(spacing: SageSpacing.gutterMD) {
         RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
             .fill(SageColors.primary)
             .frame(width: 32, height: 32)
             .overlay {
                 Image(systemName: detail.source.kind.sidebarSymbolName)
                     .font(.system(size: 16, weight: .medium))
                     .foregroundStyle(SageColors.onPrimary)
             }

         VStack(alignment: .leading, spacing: 2) {
             Text(L10n.QuickEdit.title(language: language))
                 .sageText(.titleMd, color: SageColors.onSurface)
                 .lineLimit(1)

             Text(detail.source.title)
                 .sageText(.labelSm, color: SageColors.onSurfaceVariant)
                 .lineLimit(1)
                 .truncationMode(.tail)
         }

         Spacer(minLength: 0)
     }
     .padding(.horizontal, SageSpacing.gutterXL)
     .padding(.vertical, SageSpacing.gutterLG)
     .background(SageColors.surfaceContainerLow)
     ```
2. 清理死代码：删除 `QuickEditHighlightSheet` 底部不再使用的 `private static let dateFormatter` 与 `private static func formatTimestamp(_:)`。
3. **取消/关闭路径**：
   - 底栏「取消」按钮（`.keyboardShortcut(.cancelAction)`）与 `Esc` 键继续调用 `dismiss()`。

---

## 4. 测试与验证策略

### 4.1 `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`

现有测试中，有 3 个 live `QuickNotePanel` 用例依赖 `hostedTopRightActionProxy(in: panel)` 来验证顶栏贴顶、未裁剪以及点击 `×` 关闭。本次同步调整并新增针对性回归断言：

1. **顶栏结构与右对齐验证**：
   - 验证 live `QuickNotePanel` 顶栏区域（滚动容器外、窗口上半区）**不存在**可点击关闭按钮代理（不再有右上角 `×` 按钮）。
   - 验证顶栏仍完整渲染三语标题与快捷键徽章（如 `⌥⇧N`），且无顶部标题栏安全区空隙（`contentView.safeAreaInsets.top == 0` 且顶栏文本/内容紧贴上边缘）。
   - 验证在 live `QuickNotePanel` 中，快捷键徽章文本位于标题文本右侧（靠近顶栏右侧，右对齐布局）。
2. **底栏取消与防裁剪验证**：
   - 将原 `liveQuickNotePanelHasNoTitlebarSafeAreaGapAndCloseButtonWorks` 更新为验证顶栏无安全区空隙、无顶栏关闭按钮，且点击底栏左下角 **Cancel** 按钮可正常 `dismiss()` 关闭面板（`controller.isPresented == false`）。
   - 在 `liveQuickNotePanelClampsExpansionToMaxHeightAndShrinksOnCollapse` 与 `liveQuickNotePanelClampsToCompactVisibleFrameWithoutClippingChrome` 中，改用底栏左下角 Cancel 按钮、底栏右下角 Save 按钮以及非滚动顶栏边界/文本位置，验证展开/收起与 `460pt` 紧凑屏幕下顶栏与底栏均严格位于 `contentView.bounds` 内且按钮可点击。
   - 移除不再使用的 `hostedTopRightActionProxy(in:)`，改为使用顶栏无按钮检查（校验滚动容器外上半区无按钮代理）与 `hostedBottomLeftActionProxy(in:)`（定位底栏 Cancel 按钮），保证测试代码零死代码。

### 4.2 `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`

在 `QuickEditHighlightSheet` 测试套件中补充并强化断言：

1. **三语内容与无时间戳验证**：
   - 保留对 `560pt` 宽度、主标题（`L10n.QuickEdit.title`）、来源标题（`detail.source.title`）、可选批注标签、标签区与底栏按钮的断言。
   - 新增负向断言：验证三语渲染结果中**不包含**格式化的创建时间文本（如 `yyyy-MM-dd HH:mm` 或 `"· "` 拼接串）。
2. **无顶栏关闭按钮验证**：
   - 在 hosted `QuickEditHighlightSheet` 窗口中，检查顶栏区域（如 `maxY` 顶部 `72pt` 范围内）**不存在**任何按钮/可点击动作代理（`KeyViewProxy` / `NSButton`），确认右上角 `×` 已完全移除，且底栏「取消」与「保存修改」按钮正常存在并可点击。

### 4.3 全量构建与打包验证

- 全量执行 `swift test`（纯 CLT 环境下按 `scripts/bundle-app.sh` 同样方式设置 `SDKROOT`），确认所有测试套 100% 通过且零新增编译警告。
- 执行 `./scripts/bundle-app.sh` 并验证 `codesign --verify --deep --strict build/JustHighlights.app`。
- 真机验证 `QuickNotePanel`（`Capture with note` 与 `Quick Save → Add note`）及 `QuickEditHighlightSheet`（看板双击卡片）顶栏视觉与取消/保存交互。
