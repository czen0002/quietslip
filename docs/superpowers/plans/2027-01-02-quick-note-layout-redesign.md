# Quick Note Panel Layout & Read-Only Fields Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Redesign the Quick Note floating panel (`快捷批注`) to match the Quick Edit panel's width (`560pt`) and screen-margin clamping, make Source Title read-only, move the Quote header outside a read-only scrollable box styled to match Source Title, add a Tags section header with internal scrolling, and enforce a strict `5 : 3 : 2` vertical height ratio across Quote, Note, and Tags.

**Architecture:** First, tighten the data and persistence contract so `QuickNoteDraft.sourceTitle` is immutable and Quick Note saves never call `repository.renameSource`. Next, replace Quick Note's legacy dynamic height-reporting loop and expand/collapse quote toggle with a synchronous `QuickNoteProportionalSectionsLayout` (`5 : 3 : 2`, `400pt` baseline) inside a `560pt` QuickEdit-clamped panel where Quote, Note, and Tags each scroll internally on overflow. Finally, remove the now-unused `quick_note` localization keys across all three locales and update localization tests.

**Tech Stack:** Swift 6, SwiftUI, AppKit (`NSPanel`, `NSHostingView`), Swift Testing (`@Test`, `#expect`), `AppLocalization`, `QuietslipUI`

**Spec:** [docs/superpowers/specs/2027-01-02-quick-note-layout-redesign-design.md](../specs/2027-01-02-quick-note-layout-redesign-design.md)

## Global Constraints

- Panel style remains `.borderless` with zero `safeAreaInsets`, draggable header and footer (`WindowTitlebarInteractionView(allowsDoubleClickAction: false)`), no header close button, and no shortcut badges.
- Initial keyboard focus remains on the Note `TextEditor`; all dynamic shortcuts (`Esc`, `quickSave`, `quickSaveAndView`, IME marked-text guard) remain intact.
- Panel width is `560pt` (`QuickNotePanelController.panelWidth == 560`), matching `QuickEditPanelController.panelWidth`; clamping removes legacy `minPanelHeight = 420` / `maxPanelHeight = 580` limits and clamps solely to `visibleFrame` minus `floor(min(24, visibleFrame * 0.05))`.
- Read-only containers (Source Title box and Quote scroll box) share `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)`, fill `SageColors.surfaceContainerLow`, and `1pt` `SageColors.outlineVariant` stroke; editable Note box keeps `SageColors.surfaceContainerLowest` white fill with `SageColors.primary` focus border.
- Quote, Note, and Tags sections strictly split their combined height at `5 : 3 : 2` (`baseSectionsTotalHeight = 400pt` → `200 : 120 : 80` at baseline, scaling proportionally when clamped on compact screens).
- `CaptureCoordinator.commitPendingCapture`'s public signature remains unchanged.
- All three localizations (`en`, `zh-Hans`, `zh-Hant`) remain synchronized and verified.

## Review Focus

1. **Multi-paragraph CJK quote with leading/trailing whitespace:** Full quote preserves internal paragraph breaks (trimmed only at ends, never collapsed to a single line), scrolls vertically inside the 5-part box, and clears CJK first-line top ascender clipping (`firstInkRow > 0`). (Pinned in Task 2)
2. **Very long single-line source title (120+ characters):** Read-only Source Title stays on one line with tail truncation without widening the `560pt` panel or inflating the source section height. (Pinned in Task 1 & Task 2)
3. **Compact screen clamping (`460pt` tall or `480pt` wide `visibleFrame`):** Panel clamps strictly inside `visibleFrame` margins, header and footer remain unclipped and clickable, and Quote : Note : Tags still preserve the `5 : 3 : 2` ratio with no negative/zero layout errors. (Pinned in Task 2)
4. **Heavy wrapping tags + suggestions overflow:** Many selected and suggested tags remain confined inside the 2-part Tags section's internal `ScrollView` without expanding the panel height, shifting the `5 : 3 : 2` ratio, or clipping footer buttons. (Pinned in Task 2)
5. **Existing user-renamed source across both pending capture (`⌥⇧N`) and post-silent-toast annotate:** Quick Note displays the custom source title read-only, persists note and tags cleanly, and never invokes `repository.renameSource` (even when a repository stub throws on `renameSource`). (Pinned in Task 1)

