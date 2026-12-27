# Board View Dynamic Header, Aligned Subheader & Footer Bar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Align `BoardGridView`'s title behavior with `HighlightListView` (dynamic `vm.headerTitle(language:)`, tail truncation, and single-source truncated hover tooltip), align `boardSubheader` height to `56pt` with full remaining width reserved for the title, add a permanently mounted `36pt` `boardFooterBar` aligned with `SidebarView.footerBar` holding the right-aligned drag hint, and remove unused `L10n.Board.title` / `"board.title"`.

**Architecture:** Extract a shared `internal struct LibraryHeaderTitleView` (and `SingleSourceHeaderTooltipContext` + target-scoped tooltip sync) into `Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift`, consumed by both `HighlightListView` and `BoardGridView` with distinct `tooltipTargetID`s while preserving `HighlightListView`'s existing internal static test seams. Introduce `MainWindowLayout.paneFooterHeight = 36` and extend `WorkspacePaneHeaderID` so `SidebarView.footerBar` and `BoardGridView.boardFooterBar` share an exact pixel-aligned `1pt + 36pt` bottom geometry verified by hosted layout tests.

**Tech Stack:** Swift 5.10+, SwiftUI, AppKit, Swift Testing (`import Testing`), SwiftPM (`SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` on CLT-only macOS hosts).

**Spec:** `docs/superpowers/specs/2026-12-27-board-view-header-and-footer-design.md`

## Global Constraints

- Platform target: macOS 14.0+, built and tested with `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` on CommandLineTools-only hosts.
- Preserve `L10n.MainWindow.boardMode` (`"main_window.view_mode.board"`) untouched for the topbar mode toggle button; remove only `L10n.Board.title` and `"board.title"` across `en`, `zh-Hans`, and `zh-Hant`.
- Preserve `SageColors.surface` for `BoardGridView` (`boardSubheader`, canvas, and `boardFooterBar`) and `SageColors.surfaceContainerLow` for `SidebarView.footerBar`.
- Exact layout constants: `MainWindowLayout.paneHeaderHeight = 56`, `MainWindowLayout.paneFooterHeight = 36`, `SageBorder.hairline = 1`, `SageSpacing.pageMargin = 24`, `SageSpacing.gutterSM = 8`, `SageSpacing.gutterMD = 12`.
- Distinct tooltip target IDs: `HighlightListView.headerSourceTooltipTargetID == "highlightList.header.source"` and `BoardGridView.headerSourceTooltipTargetID == "boardGrid.header.source"`.
- Do NOT add floating tooltips to `BoardCardView` source labels or `boardFooterBar` drag hint text.
- Strictly serial execution (`Task 1` → `Task 2` → `Task 3`) in an isolated feature worktree (`.worktrees/board-view-header-and-footer`, branch `feat/board-view-header-and-footer`) with independent Implementer + Task Reviewer per task, pause for confirmation between tasks, and a final whole-branch review.

## Review Focus

1. **List ↔ Board mode toggle tooltip isolation**: Dismissing `"highlightList.header.source"` on `HighlightListView` unmount must never clear or block `"boardGrid.header.source"` (and vice versa). *(Pinned in Task 1 & Task 2)*
2. **Board single-source + long trailing tag false-positive guard**: Short single source with an overflowing trailing tag must not trigger a source tooltip in `LibraryHeaderTitleView`, while a genuinely truncated single source does trigger `fullSourceTitle`. *(Pinned in Task 1 & Task 2)*
3. **Sidebar collapse/expand (`⌥⌘S`) and narrow-window subheader allocation**: Toggling sidebar in Board View dismisses an active Board header tooltip immediately; `N cards` and `Undo ⌘Z` stay `.fixedSize()` while the dynamic title claims all remaining subheader width. *(Pinned in Task 2 & Task 3)*
4. **Sidebar footer alignment when Quick Save shortcut is cleared**: Even when `shortcutStore.displayString(for: .captureSilent)` is `nil`, `SidebarView.footerBar` stays exactly `36pt` tall and aligns its top `1pt` divider with `BoardGridView.boardFooterBar`. *(Pinned in Task 3)*
5. **Empty-state Board footer persistence & narrow-window drag hint truncation**: In empty library, empty filtered, and empty search states across `en`, `zh-Hans`, and `zh-Hant`, `boardSubheader` stays `56pt` showing `vm.headerTitle(language:)` (never `"Board View"`) and `boardFooterBar` stays mounted at `36pt` aligned with `SidebarView.footerBar` with single-line tail-truncated `dragHintShort`. *(Pinned in Task 2 & Task 3)*

