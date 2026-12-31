# JustHighlights 右侧详情栏内容自适应高度与 5:3:2 封顶布局设计规格

- **日期**：2026-12-31
- **状态**：设计已确认，待规格复核
- **关联前置规格**：`docs/superpowers/specs/2026-12-24-list-splitview-and-inspector-layout-design.md`
- **目标范围**：
  1. 解决列表模式下右侧详情栏（`HighlightInspectorView`）在大屏中内容较短时（尤其是标签区）被强制按 `5 : 3 : 2` 拉得过高、留白过多的问题；
  2. 将「捕获摘录」「批注」「标签」三区块的纵向尺寸策略调整为：**固定初始最小高度 + 随实际内容自适应增高 + 按 `5 : 3 : 2` 比例封顶（超出则区块内部滚动）**；
  3. 保持「来源元数据卡片（`sourceMetadataCard`）」固有高度不变，且在视口有剩余空间时继续稳居视口底部（距底边 `32pt`），在矮窗或内容超出视口时于单一 `ScrollView` 内无缝退化为整页一体滚动。

---

## 1. 背景与目标

### 1.1 现状问题

在 2026-12-24 的自适应布局改动后，`HighlightInspectorView` 在高度充裕的大屏窗口下将可用净高度（`viewportHeight - 160 - sourceCardHeight`）**无条件按 `5 : 3 : 2` 全部撑满**给「捕获摘录」「批注」「标签」三个区块：

- 例如在三区可用总高为 `1400pt` 的大屏窗口下，即便当前高亮只有两行摘录、没有批注、只有 1 个标签，三区块也会被硬撑成 `700pt / 420pt / 280pt`。
- 其中**标签区（20%）**尤为明显：仅 1 行胶囊却占据近 `280pt` 的纵向高度，下方产生大面积空白；摘录与批注卡片在短内容时也显得空洞松散。

### 1.2 核心目标

1. **固定初始最小高度**：三区块各自拥有紧凑且统一的初始最小高度：
   - **捕获摘录**：默认 3 行 `.quoteLg` 文字高度（含卡片内边距与区块标题）；
   - **批注**：默认 3 行 `.bodyMd` 文字高度（含卡片内边距与区块标题）；
   - **标签**：默认 1 行胶囊高度（含区块标题）。
2. **随实际内容增长，严格按 `5 : 3 : 2` 封顶**：
   - 保持既有的 `5 : 3 : 2` 比例作为各区块的**最大高度上限（Cap）**；
   - 实际内容超出初始高度时，区块随内容自然增高（无多余滚动条）；
   - 实际内容超过对应比例上限时，区块锁定在该上限高度，由区块内部滚动条（摘录/批注为 `TextEditor` 内部滚动，标签为内置垂直 `ScrollView`）承接溢出；
   - 标签区的实际内容高度包含「已选标签 + 添加按钮/输入框 + 下方建议标签」全部内容。
3. **来源元数据卡片固有高度不变且视口有余量时沉底**：
   - 来源元数据卡片继续保留按来源类型与文件状态决定的固有高度；
   - 当四区块加间距总高度小于右侧视口高度时，来源元数据卡片依然贴齐视口底部（距底边 `32pt`）；
   - 当总高度超过视口高度（如 `600pt` 最小窗口）时，与上方三区块一起在单一 `ScrollView` 中整页一体滚动，不重建视图、不丢失输入焦点。

---

## 2. 非目标

- 不修改 `MainWindowView` 中 `HSplitView` 的分栏宽度策略及 `MainWindowLayout` 最小尺寸约束（`sidebarWidth = 256`、`highlightListMinWidth = 320`、`inspectorMinWidth = 420`、`minimumWindowWidth = 1000`、`minimumWindowHeight = 600`、`paneHeaderHeight = 56`）。
- 不修改右侧栏横向全宽铺满规则（左右边距仍为 `SageSpacing.section = 32pt`，与顶栏 `actionToolbar` 对齐）。
- 不修改右侧栏空选择态（`emptySelectionInspector`）和多选态（`multiSelectionInspector`）。
- 不修改看板视图（`BoardGridView`）、左侧栏（`SidebarView`）、快捷编辑弹窗（`QuickEditHighlightSheet`）或浮动面板。
- 不修改自动保存防抖逻辑、标签增删逻辑、CJK 顶部防裁剪机制或本地化文案。

---

## 3. 纵向布局架构与高度计算模型（`Sources/JustHighlightsUI/Views/HighlightInspectorView.swift`）

