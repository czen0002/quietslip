# Quick Edit Panel Layout Alignment Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Align the Quick Edit floating panel (`快速编辑摘录`) visually, structurally, and proportionally (`5 : 3 : 2`) with the Quick Note panel (`快捷批注`)—moving Source Title into a read-only body box, removing the Note "Optional" hint, adopting Quick Note's inline capsule scrollable Tags section and Header/Footer distribution, and preserving the existing editable Quote style.

**Architecture:** First, update `QuickEditHighlightSheet` and `QuickEditPanelController` to reuse `QuickNoteProportionalSectionsLayout` and `QuickNoteLayoutMetrics` (`400pt` baseline, `5 : 3 : 2` weights), replace dynamic height-growth resizing with synchronous single-pass presentation sizing, and update UI/drag/layout tests. Second, remove the now-unused `quick_edit.note.optional` and `quick_edit.tags.placeholder` localization keys across `L10n.swift` and all three locale tables and sync `AppLocalizationTests`.

**Tech Stack:** Swift 6, SwiftUI, AppKit (`NSPanel`, `NSHostingView`), Swift Testing (`@Test`, `#expect`), `AppLocalization`, `QuietslipUI`

**Spec:** [docs/superpowers/specs/2027-01-02-quick-edit-layout-alignment-design.md](../specs/2027-01-02-quick-edit-layout-alignment-design.md)

## Global Constraints

- Panel style remains `.borderless` with `panelWidth = 560`, `level = .normal`, attached as child window to `parentWindow`, zero `safeAreaInsets`, draggable header and footer (`WindowTitlebarInteractionView(allowsDoubleClickAction: false)`), no header close button, and no shortcut badges.
- Initial keyboard focus remains on the Note `TextEditor`; blank-quote save guard, pending-tag auto-commit on Save, `QuickEditSaveShortcutMonitor` (`.quickSave`), and IME marked-text `Esc` guard remain intact.
- Public initializer and `onSave(_ quote: String, _ note: String, _ tagNames: [String])` signature on `QuickEditHighlightSheet`, and `QuickEditPanelController.clampedPanelFrame(for:in:parentFrame:existingFrame:)`, remain unchanged.
- Read-only Source Title box uses `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)`, fill `SageColors.surfaceContainerLow`, and `1pt` `SageColors.outlineVariant` stroke; editable Quote and Note editors use `SageColors.surfaceContainerLowest` white fill with `SageColors.primary` focus border.
- Quote, Note, and Tags sections strictly split their combined height at `5 : 3 : 2` (`baseSectionsTotalHeight = 400pt` → `200 : 120 : 80` at baseline, scaling proportionally when clamped on compact screens).
- All three localizations (`en`, `zh-Hans`, `zh-Hant`) remain synchronized and verified.

## Review Focus

1. **Very long single-line source title (120+ characters) in read-only body box:** Source Title renders single-line with tail truncation inside `surfaceContainerLow`, never hosts an editable `NSTextField`, and never widens the `560pt` panel or inflates section height. (Pinned in Task 1)
2. **Editable CJK Quote inside flexible `5/10` TextEditor:** First line of Chinese text inside the flexible-height Quote `TextEditor` clears CJK top clipping (`topRenderY >= 0`, `textContainerInset.height == SageTextStyle.quoteMd.cjkTopOverflowInset`), while the sibling Note `TextEditor` stays untouched (`textContainerInset.height == 0`). (Pinned in Task 1 via `CJKQuoteTopClippingTests`)
3. **Blank/whitespace-only Quote guard + pending tag commit on Save:** Clearing the Quote `TextEditor` to whitespace disables Save Changes and prevents `onSave`; typing an unsubmitted tag into the inline capsule `TextField` and clicking Save Changes commits the pending tag. (Pinned in Task 1)
4. **Heavy wrapping tags + suggestions overflow inside `2/10` Tags section:** Adding multiple long wrapping tags scrolls internally inside the Tags `ScrollView` without growing the panel height, disturbing the `5 : 3 : 2` ratio, shifting a user-dragged panel frame, or clipping footer buttons. (Pinned in Task 1)
5. **Compact screen clamping (`460pt` tall `visibleFrame`) + Header/Footer drag & IME Esc guard:** Panel clamps strictly inside `visibleFrame` margins, preserves `5 : 3 : 2` proportions, keeps left-Cancel and right-Save Changes unclipped and clickable, keeps the middle footer gap draggable via `WindowTitlebarInteractionNSView`, and preserves IME marked-text `Esc` guarding. (Pinned in Task 1)

