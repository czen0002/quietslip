# Source Title Hover Tooltip Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show a Sage Archive floating tooltip displaying the full source title on hover whenever a source title is visually truncated in the left sidebar (`SidebarSourceRow`) or in the middle highlight list header (`HighlightListView.streamSubheader`) while a single source is selected.

**Architecture:** Task 1 builds the standalone non-activating `NSPanel` tooltip subsystem (`FloatingTooltipPanelController.swift`), separating pure, testable geometry, truncation evaluation, and cold/warm hover delay policies from AppKit panel presentation and window/menu/scroll auto-dismiss observers. Task 2 adds the reusable SwiftUI transparent anchor and dual-width `GeometryReader` truncation observer (`TruncatedTextTooltipSupport.swift`) with an injectable environment controller, and integrates it into `SidebarView.swift` (`SidebarSourceRow`). Task 3 adds `SingleSourceHeaderTooltipContext` and integrates the middle-pane header tooltip into `HighlightListView.swift`, followed by full regression and bundle verification.

**Tech Stack:** Swift 6 / SwiftPM, SwiftUI / AppKit (macOS 14+), Swift Testing (`Testing`), `JustHighlightsUI`, `CoreModel`, `Storage`, `AppLocalization`.

**Spec:** [docs/superpowers/specs/2026-12-25-source-title-hover-tooltip-design.md](../specs/2026-12-25-source-title-hover-tooltip-design.md)

## Global Constraints

- **Isolated worktree & serial execution**: Execute strictly serially (Task 1 → Task 2 → Task 3) on a dedicated feature branch inside `.worktrees/source-title-hover-tooltip` (`feat/source-title-hover-tooltip`); never edit implementation code directly on `main`.
- **Exact visual specification**: Paper-style bubble only (no inverse dark variant) — `SageColors.surface` fill, `1pt` (`SageBorder.hairline`) `SageColors.primary` stroke, `8pt` (`SageRadius.md`, `.continuous`) corner radius, AppKit panel shadow (`hasShadow = true`), no pointer arrow, `SageTextStyle.bodySm` in `SageColors.onSurface`, multi-line wrap, padding `horizontal: 10pt` / `vertical: 6pt`, `maxWidth: 360pt`, `maxHeight: 200pt`, panel `appearance` synced to host window `effectiveAppearance`.
- **Exact placement & timing constants**: Anchor gap `6pt`, screen safety margin `8pt`; `.trailing` fallback order is right → below left-aligned → above left-aligned → clamped to `visibleFrame`; `.below` fallback order is below left-aligned → above left-aligned → clamped to `visibleFrame`; `coldDelay = 0.30s`, `warmDelay = 0.06s`, `warmWindow = 0.25s`, fade-in `0.12s`, immediate dismiss.
- **Non-activating & click-through**: Single reused `NonActivatingTooltipPanel` with `ignoresMouseEvents = true`, `canBecomeKey = false`, `canBecomeMain = false`, `hidesOnDeactivate = true`, `level = .floating`; `TooltipAnchorView.hitTest(_:)` must return `nil`.
- **Exact truncation constants**: `defaultTolerance = 0.5pt`; middle-pane combined filter `trailingEllipsisReserve = 12pt`; only show when text is actually truncated; middle header shows `activeSourceSummary.source.title` whenever `vm.activeSourceSummary != nil` (including combined annotation/tag filters).
- **Swift 6 strict concurrency & existing invariants**: Mark pure value types `Sendable`, controllers/panel/UI tests `@MainActor`; preserve `MainWindowLayout` constants, `SidebarSourceRow` click/⌘/⇧/context-menu/`···` behavior, and `MainWindowLayoutAlignmentTests` assertions.

## Review Focus

