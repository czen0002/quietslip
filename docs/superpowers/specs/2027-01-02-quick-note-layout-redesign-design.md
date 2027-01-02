# Quick Note Panel Layout & Read-Only Fields Redesign

**Date:** 2027-01-02  
**Size:** Small change (focused UI layout & save-path cleanup in `QuickNotePanelController`, `AppState`, localization, and tests)

## Intent & Why

Align the Quick Note floating panel (`快捷批注`) visually and spatially with the Quick Edit panel (`快速编辑摘录`) and the Main Window Inspector (`5:3:2` vertical proportions), while making the distinction between read-only captured metadata (Source Title, Quote) and editable user input (Note, Tags) immediately obvious without extra expand/collapse toggles.

## Goals

1. **Read-only Source Title:** Display the source icon and title as non-editable text; stop renaming sources from the Quick Note panel.
2. **Restructured Read-only Quote Section:**
   - Move the section title (`原文` / `Quote` / `原文`) outside above the quote container.
   - Remove the in-box `Show full` / `Collapse` (`展开全文` / `收起`) button and collapsed 2-line preview mode.
   - Always render the full quote inside a vertically scrollable container with scrollbar and CJK first-line top-clipping protection.
   - Share the same quiet read-only surface (`SageColors.surfaceContainerLow` + `1pt` `SageColors.outlineVariant` border, `SageRadius.md`) with the Source Title box so read-only fields are visually distinct from the editable white Note editor (`SageColors.surfaceContainerLowest`), while matching the Note box's container geometry and scrollbar behavior.
3. **Tags Section Header & Overflow Scrolling:** Add `SageSectionHeader(L10n.Inspector.tagsTitle)` (`标签` / `Tags` / `標籤`) above the tags area and make the tags body vertically scrollable when tags/suggestions exceed its allocated height.
4. **Strict `5 : 3 : 2` Vertical Ratio:** Allocate height across Quote (`5`), Note (`3`), and Tags (`2`) sections strictly at `5 : 3 : 2`.
5. **Panel Sizing Aligned with Quick Edit:** Match `QuickEditPanelController`'s width (`560pt`) and screen-margin clamping rules (remove the legacy `420–580pt` hard height clamp; clamp only to `visibleFrame` minus `24pt` / `5%` margins).

## Non-Goals & Anti-Goals

- **Non-goal:** Making the Quick Note quote editable (quote remains strictly read-only; editing quotes stays in Main Window Inspector and Quick Edit).
- **Non-goal:** Adding manual resize handles to `.borderless` floating panels or changing `CaptureCoordinator.commitPendingCapture`'s public API.
- **Anti-goal:** Layout height jitter during typing/tag changes, clipped header/footer chrome on compact screens, or CJK top-glyph clipping on the first line of the scrollable quote.

## Constraints

- Preserve `.borderless` style mask, zero `safeAreaInsets`, draggable header and footer (`WindowTitlebarInteractionView(allowsDoubleClickAction: false)`), no header close button, and no shortcut badges.
- Keep initial keyboard focus on the Note `TextEditor`, and preserve all dynamic shortcuts (`Esc`, `quickSave`, `quickSaveAndView`, IME marked-text guard).
- Preserve all three localizations (`en`, `zh-Hans`, `zh-Hant`).

## Approaches Considered