## File Structure

- `Sources/QuietslipUI/Views/QuickEditHighlightSheet.swift`: Aligned `headerSection` (`28×28` `square.and.pencil`, title only), read-only `sourceTitleSection`, `QuickEditLayoutRegionID` / `QuickEditLayoutRegionFramesKey`, `QuickNoteProportionalSectionsLayout`-backed `5 : 3 : 2` `bodyFields` (editable flexible `quoteSection` with CJK inset, clean `noteSection` without optional badge, scrollable inline-capsule `tagsSection`), left-Cancel / right-Save `footerSection`; removes `QuickEditHeightReporterLayout`, `QuickEditHeightTracker`, and `onPreferredHeightChange`.
- `Sources/QuietslipUI/Panels/QuickEditPanelController.swift`: Synchronous single-pass `fittingSize` + `clampedPanelFrame` sizing on `present(...)`; removes dead `onPreferredHeightChange`, `presentationToken`, and `resizePanel(toDesiredHeight:animated:)`.
- `Tests/QuietslipUITests/BoardAndQuickEditViewTests.swift`: Update copy/layout assertions and add strict `5 : 3 : 2` ratio, read-only Source Title, editable Quote surface, and compact-screen layout tests.
- `Tests/QuietslipUITests/DraggableQuickPanelsTests.swift`: Update header vertical probe, middle footer drag-gap probe (between left Cancel and right Save Changes), and stable-height tag-overflow test (replacing legacy dynamic-growth assertion).
- `Sources/AppLocalization/L10n.swift` & `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings`: Remove unused `quick_edit.note.optional` and `quick_edit.tags.placeholder`.
- `Tests/AppLocalizationTests/AppLocalizationTests.swift`: Remove obsolete `noteOptional` assertions and assert absence of both removed keys across all locales.

---

### Task 1: Align Quick Edit Layout (`5 : 3 : 2`, Read-Only Source Title, Note Cleanup, Capsule Scrollable Tags, Synchronous Sizing)

**Files:**
- Modify: `Sources/QuietslipUI/Views/QuickEditHighlightSheet.swift`
- Modify: `Sources/QuietslipUI/Panels/QuickEditPanelController.swift`
- Test: `Tests/QuietslipUITests/BoardAndQuickEditViewTests.swift`
- Test: `Tests/QuietslipUITests/DraggableQuickPanelsTests.swift`
- Verify: `Tests/QuietslipUITests/CJKQuoteTopClippingTests.swift`
- Verify: `Tests/QuietslipUITests/DynamicPanelShortcutsTests.swift`

**Interfaces:**
- Consumes: `QuickNoteLayoutMetrics`, `QuickNoteProportionalSectionsLayout` (internal in `QuietslipUI` from `QuickNotePanelController.swift`), `L10n.QuickNote.sourceTitleLabel`, `L10n.QuickNote.tagsPlaceholder`, `L10n.Inspector.quoteTitle`, `L10n.Inspector.noteTitle`, `L10n.Inspector.notePlaceholder`, `L10n.Inspector.tagsTitle`, `L10n.QuickEdit.title`, `L10n.QuickEdit.tagsSuggestedLabel`, `L10n.QuickEdit.saveChanges`.
- Produces:
  - `internal enum QuickEditLayoutRegionID: Hashable, Sendable { case quoteSection, noteSection, tagsSection }`
  - `internal struct QuickEditLayoutRegionFramesKey: PreferenceKey` (`[QuickEditLayoutRegionID: CGRect]`)
  - `internal` view accessors on `QuickEditHighlightSheet`: `headerSection`, `sourceTitleSection`, `quoteSection`, `noteSection`, `tagsSection`, `footerSection`
  - Unchanged public `QuickEditHighlightSheet.init(detail:availableTags:shortcutStore:onDismiss:onSave:)` and `QuickEditPanelController.present(...)` / `clampedPanelFrame(for:in:parentFrame:existingFrame:)`.

- [ ] **Step 1: Write failing tests for aligned Quick Edit layout, read-only Source Title, removed Optional hint, `5 : 3 : 2` proportions, left/right footer, and stable height on tag overflow**

