# Quick Edit Panel Layout Alignment with Quick Note

**Date:** 2027-01-02  
**Size:** Small change (focused UI layout alignment & dead localization cleanup in `QuickEditHighlightSheet`, `QuickEditPanelController`, `AppLocalization`, and UI/localization tests)

## Intent & Why

Align the Quick Edit floating panel (`快速编辑摘录`) visually, structurally, and proportionally with the newly redesigned Quick Note panel (`快捷批注`) so both floating panels share a single consistent visual language and `5 : 3 : 2` vertical rhythm, while preserving Quick Edit's sole behavioral distinction: an editable Quote field.

## Goals

1. **Move Source Title into Read-Only Body Section:**
   - Remove the source title subtitle from the Quick Edit header.
   - Add a read-only `sourceTitleSection` at the top of the body (identical to `QuickNoteContentView.sourceTitleSection`): `SageSectionHeader(L10n.QuickNote.sourceTitleLabel)` above a single-line truncated row (`detail.source.displaySymbolName` icon + `detail.source.title`) on `SageColors.surfaceContainerLow` with a `1pt` `SageColors.outlineVariant` stroke (`SageRadius.md`). It is strictly non-editable.
2. **Remove Note "Optional" Hint:**
   - Remove the trailing `Optional` / `可选` / `選填` badge from the Note section header so it renders a clean `SageSectionHeader(L10n.Inspector.noteTitle)`.
3. **Align Tags Input Style & Overflow Scrolling with Quick Note:**
   - Replace the full-width rectangular `+` tag input box with Quick Note's inline capsule `TextField` placed inside the same `SageFlowLayout` as selected `SageTagChip`s, using `L10n.QuickNote.tagsPlaceholder` (`添加标签…` / `Add tag…` / `新增標籤…`).
   - Wrap the tags flow layout and suggested tags row in a vertical `ScrollView` inside the Tags section so heavy tag lists scroll internally without growing the window.
4. **Strict `5 : 3 : 2` Vertical Ratio & Synchronous Panel Sizing:**
   - Distribute Quote (`5`), Note (`3`), and Tags (`2`) height strictly at `5 : 3 : 2` using `QuickNoteProportionalSectionsLayout` and `QuickNoteLayoutMetrics` (`baseSectionsTotalHeight = 400pt`, spacing `SageSpacing.gutterLG`), scaling proportionally when clamped on compact screens.
   - Size `QuickEditPanelController` synchronously once on presentation via `fittingSize` + `clampedPanelFrame` (removing dynamic height-growth resizing on tag wrapping so the panel never jumps while editing).
5. **Preserve Existing Editable Quote Style:**
   - Keep `quoteSection` as an editable `TextEditor` on white `SageColors.surfaceContainerLowest` with `SageColors.primary` focus border, `.quoteMd` typography, and `SageTextStyle.quoteMd.cjkTopOverflowInset` CJK first-line top-clipping protection, filling its `5/10` slot cleanly.
6. **Align Header & Footer Chrome with Quick Note:**
   - Header: `28×28` `SageColors.primary` rounded badge with `square.and.pencil` (`14pt`, `.medium`) + single-line `L10n.QuickEdit.title`, `gutterSM` spacing, `.horizontal(gutterXL)` / `.vertical(gutterMD)` padding, draggable via `WindowTitlebarInteractionView(allowsDoubleClickAction: false)`, no close button.
   - Footer: `Cancel` on the left, `Spacer` in the middle, `Save Changes` (`SagePrimaryButtonStyle`, disabled when Quote is whitespace-only) on the right, `.horizontal(gutterXL)` / `.vertical(gutterMD)` padding, draggable via `WindowTitlebarInteractionView(allowsDoubleClickAction: false)`.

## Non-Goals & Anti-Goals

- **Non-goal:** Making Source Title editable in Quick Edit or changing `QuickEditHighlightSheet`'s public initializer / `onSave(_ quote: String, _ note: String, _ tagNames: [String])` contract.
- **Non-goal:** Changing `QuickEditPanelController`'s child-window attachment (`level = .normal`, attached via `addChildWindow`, detached on dismiss / parent close), `QuickEditSaveShortcutMonitor`, or IME `Esc` guard.
- **Anti-goal:** Window height jitter when adding tags or typing, CJK top-glyph clipping on the Quote `TextEditor`, or clipped header/footer controls on compact screens.

## Constraints

- Preserve `.borderless` style mask, `panelWidth = 560`, zero `safeAreaInsets`, draggable header and footer (`WindowTitlebarInteractionView(allowsDoubleClickAction: false)`), no header close button, and no shortcut badges.
- Keep initial keyboard focus on the Note `TextEditor`, blank-quote save guard, pending-tag auto-commit on Save, and all keyboard shortcuts (`Esc` with IME marked-text guard, dynamic `.quickSave`).
- Preserve `QuickEditPanelController.clampedPanelFrame(for:in:parentFrame:existingFrame:)` clamping semantics (`visibleFrame` minus `floor(min(24, visibleFrame * 0.05))`).
- Preserve all three localizations (`en`, `zh-Hans`, `zh-Hant`).

