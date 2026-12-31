# Inspector Content-Driven Section Heights & 5:3:2 Caps Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade `HighlightInspectorView` so Quote, Note, and Tags start at fixed compact minimum heights (3 lines / 3 lines / 1 pill row), grow dynamically with actual content, cap strictly at their existing `5 : 3 : 2` proportional ceilings with internal scrolling on overflow, and keep `sourceMetadataCard` at its intrinsic height pinned to the viewport bottom when space permits (or whole-page scrolling seamlessly in compact windows).

**Architecture:** Task 1 adds a read-only AppKit `TextKit` content-height observer modifier (`.sageTextEditorContentHeightObserver(resetID:text:onContentHeightChange:)`) in `SageArchiveComponents.swift` that reuses `SageTextEditorInsetHelper.locateMatchingTextView(for:)` without mutating `textContainerInset`. Task 2 refactors `HighlightInspectorView.swift` to compute `[min, 5:3:2 cap]` clamped heights in `resolvedVerticalSectionLayout(...)`, wires live content measurements for Quote, Note, and Tags (resetting on highlight switch), and restructures `detailInspector`'s single `ScrollView` with a flexible `Spacer(minLength: 32)` so `sourceMetadataCard` stays bottom-pinned when spare height exists and degrades cleanly to whole-page scrolling when compact.

**Tech Stack:** Swift 6 / SwiftPM, SwiftUI / AppKit (macOS 14+), TextKit 2 / TextKit 1, Swift Testing (`Testing`), `JustHighlightsUI`, `Storage`, `CoreModel`, `AppLocalization`.

**Spec:** [docs/superpowers/specs/2026-12-31-inspector-content-driven-section-heights-design.md](../specs/2026-12-31-inspector-content-driven-section-heights-design.md)

## Global Constraints

- **Isolated worktree & serial execution**: Follow `.agents/rules/rules.md` — execute strictly serially (Task 1 → Task 2) on a dedicated feature branch inside `.worktrees/inspector-content-driven-heights` (`feat/inspector-content-driven-heights`); never edit implementation code directly on `main`.
- **Single-`ScrollView` vertical architecture**: Keep one `ScrollView` inside `detailInspector` (no `if/else` view-tree split across compact/expanded thresholds so `TextEditor` focus and cursor position survive live resizing); measure `sourceMetadataCard` height live.
- **Exact vertical layout constants & ratio**:
  - `baseSectionsTotalHeight == 400`, weights `5 : 3 : 2` (`quoteWeight = 5`, `noteWeight = 3`, `tagsWeight = 2`, `totalWeight = 10`, `tagsCapHeight = totalCapHeight - quoteCapHeight - noteCapHeight`).
  - `verticalPadding == 32`, `sectionSpacing == 32`, `scrollVerticalChrome == 160`.
  - `sectionHeaderHeight == 18`, `sectionHeaderGutter == 8`, `sectionHeaderChrome == 26`, `contentHeightSlack == 2`.
  - Minimum heights: `quoteMinBodyHeight == 126` (`quoteMinSectionHeight == 152`), `noteMinBodyHeight == 87` (`noteMinSectionHeight == 113`), `tagsMinBodyHeight == 26` (`tagsMinSectionHeight == 52`).
- **Read-only observer & CJK isolation**: `.sageTextEditorContentHeightObserver` must never mutate `NSTextView.textContainerInset` or layout attributes; `quoteSection` keeps `.sageTextEditorVerticalInset(SageTextStyle.quoteLg.cjkTopOverflowInset)` and `noteSection` keeps `textContainerInset.height == 0`.
- **Preserve untouched surfaces & invariants**: Do not modify `MainWindowView.swift`, `MainWindowLayout` constants, `BoardGridView`, `SidebarView`, `emptySelectionInspector`, `multiSelectionInspector`, `QuickEditHighlightSheet`, or storage/localization layers.
- **Swift 6 strict concurrency**: Mark value types `Sendable` and AppKit/UI helpers and test suites `@MainActor`.

## Review Focus