In `Tests/QuietslipUITests/BoardAndQuickEditViewTests.swift`:
- Update `quickEditHighlightSheetRendersLocalizedCopyAnd560WidthAcrossLanguages()`:
  - Across `.en`, `.zhHans`, `.zhHant`:
    - Assert rendered strings contain `L10n.QuickEdit.title(language: lang)`, `L10n.QuickNote.sourceTitleLabel(language: lang)`, `detail.source.title`, `L10n.Inspector.quoteTitle(language: lang)`, `L10n.Inspector.noteTitle(language: lang)`, `L10n.Inspector.tagsTitle(language: lang)`, `L10n.QuickEdit.tagsSuggestedLabel(language: lang)`, `L10n.App.cancel(language: lang)`, `L10n.QuickEdit.saveChanges(language: lang)`, `#workflow`, `#typography`.
    - Assert rendered strings do NOT contain `"Optional"`, `"可选"`, or `"選填"`.
    - Assert `collectSwiftUITextStrings(for: sheet.headerSection, language: lang)` contains `L10n.QuickEdit.title(language: lang)` and does NOT contain `detail.source.title`.
    - Assert `collectSwiftUITextStrings(for: sheet.sourceTitleSection, language: lang)` contains `L10n.QuickNote.sourceTitleLabel(language: lang)` and `detail.source.title`.
- Update `quickEditHighlightSheetHasNoHeaderCloseButtonAndFooterActionsRemainInteractive()`:
  - Keep existing assertions (0 header proxies, 2 footer proxies, both inside `contentBounds`, `cancelFrame.maxX < saveFrame.minX`, Cancel dismisses without saving, Save Changes saves).
  - Add alignment check verifying Cancel sits in the leading half (`cancelFrame.midX < contentBounds.midX`) and Save Changes sits in the trailing half (`saveFrame.midX > contentBounds.midX`), matching Quick Note's left-Cancel / right-Save distribution.
- Add `@Test("QuickEdit sections maintain strict 5:3:2 vertical ratio with read-only Source Title and editable Quote across standard and compact screens") func quickEditSectionsMaintainStrictFiveThreeTwoRatioAndReadOnlySourceTitleAcrossScreens() throws`:
  - Build a short fixture (short quote, 1 tag) and a heavy fixture (long multi-paragraph quote, 6+ selected/available wrapping tags, 140-character source title).
  - Present live `QuickEditPanelController` in standard (`1440×900`) and compact (`800×460`) `visibleFrame`s for both fixtures; assert width == `560`, `visibleFrame.contains(panel.frame)`, standard-screen heights match within `1pt` (`abs(shortH - heavyH) <= 1`), and compact screen keeps header empty of buttons and both footer buttons strictly inside `contentView.bounds`.
  - Capture `[QuickEditLayoutRegionID: CGRect]` via `.onPreferenceChange(QuickEditLayoutRegionFramesKey.self)` hosted at all 4 live sizes (`standard-short`, `standard-heavy`, `compact-short`, `compact-heavy`). Assert for every case:
    - `quoteFrame.height > 0`, `noteFrame.height > 0`, `tagsFrame.height > 0`
    - `abs(quoteFrame.height / total - 0.5) <= 0.015`
    - `abs(noteFrame.height / total - 0.3) <= 0.015`
    - `abs(tagsFrame.height / total - 0.2) <= 0.015`
    - `quoteFrame.maxY <= noteFrame.minY + 0.5` and `noteFrame.maxY <= tagsFrame.minY + 0.5`
  - Verify surface & editability hierarchy on a hosted `QuickEditHighlightSheet`:
    - `sourceTitleSection` uses `SageColors.surfaceContainerLow` and does NOT use `SageColors.surfaceContainerLowest`.
    - `quoteSection` and `noteSection` both use `SageColors.surfaceContainerLowest`.
    - Editable `NSTextView` count == `2` (Quote and Note); editable `NSTextField` count == `1` (the inline capsule tag input, NOT containing `detail.source.title`).

In `Tests/QuietslipUITests/DraggableQuickPanelsTests.swift`:
- Update `liveQuickEditPanelChromeChildAttachmentDragAndSave()`:
  - Probe header hit-testing at `headerY = contentView.bounds.maxY - 26` (center of the `28×28` + `gutterMD` header).
  - Probe footer empty drag space at `footerEmptyPoint = NSPoint(x: (cancelFrame.maxX + saveFrame.minX) / 2, y: cancelFrame.midY)` (the open spacer gap between left Cancel and right Save Changes).