## File Structure

- `Sources/QuietslipUI/Panels/QuickNotePanelController.swift`: Immutable `QuickNoteDraft.sourceTitle`, read-only `sourceTitleSection`, `560pt` QuickEdit-aligned clamping, `QuickNoteLayoutMetrics`, `QuickNoteLayoutRegionID` / `QuickNoteLayoutRegionFramesKey`, `QuickNoteProportionalSectionsLayout`, read-only scrollable `capturedPassageSection`, flexible `noteSection`, titled scrollable `tagsSection`.
- `Sources/QuietslipUI/AppState.swift`: Remove source-rename calls from Quick Note save paths (`openQuickNote`, `saveQuickNote`, `commitPendingQuickNote`).
- `Sources/AppLocalization/L10n.swift` & `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings`: Remove unused `quick_note.quote.show_full`, `quick_note.quote.collapse`, and `quick_note.source_title_placeholder`.
- `Tests/QuietslipUITests/QuickNoteCancelTests.swift`, `Tests/QuietslipUITests/QuickNoteSaveAndViewTests.swift`, `Tests/QuietslipUITests/DynamicPanelShortcutsTests.swift`, `Tests/QuietslipUITests/DraggableQuickPanelsTests.swift`: Update `onSave` callback arity and verify read-only source title persistence contract.
- `Tests/QuietslipUITests/FloatingPanelsRedesignTests.swift`, `Tests/QuietslipUITests/CJKQuoteTopClippingTests.swift`: Verify `560pt` sizing, QuickEdit clamping, `5 : 3 : 2` section proportions (standard & compact screens), read-only quote surface & scrollbar, Tags section header, heavy tag scrolling, and CJK top clearance.
- `Tests/AppLocalizationTests/AppLocalizationTests.swift`: Remove deleted key assertions and assert absence of all three deleted keys across all locales.

---

### Task 1: Read-Only Source Title & Save-Path Contract

**Files:**
- Modify: `Sources/QuietslipUI/Panels/QuickNotePanelController.swift`
- Modify: `Sources/QuietslipUI/AppState.swift`
- Test: `Tests/QuietslipUITests/QuickNoteCancelTests.swift`
- Test: `Tests/QuietslipUITests/QuickNoteSaveAndViewTests.swift`
- Test: `Tests/QuietslipUITests/DynamicPanelShortcutsTests.swift`
- Test: `Tests/QuietslipUITests/DraggableQuickPanelsTests.swift`
- Test: `Tests/QuietslipUITests/FloatingPanelsRedesignTests.swift`

**Interfaces:**
- Consumes: `CaptureCoordinator.commitPendingCapture(_:sourceTitle:note:tagNames:didEditSourceTitle:)` (unchanged)
- Produces:
  - `QuickNoteDraft.sourceTitle: String` (immutable `let`; removes `originalSourceTitle`)
  - `QuickNoteDraft.finalizedPayload() -> (note: String, tags: [String])`
  - `QuickNotePanelController.present(for detail: HighlightDetail, availableTags: [Tag], onSave: @escaping (_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode) -> Void)`
  - `QuickNotePanelController.presentPendingCapture(_ payload: CapturedPayload, initialSourceTitle: String, availableTags: [Tag], onSave: @escaping (_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode) -> Void)`
  - `QuickNotePanelController.updateDraft(note: String? = nil, selectedTags: [String]? = nil, tagInput: String? = nil)`
  - `QuickNoteContentView.sourceTitleSection` rendered as a single-line read-only `Text(draft.sourceTitle)` row on `SageColors.surfaceContainerLow` with `SageColors.outlineVariant` stroke (no `NSTextField`).

- [ ] **Step 1: Write failing tests for read-only Source Title UI & non-renaming save contract**

