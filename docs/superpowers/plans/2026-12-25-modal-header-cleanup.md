# Modal Header Cleanup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the redundant top-right `×` close buttons from `QuickNotePanel` (`QuickNoteContentView`) and `QuickEditHighlightSheet`, right-align the shortcut badge in `QuickNotePanel`'s header, and remove the header timestamp from `QuickEditHighlightSheet`.

**Architecture:** Both changes are self-contained SwiftUI header layout simplifications inside `JustHighlightsUI` (`QuickNotePanelController.swift` and `QuickEditHighlightSheet.swift`), with zero changes to public APIs, localization keys, or underlying AppKit panel/sheet lifecycle. Each view's dismissal path converges cleanly onto its bottom `Cancel` button and `Esc` shortcut, verified by updated and expanded Swift Testing UI tests in `FloatingPanelsRedesignTests.swift` and `BoardAndQuickEditViewTests.swift`.

**Tech Stack:** Swift 5.10+, SwiftUI, AppKit, Swift Testing (`import Testing`), SwiftPM (`SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` on CLT-only macOS hosts).

**Spec:** `docs/superpowers/specs/2026-12-25-modal-header-cleanup-design.md`

## Global Constraints

- Platform target: macOS 14.0+ (`LSMinimumSystemVersion` 14.0), built/tested with `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` on CommandLineTools-only hosts.
- Preserve `L10n.App.close` in `AppLocalization` without modification (public localization key covered by `AppLocalizationTests`).
- Do NOT enable `⌘W` closing on either `QuickNotePanel` (stays `.borderless` with no `performClose:` override) or `QuickEditHighlightSheet` (native modal `.sheet`).
- Do NOT modify `ToastPanelController`, `OnboardingView`, `SettingsView`, `SidebarView` sheets, `BoardCardView` timestamps, `HighlightListView` timestamps, or `HighlightInspectorView` timestamps.
- Strictly serial execution (`Task 1` → `Task 2`) in an isolated feature worktree (`.worktrees/modal-header-cleanup`, branch `feat/modal-header-cleanup`) with independent Implementer + Task Reviewer per task and final whole-branch review.

## Review Focus

1. **`QuickNotePanel` dynamic height measurement & clamping after 4pt header height change (56pt → 52pt)**: Expanding/collapsing a long quote with wrapping tags and presenting inside a compact `460pt` visible frame must still clamp cleanly within `maxPanelHeight` (`580pt`) / visible frame without clipping bottom `Cancel` or `Save` buttons. (Pinned in Task 1)
2. **`QuickNotePanel` dismissal via bottom-left `Cancel` button once top-right `×` is removed**: Clicking the bottom-left `Cancel` button in a live hosted `QuickNotePanel` must set `controller.isPresented == false` and leave zero interactive buttons in the top header chrome. (Pinned in Task 1)
3. **`QuickNotePanel` trailing shortcut badge alignment across all locales**: `SageShortcutBadge(shortcutText)` must appear after `Spacer` on the trailing side of `headerSection` (matching `ToastSavedView.headerRow`) while preserving live localized title and shortcut text across `en`, `zh-Hans`, and `zh-Hant`. (Pinned in Task 1)
4. **`QuickEditHighlightSheet` timestamp & separator removal across all locales**: No `yyyy-MM-dd HH:mm` timestamp or `"· "` separator may remain in rendered text, `560pt` modal width must hold, and dead `dateFormatter`/`formatTimestamp` helpers must be removed. (Pinned in Task 2)
5. **`QuickEditHighlightSheet` header button absence & footer action integrity**: Top header band (`maxY - 72 ... maxY`) must contain zero interactive button proxies while bottom `Cancel` and `Save Changes` buttons, pending tag commit on Save, and blank-quote guard continue working cleanly. (Pinned in Task 2)

---

### Task 1: Remove `QuickNotePanel` Header Close Button and Right-Align Shortcut Badge

**Files:**
- Modify: `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift:688-725`
- Test: `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift:448-690,850-890`

**Interfaces:**
- Consumes: Existing `QuickNotePanelController`, `QuickNoteContentView`, `SageShortcutBadge`, `SageSpacing`, `SageColors`, `SageRadius`, `L10n.QuickNote.windowTitle(language:)`.
- Produces: `QuickNoteContentView.headerSection` with `internal` visibility (for structural header order inspection in `FloatingPanelsRedesignTests`) rendering `[28×28 icon, title, Spacer, SageShortcutBadge]` and zero header `Button`s.