1. **Switching between two different highlights whose measured text heights happen to be equal**: `loadDrafts(from:)` resets `@State` measured heights to `0`; if the observer's `Coordinator` kept `lastReportedHeight`, it would suppress re-reporting the equal height and leave the section stuck at minimum height. Passing `resetID: detail.id` clears `lastReportedHeight` on switch. *(Pinned in Task 1 & Task 2)*
2. **Trailing newline (pressing Return past line 3) inside `TextEditor`**: Appending `\n` to start an empty 4th line must increase measured text height immediately so the editor expands rather than waiting for a printable character. *(Pinned in Task 1)*
3. **Mount-order race between `.sageTextEditorVerticalInset` and `.sageTextEditorContentHeightObserver`**: If height measurement runs before `VerticalInsetAnchor` applies `cjkTopOverflowInset` (`~8pt`) to `quoteTextView`, the height would be `16pt` short. Tracking `lastMeasuredInsetHeight` in `Coordinator` triggers automatic re-measurement when `textContainerInset.height` changes. *(Pinned in Task 1)*
4. **Horizontal narrowing (`HSplitView` drag or window resize) causing 3-line text to re-wrap taller**: Anchor width changes (`> 0.5pt`) must trigger re-measurement and grow the section up to its cap, whereas vertical-only frame changes must NOT re-trigger measurement (no oscillation loop). *(Pinned in Task 1 & Task 2)*
5. **CJK top-clipping isolation, `noteTextView` zero-inset invariant, and top `NSScrollView` divider alignment**: Adding the read-only observer and `Spacer`-pinned `ScrollView` must leave `CJKQuoteTopClippingTests`, `MainWindowLayoutAlignmentTests`, and `InspectorGoToSourceTests` 100% green untouched. *(Pinned in Task 2)*

## File Structure

- `Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift` — Add `SageTextEditorContentHeightHelper` (pure `NSTextView` TextKit 2/1 measurement) and `View.sageTextEditorContentHeightObserver(resetID:text:onContentHeightChange:)` reusing `SageTextEditorInsetHelper.locateMatchingTextView(for:)`.
- `Tests/JustHighlightsUITests/TextEditorContentHeightObserverTests.swift` — Dedicated unit and hosted `NSWindow` tests for `SageTextEditorContentHeightHelper` and `.sageTextEditorContentHeightObserver(...)`.
- `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift` — Update `InspectorVerticalLayoutMetrics`, `InspectorVerticalSectionLayout`, `resolvedVerticalSectionLayout(...)`, live content height state + reset on highlight switch, uniform `18pt` headers, `tagsSection` height measurement (`InspectorTagsContentHeightKey`), and `detailInspector`'s bottom-pinned single `ScrollView`.
- `Tests/JustHighlightsUITests/ListSplitViewAndInspectorLayoutTests.swift` — Update and expand pure-math and hosted `NSWindow` inspector layout tests (short/medium/overflowing content, long→short switch, horizontal narrowing re-wrap, compact whole-page scroll, Missing-PDF dynamic cap shift).

---

### Task 1: Read-Only `TextEditor` Content Height Observer

**Files:**
- Modify: `Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift:906-1081`
- Create: `Tests/JustHighlightsUITests/TextEditorContentHeightObserverTests.swift`

**Interfaces:**
- Consumes: Existing `SageTextEditorInsetHelper.locateMatchingTextView(for:)` and `.sageTextEditorVerticalInset(_:)` in `Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift`, `SageTypography` / `SageTextStyle` in `Sources/JustHighlightsUI/Theme/SageArchiveTypography.swift`.
- Produces:
  - `@MainActor internal enum SageTextEditorContentHeightHelper` with `static func measureContentHeight(of textView: NSTextView) -> CGFloat`.
  - `public extension View`:
    ```swift
    func sageTextEditorContentHeightObserver<ResetID: Hashable>(
        resetID: ResetID,
        text: String,
        onContentHeightChange: @escaping @MainActor (CGFloat) -> Void
    ) -> some View
    ```

- [ ] **Step 1: Write the failing unit & hosted `NSWindow` tests for `SageTextEditorContentHeightHelper` and `.sageTextEditorContentHeightObserver`**

Create `Tests/JustHighlightsUITests/TextEditorContentHeightObserverTests.swift` (`@Suite("TextEditor Content Height Observer", .serialized)`, `@MainActor`) with 3 tests:

1. `measureContentHeightReflectsLineCountTrailingNewlineCJKAndTextContainerInset()` — constructs an `NSTextView` (width `320pt`) with `SageTypography.nsFont(for: .quoteLg)` and `SageTextStyle.quoteLg.lineSpacing`:
   - Measures 1-line text vs 3-line text vs 8-line text and asserts strict monotonic growth (`h1 < h3 < h8`, with `h3 >= 3 * SageTextStyle.quoteLg.naturalLineHeight`).
   - Appends a trailing `"\n"` to 3-line text (`"Line 1\nLine 2\nLine 3\n"`) and asserts `h3WithTrailingNewline > h3 + 10`.
   - Sets `textView.textContainerInset = NSSize(width: 0, height: SageTextStyle.quoteLg.cjkTopOverflowInset)` and asserts measured height increases by `>= SageTextStyle.quoteLg.cjkTopOverflowInset * 2 - 1` (and does not mutate `textView.textContainerInset`).
   - Measures wrapped CJK text (`"量留好回溯次数..."` repeated across multiple lines) and asserts height strictly exceeds 1-line height.

2. `observerIsolatesSiblingTextEditorsLeavesInsetsUntouchedAndTracksTextAndWidthChanges()` — hosts a SwiftUI view with two sibling `TextEditor`s in one `NSWindow`:
   - Editor A (`quoteDraft`) has `.sageTextEditorVerticalInset(SageTextStyle.quoteLg.cjkTopOverflowInset)` AND `.sageTextEditorContentHeightObserver(resetID: id, text: quoteDraft) { ... }` before `.padding(...)`.
   - Editor B (`noteDraft`) has ONLY `.sageTextEditorContentHeightObserver(resetID: id, text: noteDraft) { ... }` before `.padding(...)`.
   - Asserts:
     - Both observers report positive heights matching their respective `NSTextView`s.
     - `quoteTextView.textContainerInset.height == SageTextStyle.quoteLg.cjkTopOverflowInset` and `noteTextView.textContainerInset.height == 0` (observer is strictly read-only).
     - Updating `quoteDraft` from 1 line to 10 lines increases Editor A's reported height significantly while Editor B's reported height stays unchanged (`abs(after - before) <= 0.5`).
     - Shrinking `quoteDraft` back to 1 line decreases Editor A's reported height back within `2pt` of its initial 1-line height.
     - Narrowing the hosted window width (e.g. `640pt` → `280pt`) with a multi-word paragraph causes wrapped line count to grow and increases Editor A's reported height (`narrowHeight > wideHeight + 20`).

3. `observerReReportsIdenticalHeightWhenResetIDChanges()` — hosts a single `TextEditor` with `@State var resetID = UUID()` and a callback counter:
   - After initial height `h0` is reported (`callCount >= 1`), changes `resetID` to a new `UUID()` while keeping `text` identical (`measuredHeight` still equals `h0`).
   - Asserts callback fires again (`callCount` increments) with `abs(reported - h0) <= 0.5`.

- [ ] **Step 2: Run the new tests to verify RED failure**

Run: `swift test --filter TextEditorContentHeightObserverTests`
Expected: FAIL to compile (`SageTextEditorContentHeightHelper` and `sageTextEditorContentHeightObserver` do not exist yet).

- [ ] **Step 3: Implement `SageTextEditorContentHeightHelper` and `.sageTextEditorContentHeightObserver` in `Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift`**

In `Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift` (immediately after `.sageTextEditorVerticalInset(_:)`):

1. Implement `@MainActor internal enum SageTextEditorContentHeightHelper`:
   - `static func measureContentHeight(of textView: NSTextView) -> CGFloat`:
     - Compute `usedHeight: CGFloat`:
       - If `let textLayoutManager = textView.textLayoutManager`:
         - Call `textLayoutManager.ensureLayout(for: textLayoutManager.documentRange)`.
         - Start with `var maxY = textLayoutManager.usageBoundsForTextContainer.maxY`.
         - Enumerate trailing layout fragment via `textLayoutManager.enumerateTextLayoutFragments(from: textLayoutManager.documentRange.endLocation, options: [.reverse, .ensuresLayout]) { fragment in maxY = max(maxY, fragment.layoutFragmentFrame.maxY); return false }`.
         - Handle TextKit 2 empty trailing line after `"\n"` if `textView.string.hasSuffix("\n")` and the last fragment did not already grow beyond the previous line's bottom: also inspect `textLayoutManager.textContentManager` or `extraLineFragment` (verify against Step 1's trailing-newline test; if TK2's `usageBoundsForTextContainer` / reverse fragment omits the extra empty line on macOS, add one line height computed from `typingAttributes` / `font` + paragraph `lineSpacing` when the trailing fragment's range ends with `"\n"` and its `textLineFragments.count == 1` with empty/newline-only text or doesn't include an extra empty line fragment).
       - Else if `let layoutManager = textView.layoutManager, let textContainer = textView.textContainer`:
         - Call `layoutManager.ensureLayout(for: textContainer)`.
         - `usedHeight = layoutManager.usedRect(for: textContainer).height`.
     - Return `max(0, ceil(usedHeight + textView.textContainerInset.height * 2))`.
     - Never write to `textView.textContainerInset`, `textView.typingAttributes`, or any other mutable property.