Update `Tests/QuietslipUITests/QuickNoteCancelTests.swift` and `Tests/QuietslipUITests/QuickNoteSaveAndViewTests.swift`:
- Replace legacy source-renaming assertions with tests verifying:
  1. `existingRenamedSourceTitleRemainsReadOnlyAndNeverCallsRenameSource()` in `QuickNoteCancelTests.swift`:
     - Seed an existing source and rename it via `repo.renameSource` to `"My Custom Source"`.
     - Enable `failingRepo.setShouldFailRename(true)` (a repository stub whose `renameSource` throws).
     - Trigger `.withNote` capture on the same source: assert `quickNoteController.currentSourceTitle == "My Custom Source"`.
     - Call `updateDraft(note: "Note on custom source", selectedTags: ["Swift"], tagInput: "macOS")` and `performSaveAction()`, await `waitForPendingCaptureCommit()`.
     - Assert highlight saved with note & tags, source title stays `"My Custom Source"`, no error toast (`toastController.lastNotice == nil`), proving `renameSource` was never invoked.
  2. `silentToastAnnotateSaveAndOpenUpdatesNoteAndTagsWithoutCallingRenameSource()` in `QuickNoteSaveAndViewTests.swift`:
     - Seed highlight via `.silent`, rename source to `"Custom Renamed Source"`, enable `failingRepo.setShouldFailRename(true)`.
     - Open Quick Note via `toastController.performAnnotateAction()`, assert `quickNoteController.currentSourceTitle == "Custom Renamed Source"`, call `updateDraft(note: "Annotated after silent save", selectedTags: ["Design"], tagInput: "UX")` and `performSaveAndOpenAction()`.
     - Assert updated note & tags, source title unchanged, `pendingHighlightFocus?.highlightID == detail.id`, `openCount == 1`, and `toastController.lastNotice == nil`.
  3. `hostedQuickNoteRendersSourceTitleAsReadOnlyWithoutTextFieldAndTruncatesLongTitles()` in `QuickNoteSaveAndViewTests.swift`:
     - Host `QuickNoteContentView` with a 140-character source title inside an `NSWindow`.
     - Inspect all `NSTextField` descendants in `window.contentView`: assert none is editable with the source title string (only the tag input `NSTextField` is editable).
     - Assert the rendered window width stays within `QuickNotePanelController.panelWidth` (no horizontal expansion from the 140-character title).
- Update existing `quickNoteController.present(...)` test closures in `DynamicPanelShortcutsTests.swift`, `DraggableQuickPanelsTests.swift`, and `FloatingPanelsRedesignTests.swift` from 4 arguments `{ _, _, _, mode in }` to 3 arguments `{ _, _, mode in }` (and `{ note, _, mode in }` where `note` is read).

- [ ] **Step 2: Run tests to verify they fail (compile/test failure before implementation)**

Run: `swift test --filter "QuickNoteCancelTests|QuickNoteSaveAndViewTests"`
Expected: FAIL (compile error on 3-arg `present` closure / removed `sourceTitle:` in `updateDraft` / failing read-only assertions).

- [ ] **Step 3: Implement read-only Source Title in `QuickNotePanelController.swift` and `AppState.swift`**

In `Sources/QuietslipUI/Panels/QuickNotePanelController.swift`:
- Change `QuickNoteDraft.sourceTitle` to `let sourceTitle: String`, remove `originalSourceTitle`, and update `finalizedPayload() -> (note: String, tags: [String])`.
- Change `onSaveHandler`, `present(for:availableTags:onSave:)`, `presentPendingCapture(_:initialSourceTitle:availableTags:onSave:)`, and `presentDraft(_:onSave:)` to use `(_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode) -> Void`.
- Remove `sourceTitle: String? = nil` from `QuickNotePanelController.updateDraft(...)`.
- In `QuickNoteContentView`:
  - Remove `FocusField.sourceTitle`.
  - Replace `sourceTitleSection`'s `TextField` with read-only `HStack(spacing: SageSpacing.gutterSM)` containing `Image(systemName: draft.sourceDisplayCategory.symbolName)` (`14pt`, `SageColors.onSurfaceVariant`) and `Text(draft.sourceTitle)` (`.sageText(.bodyMd, color: SageColors.onSurface)`, `.lineLimit(1)`, `.truncationMode(.tail)`, `.frame(maxWidth: .infinity, alignment: .leading)`).
  - Style the container with `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)`, fill `SageColors.surfaceContainerLow`, stroke `SageColors.outlineVariant` (`SageBorder.hairline`), padding `.horizontal(SageSpacing.gutterMD)`, `.vertical(SageSpacing.gutterSM)`.