### 3.1 单一 `ScrollView` 双态无缝容器

保留 `detailInspector(_ detail:)` 的三层外框（`actionToolbar 56pt` + `1pt` 分割线 + 单一 `ScrollView`），在 `ScrollView` 内通过「上部三区 `VStack` + 弹性 `Spacer` + 底部 `sourceMetadataCard`」实现宽裕态沉底与矮窗态整页滚动的无缝衔接：

```text
┌──────────────────────────────────────────────────────────────┐
│ actionToolbar (56pt, horizontal padding 32pt)                │
├──────────────────────────────────────────────────────────────┤ ← hairline (1pt)
│ ScrollView（视口高 = measuredViewportHeight，顶部紧贴分割线）   │
│  └─ VStack(alignment: .leading, spacing: 0)                  │
│      ├─ VStack(alignment: .leading, spacing: 32pt)           │
│      │   ├─ quoteSection  (height = layout.quoteHeight)      │ ← clamp(content, 152, quoteCap)
│      │   ├─ noteSection   (height = layout.noteHeight)       │ ← clamp(content, 113, noteCap)
│      │   └─ tagsSection   (height = layout.tagsHeight)       │ ← clamp(content,  52, tagsCap)
│      ├─ Spacer(minLength: 32pt)                              │ ← 视口有余量时吸收剩余高度，推动来源卡片沉底
│      └─ sourceMetadataCard (固有高度，实时测量上报不变)          │
│     .padding(32pt)                                           │
│     .frame(                                                  │
│         maxWidth: .infinity,                                 │
│         minHeight: measuredViewportHeight > 0                │
│             ? measuredViewportHeight : nil,                  │
│         alignment: .topLeading                               │
│     )                                                        │
└──────────────────────────────────────────────────────────────┘
```

关键几何性质：

1. **视口有余量时（内容总高 ≤ `measuredViewportHeight`）**：
   - `.padding(32pt)` 在 `.frame(minHeight: measuredViewportHeight)` 之内，使容器整体高度恰好等于 `measuredViewportHeight`；
   - `Spacer(minLength: 32pt)` 吸收全部多余垂直空间，将 `sourceMetadataCard` 精确推至视口底部上方 `32pt` 处；
   - 外层 `ScrollView` 文档高度等于视口高度，不产生多余外层滚动。
2. **内容超过视口时（例如 `600pt` 最小窗口）**：
   - `Spacer(minLength: 32pt)` 收缩至最小长度 `32pt`（与上方区块间距完全一致）；
   - 容器自然超出 `measuredViewportHeight`，同一个 `ScrollView` 自动启用整页一体滚动；
   - 拖拽窗口高度跨过临界值时不触发 `if/else` 视图树重建，`TextEditor` 焦点与光标位置完全保留。
3. **顶栏对齐测试兼容**：
   - 外层 `ScrollView` 依然紧贴 `inspectorDivider` 下方 `y = 0`，完全满足既有 `MainWindowLayoutAlignmentTests` 的顶边对齐断言。

### 3.2 统一标题行与固定初始最小高度

三个区块的标题行统一设置 `.frame(height: 18)`（`InspectorVerticalLayoutMetrics.sectionHeaderHeight = 18pt`，兼容英文 `ProzaLibre` / `RedHatMono` 与中文 `PingFang SC` 字体行高且不裁剪），加上标题与内容区间距 `SageSpacing.gutterSM = 8pt`，形成精确且跨语言一致的头部开销 `sectionHeaderChrome = 26pt`：

| 区块 | 正文初始基准 | 正文最小高度 | 区块最小总高（含 `26pt` 头部） | 保底比例上限（`totalCap = 400pt`） |
| --- | --- | --- | --- | --- |
| 捕获摘录 (`quoteSection`) | 3 行 `.quoteLg`（`30 × 3 = 90pt`）+ 卡片上下内边距 `36pt`（含 `cjkTopOverflowInset`） | `126pt` | **`152pt`** | `200pt`（`50%`） |
| 批注 (`noteSection`) | 3 行 `.bodyMd`（`21 × 3 = 63pt`）+ 卡片上下内边距 `24pt` | `87pt` | **`113pt`** | `120pt`（`30%`） |
| 标签 (`tagsSection`) | 1 行胶囊高度（`26pt`，容纳 `.labelMd` + 上下 padding + 边框） | `26pt` | **`52pt`** | `80pt`（`20%`） |
| **合计** | — | **`239pt`** | **`317pt`** | **`400pt`** |