1. **Non-finite/zero/negative inputs & ultra-long spaceless titles stay clamped**: `TooltipGeometry.panelFrame` and `TextTruncationEvaluator` must handle `.nan`, `.infinity`, `-.infinity`, `0`, and negative dimensions safely without producing invalid frames or false truncations, and ultra-long bubble sizes must clamp inside `visibleScreenFrame` margins. *(Pinned in Task 1)*
2. **Stale pending hover timer cancels cleanly before firing**: Exiting hover, dismissing, opening any menu (`NSMenu.didBeginTrackingNotification`), or unfocusing/moving/resizing/closing the host window during the `300ms` cold delay must cancel the pending timer so no phantom tooltip appears afterward. *(Pinned in Task 1)*
3. **Scrolling an enclosing `NSScrollView` dismisses active and pending tooltips**: Posting `NSView.boundsDidChangeNotification` on the anchor's enclosing `NSScrollView.contentView` must immediately hide an active tooltip and cancel any pending show. *(Pinned in Task 1)*
4. **Sidebar interaction parity & `···` button isolation**: `TooltipAnchorView.hitTest(_:)` returning `nil` must leave row click, `⌘`/`⇧` multi-select, right-click `.contextMenu`, and `···` menu fully functional, and hovering `···` must dismiss any active source-title tooltip without breaking `actionsHelp`. *(Pinned in Task 2)*
5. **Middle header combined filter (`annotated` + short source + long tag) & live split-view resize**: A short source name combined with a long trailing tag must NOT trigger the source tooltip when only the tag overflows, and widening the middle pane from `320pt` to `900pt` must flip truncation to `false` and dismiss an active tooltip. *(Pinned in Task 3)*

## File Structure

- `Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift` — Pure `TooltipPlacement`, `TooltipGeometry`, `TextTruncationEvaluator`, `TooltipHoverTimings`, `TooltipHoverDelayPolicy`; AppKit `NonActivatingTooltipPanel`, `FloatingTooltipPanelController` (singleton + testable initializer + window/app/menu/scroll observers), and SwiftUI `FloatingTooltipBubbleView`.
- `Sources/JustHighlightsUI/Views/TruncatedTextTooltipSupport.swift` — SwiftUI `EnvironmentValues.floatingTooltipController`, weak-holding `TooltipAnchorBox`, hit-test-transparent `TooltipAnchorView`, and dual-width `SingleLineTruncationObserver` modifier.
- `Sources/JustHighlightsUI/Views/SidebarView.swift` — Wire truncation observation, row anchor, main-button hover/click/disappear callbacks, and `···` hover dismissal into `SidebarSourceRow`.
- `Sources/JustHighlightsUI/Views/HighlightListView.swift` — Add `SingleSourceHeaderTooltipContext` + resolver and wire truncation observation, title anchor, and hover/change/disappear callbacks into `streamSubheader`.
- `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift` — Dedicated unit and hosted `NSWindow`/`NSHostingView` test suite covering Tasks 1–3.

---

### Task 1: Floating Tooltip Core Logic, Bubble View & Non-Activating Panel Controller

**Files:**
- Create: `Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift`
- Create: `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`

**Interfaces:**
- Consumes: `SageColors`, `SageRadius`, `SageBorder`, `SageTextStyle`, `SageMotion` from `Sources/JustHighlightsUI/Theme/`.
- Produces (in `Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift`):
  - `internal enum TooltipPlacement: Equatable, Sendable { case trailing, below }`
  - `internal enum TooltipGeometry` with `defaultGap: CGFloat = 6`, `defaultScreenMargin: CGFloat = 8`, `static func panelFrame(anchorScreenRect: CGRect, bubbleSize: CGSize, visibleScreenFrame: CGRect, placement: TooltipPlacement, gap: CGFloat = defaultGap, screenMargin: CGFloat = defaultScreenMargin) -> CGRect`
  - `internal enum TextTruncationEvaluator` with `defaultTolerance: CGFloat = 0.5`, `trailingEllipsisReserve: CGFloat = 12`, `static func isTruncated(intrinsicWidth: CGFloat, renderedWidth: CGFloat, tolerance: CGFloat = defaultTolerance) -> Bool`, `static func isSingleSourceHeaderTruncated(fullHeaderIntrinsicWidth: CGFloat, sourcePrefixIntrinsicWidth: CGFloat, renderedWidth: CGFloat, hasTrailingSegments: Bool, tolerance: CGFloat = defaultTolerance, ellipsisReserve: CGFloat = trailingEllipsisReserve) -> Bool`
  - `internal struct TooltipHoverTimings: Equatable, Sendable` (`coldDelay: TimeInterval = 0.30`, `warmDelay: TimeInterval = 0.06`, `warmWindow: TimeInterval = 0.25`, `fadeInDuration: TimeInterval = 0.12`)
  - `internal enum TooltipHoverDelayPolicy` with `static func delay(now: TimeInterval, isCurrentlyVisible: Bool, lastDismissedAt: TimeInterval?, timings: TooltipHoverTimings) -> TimeInterval`
  - `internal final class NonActivatingTooltipPanel: NSPanel`
  - `internal struct FloatingTooltipBubbleView: View` (`maxBubbleWidth: CGFloat = 360`, `maxBubbleHeight: CGFloat = 200`, `horizontalPadding: CGFloat = 10`, `verticalPadding: CGFloat = 6`, `init(text: String)`)
  - `@MainActor internal final class FloatingTooltipPanelController`:
    - `static let shared = FloatingTooltipPanelController()`
    - `init(timings: TooltipHoverTimings = .default, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, notificationCenter: NotificationCenter = .default)`
    - `private(set) var activeTargetID: String?`
    - `private(set) var pendingTargetID: String?`
    - `private(set) var displayedText: String?`
    - `var isVisible: Bool`
    - `func hoverEntered(targetID: String, text: String, placement: TooltipPlacement, anchorView: NSView?)`
    - `func hoverExited(targetID: String)`
    - `func updateTargetIfActive(targetID: String, text: String, isTruncated: Bool, placement: TooltipPlacement, anchorView: NSView?)`
    - `func dismiss(targetID: String? = nil)`