## Approaches Considered

1. **Approach 1 (Selected): Reuse Quick Note's Stable `400pt` Baseline + Strict `5 : 3 : 2` Proportional Layout**
   - Reuse `QuickNoteProportionalSectionsLayout` and `QuickNoteLayoutMetrics` (`[5, 3, 2]`, `baseSectionsTotalHeight = 400`, `spacing = SageSpacing.gutterLG`) inside `QuickEditHighlightSheet`, wrap Quote/Note/Tags so each fills its proportional slice and scrolls internally on overflow, and size `QuickEditPanelController` synchronously once on presentation.
   - *Tradeoff:* Panel height stays constant (~`650–660pt` on standard screens) regardless of tag count instead of dynamically growing on tag wrap, eliminating resize jitter and matching Quick Note's footprint pixel-for-pixel.
2. **Approach 2 (Rejected): Keep Legacy Dynamic `QuickEditHeightReporterLayout` + `onPreferredHeightChange`**
   - Continue measuring body height dynamically and resizing the panel when tags wrap.
   - *Why rejected:* Incompatible with strict `5 : 3 : 2` proportions (changing Tags height breaks the ratio or forces whole-window jumps while typing) and duplicates layout complexity already eliminated in Quick Note.

## Decided Design Details

- **Header (`headerSection`):** `28×28` `SageColors.primary` rounded icon (`square.and.pencil`, `14pt`) + single-line `L10n.QuickEdit.title`, `gutterSM` spacing, `gutterXL` horizontal / `gutterMD` vertical padding.
- **Read-only Source Title (`sourceTitleSection`):** `SageSectionHeader(L10n.QuickNote.sourceTitleLabel)` + `HStack` with `detail.source.displaySymbolName` (`14pt`, `SageColors.onSurfaceVariant`) and single-line tail-truncated `detail.source.title` on `SageColors.surfaceContainerLow` + `SageColors.outlineVariant` (`1pt`, `SageRadius.md`).
- **Proportional `5 : 3 : 2` sections:**
  - `quoteSection` (`5`): `SageSectionHeader(L10n.Inspector.quoteTitle)` + editable `TextEditor` (`SageColors.surfaceContainerLowest`, `.quoteMd`, focus border, `.sageTextEditorVerticalInset(verticalInset)` with `.padding(.horizontal, SageSpacing.gutterMD)` and `.padding(.vertical, max(0, SageSpacing.gutterMD - verticalInset))`), filling `.frame(maxWidth: .infinity, maxHeight: .infinity)`.
  - `noteSection` (`3`): `SageSectionHeader(L10n.Inspector.noteTitle)` (no optional hint) + editable `TextEditor` (`SageColors.surfaceContainerLowest`, `.bodyMd`, focus border, `gutterMD` padding, placeholder `L10n.Inspector.notePlaceholder`), filling `.frame(maxWidth: .infinity, maxHeight: .infinity)`.
  - `tagsSection` (`2`): `SageSectionHeader(L10n.Inspector.tagsTitle)` + vertical `ScrollView` containing `SageFlowLayout` of removable `SageTagChip`s + inline capsule `TextField` (`L10n.QuickNote.tagsPlaceholder`) followed by `L10n.QuickEdit.tagsSuggestedLabel` + up to 8 `SageSuggestionChip`s.
- **Footer (`footerSection`):** `Cancel` on the left, `Spacer` in the middle, `Save Changes` on the right, `gutterXL` horizontal / `gutterMD` vertical padding.
- **Dead code & localization cleanup (approved defaults):**
  - Remove unused `QuickEditHeightReporterLayout`, `QuickEditHeightTracker`, `onPreferredHeightChange`, `presentationToken`, and `resizePanel(toDesiredHeight:animated:)`.
  - Remove now-unused `quick_edit.note.optional` and `quick_edit.tags.placeholder` from `L10n.QuickEdit` and all three `Localizable.strings` files, updating `AppLocalizationTests` accordingly.

## Left to the Builder

- Exposing internal section views and `QuickEditLayoutRegionID` / `QuickEditLayoutRegionFramesKey` for deterministic layout tests mirroring `QuickNoteContentView`.
- Updating affected UI tests (`BoardAndQuickEditViewTests`, `DraggableQuickPanelsTests`) and localization tests (`AppLocalizationTests`), and verifying `CJKQuoteTopClippingTests` and `DynamicPanelShortcutsTests` remain green.