---

### Task 1: Extract Shared `LibraryHeaderTitleView` and Rewire `HighlightListView`

**Files:**
- Create: `Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift`
- Modify: `Sources/JustHighlightsUI/Views/HighlightListView.swift:52-255`
- Test: `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`

**Interfaces:**
- Consumes: Existing `LibraryViewModel.headerTitle(language:)`, `LibraryViewModel.activeSourceSummary`, `LibraryViewModel.isSidebarCollapsed`, `TooltipAnchorBox`, `TooltipAnchorView`, `observeSingleLineTruncation(...)`, `FloatingTooltipPanelController`, `EnvironmentValues.floatingTooltipControllerOverride`, `SageTextStyle.titleLg`, `SageColors.onSurface`.
- Produces:
  - `internal struct SingleSourceHeaderTooltipContext: Equatable, Sendable` (moved from `HighlightListView.swift` to `LibraryHeaderTitleView.swift`, identical fields: `fullSourceTitle`, `displayedHeaderTitle`, `sourcePrefixTitle`, `hasTrailingSegments`)
  - `internal struct LibraryHeaderTitleView: View` with:
    - `@MainActor init(vm: LibraryViewModel, tooltipTargetID: String)`
    - `@MainActor static func singleSourceHeaderTooltipContext(for vm: LibraryViewModel, language: ResolvedLanguage?) -> SingleSourceHeaderTooltipContext?`
    - `@MainActor static func syncHeaderTooltip(targetID: String, isHovered: Bool, isTruncated: Bool, context: SingleSourceHeaderTooltipContext?, anchorView: NSView?, controller: FloatingTooltipPanelController)`
  - Preserved forwarding wrappers on `HighlightListView`: `headerSourceTooltipTargetID`, `singleSourceHeaderTooltipContext(for:language:)`, `syncHeaderTooltip(isHovered:isTruncated:context:anchorView:controller:)`.

- [ ] **Step 1: Write failing tests for `LibraryHeaderTitleView` context resolution and targetID isolation in `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`**