> 所有区块的初始最小总高均严格小于各自在保底总高 `400pt` 下的比例上限（`152 < 200`、`113 < 120`、`52 < 80`），因此即使在 `600pt` 最小窗口下也始终满足 `minSectionHeight < capHeight`，不会出现上下界倒挂。

### 3.3 纯函数布局计算契约

更新 `HighlightInspectorView.swift` 内的可独立单测值类型与纯函数：

```swift
internal struct InspectorVerticalSectionLayout: Equatable, Sendable {
    let totalCapHeight: CGFloat
    let quoteCapHeight: CGFloat
    let noteCapHeight: CGFloat
    let tagsCapHeight: CGFloat

    let quoteHeight: CGFloat
    let noteHeight: CGFloat
    let tagsHeight: CGFloat

    /// `true` 表示当前渲染总高度（含三区块、来源卡片与固定纵距）超过视口高度，
    /// 外层单一 `ScrollView` 进入整页一体滚动状态。
    let isCompactWholePageScroll: Bool
}

internal enum InspectorVerticalLayoutMetrics {
    static let baseSectionsTotalHeight: CGFloat = 400
    static let quoteWeight: CGFloat = 5
    static let noteWeight: CGFloat = 3
    static let tagsWeight: CGFloat = 2
    static let totalWeight: CGFloat = quoteWeight + noteWeight + tagsWeight // 10

    static let verticalPadding: CGFloat = SageSpacing.section // 32
    static let sectionSpacing: CGFloat = SageSpacing.section  // 32
    static let scrollVerticalChrome: CGFloat = verticalPadding * 2 + sectionSpacing * 3 // 160

    static let sectionHeaderHeight: CGFloat = 18
    static let sectionHeaderGutter: CGFloat = SageSpacing.gutterSM // 8
    static let sectionHeaderChrome: CGFloat = sectionHeaderHeight + sectionHeaderGutter // 26
    static let contentHeightSlack: CGFloat = 2

    static let quoteDefaultLineCount: CGFloat = 3
    static let quoteCardVerticalPadding: CGFloat = max(36, SageTextStyle.quoteLg.cjkTopOverflowInset * 2)
    static let quoteMinBodyHeight: CGFloat =
        SageTextStyle.quoteLg.lineHeight * quoteDefaultLineCount + quoteCardVerticalPadding // 126
    static let quoteMinSectionHeight: CGFloat = sectionHeaderChrome + quoteMinBodyHeight    // 152

    static let noteDefaultLineCount: CGFloat = 3
    static let noteCardVerticalPadding: CGFloat = 24
    static let noteMinBodyHeight: CGFloat =
        SageTextStyle.bodyMd.lineHeight * noteDefaultLineCount + noteCardVerticalPadding    // 87
    static let noteMinSectionHeight: CGFloat = sectionHeaderChrome + noteMinBodyHeight      // 113

    static let tagsMinBodyHeight: CGFloat = 26
    static let tagsMinSectionHeight: CGFloat = sectionHeaderChrome + tagsMinBodyHeight      // 52
}
```

纯函数签名与步骤：

```swift
internal static func resolvedVerticalSectionLayout(
    availableViewportHeight: CGFloat,
    sourceCardHeight: CGFloat,
    quoteBodyContentHeight: CGFloat,
    noteBodyContentHeight: CGFloat,
    tagsBodyContentHeight: CGFloat
) -> InspectorVerticalSectionLayout
```

计算步骤：

1. **输入防护**：对 5 个 `CGFloat` 参数分别消毒——若 `!value.isFinite || value <= 0`，按 `0` 处理。
2. **计算 `5 : 3 : 2` 比例上限（Cap）**：
   - `availableSectionsHeight = max(0, sanitizedViewportHeight - scrollVerticalChrome - sanitizedSourceCardHeight)`
   - `totalCapHeight = max(baseSectionsTotalHeight, availableSectionsHeight)`
   - `quoteCapHeight = totalCapHeight * (quoteWeight / totalWeight)`
   - `noteCapHeight = totalCapHeight * (noteWeight / totalWeight)`
   - `tagsCapHeight = totalCapHeight - quoteCapHeight - noteCapHeight`（减法消除浮点累积误差，确保三者之和精确等于 `totalCapHeight`）