- [ ] **Step 1: Write failing tests and update live `QuickNotePanel` chrome helpers in `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`**

Add/update tests in `FloatingPanelsRedesignTests.swift`:
1. In `quickNoteContentViewRendersLocalizedCopyAndExpansionAcrossLanguages`:
   - Inspect `collapsedView.headerSection` via a helper verifying:
     - `headerSection` places `Text` (title) before `Spacer` before `SageShortcutBadge` (trailing-aligned badge);
     - `headerSection` contains no `Button` (no header close button).
2. Update `liveQuickNotePanelHasNoTitlebarSafeAreaGapAndCloseButtonWorks` → `liveQuickNotePanelHasFlushHeaderWithoutCloseButtonAndCancelButtonDismisses`:
   - Assert `contentView.safeAreaInsets.top == 0` and `hostedHeaderActionProxies(in: panel).isEmpty` (no interactive button in top `60pt` non-scroll header band).
   - Locate bottom-left `Cancel` button via `hostedBottomLeftActionProxy(in: panel)` (strictly inside `contentView.bounds`), click it, render, and assert `controller.isPresented == false`.
3. Update `liveQuickNotePanelClampsExpansionToMaxHeightAndShrinksOnCollapse` and `liveQuickNotePanelClampsToCompactVisibleFrameWithoutClippingChrome`:
   - Replace `hostedTopRightActionProxy(in: panel)` checks with:
     - `#expect(hostedHeaderActionProxies(in: panel).isEmpty)`
     - `#expect(contentView.safeAreaInsets.top == 0)`
     - Bottom-left `cancelProxy` (`hostedBottomLeftActionProxy(in: panel)`) and bottom-right `saveProxy` (`hostedBottomRightActionProxy(in: panel)`) are both strictly contained inside `contentView.bounds` (unclipped).