In `Sources/QuietslipUI/AppState.swift`:
- Update `openQuickNote(for:)` and `openQuickNote(forPendingCapture:)` closures to receive `note, tagNames, mode`.
- Simplify `saveQuickNote(for:note:tagNames:openAfterSave:)` to drop `newTitle` and remove the `repository.renameSource` branch completely.
- Simplify `commitPendingQuickNote(payload:initialSourceTitle:note:tagNames:openAfterSave:)` to drop `newTitle`, pass `sourceTitle: initialSourceTitle, didEditSourceTitle: false` to `coordinator.commitPendingCapture`, and remove dead `PendingCaptureCommitError.sourceRenameFailed` handling (or keep generic catch).

- [ ] **Step 4: Run full test suite to verify Task 1 passes**

Run: `swift test`
Expected: PASS (0 failures across all targets).

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/QuietslipUI/Panels/QuickNotePanelController.swift Sources/QuietslipUI/AppState.swift Tests/QuietslipUITests/QuickNoteCancelTests.swift Tests/QuietslipUITests/QuickNoteSaveAndViewTests.swift Tests/QuietslipUITests/DynamicPanelShortcutsTests.swift Tests/QuietslipUITests/DraggableQuickPanelsTests.swift Tests/QuietslipUITests/FloatingPanelsRedesignTests.swift
git commit -m "refactor(quick-note): make source title read-only and remove quick-note source renaming"
```

---

### Task 2: Quick Note `560pt` Sizing, Read-Only Scrollable Quote, Tags Header & Strict `5 : 3 : 2` Layout

**Files:**
- Modify: `Sources/QuietslipUI/Panels/QuickNotePanelController.swift`
- Test: `Tests/QuietslipUITests/FloatingPanelsRedesignTests.swift`
- Test: `Tests/QuietslipUITests/CJKQuoteTopClippingTests.swift`

**Interfaces:**
- Consumes: Task 1's immutable `QuickNoteDraft.sourceTitle`, 3-argument `onSave`, and read-only `sourceTitleSection`.
- Produces:
  - `QuickNotePanelController.panelWidth: CGFloat = 560`
  - `QuickNotePanelController.clampedPanelFrame(for desiredSize: NSSize, in visibleFrame: NSRect, existingFrame: NSRect? = nil) -> NSRect` (matches `QuickEditPanelController.clampedPanelFrame` margin clamping without `minPanelHeight`/`maxPanelHeight`)
  - `internal enum QuickNoteLayoutMetrics`: `baseSectionsTotalHeight: CGFloat = 400`, `quoteWeight: CGFloat = 5`, `noteWeight: CGFloat = 3`, `tagsWeight: CGFloat = 2`, `totalWeight: CGFloat = 10`
  - `internal enum QuickNoteLayoutRegionID: Hashable, Sendable { case quoteSection, noteSection, tagsSection }`
  - `internal struct QuickNoteLayoutRegionFramesKey: PreferenceKey` (`[QuickNoteLayoutRegionID: CGRect]`)
  - `internal struct QuickNoteProportionalSectionsLayout: Layout`
  - `QuickNoteContentView.init(draft: QuickNoteDraft, onSave: @escaping () -> Void, onSaveAndOpen: @escaping () -> Void, onCancel: @escaping () -> Void)` (removes `initialQuoteExpanded` and `onPreferredHeightChange`)

- [ ] **Step 1: Write failing tests for `560pt` sizing, QuickEdit clamping, read-only Quote scrollbox, Tags title, `5 : 3 : 2` proportions, and CJK top clearance**

In `Tests/QuietslipUITests/FloatingPanelsRedesignTests.swift`:
- Update `quickNotePanelWidthAndClampedPanelFrameInvariants()`:
  - Assert `QuickNotePanelController.panelWidth == 560` and `QuickNotePanelController.panelWidth == QuickEditPanelController.panelWidth`.
  - Assert `clampedPanelFrame` matches `QuickEditPanelController` clamping: oversized desired height (e.g. `1200pt` in `1440×900` screen) clamps to `visibleFrame.height - 48` (`852pt`), NOT legacy `580pt`; compact desired height (e.g. `360pt`) preserves `360pt` (no legacy `420pt` floor); small screen (`480×380`) clamps strictly inside `visibleFrame`; `existingFrame` preserves top-edge anchor and shifts cleanly inside `visibleFrame`.
- Update `quickNoteContentViewRendersLocalizedCopyAndExpansionAcrossLanguages()` (rename to `quickNoteContentViewRendersLocalizedSectionsWithoutExpandToggleAcrossLanguages()`):
  - Across `.en`, `.zhHans`, `.zhHant`:
    - Assert rendered strings contain `L10n.QuickNote.windowTitle`, `L10n.QuickNote.sourceTitleLabel`, `L10n.Inspector.quoteTitle`, `L10n.Inspector.noteTitle`, `L10n.Inspector.tagsTitle`, `L10n.QuickEdit.tagsSuggestedLabel`, `L10n.App.cancel`, `L10n.QuickNote.saveAndViewButton`, `L10n.App.save`, `#workflow`, `#typography`.
    - Assert rendered strings do NOT contain `"Show full"`, `"展开全文"`, `"展開全文"`, `"Collapse"`, `"收起"`, or any shortcut badge.
    - Assert `headerSection` still has order `[.titleText, .spacer]` with no close button.
    - Assert multi-paragraph quote text (`"First paragraph\n\nSecond paragraph"`) preserves internal newlines (is not collapsed into spaces).