1. **Approach 1 (Selected): Stable Comfortable Baseline + Strict `5 : 3 : 2` Split**
   - Set panel width to `560pt`, use a `400pt` combined baseline height for Quote + Note + Tags (`200pt : 120pt : 80pt`, producing ~`650–660pt` total panel height matching Quick Edit's visual footprint), and clamp total height strictly to `visibleFrame` minus `24pt` margins.
   - Inside the body, distribute available height across Quote, Note, and Tags strictly at `5 : 3 : 2` (even when clamped on compact screens), with each section scrolling internally on overflow.
   - *Tradeoff:* Panel height stays stable (~`650pt` on standard screens) even for short quotes rather than shrinking down, in exchange for guaranteed `5 : 3 : 2` proportions, zero resize jitter, and simple synchronous layout.
2. **Approach 2 (Rejected): Content-Driven Adaptive Caps (Inspector-style)**
   - Measure live heights of Quote, Note, and Tags to shrink the panel on short content and cap each section at `5 : 3 : 2`.
   - *Why rejected:* Short quotes/empty notes do not visually appear as `5 : 3 : 2`, and multi-section dynamic measurement introduces resize-loop complexity and window height jumping while typing.

## Decided Design Details

- **Panel dimensions (`QuickNotePanelController`):**
  - `panelWidth = 560` (matches `QuickEditPanelController.panelWidth`).
  - `clampedPanelFrame(for:in:existingFrame:)` matches `QuickEditPanelController` (clamps width and height only to `visibleFrame` minus `floor(min(24, visibleFrame * 0.05))`, without `minPanelHeight`/`maxPanelHeight`).
  - Remove `QuickNoteHeightReporterLayout`, `QuickNoteHeightTracker`, and dynamic resize callback (`onPreferredHeightChange`), since the panel sizes cleanly on presentation via `fittingSize` + `clampedPanelFrame`.
- **Visual surface hierarchy:**
  - Read-only containers (Source Title box & Quote scroll box): `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)`, fill `SageColors.surfaceContainerLow`, border `SageColors.outlineVariant` (`1pt`).
  - Editable Note editor: `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)`, fill `SageColors.surfaceContainerLowest`, border `isFocused ? SageColors.primary : SageColors.outlineVariant` (`1pt`).
- **Proportional `5 : 3 : 2` section layout:**
  - Use a dedicated SwiftUI `Layout` (e.g. `QuickNoteProportionalSectionsLayout` with weights `[5, 3, 2]`, `baseSectionsTotalHeight = 400`, spacing `SageSpacing.gutterLG`) wrapping `quoteSection`, `noteSection`, and `tagsSection`.
  - During intrinsic measurement (`proposal.height == nil`), report `400 + spacing * 2` (`432pt`). Under finite proposed height (normal or compact clamped window), divide `bounds.height - spacing * 2` strictly `5 : 3 : 2` (computing the third height as remainder to prevent sub-pixel drift).
- **Read-only Source Title & Save Path:**
  - `QuickNoteDraft.sourceTitle` becomes an immutable `let`; `isQuoteExpanded` and `originalSourceTitle` are removed.
  - `QuickNotePanelController.present` / `presentPendingCapture` `onSave` callback passes `(_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode)` (no mutable title).
  - `AppState.saveQuickNote` no longer calls `repository.renameSource`; `AppState.commitPendingQuickNote` passes `sourceTitle: initialSourceTitle, didEditSourceTitle: false` to `CaptureCoordinator.commitPendingCapture`.
- **Localization cleanup (agent call):**
  - Reuse existing `L10n.Inspector.tagsTitle` for the Tags section header and `L10n.Inspector.quoteTitle` for Quote.
  - Remove now-unused `quick_note.quote.show_full`, `quick_note.quote.collapse`, and `quick_note.source_title_placeholder` from `L10n.QuickNote` and all three `Localizable.strings` files, updating `AppLocalizationTests` accordingly.

## Left to the Builder

- Exact internal padding/scroll-content alignment of the Quote `ScrollView` so the vertical scrollbar aligns cleanly with the box edge while preserving `SageTextStyle.quoteMd.cjkTopOverflowInset` top clearance.
- Updating affected UI/unit tests (`FloatingPanelsRedesignTests`, `CJKQuoteTopClippingTests`, `QuickNoteCancelTests`, `QuickNoteSaveAndViewTests`, `DynamicPanelShortcutsTests`, `AppLocalizationTests`) and adding dedicated layout tests verifying the `5 : 3 : 2` height proportions on both standard and compact screens, read-only source title / quote behavior, and Tags section header rendering across all three languages.