Add a `@Test` `libraryHeaderTitleViewResolvesContextAndIsolatesTooltipTargetIDs()` in `SourceTitleTooltipTests.swift` verifying:
1. `LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en)` matches `HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en)` across `.all`, single source, single source + annotated + tag (`hasTrailingSegments == true`, `sourcePrefixTitle == "\(annotated) · \(title)"`), and multi-source (`nil`).
2. Calling `LibraryHeaderTitleView.syncHeaderTooltip(targetID: "boardGrid.header.source", isHovered: true, isTruncated: true, context: ctx, anchorView: anchor, controller: controller)` schedules/presents with `targetID == "boardGrid.header.source"`, and dismissing `"highlightList.header.source"` via `controller.dismiss(targetID: HighlightListView.headerSourceTooltipTargetID)` leaves `"boardGrid.header.source"` visible and untouched.
3. Calling `LibraryHeaderTitleView.syncHeaderTooltip(targetID: "boardGrid.header.source", isHovered: false, isTruncated: true, ...)` dismisses `"boardGrid.header.source"`.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter SourceTitleTooltipTests`
Expected: FAIL to compile (`cannot find 'LibraryHeaderTitleView' in scope`).

- [ ] **Step 3: Create `Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift` and rewire `Sources/JustHighlightsUI/Views/HighlightListView.swift`**

1. Create `Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift` implementing `SingleSourceHeaderTooltipContext` and `LibraryHeaderTitleView` exactly per Spec §3.1:
   - Renders `Text(headerTitle)` with `.sageText(.titleLg, color: SageColors.onSurface)`, `.lineLimit(1)`, `.truncationMode(.tail)`.
   - Attaches `TooltipAnchorView(anchorBox: headerAnchorBox)`, `.observeSingleLineTruncation(text:style:prefixText:hasTrailingSegments:)`, `.onHover`, `.onChange(of: isHeaderSourceTruncated)`, `.onChange(of: tooltipContext)`, `.onChange(of: vm.isSidebarCollapsed)` (dismisses `tooltipTargetID`), and `.onDisappear` (resets `isHeaderHovered = false` and dismisses `tooltipTargetID`).
2. In `Sources/JustHighlightsUI/Views/HighlightListView.swift`:
   - Remove the relocated `SingleSourceHeaderTooltipContext` definition, `@Environment(\.floatingTooltipControllerOverride)`, `tooltipController`, `@StateObject headerAnchorBox`, `@State isHeaderSourceTruncated`, and `@State isHeaderHovered`.
   - Keep `headerSourceTooltipTargetID = "highlightList.header.source"`, forwarding `singleSourceHeaderTooltipContext(for:language:)` and `syncHeaderTooltip(isHovered:isTruncated:context:anchorView:controller:)` to `LibraryHeaderTitleView`.
   - In `streamSubheader`, replace the inline `Text(headerTitle)` + tooltip modifier chain with `LibraryHeaderTitleView(vm: vm, tooltipTargetID: Self.headerSourceTooltipTargetID)`.

- [ ] **Step 4: Run targeted tests to verify GREEN**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "SourceTitleTooltipTests|MainWindowLayoutAlignmentTests"`
Expected: PASS — all tests pass with 0 warnings/failures.

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/JustHighlightsUI/Views/LibraryHeaderTitleView.swift Sources/JustHighlightsUI/Views/HighlightListView.swift Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift
git commit -m "refactor(ui): extract shared LibraryHeaderTitleView for header title and tooltip"
```

---

### Task 2: Wire `BoardGridView` Dynamic Title & Tooltip, and Remove Unused `L10n.Board.title`

**Files:**
- Modify: `Sources/JustHighlightsUI/Views/BoardGridView.swift:7-115`
- Modify: `Sources/AppLocalization/L10n.swift:852-857`
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings:209`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings:209`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings:209`
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift:366-370`
- Test: `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift:16-235`
- Test: `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`

**Interfaces:**
- Consumes: `LibraryHeaderTitleView(vm:tooltipTargetID:)`, `LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for:language:)`, `LibraryHeaderTitleView.syncHeaderTooltip(targetID:isHovered:isTruncated:context:anchorView:controller:)`.
- Produces:
  - `BoardGridView.headerSourceTooltipTargetID = "boardGrid.header.source"` (`internal static let`)
  - `BoardGridView.boardSubheader` rendering `LibraryHeaderTitleView(vm: vm, tooltipTargetID: Self.headerSourceTooltipTargetID)`.
  - Clean `AppLocalization` with `"board.title"` and `L10n.Board.title(language:)` removed while `L10n.MainWindow.boardMode(language:)` remains intact.

- [ ] **Step 1: Write failing tests in `BoardAndQuickEditViewTests.swift`, `SourceTitleTooltipTests.swift`, and update `AppLocalizationTests.swift`**

1. In `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`:
   - Update `boardGridViewRendersLocalizedSubheaderAndCardsAcrossLanguages`:
     - When `vm.filter = .all`, assert `rendered.contains(vm.headerTitle(language: lang))` (`L10n.Sidebar.allHighlights(language: lang)`) and assert `!rendered.contains(L10n.MainWindow.boardMode(language: lang))` (never displays `"Board View"` / `"看板视图"` / `"看板檢視"`).
     - When `vm.filter = .source(second.source.id)`, assert `singularRendered.contains(vm.headerTitle(language: lang))` (the source title) and `singularRendered.contains(L10n.Board.cardCount(1, language: lang))`.
     - Also assert multi-source (`HighlightFilter(sourceIDs: [first.source.id, second.source.id])`) and combined (`HighlightFilter(annotationScope: .annotated, sourceIDs: [first.source.id], tagIDs: [workflowTagID])`) filters render `vm.headerTitle(language: lang)` identically across `.en`, `.zhHans`, and `.zhHant`.
   - Update `boardGridViewRendersLocalizedEmptyStatesAcrossLanguages`:
     - Replace all 3 `L10n.Board.title(language: lang)` assertions (empty library, empty filtered, empty search+filter) with `vm.headerTitle(language: lang)` (using `emptyLibraryVM.headerTitle(language: lang)` for empty library and `vm.headerTitle(language: lang)` for filtered/search states), and assert empty library does NOT contain `L10n.MainWindow.boardMode(language: lang)`.
2. In `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`:
   - Add `@Test("BoardGridView header tooltip shows fullSourceTitle below anchor and dismisses on resize, filter change, or sidebar collapse")` `boardGridHeaderTooltipLifecycleFollowsSingleSourceSelectionAndTruncation()`:
     - Assert `BoardGridView.headerSourceTooltipTargetID == "boardGrid.header.source"` and `BoardGridView.headerSourceTooltipTargetID != HighlightListView.headerSourceTooltipTargetID`.
     - Host narrow `BoardGridView(vm: vm)` (`320×600`) with `.environment(\.floatingTooltipControllerOverride, controller)` under `HighlightFilter(annotationScope: .annotated, sourceIDs: [s1.id], tagIDs: [t1.id])` where `s1` has a long title.
     - Verify `PassThroughAnchorNSView` is attached (`hitTest == nil`).
     - Verify hovering + truncated via `LibraryHeaderTitleView.syncHeaderTooltip(targetID: BoardGridView.headerSourceTooltipTargetID, ...)` shows `controller.displayedText == longTitle` positioned below the anchor (`panel.frame.maxY <= anchorScreenRect.minY`).
     - Verify dismissal on: (a) `isTruncated = false`, (b) live `vm.filter = .all`, (c) live multi-source `vm.filter = HighlightFilter(sourceIDs: [s1.id, s2.id])`, and (d) live `vm.toggleSidebar()`.
3. In `Tests/AppLocalizationTests/AppLocalizationTests.swift`:
   - Remove the 3 `L10n.Board.title` assertions (lines 367–369); keep `L10n.MainWindow.boardMode` and all other `L10n.Board.*` assertions untouched.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "BoardAndQuickEditViewTests|SourceTitleTooltipTests"`