- [ ] **Step 1: Write the failing unit & controller lifecycle tests**

Create `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift` with `@Suite("Source Title Hover Tooltip", .serialized)` (`@MainActor`) containing 5 test functions:

1. `tooltipGeometryComputesTrailingAndBelowPlacementsWithBoundaryFallbacks()` — asserts:
   - `.trailing` places frame at `x = anchor.maxX + 6`, vertically centered on `anchor.midY` when space permits.
   - `.trailing` near right edge falls back below left-aligned (`x = anchor.minX`, `y = anchor.minY - 6 - height`).
   - `.trailing` near bottom-right corner falls back above left-aligned (`y = anchor.maxY + 6`) and stays clamped within `[visible.minX + 8, visible.maxX - width - 8]`.
   - `.below` places frame at `x = anchor.minX`, `y = anchor.minY - 6 - height`; flips above when `anchor.minY - 6 - height < visible.minY + 8`.
   - Secondary display with non-zero origin (e.g. `x: 1440, y: 100, w: 1200, h: 800`) and oversized/non-finite inputs clamp cleanly within `visibleFrame` margins without `NaN` or `infinite` coordinates.

2. `textTruncationEvaluatorHandlesStandardToleranceAndCombinedHeaderFilters()` — asserts:
   - Standard `isTruncated`: returns `false` for `<= 0` or non-finite inputs, `intrinsic == rendered`, and `intrinsic == rendered + 0.4` (`<= 0.5pt`); returns `true` for `intrinsic == rendered + 1.0`.
   - Combined `isSingleSourceHeaderTruncated`:
     - Full header fits → `false`.
     - Pure single source (`hasTrailingSegments: false`) overflows → `true`.
     - Short source + long trailing tag (`hasTrailingSegments: true`, `fullHeader = 260`, `sourcePrefix = 110`, `rendered = 200`) → `false`.
     - Source + annotation + trailing tag where `sourcePrefix = 195`, `rendered = 200` (`195 + 12 > 200 - 0.5`) → `true`.

3. `hoverDelayPolicySwitchesBetweenColdAndWarmDelays()` — asserts:
   - Initially (`isCurrentlyVisible: false, lastDismissedAt: nil`) → `0.30`.
   - While visible (`isCurrentlyVisible: true`) → `0.06`.
   - Within `0.25s` after dismiss (`now - lastDismissedAt == 0.15`) → `0.06`.
   - At/beyond `0.25s` after dismiss (`now - lastDismissedAt == 0.26`) → `0.30`.