4. Replace unused `hostedTopRightActionProxy(in:)` helper with:
   - `hostedHeaderActionProxies(in window: NSWindow) -> [NSView]`: non-scroll action proxies whose window-space `frame.maxY > contentView.bounds.maxY - 60`.
   - `hostedBottomLeftActionProxy(in window: NSWindow) -> NSView?`: non-scroll action proxy with smallest `minY` (within `10pt` tie-break) and smallest `minX`.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter FloatingPanelsRedesignTests`
Expected: FAIL — `headerSection` still has a `Button` before removal, `SageShortcutBadge` precedes `Spacer`, and `hostedHeaderActionProxies(in: panel).isEmpty` fails because the `32×32` `×` button proxy is present in the header band.

- [ ] **Step 3: Update `QuickNoteContentView.headerSection` in `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`**

In `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`:
- Change `private var headerSection: some View` to `internal var headerSection: some View`.
- Remove `closeShape` and the trailing `Button(action: onCancel)` (`xmark` icon, `SageIconButtonStyle(size: 32)`, background/overlay, `.help`, `.accessibilityLabel`).
- Move `SageShortcutBadge(shortcutText)` after `Spacer(minLength: SageSpacing.gutterSM)` so the `HStack(spacing: SageSpacing.gutterSM)` contains: `28×28` primary icon, `Text(L10n.QuickNote.windowTitle(language: language))` (`.sageText(.titleMd, color: SageColors.onSurface).lineLimit(1)`), `Spacer(minLength: SageSpacing.gutterSM)`, and `SageShortcutBadge(shortcutText)`.
- Keep `.padding(.horizontal, SageSpacing.gutterXL)`, `.padding(.vertical, SageSpacing.gutterMD)`, and `.background(SageColors.surfaceContainerLow)`.

- [ ] **Step 4: Run targeted tests to verify GREEN**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "FloatingPanelsRedesignTests|QuickNoteCancelTests|QuickNoteSaveAndViewTests"`
Expected: PASS — all tests across all 3 suites pass with 0 warnings/failures.

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift
git commit -m "feat(ui): remove QuickNotePanel header close button and right-align shortcut badge"
```

---

### Task 2: Remove `QuickEditHighlightSheet` Header Close Button and Timestamp

**Files:**
- Modify: `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift:80-128,349-362`
- Test: `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift:233-345,560-610`

**Interfaces:**
- Consumes: Existing `QuickEditHighlightSheet`, `SageSpacing`, `SageColors`, `SageRadius`, `L10n.QuickEdit.title(language:)`, `detail.source.title`, `detail.source.kind.sidebarSymbolName`.
- Produces: Simplified `QuickEditHighlightSheet.headerSection` (`[32×32 icon, VStack(title, sourceTitle), Spacer(minLength: 0)]`) with zero header close button and zero timestamp formatting helpers.

- [ ] **Step 1: Write failing tests in `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`**

In `BoardAndQuickEditViewTests.swift`:
1. In `quickEditHighlightSheetRendersLocalizedCopyAnd560WidthAcrossLanguages`:
   - Assert no header timestamp fragment is rendered:
     - `!rendered.contains { $0.hasPrefix("· ") }` (catches the removed `"· yyyy-MM-dd HH:mm"` header text without conflicting with `L10n.QuickEdit.footerHint`, which starts with `"Esc"`);
     - `!rendered.contains { $0.range(of: #"\d{4}-\d{2}-\d{2} \d{2}:\d{2}"#, options: .regularExpression) != nil }` (no formatted timestamp anywhere in rendered strings).
   - Keep asserting `rendered.contains(L10n.QuickEdit.title(language: lang))`, `rendered.contains(detail.source.title)`, `rendered.contains(L10n.QuickEdit.footerHint(language: lang))`, and `abs(fittingWidth - 560) <= 2`.
2. Add a hosted regression test `quickEditHighlightSheetHasNoHeaderCloseButtonAndFooterActionsRemainInteractive`:
   - Host `QuickEditHighlightSheet` at `560×640` via `makeHostedWindow`.
   - Assert zero interactive button proxies (`KeyViewProxy` or `NSButton`) exist in the top header band (`frame.maxY > contentView.bounds.maxY - 72`).
   - Assert bottom footer band (`frame.minY < 64`) contains exactly 2 interactive action proxies (`Cancel` on the left, `Save Changes` on the right of the footer trailing pair), both strictly inside `contentView.bounds`.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter BoardAndQuickEditViewTests`
Expected: FAIL — rendered text still contains `"· <yyyy-MM-dd HH:mm>"` and the top header band still contains the `32×32` `×` close button proxy.

- [ ] **Step 3: Simplify `QuickEditHighlightSheet.headerSection` and remove unused timestamp helpers in `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift`**

In `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift`:
- In `headerSection`:
  - Remove `closeShape` and the trailing `Button { dismiss() }` (`xmark` icon, `SageIconButtonStyle(size: 32)`, background/overlay, `.help`, `.accessibilityLabel`).
  - Replace the subtitle `HStack` (`detail.source.title` + `· \(Self.formatTimestamp(detail.highlight.createdAt))`) with a single `Text(detail.source.title)` styled with `.sageText(.labelSm, color: SageColors.onSurfaceVariant)`, `.lineLimit(1)`, `.truncationMode(.tail)`.
  - Use `Spacer(minLength: 0)` after the title/subtitle `VStack`.
  - Preserve `.padding(.horizontal, SageSpacing.gutterXL)`, `.padding(.vertical, SageSpacing.gutterLG)`, and `.background(SageColors.surfaceContainerLow)`.
- Remove the now-unused private helpers `dateFormatter` and `formatTimestamp(_:)` at the bottom of `QuickEditHighlightSheet`.

- [ ] **Step 4: Run targeted tests, full test suite, and app bundle verification to verify GREEN**

Run:
1. `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "BoardAndQuickEditViewTests|CJKQuoteTopClippingTests|AppLocalizationTests"`
   Expected: PASS — all tests pass (including `L10n.App.close` intact and CJK quote top-clipping unaffected).
2. `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test`
   Expected: PASS — full suite passes (0 failures).
3. `./scripts/bundle-app.sh && codesign --verify --deep --strict build/JustHighlights.app`
   Expected: PASS — `.app` builds with `minos=14.0 sdk=26.5` and verifies cleanly.

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift
git commit -m "feat(ui): remove QuickEditHighlightSheet header close button and timestamp"
```