3. **计算三区块最终渲染高度（区间钳位）**：
   - `quoteHeight = min(sectionHeaderChrome + max(quoteMinBodyHeight, sanitizedQuoteBody), max(quoteMinSectionHeight, quoteCapHeight))`
   - `noteHeight = min(sectionHeaderChrome + max(noteMinBodyHeight, sanitizedNoteBody), max(noteMinSectionHeight, noteCapHeight))`
   - `tagsHeight = min(sectionHeaderChrome + max(tagsMinBodyHeight, sanitizedTagsBody), max(tagsMinSectionHeight, tagsCapHeight))`
4. **整页滚动判定**：
   - `renderedTotal = quoteHeight + noteHeight + tagsHeight + sanitizedSourceCardHeight + scrollVerticalChrome`
   - `isCompactWholePageScroll = sanitizedViewportHeight <= 0 || renderedTotal > sanitizedViewportHeight + 0.5`

### 3.4 典型场景数值验证

以普通网页/PDF 来源卡片固有高度 `108pt` 为例：

| 窗口 / 视口情形 | 三区总上限 (`totalCapHeight`) | 各区上限 (`5 : 3 : 2`) | 短内容（2行摘录 / 空批注 / 1行标签） | 超长内容（全部溢出） | 来源卡片行为 |
| --- | --- | --- | --- | --- | --- |
| 超大屏（`viewport = 1668pt`） | `1400pt` | `700 / 420 / 280pt` | `152 / 113 / 52pt`（紧凑无内滚） | `700 / 420 / 280pt`（精确 `5:3:2` + 内滚） | 稳居视口底部（距底 `32pt`），无外层滚动 |
| 大屏（`viewport = 1286pt`） | `1018pt` | `509 / 305.4 / 203.6pt` | `152 / 113 / 52pt`（紧凑无内滚） | `509 / 305.4 / 203.6pt`（精确 `5:3:2` + 内滚） | 稳居视口底部（距底 `32pt`），无外层滚动 |
| 最小矮窗 `600pt`（`viewport = 486pt`） | `400pt`（保底） | `200 / 120 / 80pt` | `152 / 113 / 52pt`（内容总高 `585pt > 486pt`） | `200 / 120 / 80pt`（内滚，内容总高 `668pt > 486pt`） | 紧随标签下方 `32pt`，整页一体滚动 |

---

## 4. 实时内容高度测量机制与边界处理

### 4.1 摘录 / 批注 `TextEditor` 只读测高观察器（`Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift`）

新增轻量级修饰器 `.sageTextEditorContentHeightObserver(resetID:text:onContentHeightChange:)`，与既有的 `.sageTextEditorVerticalInset(_:)` 并列存在、互不侵入：

1. **精确定位与隔离**：
   - 复用既有 `SageTextEditorInsetHelper.locateMatchingTextView(for: anchorView)` 通过窗口坐标 frame 匹配定位当前 `TextEditor` 对应的 `NSTextView`，确保同屏内的摘录编辑器与批注编辑器彼此完全隔离。
   - 必须直接挂载在 `TextEditor` 上（位于外层 `.padding(...)` 之前），使 `AnchorView` 与底层 `NSScrollView` 拥有完全一致的窗口 frame。
2. **严格只读契约**：
   - 观察器**严禁修改** `textView.textContainerInset` 或任何排版属性，保证 `CJKQuoteTopClippingTests` 断言（`quoteTextView.textContainerInset.height == quoteLg.cjkTopOverflowInset` 且 `noteTextView.textContainerInset.height == 0`）100% 不回归。
3. **TextKit 2 / TextKit 1 精确排版测高**：
   - **TextKit 2（`textView.textLayoutManager`）**：
     - 调用 `textLayoutManager.ensureLayout(for: textLayoutManager.documentRange)`；
     - 取 `usageBoundsForTextContainer.maxY` 与反向枚举末行 fragment（`enumerateTextLayoutFragments(from: documentRange.endLocation, options: [.reverse, .ensuresLayout])`）的 `layoutFragmentFrame.maxY` 的较大值（准确覆盖末尾换行符产生的空行）。
   - **TextKit 1 回退（`textView.layoutManager` + `textView.textContainer`）**：
     - 调用 `layoutManager.ensureLayout(for: textContainer)`；
     - 取 `layoutManager.usedRect(for: textContainer).height`（包含 `extraLineFragmentRect`）。
   - 最终上报 `ceil(usedTextHeight + textView.textContainerInset.height * 2)`。