Expected: FAIL — `BoardGridView` lacks `headerSourceTooltipTargetID`, still renders `"Board View"` instead of `vm.headerTitle(language:)`.

- [ ] **Step 3: Wire `LibraryHeaderTitleView` in `BoardGridView.swift` and remove `L10n.Board.title` / `"board.title"`**

1. In `Sources/JustHighlightsUI/Views/BoardGridView.swift`:
   - Add `internal static let headerSourceTooltipTargetID = "boardGrid.header.source"`.
   - In `boardSubheader`, replace `Text(L10n.Board.title(language: language)).sageText(.titleLg, color: SageColors.onSurface).lineLimit(1).fixedSize()` with `LibraryHeaderTitleView(vm: vm, tooltipTargetID: Self.headerSourceTooltipTargetID)`.
2. In `Sources/AppLocalization/L10n.swift`:
   - Remove `public static func title(language: ResolvedLanguage? = nil) -> String` from `L10n.Board`.
3. In `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings`:
   - Remove `"board.title" = ...;` (line 209 in each file).

- [ ] **Step 4: Run targeted tests to verify GREEN**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "AppLocalizationTests|BoardAndQuickEditViewTests|SourceTitleTooltipTests"`
Expected: PASS — all localization parity tests, board view tests, and tooltip tests pass.

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/JustHighlightsUI/Views/BoardGridView.swift Sources/AppLocalization/L10n.swift Sources/AppLocalization/Resources/en.lproj/Localizable.strings Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings Tests/AppLocalizationTests/AppLocalizationTests.swift Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift
git commit -m "feat(board): align Board View title and tooltip with List View"
```

---

### Task 3: Align Board Subheader Height (`56pt`) and Add `36pt` Aligned Board Footer Bar