4. `panelControllerRespectsDelaysCancelsPendingAndReusesSinglePanel()` — uses a hosted `NSWindow` + anchor `NSView` and injectable fast timings (`coldDelay: 0.04, warmDelay: 0.01, warmWindow: 0.20, fadeInDuration: 0`) + controllable clock closure to assert:
   - Empty or whitespace-only text is ignored (`pendingTargetID == nil`, `isVisible == false`).
   - `hoverEntered` sets `pendingTargetID`, does NOT show immediately; `hoverExited` before delay cancels so tooltip stays hidden after waiting past `coldDelay`.
   - Waiting past `coldDelay` displays the tooltip (`isVisible == true`, `activeTargetID == "row.1"`, `displayedText == "Long Title 1"`), and underlying panel satisfies `ignoresMouseEvents == true`, `canBecomeKey == false`, `canBecomeMain == false`, `hasShadow == true`, `hidesOnDeactivate == true`.
   - Switching to `"row.2"` while visible reuses the same panel instance and updates `activeTargetID` and `displayedText` after `warmDelay`.
   - `updateTargetIfActive(..., text: "Renamed Title", isTruncated: true, ...)` updates `displayedText`; `updateTargetIfActive(..., isTruncated: false, ...)` immediately dismisses.

5. `panelControllerAutoDismissesOnWindowAppMenuAndScrollEvents()` — hosts an anchor `NSView` inside an `NSScrollView` in an `NSWindow` and uses a dedicated `NotificationCenter` to assert that both an active visible tooltip and a pending delayed tooltip immediately dismiss/cancel on:
   - `NSWindow.didResignKeyNotification` (for host window),
   - `NSWindow.didMoveNotification`,
   - `NSWindow.didResizeNotification`,
   - `NSWindow.willCloseNotification`,
   - `NSApplication.didResignActiveNotification`,
   - `NSMenu.didBeginTrackingNotification`,
   - `NSView.boundsDidChangeNotification` on the enclosing `NSScrollView.contentView`.

- [ ] **Step 2: Run the new tests to verify RED failure**

Run: `swift test --filter SourceTitleTooltipTests`
Expected: FAIL to compile (`TooltipPlacement`, `TooltipGeometry`, `TextTruncationEvaluator`, `FloatingTooltipPanelController` not defined).

- [ ] **Step 3: Implement `Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift`**

Implement all types in the Interfaces block:
- `TooltipGeometry.panelFrame`: sanitize non-finite/negative sizes; compute `.trailing` (right → below left-aligned → above left-aligned) and `.below` (below left-aligned → above left-aligned), then clamp `x` and `y` within `visibleScreenFrame` inset by `screenMargin`.
- `TextTruncationEvaluator`: guard `isFinite` and `> 0`; implement `isTruncated` and `isSingleSourceHeaderTruncated` per Spec Section 5.1–5.2.
- `TooltipHoverDelayPolicy`: return `timings.warmDelay` when `isCurrentlyVisible` or when `lastDismissedAt` is within `timings.warmWindow`; otherwise `timings.coldDelay`.
- `NonActivatingTooltipPanel`: `.borderless, .nonactivatingPanel`, `level = .floating`, `collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]`, `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = true`, `ignoresMouseEvents = true`, `isMovable = false`, `isFloatingPanel = true`, `hidesOnDeactivate = true`, `canBecomeKey = false`, `canBecomeMain = false`.
- `FloatingTooltipBubbleView`: `Text(text).sageText(.bodySm, color: SageColors.onSurface).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)` inside `.padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: 360, maxHeight: 200, alignment: .leading)` with `RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)` filled with `SageColors.surface` and stroked with `SageColors.primary` (`lineWidth: SageBorder.hairline`).
- `FloatingTooltipPanelController`: reuse one `NonActivatingTooltipPanel`; size via `NSHostingView(rootView: FloatingTooltipBubbleView(text:))` constrained to `maxBubbleWidth` (`360`) / `maxBubbleHeight` (`200`); convert `anchorView.bounds` via `anchorView.convert(anchorView.bounds, to: nil)` + `window.convertToScreen(_:)`; resolve target screen containing `anchorScreenRect` (falling back to `window.screen`, `NSScreen.main`, `NSScreen.screens.first`); sync `panel.appearance = window.effectiveAppearance`; attach/remove observers on host window, `NSApplication.didResignActiveNotification`, `NSMenu.didBeginTrackingNotification`, and enclosing `NSScrollView.contentView` (setting `postsBoundsChangedNotifications = true`) whenever showing or scheduling; cancel pending `Task` on exit/dismiss/notification; handle both `activeTargetID == targetID` and `pendingTargetID == targetID` inside `updateTargetIfActive` (canceling pending show if `isTruncated == false`); animate `alphaValue` `0 -> 1` over `timings.fadeInDuration` on cold show and update in-place when already visible.