- Replace `quickNoteContentViewFittingHeightGrowsOnQuoteExpansion()` and `liveQuickNotePanelClampsExpansionToMaxHeightAndShrinksOnCollapse()` with:
  1. `quickNoteSectionsMaintainStrictFiveThreeTwoRatioAcrossStandardAndCompactScreens()`:
     - Present a live `QuickNotePanelController` in both a standard `1440×900` `visibleFrame` and a compact `460pt`-tall `visibleFrame`, testing both short quote / few tags AND long multi-paragraph quote / heavy wrapping tags / 140-character source title, to obtain the exact live `panel.frame.size` for each case.
     - Also host `QuickNoteContentView` wrapped with `.onPreferenceChange(QuickNoteLayoutRegionFramesKey.self)` in an offscreen `NSWindow` at both the standard live panel size and the compact clamped live panel size to capture `.quoteSection`, `.noteSection`, and `.tagsSection` frames.
     - Assert for every case:
       - `quoteFrame.height`, `noteFrame.height`, `tagsFrame.height` are all `> 0`.
       - `abs(quoteFrame.height / total - 0.5) <= 0.015`
       - `abs(noteFrame.height / total - 0.3) <= 0.015`
       - `abs(tagsFrame.height / total - 0.2) <= 0.015`
       - Non-overlapping vertical order: Quote above Note above Tags.
       - On standard screen, live panel height matches between short-content and heavy-wrapping-tags drafts (`abs(h1 - h2) <= 1`), width equals `560`, and `visibleFrame.contains(panel.frame)`.
       - On compact `460pt` screen, `panel.frame.height <= 460`, `compactFrame.contains(panel.frame)`, header has zero action proxies, and footer Cancel & Save buttons stay strictly inside `contentView.bounds` and clickable.
  2. `quickNoteQuoteBoxUsesReadOnlySurfaceDistinctFromEditableNoteEditor()`:
     - Inspect `QuickNoteContentView` mirror / hosted view: verify Quote container uses `SageColors.surfaceContainerLow` (matching `sourceTitleSection`) while `noteSection` uses `SageColors.surfaceContainerLowest`, and that only Note has an editable `NSTextView` (no editable `NSTextView` containing the quote string).