2. Implement `private struct SageTextEditorContentHeightObserverAnchor<ResetID: Hashable>: NSViewRepresentable`:
   - Reuse the `AnchorView` hit-test-transparent pattern (`hitTest(_:) -> nil`, `viewDidMoveToWindow()`, `layout()`).
   - `Coordinator` tracks:
     - `lastResetID: ResetID`
     - `lastText: String`
     - `lastAnchorWidth: CGFloat`
     - `lastMeasuredInsetHeight: CGFloat?`
     - `lastReportedHeight: CGFloat?`
     - `onContentHeightChange: @MainActor (CGFloat) -> Void`
     - `isFollowUpScheduled: Bool`
   - When `resetID != lastResetID`: update `lastResetID`, set `lastReportedHeight = nil`, and measure + schedule one async follow-up pass.
   - When `text != lastText`: update `lastText`, measure + schedule one async follow-up pass.
   - In `handleLayoutPass(anchorView:)`: check width change (`abs(anchorView.bounds.width - lastAnchorWidth) > 0.5`) OR inset change (`let currentInset = matchedTextView.textContainerInset.height; lastMeasuredInsetHeight == nil || abs(currentInset - lastMeasuredInsetHeight!) > 0.5`). Do NOT re-measure on vertical-only frame changes when width and inset are unchanged.
   - Report via `DispatchQueue.main.async` (to avoid SwiftUI state mutation warnings during layout passes) only when `lastReportedHeight == nil || abs(measured - lastReportedHeight!) > 0.5`.

3. Expose `public extension View`:
   `func sageTextEditorContentHeightObserver<ResetID: Hashable>(resetID: ResetID, text: String, onContentHeightChange: @escaping @MainActor (CGFloat) -> Void) -> some View`.

- [ ] **Step 4: Run targeted and CJK regression tests to verify GREEN**