- Update `quickEditPanelCompactClampingAndDynamicResizeAnchor()` (rename to `quickEditPanelCompactClampingAndStableHeightOnTagOverflow()`):
  - Keep Part 1 (compact `460pt` screen clamping and clickable footer buttons).
  - In Part 2 (large `1440×900` screen, panel dragged to custom `draggedOrigin`, then typing 5 long wrapping tags into the tag `NSTextField`): assert `abs(panel.frame.height - draggedFrame.height) <= 0.5`, `abs(panel.frame.minX - draggedFrame.minX) <= 0.5`, `abs(panel.frame.maxY - draggedFrame.maxY) <= 0.5`, `largeFrame.contains(panel.frame)`, and both footer buttons remain strictly inside `contentView.bounds`.

- [ ] **Step 2: Run targeted tests to verify they fail**

Run: `swift test --filter "BoardAndQuickEditViewTests|DraggableQuickPanelsTests"`
Expected: FAIL (missing `QuickEditLayoutRegionID`, `QuickEditLayoutRegionFramesKey`, private section accessors, old header/optional/footer/dynamic-resize behavior).

- [ ] **Step 3: Implement aligned Quick Edit layout in `QuickEditHighlightSheet.swift` and synchronous sizing in `QuickEditPanelController.swift`**

In `Sources/QuietslipUI/Views/QuickEditHighlightSheet.swift`:
- Remove `QuickEditHeightReporterLayout`, `QuickEditHeightTracker`, `onPreferredHeightChange`, `heightTracker`, and `middleBodyContainer`.
- Remove unused `import os`.
- Add `QuickEditLayoutRegionID`, `QuickEditLayoutRegionFramesKey`, and private `reportQuickEditLayoutRegionFrame(_:)` helper (mirroring `QuickNoteLayoutRegionID` / `QuickNoteLayoutRegionFramesKey`).
- Update `body`:
  - `VStack(alignment: .leading, spacing: 0)` containing:
    - `headerSection.fixedSize(horizontal: false, vertical: true)`
    - `Rectangle().fill(SageColors.outlineVariant).frame(height: SageBorder.hairline)`
    - `bodyFields.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(SageColors.surface)`
    - `Rectangle().fill(SageColors.outlineVariant).frame(height: SageBorder.hairline)`
    - `footerSection.fixedSize(horizontal: false, vertical: true)`
  - Keep `.frame(width: QuickEditPanelController.panelWidth)`, `.frame(maxHeight: .infinity, alignment: .top)`, `.background(SageColors.surface)`, `.background { QuickEditSaveShortcutMonitor(...) }`, and `.onAppear { DispatchQueue.main.async { focusedField = .note } }`.
- Update `bodyFields`:
  - `VStack(alignment: .leading, spacing: SageSpacing.gutterLG)` with `.padding(SageSpacing.gutterXL)`, `.frame(width: QuickEditPanelController.panelWidth, alignment: .leading)`, `.frame(maxHeight: .infinity, alignment: .top)`:
    - `sourceTitleSection.fixedSize(horizontal: false, vertical: true)`
    - `QuickNoteProportionalSectionsLayout(weights: [QuickNoteLayoutMetrics.quoteWeight, QuickNoteLayoutMetrics.noteWeight, QuickNoteLayoutMetrics.tagsWeight], baseSectionsTotalHeight: QuickNoteLayoutMetrics.baseSectionsTotalHeight, spacing: SageSpacing.gutterLG)` wrapping:
      - `quoteSection.reportQuickEditLayoutRegionFrame(.quoteSection)`
      - `noteSection.reportQuickEditLayoutRegionFrame(.noteSection)`
      - `tagsSection.reportQuickEditLayoutRegionFrame(.tagsSection)`