- [ ] **Step 4: Run targeted and full tests to verify GREEN**

Run: `swift test --filter SourceTitleTooltipTests && swift test`
Expected: PASS across all tests.

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/JustHighlightsUI/Panels/FloatingTooltipPanelController.swift Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift
git commit -m "feat(ui): add floating tooltip panel controller and truncation evaluator"
```

---

### Task 2: SwiftUI Anchor, Truncation Observer & Sidebar Source Row Integration

**Files:**
- Create: `Sources/JustHighlightsUI/Views/TruncatedTextTooltipSupport.swift`
- Modify: `Sources/JustHighlightsUI/Views/SidebarView.swift:740-845`
- Modify: `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`

**Interfaces:**
- Consumes: `FloatingTooltipPanelController`, `TooltipPlacement`, `TextTruncationEvaluator`, `SageTextStyle` from Task 1.
- Produces (in `Sources/JustHighlightsUI/Views/TruncatedTextTooltipSupport.swift` and `Sources/JustHighlightsUI/Views/SidebarView.swift`):
  - `extension EnvironmentValues { internal var floatingTooltipControllerOverride: FloatingTooltipPanelController? { get set } }` (Swift 6-safe `defaultValue = nil`; `@MainActor` views resolve `floatingTooltipControllerOverride ?? .shared`).
  - `@MainActor internal final class TooltipAnchorBox: ObservableObject { weak var view: NSView? }`
  - `internal struct TooltipAnchorView: NSViewRepresentable` (backing `NSView` subclass overrides `hitTest(_:)` to return `nil`, updates `anchorBox.view` in `makeNSView` and `updateNSView`).
  - `internal struct SingleLineTruncationObserver: ViewModifier` taking `measuredText: String`, `style: SageTextStyle`, `prefixText: String? = nil`, `hasTrailingSegments: Bool = false`, `onTruncationChanged: (Bool) -> Void`.
  - `internal extension View { func observeSingleLineTruncation(text: String, style: SageTextStyle, prefixText: String? = nil, hasTrailingSegments: Bool = false, onChange: @escaping (Bool) -> Void) -> some View }`.
  - `@MainActor internal enum SidebarSourceRowTooltipHelper` with `targetID(for sourceID: UUID) -> String`, `handleMainHoverChanged(isHovering:isTruncated:summary:anchorView:controller:)`, `handleTrailingMenuHoverChanged(isHovering:sourceID:controller:)`, `handleSourceClicked(sourceID:controller:)`.

- [ ] **Step 1: Write the failing SwiftUI bridge & sidebar tooltip tests**

Extend `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift` with 3 hosted `NSWindow`/`NSHostingView` tests:

1. `tooltipAnchorViewDoesNotInterceptHitTesting()` — hosts a button behind/overlayed with `TooltipAnchorView(anchorBox:)`, asserts `anchorBox.view != nil`, and asserts `anchorBox.view?.hitTest(NSPoint(x: 10, y: 10)) == nil`.

2. `singleLineTruncationObserverDetectsLongEnglishAndCJKWhileIgnoringShortTitles()` — hosts `Text(title).sageText(.bodySm).lineLimit(1).truncationMode(.tail).observeSingleLineTruncation(text: title, style: .bodySm, onChange: ...)` inside a `150pt`-wide frame in an `NSWindow` and asserts:
   - `"Apple Notes"` → `isTruncated == false`.
   - `"SwiftUI Layout Guide"` → `isTruncated == false`.
   - `"Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"` → `isTruncated == true`.
   - `"深度阅读与知识卡片工作流：从摘录到长文写作的系统化实践指南（2026修订版）.pdf"` → `isTruncated == true`.
   - Resizing the container to `600pt` flips the long English title back to `isTruncated == false`.

3. `sidebarSourceRowTooltipTargetTracksTruncationAndDismissesOnClickOrMenuHover()` — hosts `SidebarView(vm: vm)` at `width: MainWindowLayout.sidebarWidth` (`256pt`) with one short source (`"Apple Notes"`) and one long source (`"Distributed Systems: Principles and Paradigms (3rd Edition).pdf"`) using an injected isolated `FloatingTooltipPanelController` via `.environment(\.floatingTooltipControllerOverride, controller)`:
   - Verifies the sidebar renders both sources cleanly without changing `SidebarSourceRow` layout or click behavior (clicking selects the source via `vm.filter`).
   - Verifies `SidebarSourceRowTooltipHelper.targetID(for:)` produces unique stable IDs per source UUID, and invoking `SidebarSourceRowTooltipHelper.handleMainHoverChanged` with `isTruncated == false` does not schedule a tooltip, while `isTruncated == true` schedules/shows the full source title, and `handleTrailingMenuHoverChanged(isHovering: true, ...)` / `handleSourceClicked(...)` immediately dismisses it.

- [ ] **Step 2: Run the new tests to verify RED failure**

Run: `swift test --filter SourceTitleTooltipTests`
Expected: FAIL to compile (`TooltipAnchorBox`, `TooltipAnchorView`, `observeSingleLineTruncation`, `floatingTooltipControllerOverride`, `SidebarSourceRowTooltipHelper` not defined).

- [ ] **Step 3: Implement `TruncatedTextTooltipSupport.swift` and wire `SidebarSourceRow` in `SidebarView.swift`**

1. Create `Sources/JustHighlightsUI/Views/TruncatedTextTooltipSupport.swift`:
   - Define `FloatingTooltipControllerOverrideKey: EnvironmentKey` (`static let defaultValue: FloatingTooltipPanelController? = nil`) and `EnvironmentValues.floatingTooltipControllerOverride`.
   - Implement `TooltipAnchorBox` and `TooltipAnchorView` (with private `PassThroughAnchorNSView: NSView` returning `nil` from `hitTest(_:)`).
   - Implement `SingleLineTruncationObserver` using `.background` `GeometryReader` for `renderedWidth`, plus hidden `.fixedSize(horizontal: true, vertical: false)` copies of `Text(measuredText).sageText(style).lineLimit(1)` (and optional `Text(prefixText).sageText(style).lineLimit(1)` when `prefixText != nil`), reporting widths via internal `PreferenceKey`s and emitting deduplicated `Bool` via `TextTruncationEvaluator` on `.onAppear` and `.onChange`.
2. Update `Sources/JustHighlightsUI/Views/SidebarView.swift`:
   - Add `@MainActor internal enum SidebarSourceRowTooltipHelper` with `targetID(for sourceID: UUID) -> String`, `handleMainHoverChanged(isHovering:isTruncated:summary:anchorView:controller:)`, `handleTrailingMenuHoverChanged(isHovering:sourceID:controller:)`, `handleSourceClicked(sourceID:controller:)`.
   - In `SidebarSourceRow`, read `@Environment(\.floatingTooltipControllerOverride) private var tooltipControllerOverride` (resolving `private var tooltipController: FloatingTooltipPanelController { tooltipControllerOverride ?? .shared }`), hold `@StateObject private var rowAnchorBox = TooltipAnchorBox()`, `@State private var isTitleTruncated = false`, `@State private var isMainAreaHovered = false`.
   - Keep outer `HStack`'s `.onHover` unchanged (drives `isHovered` background and `···` opacity/hit-testing).
   - Attach `.background(TooltipAnchorView(anchorBox: rowAnchorBox))` on the outer row `HStack`.
   - Attach `.observeSingleLineTruncation(text: summary.source.title, style: .bodySm) { isTitleTruncated = $0 }` on `Text(summary.source.title)`.
   - On the main `Button`: dismiss tooltip inside `action` before calling `onSelect()`; attach `.onHover` to update `isMainAreaHovered` and call `SidebarSourceRowTooltipHelper.handleMainHoverChanged(...)`.
   - On the trailing `Menu`: attach `.onHover` calling `SidebarSourceRowTooltipHelper.handleTrailingMenuHoverChanged(...)` (keeping `.help(Text(verbatim: actionsHelp))` intact).
   - Attach `.onChange(of: isTitleTruncated)`, `.onChange(of: summary.source.title)`, and `.onDisappear` to sync via `updateTargetIfActive` or `dismiss(targetID:)`.

- [ ] **Step 4: Run targeted and regression tests to verify GREEN**

Run:
```bash
swift test --filter SourceTitleTooltipTests
swift test --filter "SidebarRedesignTests|SidebarMultiSelectTests"
swift test
```
Expected: All tests PASS.

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/JustHighlightsUI/Views/TruncatedTextTooltipSupport.swift Sources/JustHighlightsUI/Views/SidebarView.swift Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift
git commit -m "feat(ui): add truncated source title hover tooltip to sidebar rows"
```