4. **触发时机、防抖与零反馈环保证**：
   - **触发源**：
     1. 视图挂载到窗口（`viewDidMoveToWindow`）+ 一次主线程异步跟进 pass（等待 SwiftUI 完成首次 `NSTextView` 布局与 `VerticalInsetAnchor` 生效）；
     2. `text` 或 `resetID` 参数变化（用户输入、粘贴、撤销、切换高亮；当 `resetID` 变化时清空 `Coordinator` 内部缓存的 `lastReportedHeight`，确保两条高度恰好相同的不同高亮切换时仍会重新上报）；
     3. `AnchorView` **宽度**变化超过 `0.5pt`（窗口横向缩放、拖动 `HSplitView` 分割线或侧栏展开/收起导致文本重新折行）；
     4. 检测到 `textView.textContainerInset.height` 相对上次测量值变化超过 `0.5pt`（消除与 `.sageTextEditorVerticalInset` 的挂载时序竞争）。
   - **绝不因纵向高度变化重触发**：单纯纵高变化不触发重算，且回调带 `> 0.5pt` 变化阈值过滤，从结构上杜绝高度振荡环路。

#### 卡片正文所需总高度换算（`HighlightInspectorView` 内）

- **摘录 (`quoteSection`)**：
  - `quoteOuterVerticalPadding = max(0, 18 - SageTextStyle.quoteLg.cjkTopOverflowInset) * 2`
  - `quoteBodyContentHeight = measuredQuoteTextHeight > 0 ? measuredQuoteTextHeight + quoteOuterVerticalPadding + contentHeightSlack : 0`
  - 说明：`measuredQuoteTextHeight` 已含 `textContainerInset.height * 2`（约 `16pt`），叠加上下外侧 padding（约 `20pt`）恰好为 `36pt`，与 `quoteMinBodyHeight` 完全对齐；加 `2pt` 缓冲避免恰好等于内容高时误现滚动条。
- **批注 (`noteSection`)**：
  - `noteOuterVerticalPadding = 12 * 2`（`24pt`，`noteTextView.textContainerInset.height == 0`）
  - `noteBodyContentHeight = measuredNoteTextHeight > 0 ? measuredNoteTextHeight + noteOuterVerticalPadding + contentHeightSlack : 0`

### 4.2 标签区内容高度测量（`HighlightInspectorView.tagsSection`）

- 保持现有内部结构不变：顶部固定 `SageSectionHeader`（`.frame(height: 18)`），下方 `ScrollView(.vertical, showsIndicators: true)`（配合 `.scrollBounceBehavior(.basedOnSize)`）包裹包含「已选标签 + 添加按钮/输入框 + 建议标签（最多 8 条）」的内层 `VStack`。
- 在内层 `VStack` 上附加 `.padding(.vertical, 1)`（防止胶囊上下 `1pt` 描边被裁切）及隐藏 `GeometryReader` + `PreferenceKey`（`InspectorTagsContentHeightKey`），带 `> 0.5pt` 阈值防抖回传至 `@State private var measuredTagsContentHeight: CGFloat`。
- 换算：`tagsBodyContentHeight = measuredTagsContentHeight > 0 ? ceil(measuredTagsContentHeight) + contentHeightSlack : 0`。
- 内层 `VStack` 高度仅依赖右栏宽度与标签数组，完全独立于外层 `tagsSection` 的 `.frame(height:)`，零反馈环。

### 4.3 高亮切换与状态重置

- 在 `loadDrafts(from:)`（即选中高亮 ID 变化或视图初始化）时，将 `measuredQuoteTextHeight`、`measuredNoteTextHeight`、`measuredTagsContentHeight` 立即清零（`0`），随后由新一轮布局测量重新上报（配合 `resetID: detail.id` 清空观察器内部缓存）：
  - 从超长高亮切换到短高亮时，三区块立即回落到 `152 / 113 / 52pt` 初始最小高度，绝不残留上一条高亮的膨胀高度。
- 在同一高亮保持选中、外部异步刷新更新文本/标签时，`updateNSView` 与 `PreferenceKey` 自动感知最新内容并平滑调整高度。

---

## 5. 测试与验证策略

### 5.1 单元测试与托管 `NSWindow` 几何测试（`Tests/JustHighlightsUITests/ListSplitViewAndInspectorLayoutTests.swift`）