Run: `swift test --filter TextEditorContentHeightObserverTests && swift test --filter CJKQuoteTopClippingTests`
Expected: PASS across all tests in both suites.

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/JustHighlightsUI/Theme/SageArchiveComponents.swift Tests/JustHighlightsUITests/TextEditorContentHeightObserverTests.swift
git commit -m "feat(ui): add read-only TextEditor content height observer"
```

---

### Task 2: Content-Driven Section Heights, 5:3:2 Caps, and Bottom-Pinned Source Card in `HighlightInspectorView`

**Files:**
- Modify: `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift:7-620, 910-1080`
- Modify: `Tests/JustHighlightsUITests/ListSplitViewAndInspectorLayoutTests.swift:340-875`

**Interfaces:**
- Consumes:
  - `View.sageTextEditorContentHeightObserver(resetID:text:onContentHeightChange:)` from Task 1 (`SageArchiveComponents.swift`).
  - Existing `SageSpacing.section` (`32`), `SageSpacing.gutterSM` (`8`), `SageTextStyle.quoteLg`, `SageTextStyle.bodyMd`, `.sageTextEditorVerticalInset(_:)`, `InspectorLayoutRegionID`, `InspectorLayoutRegionFramesKey`.
- Produces:
  - Updated `internal struct InspectorVerticalSectionLayout: Equatable, Sendable`:
    ```swift
    internal struct InspectorVerticalSectionLayout: Equatable, Sendable {
        let totalCapHeight: CGFloat
        let quoteCapHeight: CGFloat
        let noteCapHeight: CGFloat
        let tagsCapHeight: CGFloat

        let quoteHeight: CGFloat
        let noteHeight: CGFloat
        let tagsHeight: CGFloat

        let isCompactWholePageScroll: Bool
    }
    ```
  - Updated `internal enum InspectorVerticalLayoutMetrics` with exact spec constants:
    - `baseSectionsTotalHeight: CGFloat = 400`, `quoteWeight: CGFloat = 5`, `noteWeight: CGFloat = 3`, `tagsWeight: CGFloat = 2`, `totalWeight: CGFloat = 10`
    - `verticalPadding: CGFloat = SageSpacing.section`, `sectionSpacing: CGFloat = SageSpacing.section`, `scrollVerticalChrome: CGFloat = 160`
    - `sectionHeaderHeight: CGFloat = 18`, `sectionHeaderGutter: CGFloat = SageSpacing.gutterSM`, `sectionHeaderChrome: CGFloat = 26`, `contentHeightSlack: CGFloat = 2`
    - `quoteDefaultLineCount: CGFloat = 3`, `quoteCardVerticalPadding: CGFloat = max(36, SageTextStyle.quoteLg.cjkTopOverflowInset * 2)`, `quoteMinBodyHeight: CGFloat = SageTextStyle.quoteLg.lineHeight * quoteDefaultLineCount + quoteCardVerticalPadding`, `quoteMinSectionHeight: CGFloat = sectionHeaderChrome + quoteMinBodyHeight`
    - `noteDefaultLineCount: CGFloat = 3`, `noteCardVerticalPadding: CGFloat = 24`, `noteMinBodyHeight: CGFloat = SageTextStyle.bodyMd.lineHeight * noteDefaultLineCount + noteCardVerticalPadding`, `noteMinSectionHeight: CGFloat = sectionHeaderChrome + noteMinBodyHeight`
    - `tagsMinBodyHeight: CGFloat = 26`, `tagsMinSectionHeight: CGFloat = sectionHeaderChrome + tagsMinBodyHeight`
  - Updated pure function:
    ```swift
    internal static func resolvedVerticalSectionLayout(
        availableViewportHeight: CGFloat,
        sourceCardHeight: CGFloat,
        quoteBodyContentHeight: CGFloat = 0,
        noteBodyContentHeight: CGFloat = 0,
        tagsBodyContentHeight: CGFloat = 0
    ) -> InspectorVerticalSectionLayout
    ```

- [ ] **Step 1: Write/update failing unit & hosted `NSWindow` inspector layout tests in `Tests/JustHighlightsUITests/ListSplitViewAndInspectorLayoutTests.swift`**

Keep the two existing `HSplitView` tests untouched. Update and expand the inspector tests in `Tests/JustHighlightsUITests/ListSplitViewAndInspectorLayoutTests.swift`:

1. `resolvedVerticalSectionLayoutComputesMinHeightsContentGrowthAnd532Caps()` — pure unit test asserting:
   - Invalid inputs (`.nan`, `.infinity`, `-.infinity`, `-100`, `0`) for any of the 5 parameters sanitize cleanly to `0`, keeping `quoteCapHeight + noteCapHeight + tagsCapHeight == totalCapHeight` and safe non-NaN section heights.
   - Large viewport (`availableViewportHeight: 1668, sourceCardHeight: 108` → `totalCapHeight == 1400`, caps `700 / 420 / 280`):
     - Short/empty content (`0 / 0 / 0` or `60 / 40 / 20`): returns exact minimum section heights `152 / 113 / 52`, `isCompactWholePageScroll == false`.
     - Medium content (`quoteBody: 320, noteBody: 180, tagsBody: 90`): returns exact content-driven heights `346 / 206 / 116`, `isCompactWholePageScroll == false`.
     - Overflowing content (`quoteBody: 1200, noteBody: 900, tagsBody: 600`): caps strictly at `700 / 420 / 280` (`5 : 3 : 2`), `isCompactWholePageScroll == false`.
   - Compact viewport (`availableViewportHeight: 486, sourceCardHeight: 108` → `totalCapHeight == 400`, caps `200 / 120 / 80`):
     - Even with short content (`152 / 113 / 52`), rendered total `585 > 486` → `isCompactWholePageScroll == true`.
     - With overflowing content, caps hold at `200 / 120 / 80`, `isCompactWholePageScroll == true`.
   - Source-card height variants (`58pt` App, `108pt` Web/PDF, `175pt` Missing-PDF) shift `totalCapHeight` and `5 : 3 : 2` caps precisely (`viewport: 786` → `totalCap` `568 / 518 / 451`).

2. `inspectorWideAndTallViewportKeepsShortContentCompactGrowsWithContentCapsAt532AndPinsSourceCardToBottom()` — hosts `HighlightInspectorView` at `1100 × 1100` (borderless):
   - **Short highlight** (1-line quote, empty note, 1 tag, no other highlights/suggestions):
     - All 4 regions span full width (`abs(frame.width - (1100 - 64)) <= 3`, aligned `minX`/`maxX`).
     - Quote, Note, and Tags stay near their compact minimum heights (`abs(quote.height - 152) <= 4`, `abs(note.height - 113) <= 4`, `abs(tags.height - 52) <= 4`) — strictly much smaller than old forced 5:3:2 heights (`quote < 200`, `note < 150`, `tags < 80`).
     - `sourceMetadataCard` remains bottom-pinned (`abs((1100 - source.maxY) - 32) <= 3`) with no outer scroll overflow (`outerDocHeight <= outerClipHeight + 2`).
   - **Medium highlight** (6-line quote, 5-line note, 3 assigned tags + 6 suggestion tags so tags span multiple rows):
     - Each section grows strictly above its minimum (`quote > 180`, `note > 135`, `tags > 72`) while staying strictly below its 5:3:2 cap (`quote < 380`, `note < 230`, `tags < 160`).
     - `sourceMetadataCard` remains bottom-pinned (`abs((1100 - source.maxY) - 32) <= 3`).
   - **Overflowing highlight** (40-line quote, 30-line note, 18 assigned tags + 8 suggestion tags):
     - Quote, Note, and Tags cap strictly at `5 : 3 : 2` (`abs(quote / total - 0.5) <= 0.01`, `abs(note / total - 0.3) <= 0.01`, `abs(tags / total - 0.2) <= 0.01`, `total > 700`).
     - Internal scrolling is active inside quote `NSTextView`, note `NSTextView`, and inner tags `NSScrollView` (`docHeight > clipHeight`).
     - `sourceMetadataCard` remains bottom-pinned (`abs((1100 - source.maxY) - 32) <= 3`).
   - **Switch back from overflowing → short highlight**:
     - All three sections shrink back cleanly to compact minimum heights (`quote < 200`, `note < 150`, `tags < 80`), with `sourceMetadataCard` still bottom-pinned.
   - **Horizontal narrowing re-wrap**:
     - Select a highlight with a single ~140-character paragraph that fits in ≤ 3 lines at `1100pt` width (`quote.height ≈ 152pt`), resize window to `460 × 1100`, and assert `quote.height` grows strictly above `175pt` as the paragraph wraps past 3 lines.

3. `inspectorCompactViewportDegradesToWholePageScrollWhileHolding400ptBaseCapsAndBoundingOverflowTags()` — hosts an overflowing highlight (long quote, long note, 12 assigned tags + 8 suggestion tags) in both standalone `HighlightInspectorView` (`700 × 520`) and `MainWindowContentView` (`1000 × 600`):
   - Asserts Quote, Note, and Tags cap cleanly at `200 / 120 / 80pt` (tolerance `<= 2pt`), `sourceMetadataCard` sits `32pt` below `tagsSection` (tolerance `<= 3pt`), outer `ScrollView` is scrollable (`outerDocHeight > outerClipHeight + 20`), and inner tags `ScrollView` is scrollable (`innerTagsDocHeight > innerTagsClipHeight`).

4. `inspectorMissingPDFWarningDynamicallyRecomputes532CapsAndBottomAlignment()` — uses overflowing quote/note/tags fixtures on both a Missing-PDF source (`~175pt` card) and an App-only source (`~58pt` card) at `900 × 1100` and `900 × 700`:
   - At `900 × 1100`: Missing-PDF card stays bottom-aligned (`32pt` bottom inset) with strict `5 : 3 : 2` caps above it; switching live to the App-only source shrinks the source card and expands the capped `5 : 3 : 2` total by `> 40pt` while staying bottom-aligned.
   - At `900 × 700`: Missing-PDF triggers compact whole-page scroll with `200 / 120 / 80` caps; switching live to App-only exits compact mode into bottom-aligned `5 : 3 : 2` (`total > 400`).

- [ ] **Step 2: Run the updated tests to verify RED failure**

Run: `swift test --filter ListSplitViewAndInspectorLayoutTests`
Expected: FAIL to compile (`InspectorVerticalSectionLayout` fields and `resolvedVerticalSectionLayout` signature do not match yet).

- [ ] **Step 3: Implement content-driven clamped layout & bottom-pinned single `ScrollView` in `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift`**

Apply the following changes in `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift`:

1. Add `private struct InspectorTagsContentHeightKey: PreferenceKey` (same positive-value reduction pattern as `InspectorSourceCardHeightKey`).
2. Update `InspectorVerticalSectionLayout`, `InspectorVerticalLayoutMetrics`, and `resolvedVerticalSectionLayout(availableViewportHeight:sourceCardHeight:quoteBodyContentHeight:noteBodyContentHeight:tagsBodyContentHeight:)` per the exact spec formulas in Section 3.3.
3. Add state properties on `HighlightInspectorView`:
   - `@State private var measuredQuoteTextHeight: CGFloat = 0`
   - `@State private var measuredNoteTextHeight: CGFloat = 0`
   - `@State private var measuredTagsContentHeight: CGFloat = 0`
   Reset all three to `0` inside `loadDrafts(from:)` when switching highlights.
4. Compute body content heights in `detailInspector(_ detail:)`:
   - `let quoteOuterVerticalPadding = max(0, 18 - SageTextStyle.quoteLg.cjkTopOverflowInset) * 2`
   - `let quoteBodyContentHeight = measuredQuoteTextHeight > 0 ? measuredQuoteTextHeight + quoteOuterVerticalPadding + InspectorVerticalLayoutMetrics.contentHeightSlack : 0`
   - `let noteBodyContentHeight = measuredNoteTextHeight > 0 ? measuredNoteTextHeight + InspectorVerticalLayoutMetrics.noteCardVerticalPadding + InspectorVerticalLayoutMetrics.contentHeightSlack : 0`
   - `let tagsBodyContentHeight = measuredTagsContentHeight > 0 ? ceil(measuredTagsContentHeight) + InspectorVerticalLayoutMetrics.contentHeightSlack : 0`
   Pass all 5 values into `Self.resolvedVerticalSectionLayout(...)`.
5. Restructure `detailInspector`'s single `ScrollView` content:
   - Outer `VStack(alignment: .leading, spacing: 0)` containing:
     - `VStack(alignment: .leading, spacing: SageSpacing.section)` wrapping `quoteSection`, `noteSection`, `tagsSection`
     - `Spacer(minLength: SageSpacing.section)`
     - `sourceMetadataCard(for: detail)`
   - Apply `.padding(SageSpacing.section)` and `.frame(maxWidth: .infinity, minHeight: measuredViewportHeight > 0 ? measuredViewportHeight : nil, alignment: .topLeading)`.
   - Keep `InspectorBodyViewportHeightKey` and `InspectorSourceCardHeightKey` handlers unchanged; add `.onPreferenceChange(InspectorTagsContentHeightKey.self)` with `> 0.5` hysteresis.
6. Update section headers & observers:
   - In `quoteSection`, `noteSection`, and `tagsSection`: set `.frame(height: InspectorVerticalLayoutMetrics.sectionHeaderHeight)` on the header row (`HStack` / `SageSectionHeader`).
   - In `quoteSection`: attach `.sageTextEditorContentHeightObserver(resetID: detail.id, text: quoteDraft) { ... }` immediately after `.sageTextEditorVerticalInset(verticalInset)` and BEFORE `.padding(.horizontal, 20)`.
   - In `noteSection`: attach `.sageTextEditorContentHeightObserver(resetID: detail.id, text: noteDraft) { ... }` directly on `TextEditor` BEFORE `.padding(.horizontal, 12)` (do NOT apply `.sageTextEditorVerticalInset`).
   - In `tagsSection`: add `.padding(.vertical, 1)` and a background `GeometryReader` reporting `InspectorTagsContentHeightKey` on the inner `VStack` inside the tags `ScrollView`.

- [ ] **Step 4: Run targeted tests, full test suite, and app bundle verification**

Run:
```bash
swift test --filter ListSplitViewAndInspectorLayoutTests && swift test --filter TextEditorContentHeightObserverTests && swift test --filter CJKQuoteTopClippingTests && swift test --filter MainWindowLayoutAlignmentTests && swift test --filter InspectorGoToSourceTests
```
Then run full regression & build:
```bash
swift test && ./scripts/bundle-app.sh
```
Expected: ALL tests PASS and app bundle builds cleanly with exit code 0.

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/JustHighlightsUI/Views/HighlightInspectorView.swift Tests/JustHighlightsUITests/ListSplitViewAndInspectorLayoutTests.swift
git commit -m "feat(ui): make inspector sections content-driven with 5:3:2 caps and bottom-pinned source card"
```