---

### Task 3: Middle Pane Single-Source Header Tooltip Integration & Full Verification

**Files:**
- Modify: `Sources/JustHighlightsUI/Views/HighlightListView.swift:50-165`
- Modify: `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift`

**Interfaces:**
- Consumes: `FloatingTooltipPanelController`, `TooltipPlacement.below`, `TooltipAnchorBox`, `TooltipAnchorView`, `observeSingleLineTruncation`, `EnvironmentValues.floatingTooltipControllerOverride` from Tasks 1–2; `LibraryViewModel.activeSourceSummary`, `LibraryViewModel.headerTitle(language:)`, `HighlightFilter` from existing codebase.
- Produces (in `Sources/JustHighlightsUI/Views/HighlightListView.swift`):
  - `internal struct SingleSourceHeaderTooltipContext: Equatable, Sendable` with `fullSourceTitle: String`, `displayedHeaderTitle: String`, `sourcePrefixTitle: String`, `hasTrailingSegments: Bool`.
  - `internal static func HighlightListView.singleSourceHeaderTooltipContext(for vm: LibraryViewModel, language: ResolvedLanguage?) -> SingleSourceHeaderTooltipContext?`.
  - `internal static let HighlightListView.headerSourceTooltipTargetID: String = "highlightList.header.source"`.
  - `@MainActor internal static func HighlightListView.syncHeaderTooltip(isHovered: Bool, isTruncated: Bool, context: SingleSourceHeaderTooltipContext?, anchorView: NSView?, controller: FloatingTooltipPanelController)`.