- Update `liveQuickNotePanelUsesBorderlessStyleMaskAndStaysHeightStableAcrossLayoutCycles()` to use `QuickNotePanelController.panelWidth` (`560`) and remove `defaultPanelHeight` reference; remove dead `hostedQuoteToggleProxy` helper.

In `Tests/QuietslipUITests/CJKQuoteTopClippingTests.swift`:
- Update `quickNoteExpandedChineseQuoteInsideScrollViewClearsTopOverflow()` (rename to `quickNoteScrollableChineseQuoteClearsTopOverflow()`):
  - Construct `QuickNoteContentView(draft: draft, onSave: {}, onSaveAndOpen: {}, onCancel: {})` without `initialQuoteExpanded`.
  - Host at `(width: QuickNotePanelController.panelWidth, height: 660)`.
  - Locate the Quote `NSScrollView` (the topmost non-`NSTextView` `NSScrollView` in the panel, whose height is > `140pt`), capture its `clipView` bitmap, and assert `topInkRow > 0`.

- [ ] **Step 2: Run targeted tests to verify they fail**

Run: `swift test --filter "FloatingPanelsRedesignTests|CJKQuoteTopClippingTests"`
Expected: FAIL (missing `QuickNoteLayoutMetrics`, `QuickNoteLayoutRegionID`, `panelWidth == 512 != 560`, old `initialQuoteExpanded` initializer, etc.).

- [ ] **Step 3: Implement `560pt` sizing, `QuickNoteProportionalSectionsLayout`, read-only Quote scrollbox, and titled scrollable Tags section in `QuickNotePanelController.swift`**

In `Sources/QuietslipUI/Panels/QuickNotePanelController.swift`:
- Remove `isQuoteExpanded` from `QuickNoteDraft` and `QuickNotePanelController`.
- Set `QuickNotePanelController.panelWidth: CGFloat = 560` and remove `defaultPanelHeight`, `minPanelHeight`, `maxPanelHeight`.
- Align `QuickNotePanelController.clampedPanelFrame(for:in:existingFrame:)` with `QuickEditPanelController`:
  - `horizontalMargin = floor(min(screenMargin, max(0, visibleFrame.width * 0.05)))`
  - `verticalMargin = floor(min(screenMargin, max(0, visibleFrame.height * 0.05)))`
  - `width = min(round(max(1, desiredSize.width)), maxAvailableWidth)`
  - `height = min(round(max(1, desiredSize.height)), maxAvailableHeight)`
  - Preserve `existingFrame` top-center anchor or center vertically `+40pt` on `visibleFrame`, clamped within `[minX, maxX]` and `[minY, maxY]`.