- Update `internal var headerSection`:
  - Match `QuickNoteContentView.headerSection`: `HStack(spacing: SageSpacing.gutterSM)`, `28×28` `RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)` filled `SageColors.primary` with `Image(systemName: "square.and.pencil")` (`14pt`, `.medium`, `SageColors.onPrimary`), single-line `Text(L10n.QuickEdit.title(language: language))` (`.sageText(.titleMd, color: SageColors.onSurface)`), `Spacer(minLength: SageSpacing.gutterSM)`, `.padding(.horizontal, SageSpacing.gutterXL)`, `.padding(.vertical, SageSpacing.gutterMD)`, `SageColors.surfaceContainerLow` + `WindowTitlebarInteractionView(allowsDoubleClickAction: false)`.
- Add `internal var sourceTitleSection`:
  - Match `QuickNoteContentView.sourceTitleSection`: `VStack(alignment: .leading, spacing: SageSpacing.gutterXS)` with `SageSectionHeader(L10n.QuickNote.sourceTitleLabel(language: language))` and read-only `HStack(spacing: SageSpacing.gutterSM)` (`Image(systemName: detail.source.displaySymbolName)` `14pt` `SageColors.onSurfaceVariant` + single-line tail-truncated `Text(detail.source.title)` `.sageText(.bodyMd, color: SageColors.onSurface)`), `.padding(.horizontal, SageSpacing.gutterMD)`, `.padding(.vertical, SageSpacing.gutterSM)`, `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)` filled `SageColors.surfaceContainerLow` with `SageColors.outlineVariant` hairline border.
- Update `internal var quoteSection`:
  - `VStack(alignment: .leading, spacing: SageSpacing.gutterXS)` with `SageSectionHeader(L10n.Inspector.quoteTitle(language: language))`.
  - Editable `TextEditor(text: $quoteDraft)` keeping `.font(SageTypography.font(for: .quoteMd))`, `.foregroundStyle(SageColors.onSurface)`, `.lineSpacing(SageTextStyle.quoteMd.lineSpacing)`, `.scrollContentBackground(.hidden)`, `.focused($focusedField, equals: .quote)`, `.frame(maxWidth: .infinity, maxHeight: .infinity)`, `.sageTextEditorVerticalInset(verticalInset)`, `.padding(.horizontal, SageSpacing.gutterMD)`, `.padding(.vertical, max(0, SageSpacing.gutterMD - verticalInset))`, `SageColors.surfaceContainerLowest` fill, `isFocused ? SageColors.primary : SageColors.outlineVariant` hairline border, `.animation(SageMotion.stateChange, value: isFocused)`.
  - Outer `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)`.
- Update `internal var noteSection`:
  - `VStack(alignment: .leading, spacing: SageSpacing.gutterXS)` with plain `SageSectionHeader(L10n.Inspector.noteTitle(language: language))` (removing `HStack`, `Spacer`, and `L10n.QuickEdit.noteOptional`).
  - `ZStack(alignment: .topLeading)` with flexible `TextEditor(text: $noteDraft)` (`.frame(maxWidth: .infinity, maxHeight: .infinity)`, `.padding(SageSpacing.gutterMD)`) and placeholder overlay (`L10n.Inspector.notePlaceholder(language: language)` padded `.horizontal(SageSpacing.gutterMD + 5)`, `.vertical(SageSpacing.gutterMD + 1)`), `SageColors.surfaceContainerLowest` fill, focus border, outer `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)`.
- Update `internal var tagsSection`:
  - Match `QuickNoteContentView.tagsSection`: `VStack(alignment: .leading, spacing: SageSpacing.gutterXS)` with `SageSectionHeader(L10n.Inspector.tagsTitle(language: language))` and `ScrollView(.vertical, showsIndicators: true)` wrapping:
    - `VStack(alignment: .leading, spacing: SageSpacing.gutterSM)`:
      - `SageFlowLayout(horizontalSpacing: SageSpacing.gutterSM, verticalSpacing: SageSpacing.gutterSM)` containing `ForEach(tagNamesDraft, id: \.self)` `SageTagChip`s followed by inline capsule `TextField` (`L10n.QuickNote.tagsPlaceholder(language: language)`, `.sageText(.labelMd, color: SageColors.onSurface)`, `.frame(minWidth: 108, idealWidth: 132, maxWidth: 180)`, `.padding(.horizontal, SageSpacing.gutterMD)`, `.padding(.vertical, SageSpacing.gutterXS)`, `Capsule().fill(SageColors.surfaceContainerLowest)`, focus border, `.onSubmit` + `,`/`，` `.onChange` commit).
      - Conditional `if !unselectedSuggestions.isEmpty` `SageFlowLayout` with `L10n.QuickEdit.tagsSuggestedLabel(language: language)` + `unselectedSuggestions.prefix(8)` `SageSuggestionChip`s.
  - Outer `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)`.