- [ ] **Step 1: Write the failing middle-header context & hosted resize tests**

Extend `Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift` with 3 tests:

1. `singleSourceHeaderTooltipContextResolvesAcrossAllFilterStates()` — sets up `LibraryViewModel` with 2 sources and 1 tag, and asserts `HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en)`:
   - `.all` → `nil`.
   - Annotated only (`HighlightFilter(annotationScope: .annotated)`) → `nil`.
   - Multi-source selection (`sourceIDs: [s1, s2]`) → `nil`.
   - Pure single source (`sourceIDs: [s1]`) → non-nil with `fullSourceTitle == s1.title`, `displayedHeaderTitle == s1.title`, `sourcePrefixTitle == s1.title`, `hasTrailingSegments == false`.
   - Single source + annotated (`annotationScope: .annotated, sourceIDs: [s1]`) → `fullSourceTitle == s1.title`, `sourcePrefixTitle == "\(L10n.Sidebar.annotated(language: .en)) · \(s1.title)"`, `hasTrailingSegments == false`.
   - Single source + annotated + tag (`annotationScope: .annotated, sourceIDs: [s1], tagIDs: [t1]`) → `fullSourceTitle == s1.title`, `sourcePrefixTitle == "\(L10n.Sidebar.annotated(language: .en)) · \(s1.title)"`, `displayedHeaderTitle == "\(L10n.Sidebar.annotated(language: .en)) · \(s1.title) · #\(t1.name)"`, `hasTrailingSegments == true`.
   - Transient missing `activeSourceSummary` (filtering by unknown source UUID not in `vm.sources`) → `nil`.

2. `middleHeaderTruncationHandlesCombinedShortSourceWithLongTagAndLiveResize()` — tests `SingleLineTruncationObserver` with `.titleLg` using `SingleSourceHeaderTooltipContext` values inside a hosted `NSWindow`:
   - Narrow `320pt` header with short source `"Apple Notes"` + long trailing tag `#very-long-tag-name-that-overflows-the-subheader-width` → `isTruncated == false` (only the tag overflows, source itself is visible).
   - Narrow `320pt` header with long source `"Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"` + annotated + tag → `isTruncated == true`.
   - Widening the same long single-source header from `320pt` to `960pt` flips `isTruncated` from `true` to `false`.