- Remove `QuickNoteHeightReporterLayout`, `QuickNoteHeightTracker`, `onPreferredHeightChange`, `resizePanel(toDesiredHeight:animated:)`, and `presentationToken` if no longer used.
- In `presentDraft`, measure `fittedHeight = ceil(hostingView.fittingSize.height)` at width `Self.panelWidth`, compute `desiredSize = NSSize(width: Self.panelWidth, height: max(1, fittedHeight))`, clamp via `Self.clampedPanelFrame(for: desiredSize, in: visibleFrame)`, and set frame directly.
- Define `QuickNoteLayoutMetrics`, `QuickNoteLayoutRegionID`, `QuickNoteLayoutRegionFramesKey`, and `QuickNoteProportionalSectionsLayout`:
  ```swift
  internal struct QuickNoteProportionalSectionsLayout: Layout {
      let weights: [CGFloat]
      let baseSectionsTotalHeight: CGFloat
      let spacing: CGFloat

      func sizeThatFits(
          proposal: ProposedViewSize,
          subviews: Subviews,
          cache: inout ()
      ) -> CGSize {
          let width = proposal.width ?? QuickNotePanelController.panelWidth
          let totalSpacing = spacing * CGFloat(max(0, subviews.count - 1))
          let idealHeight = baseSectionsTotalHeight + totalSpacing
          if let proposedHeight = proposal.height, proposedHeight.isFinite {
              return CGSize(width: width, height: max(0, proposedHeight))
          }
          return CGSize(width: width, height: idealHeight)
      }

      func placeSubviews(
          in bounds: CGRect,
          proposal: ProposedViewSize,
          subviews: Subviews,
          cache: inout ()
      ) {
          guard !subviews.isEmpty else { return }
          let totalSpacing = spacing * CGFloat(max(0, subviews.count - 1))
          let availableHeight = max(0, bounds.height - totalSpacing)
          let weightSum = weights.prefix(subviews.count).reduce(0, +)
          var cursorY = bounds.minY
          var remainingHeight = availableHeight

          for (index, subview) in subviews.enumerated() {
              let allocatedHeight: CGFloat
              if index == subviews.count - 1 {
                  allocatedHeight = max(0, remainingHeight)
              } else {
                  let weight = index < weights.count ? weights[index] : 1
                  let fraction = weightSum > 0 ? (weight / weightSum) : (1 / CGFloat(subviews.count))
                  allocatedHeight = max(0, floor(availableHeight * fraction))
                  remainingHeight -= allocatedHeight
              }
              subview.place(
                  at: CGPoint(x: bounds.minX, y: cursorY),
                  proposal: ProposedViewSize(width: bounds.width, height: allocatedHeight)
              )
              cursorY += allocatedHeight + spacing
          }
      }
  }
  ```
- Update `QuickNoteContentView`:
  - Remove `expandedQuoteMaxHeight`, `heightTracker`, `onPreferredHeightChange`, `initialQuoteExpanded`, `collapsedQuote`, and `expandedQuote` (replace with `displayQuote = draft.quote.trimmingCharacters(in: .whitespacesAndNewlines)`).
  - Body layout: `VStack(alignment: .leading, spacing: 0)` with `headerSection`, divider, `bodyFields` (taking `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)` directly—no outer `ViewThatFits`/`ScrollView`), divider, `footerSection`.
  - Inside `bodyFields`: `VStack(alignment: .leading, spacing: SageSpacing.gutterLG)` with `sourceTitleSection.fixedSize(horizontal: false, vertical: true)` followed by `QuickNoteProportionalSectionsLayout(weights: [5, 3, 2], baseSectionsTotalHeight: QuickNoteLayoutMetrics.baseSectionsTotalHeight, spacing: SageSpacing.gutterLG)` containing:
    1. `capturedPassageSection` (`.reportQuickNoteLayoutRegionFrame(.quoteSection)`):
       - `VStack(alignment: .leading, spacing: SageSpacing.gutterXS)`:
       - `SageSectionHeader(L10n.Inspector.quoteTitle(language: language))` outside above the box.
       - `ScrollView(.vertical, showsIndicators: true)` wrapping `Text(displayQuote)` (`.sageText(.quoteMd, color: SageColors.onSurface)`, `.multilineTextAlignment(.leading)`, `.frame(maxWidth: .infinity, alignment: .leading)`, `.padding(.horizontal, SageSpacing.gutterMD)`, `.padding(.top, max(SageSpacing.gutterMD, SageTextStyle.quoteMd.cjkTopOverflowInset))`, `.padding(.bottom, SageSpacing.gutterMD)`), with `.frame(maxWidth: .infinity, maxHeight: .infinity)` inside `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)` filled with **`SageColors.surfaceContainerLow`** and stroked with `SageColors.outlineVariant` (`SageBorder.hairline`).
    2. `noteSection` (`.reportQuickNoteLayoutRegionFrame(.noteSection)`):
       - `VStack(alignment: .leading, spacing: SageSpacing.gutterXS)`:
       - `SageSectionHeader(L10n.Inspector.noteTitle(language: language))`
       - Flexible `ZStack(alignment: .topLeading)` (`frame(maxWidth: .infinity, maxHeight: .infinity)`) with `TextEditor` (`.frame(maxWidth: .infinity, maxHeight: .infinity)`, `.padding(SageSpacing.gutterMD)`) + placeholder overlay, `SageColors.surfaceContainerLowest` fill, focus border.
    3. `tagsSection` (`.reportQuickNoteLayoutRegionFrame(.tagsSection)`):
       - `VStack(alignment: .leading, spacing: SageSpacing.gutterXS)`:
       - `SageSectionHeader(L10n.Inspector.tagsTitle(language: language))`
       - `ScrollView(.vertical, showsIndicators: true)` wrapping the existing `VStack(alignment: .leading, spacing: SageSpacing.gutterSM)` of selected tags + capsule input `TextField` + suggested tags row, `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)`.