**Files:**
- Modify: `Sources/JustHighlightsUI/Views/MainWindowView.swift:28-40`
- Modify: `Sources/JustHighlightsUI/Views/HighlightListView.swift:22-28`
- Modify: `Sources/JustHighlightsUI/Views/SidebarView.swift:473-524`
- Modify: `Sources/JustHighlightsUI/Views/BoardGridView.swift:30-120`
- Test: `Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`
- Test: `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`

**Interfaces:**
- Consumes: `LibraryHeaderTitleView` (Task 1), `BoardGridView.headerSourceTooltipTargetID` (Task 2), `MainWindowLayout.paneHeaderHeight` (`56`), `WorkspacePaneHeaderFramesKey`, `reportWorkspacePaneHeaderFrame(_:)`, `SageColors.surface`, `SageColors.surfaceContainerLow`, `SageColors.outlineVariant`, `SageBorder.hairline`, `SageSpacing.pageMargin`.
- Produces:
  - `MainWindowLayout.paneFooterHeight: CGFloat = 36`
  - Extended `WorkspacePaneHeaderID` cases: `.boardSubheader`, `.boardSubheaderDivider`, `.boardFooterDivider`, `.boardFooterBar`, `.sidebarFooterDivider`, `.sidebarFooterBar`
  - `internal var boardSubheader: some View` and `internal var boardFooterBar: some View` on `BoardGridView` (enabling direct structural placement checks in tests).
  - `SidebarView.footerBar` constrained to `.frame(height: MainWindowLayout.paneFooterHeight)` reporting `.sidebarFooterDivider` and `.sidebarFooterBar`.

- [ ] **Step 1: Write failing layout & structural placement tests in `MainWindowLayoutAlignmentTests.swift` and `BoardAndQuickEditViewTests.swift`**

1. In `Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`:
   - In the layout constants test, assert `#expect(MainWindowLayout.paneFooterHeight == 36)`.
   - Add `@Test("Board View subheader aligns at 56pt and footer aligns at 36pt with Sidebar footer across populated, empty, and cleared-shortcut states")` `boardSubheaderAndFooterAlignWithListAndSidebarAcrossStates()`:
     - Host `MainWindowContentView` (`1240×780`) with `.onPreferenceChange(WorkspacePaneHeaderFramesKey.self)` capturing frames.
     - Measure List mode `listSubheaderFrame.minY`, then switch `session.vm.viewMode = .board` and `relayout(window)`.
     - Assert `boardSubheader` height == `56pt` (`abs(height - MainWindowLayout.paneHeaderHeight) <= 1.5`), `boardSubheader.minY` matches `listSubheaderFrame.minY` (`<= 1.5pt`), and `boardSubheaderDivider.minY - boardSubheader.minY == 56pt` (`<= 1.5pt`).
     - Assert `boardFooterBar.height == 36pt` and `sidebarFooterBar.height == 36pt` (`<= 1.5pt`), `boardFooterDivider.minY` equals `sidebarFooterDivider.minY` (`<= 1.5pt`), and `boardFooterBar.minY` equals `sidebarFooterBar.minY` (`<= 1.5pt`).
     - Verify `boardFooterBar` remains permanently mounted and aligned with `sidebarFooterBar` in empty filtered/search state (`session.vm.searchQuery = "no-such-match"`).
     - Verify clearing `.captureSilent` shortcut (`appState.shortcutStore.set(nil, for: .captureSilent)`) keeps `sidebarFooterBar.height == 36pt` and `boardFooterDivider.minY == sidebarFooterDivider.minY` (`<= 1.5pt`).
     - Verify in a narrow hosted `BoardGridView` (`640×500`) with a long single-source title that the title's `TooltipAnchorView` occupies the remaining subheader width (`anchorWidth > 360pt`), proving `dragHintShort` no longer competes for subheader space and only `N cards` + `Undo ⌘Z` occupy fixed space.
2. In `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`:
   - Add assertions verifying structural placement across all 3 languages (`en`, `zh-Hans`, `zh-Hant`):
     - `boardSubheader` strings contain `vm.headerTitle(language: lang)`, `L10n.Board.cardCount(...)`, and `L10n.Board.undoBadge(language: lang)`, and do **NOT** contain `L10n.Board.dragHintShort(language: lang)`.
     - `boardFooterBar` strings contain `L10n.Board.dragHintShort(language: lang)`, and do **NOT** contain `L10n.Board.undoBadge(language: lang)`.
     - Inspect `boardFooterBar`'s horizontal `HStack` order (mirroring `QuickNoteContentView.headerSection` test pattern): `Spacer` precedes `Text(dragHintShort)` so the hint is right-aligned.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "MainWindowLayoutAlignmentTests|BoardAndQuickEditViewTests"`