3. `highlightListHeaderTooltipLifecycleFollowsSingleSourceSelectionAndTruncation()` — hosts `HighlightListView(vm: vm)` at `320 × 600` with an injected isolated `FloatingTooltipPanelController` (`.environment(\.floatingTooltipControllerOverride, controller)`), verifies `HighlightListView.syncHeaderTooltip(...)` shows `fullSourceTitle` (not the combined annotated/tag string) with `.below` placement when hovered + truncated, dismisses immediately when `isTruncated` flips to `false` (simulating split-view widening) or when `vm.filter` changes from single source to `.all` / multi-source.

- [ ] **Step 2: Run the new tests to verify RED failure**

Run: `swift test --filter SourceTitleTooltipTests`
Expected: FAIL to compile (`SingleSourceHeaderTooltipContext`, `singleSourceHeaderTooltipContext(for:language:)`, `headerSourceTooltipTargetID`, `syncHeaderTooltip` not defined).

- [ ] **Step 3: Wire single-source header tooltip into `Sources/JustHighlightsUI/Views/HighlightListView.swift`**

1. Define `SingleSourceHeaderTooltipContext`, `HighlightListView.headerSourceTooltipTargetID = "highlightList.header.source"`, `HighlightListView.singleSourceHeaderTooltipContext(for:language:)` (returning `nil` unless `let activeSource = vm.activeSourceSummary` and trimmed title is non-empty; building `sourcePrefixTitle` using the exact same annotation prefix + `" · "` join as `LibraryViewModel.headerTitle(language:)` and `hasTrailingSegments = !vm.filter.tagIDs.isEmpty`), and `HighlightListView.syncHeaderTooltip(isHovered:isTruncated:context:anchorView:controller:)`.
2. In `HighlightListView`:
   - Add `@Environment(\.floatingTooltipControllerOverride) private var tooltipControllerOverride` (resolving `private var tooltipController: FloatingTooltipPanelController { tooltipControllerOverride ?? .shared }`), `@StateObject private var headerAnchorBox = TooltipAnchorBox()`, `@State private var isHeaderSourceTruncated = false`, `@State private var isHeaderHovered = false`.
   - In `streamSubheader`, compute `let tooltipContext = Self.singleSourceHeaderTooltipContext(for: vm, language: language)` and attach to the title `Text(vm.headerTitle(language: language))`:
     - `.background(TooltipAnchorView(anchorBox: headerAnchorBox))`
     - `.observeSingleLineTruncation(text: tooltipContext?.displayedHeaderTitle ?? vm.headerTitle(language: language), style: .titleLg, prefixText: tooltipContext?.sourcePrefixTitle, hasTrailingSegments: tooltipContext?.hasTrailingSegments ?? false) { isHeaderSourceTruncated = $0 }`
     - `.onHover { hovering in isHeaderHovered = hovering; Self.syncHeaderTooltip(...) }`
     - `.onChange(of: isHeaderSourceTruncated)`, `.onChange(of: tooltipContext)`, and `.onDisappear` to update or dismiss via `tooltipController`.
   - Keep `streamSubheader`'s height (`MainWindowLayout.paneHeaderHeight = 56pt`), horizontal padding, `.reportWorkspacePaneHeaderFrame(.highlightListSubheader)`, count label, and shortcut hint layout completely unchanged.

- [ ] **Step 4: Run targeted tests, full `swift test`, and app bundle script**

Run:
```bash
swift test --filter SourceTitleTooltipTests
swift test --filter "MainWindowLayoutAlignmentTests|SidebarRedesignTests|SidebarMultiSelectTests|ListSplitViewAndInspectorLayoutTests"
swift test
./scripts/bundle-app.sh
```
Expected: All tests PASS and `./scripts/bundle-app.sh` exits 0 cleanly.

- [ ] **Step 5: Commit Task 3**

```bash
git add Sources/JustHighlightsUI/Views/HighlightListView.swift Tests/JustHighlightsUITests/SourceTitleTooltipTests.swift
git commit -m "feat(ui): add truncated single-source hover tooltip to highlight list header"
```