- [ ] **Step 4: Run full test suite to verify Task 2 passes**

Run: `swift test`
Expected: PASS (0 failures across all targets).

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/QuietslipUI/Panels/QuickNotePanelController.swift Tests/QuietslipUITests/FloatingPanelsRedesignTests.swift Tests/QuietslipUITests/CJKQuoteTopClippingTests.swift
git commit -m "feat(quick-note): align sizing with quick edit and apply 5:3:2 layout with scrollable quote and tags"
```

---

### Task 3: Remove Unused QuickNote Localization Keys & Sync Localization Tests

**Files:**
- Modify: `Sources/AppLocalization/L10n.swift`
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift`

**Interfaces:**
- Consumes: Task 1 & Task 2 (zero remaining references in `Sources/QuietslipUI` to `L10n.QuickNote.sourceTitlePlaceholder`, `quoteShowFull`, or `quoteCollapse`).
- Produces: Clean `L10n.QuickNote` namespace and synchronized `Localizable.strings` across `en`, `zh-Hans`, `zh-Hant` with no dead QuickNote keys.

- [ ] **Step 1: Write failing localization absence test**

In `Tests/AppLocalizationTests/AppLocalizationTests.swift`:
- Remove the obsolete assertions for `L10n.QuickNote.quoteShowFull` and `L10n.QuickNote.quoteCollapse`.
- Add `@Test("Removed quick-note expand and source-title placeholder keys do not exist in any localization table") func removedQuickNoteLegacyKeysAreAbsentFromAllTables() throws`:
  - Assert that for every `language` in `ResolvedLanguage.allCases`, `table["quick_note.source_title_placeholder"] == nil`, `table["quick_note.quote.show_full"] == nil`, and `table["quick_note.quote.collapse"] == nil`.

- [ ] **Step 2: Run localization tests to verify the new test fails**

Run: `swift test --filter AppLocalizationTests`
Expected: FAIL because the three keys still exist in `Localizable.strings`.

- [ ] **Step 3: Remove the three unused keys from `L10n.swift` and all three `Localizable.strings` files**

- Delete `sourceTitlePlaceholder`, `quoteShowFull`, and `quoteCollapse` from `L10n.QuickNote` in `Sources/AppLocalization/L10n.swift`.
- Delete `"quick_note.source_title_placeholder"`, `"quick_note.quote.show_full"`, and `"quick_note.quote.collapse"` from:
  - `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
  - `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
  - `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`

- [ ] **Step 4: Run full test suite and bundle build to verify Task 3 passes**

Run: `swift test && ./scripts/bundle-app.sh`
Expected: All unit/UI tests PASS and app bundle builds cleanly.

- [ ] **Step 5: Commit Task 3**

```bash
git add Sources/AppLocalization/L10n.swift Sources/AppLocalization/Resources/en.lproj/Localizable.strings Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings Tests/AppLocalizationTests/AppLocalizationTests.swift
git commit -m "chore(l10n): remove unused quick-note expand and source placeholder keys"
```