Expected: FAIL to compile (`paneFooterHeight`, new `WorkspacePaneHeaderID` cases, and `boardFooterBar` do not exist yet).

- [ ] **Step 3: Implement `paneFooterHeight`, frame IDs, `SidebarView.footerBar`, and `BoardGridView` subheader + footer**

1. In `Sources/JustHighlightsUI/Views/MainWindowView.swift` (`MainWindowLayout`):
   - Add `static let paneFooterHeight: CGFloat = 36`.
2. In `Sources/JustHighlightsUI/Views/HighlightListView.swift` (`WorkspacePaneHeaderID`):
   - Add `.boardSubheader`, `.boardSubheaderDivider`, `.boardFooterDivider`, `.boardFooterBar`, `.sidebarFooterDivider`, `.sidebarFooterBar`.
3. In `Sources/JustHighlightsUI/Views/SidebarView.swift` (`footerBar`):
   - Attach `.reportWorkspacePaneHeaderFrame(.sidebarFooterDivider)` to the top `1pt` hairline `Rectangle`.
   - Replace `.padding(.vertical, SageSpacing.gutterSM)` on the `HStack` with `.frame(height: MainWindowLayout.paneFooterHeight)` and attach `.reportWorkspacePaneHeaderFrame(.sidebarFooterBar)`.
4. In `Sources/JustHighlightsUI/Views/BoardGridView.swift`:
   - In `body`, report `.boardSubheader` on `boardSubheader`, `.boardSubheaderDivider` on the divider below it, and append `boardFooterBar` directly after the `Group { emptyStateView / boardGridScrollView }` inside the outer `VStack(spacing: 0)`.
   - Change `boardSubheader` to `internal var boardSubheader: some View`: remove `dragHintShort`, keep `LibraryHeaderTitleView` + fixed `N cards`, `Spacer(minLength: SageSpacing.gutterSM)`, and fixed `SageShortcutBadge(L10n.Board.undoBadge(language: language))`; replace `.padding(.vertical, SageSpacing.gutterMD)` with `.frame(height: MainWindowLayout.paneHeaderHeight)`; keep `.padding(.horizontal, SageSpacing.pageMargin)` and `.background(SageColors.surface)`.
   - Add `internal var boardFooterBar: some View` per Spec §3.3: `VStack(spacing: 0)` with top `1pt` `SageColors.outlineVariant` divider (`.reportWorkspacePaneHeaderFrame(.boardFooterDivider)`) + `HStack(spacing: SageSpacing.gutterSM)` containing `Spacer(minLength: 0)` and `Text(L10n.Board.dragHintShort(language: language))` (`.sageText(.bodySm, color: SageColors.onSurfaceVariant)`, `.lineLimit(1)`, `.truncationMode(.tail)`), styled with `.padding(.horizontal, SageSpacing.pageMargin)`, `.frame(height: MainWindowLayout.paneFooterHeight)`, `.background(SageColors.surface)`, and `.reportWorkspacePaneHeaderFrame(.boardFooterBar)`.

- [ ] **Step 4: Run full test suite and bundle verification**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test`
Expected: PASS — all test suites pass with 0 failures and 0 new compiler warnings.

Run: `./scripts/bundle-app.sh && codesign --verify --deep --strict build/JustHighlights.app`
Expected: App bundles cleanly and codesign verification exits 0.

- [ ] **Step 5: Commit Task 3**

```bash
git add Sources/JustHighlightsUI/Views/MainWindowView.swift Sources/JustHighlightsUI/Views/HighlightListView.swift Sources/JustHighlightsUI/Views/SidebarView.swift Sources/JustHighlightsUI/Views/BoardGridView.swift Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift
git commit -m "feat(board): align subheader height and add sidebar-aligned footer bar"
```