1. **纯函数 `resolvedVerticalSectionLayout` 单测**：
   - 非法值消毒：`NaN`、`+infinity`、`-infinity`、`0`、负值输入在全部 5 个参数下均安全回退且 `quoteCapHeight + noteCapHeight + tagsCapHeight == totalCapHeight`。
   - 短内容初始高度：大屏（如 `viewport = 1668, sourceCard = 108` → `totalCap = 1400`）下内容高度为 `0` 或小于最小值时，三区块严格保持 `152 / 113 / 52pt`，`isCompactWholePageScroll == false`。
   - 中等内容自适应增长：内容高度介于初始高度与比例上限之间时，各区块精确等于 `sectionHeaderChrome + bodyContentHeight`，且彼此独立互不挤压。
   - 超长内容 `5 : 3 : 2` 封顶：三区内容均溢出时，精确钳位到 `quoteCap / noteCap / tagsCap`（严格 `5 : 3 : 2`）。
   - 来源卡片高度变体（纯应用 `58pt`、网页/PDF `108pt`、PDF 缺失警告 `175pt`）：正确动态重算 `totalCapHeight`、`5 : 3 : 2` 上限及 `isCompactWholePageScroll`。
2. **大屏托管 `NSWindow`（`1100 × 1100`）端到端几何测试**：
   - **短内容高亮**（1 行摘录、空批注、1 个标签且库中无多余建议标签）：
     - 四区块横向铺满右栏并与顶栏左右对齐；
     - 摘录、批注、标签均保持在初始最小高度附近（显著低于旧版强撑的 `5 : 3 : 2` 高度），不再出现大块留白；
     - 来源元数据卡片底边依然精确停靠在视口底部上方 `32pt` 处，外层 `ScrollView` 无溢出滚动。
   - **中等内容高亮**（多行摘录、多行批注、多行已选+建议标签）：
     - 三区块实测高度均大于各自初始最小高度且小于各自 `5 : 3 : 2` 上限；
     - 来源元数据卡片仍精确停靠底部。
   - **超长内容高亮**（数十行摘录、数十行批注、大量已选与建议标签）：
     - 三区块实测高度严格满足 `5 : 3 : 2` 封顶比例（容差 `≤ 2pt`），且各自内部滚动条激活（`docHeight > clipHeight`）；
     - 来源元数据卡片精确停靠底部（距底 `32pt`）。
   - **切换高亮回缩**：从超长高亮切回短高亮后，三区块高度回落至初始最小高度附近。
   - **横向缩窄重折行**：将窗口/右栏宽度明显收窄后，原本刚好 3 行的文本折行变长，区块高度随之自动增高（不超过封顶）。
3. **紧凑矮窗（`700 × 520` 独立测试与 `MainWindowContentView 1000 × 600`）**：
   - 外层 `ScrollView` 退化为整页一体滚动（`outerDocHeight > outerClipHeight`）；
   - 溢出区块钳位在保底上限 `200 / 120 / 80pt`（容差 `≤ 2pt`）并开启内部滚动；
   - 来源元数据卡片位于标签区下方精确 `32pt` 处。
4. **PDF 缺失警告态动态重算**：
   - 高屏下超长内容从 PDF 缺失警告源切换到纯应用源时，来源卡片变矮且仍贴齐底边，三区 `5 : 3 : 2` 封顶高度同步扩大。

### 5.2 全量回归与构建验收

- 保留并确保既有 `HSplitView` 分栏拖动测试全部通过。
- 运行全套 `swift test`，重点验证 `CJKQuoteTopClippingTests`、`MainWindowLayoutAlignmentTests`、`InspectorGoToSourceTests`、`ListSplitViewAndInspectorLayoutTests` 全部通过。
- 运行 `./scripts/bundle-app.sh` 确认应用打包成功。

---

## 6. 全局约束

- **Swift 6 严格并发**：所有新增值类型标注 `Sendable`，AppKit 视图观察器与 UI 测试辅助逻辑标注 `@MainActor`。
- **CJK 顶部防裁剪隔离不回归**：`.sageTextEditorContentHeightObserver` 严格只读，绝不改动 `textContainerInset`；`quoteSection` 继续保留 `.sageTextEditorVerticalInset(SageTextStyle.quoteLg.cjkTopOverflowInset)`，`noteSection` 保持 `textContainerInset.height == 0`。
- **多语言与主题兼容**：沿用 `SageColors`、`SageSpacing`、`SageTypography` 与 `L10n`，不硬编码颜色或文案，不破坏 `en` / `zh-Hans` / `zh-Hant` 排版。