- Update `internal var footerSection`:
  - `HStack(spacing: SageSpacing.gutterMD)` with `cancelButton` on the left, `Spacer(minLength: SageSpacing.gutterSM)` in the middle, and `Button(L10n.QuickEdit.saveChanges(language: language)) { save() }` (`.buttonStyle(SagePrimaryButtonStyle())`, `.disabled(!canSave)`) on the right.
  - Padding `.padding(.horizontal, SageSpacing.gutterXL)`, `.padding(.vertical, SageSpacing.gutterMD)`, `SageColors.surfaceContainerLow` + `WindowTitlebarInteractionView(allowsDoubleClickAction: false)`.

In `Sources/QuietslipUI/Panels/QuickEditPanelController.swift`:
- Remove `presentationToken`, `.onPreferredHeightChange { ... }` modifier on `rootView`, and `resizePanel(toDesiredHeight:animated:)`.
- Keep synchronous `fittingSize` + `clampedPanelFrame(for: desiredSize, in: visibleFrame, parentFrame: parentWindow?.frame)` presentation flow intact.

- [ ] **Step 4: Run full test suite to verify Task 1 passes**

Run: `swift test`
Expected: PASS (0 failures across all targets, including `BoardAndQuickEditViewTests`, `DraggableQuickPanelsTests`, `CJKQuoteTopClippingTests`, and `DynamicPanelShortcutsTests`).

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/QuietslipUI/Views/QuickEditHighlightSheet.swift Sources/QuietslipUI/Panels/QuickEditPanelController.swift Tests/QuietslipUITests/BoardAndQuickEditViewTests.swift Tests/QuietslipUITests/DraggableQuickPanelsTests.swift
git commit -m "feat(quick-edit): align panel layout and 5:3:2 proportions with quick note"
```

---

### Task 2: Remove Unused Quick Edit Localization Keys & Sync Localization Tests

**Files:**
- Modify: `Sources/AppLocalization/L10n.swift`
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift`

**Interfaces:**
- Consumes: Task 1 (zero remaining references in `Sources/QuietslipUI` to `L10n.QuickEdit.noteOptional` or `L10n.QuickEdit.tagsPlaceholder`).
- Produces: Clean `L10n.QuickEdit` namespace (`title`, `tagsSuggestedLabel`, `saveChanges`) and synchronized `Localizable.strings` across `en`, `zh-Hans`, `zh-Hant` with no dead Quick Edit keys.

- [ ] **Step 1: Write failing localization absence test**

In `Tests/AppLocalizationTests/AppLocalizationTests.swift`:
- Remove the obsolete `L10n.QuickEdit.noteOptional` assertions.
- Add `@Test("Removed quick-edit optional note and legacy tag placeholder keys do not exist in any localization table") func removedQuickEditLegacyKeysAreAbsentFromAllTables() throws`:
  - Assert that for every `language` in `ResolvedLanguage.allCases`, `table["quick_edit.note.optional"] == nil` and `table["quick_edit.tags.placeholder"] == nil`.

- [ ] **Step 2: Run localization tests to verify the new test fails**

Run: `swift test --filter AppLocalizationTests`
Expected: FAIL because both keys still exist in `Localizable.strings`.

- [ ] **Step 3: Remove the two unused keys from `L10n.swift` and all three `Localizable.strings` files**

- Delete `noteOptional` and `tagsPlaceholder` from `L10n.QuickEdit` in `Sources/AppLocalization/L10n.swift`.
- Delete `"quick_edit.note.optional"` and `"quick_edit.tags.placeholder"` from:
  - `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
  - `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
  - `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`

- [ ] **Step 4: Run full test suite and app bundle build to verify Task 2 passes**

Run: `swift test && ./scripts/bundle-app.sh`
Expected: All unit/UI tests PASS and app bundle builds cleanly.

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/AppLocalization/L10n.swift Sources/AppLocalization/Resources/en.lproj/Localizable.strings Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings Tests/AppLocalizationTests/AppLocalizationTests.swift
git commit -m "chore(l10n): remove unused quick-edit optional and tag placeholder keys"
```
