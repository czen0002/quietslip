# Customizable Shortcuts & Conflict Detection Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enable full customization, explicit disabling, conflict detection (system hotkeys, reserved menu items, and internal collisions), and reset-to-defaults for all 8 non-standard shortcuts in JustHighlights—updating `toggleSidebar`'s default from `⌘⌥S` to `⌘1` and propagating live shortcut bindings and badges across the entire app in `en`, `zh-Hans`, and `zh-Hant`.

**Architecture:** Introduce a single source of truth `AppShortcutStore` in `CaptureCoordinator` with strict scope isolation: only the 2 `.global` capture actions sync to `KeyboardShortcuts` (Carbon global hotkeys), while the 4 `.appWindow` and 2 `.modalPanel` actions persist exclusively in `UserDefaults` with three-state semantics (default / custom / explicit `"disabled"` sentinel) and never register global hotkeys. Pair it with a pure, dependency-injectable `ShortcutConflictDetector` (`CopySymbolicHotKeys` + main menu + internal 8-action checks), a unified Sage Archive AppKit/SwiftUI `SageShortcutRecorder`, and live store wiring across `JustHighlightsApp`, `SettingsView`, `OnboardingView`, main window views, and floating panels.

**Tech Stack:** Swift 5.10 / SwiftPM, SwiftUI & AppKit (macOS 14+), Carbon `HIToolbox` (`CopySymbolicHotKeys`), vendored `KeyboardShortcuts` (unmodified), Swift Testing (`Testing`), `CaptureCoordinator`, `AppLocalization`, `JustHighlightsUI`, `JustHighlightsApp`.

**Spec:** [docs/superpowers/specs/2026-12-25-customizable-shortcuts-design.md](../specs/2026-12-25-customizable-shortcuts-design.md)

## Global Constraints

- **Strict serial execution & isolated worktree**: Execute Tasks 1 → 6 strictly serially (never in parallel) inside a dedicated worktree `.worktrees/customizable-shortcuts` on branch `feat/customizable-shortcuts`, following the project's single-Task Implementer + fresh Task Reviewer cycle with a pause for user confirmation after each Task commit.
- **Zero edits to vendored `Packages/KeyboardShortcuts`**: Do not modify any file inside `Packages/KeyboardShortcuts/`. Query macOS system hotkeys directly via `CopySymbolicHotKeys` in `CaptureCoordinator`.
- **Strict scope isolation (no global hijacking)**: Only `.captureSilent` and `.captureWithNote` (`.global`) may touch `GlobalShortcutBacking` / `KeyboardShortcuts`. The 6 `.appWindow` / `.modalPanel` actions must never register Carbon global hotkeys.
- **Exact default bindings (all 8 actions)**:
  - `.global`: `captureSilent` = `⌥⇧H`, `captureWithNote` = `⌥⇧N`
  - `.appWindow`: `openMainWindow` = `⌘0`, `toggleSidebar` = `⌘1` (replaces legacy `⌘⌥S`), `toggleBoardMode` = `⌘2`, `focusSearch` = `⌘F`
  - `.modalPanel`: `quickSave` = `⌘↩`, `quickSaveAndView` = `⇧⌘↩`
- **Excluded macOS standard shortcuts**: Do not make `⌘,`, `⌘Q`, `⌘Z`, `⇧⌘Z`, `⌘W`, `Esc`, `↩`, or `⌘`/`⇧`+click customizable; reserved menu shortcuts must be blocked by conflict detection.
- **Backward compatibility & test isolation**: Existing user values for `KeyboardShortcuts_captureSilent` / `KeyboardShortcuts_captureWithNote` remain intact via `LiveGlobalShortcutBacking`. All unit tests must inject ephemeral `UserDefaults` + in-memory `GlobalShortcutBacking` and never mutate `UserDefaults.standard` or register real Carbon hotkeys.
- **Design system & layout invariants**: `SettingsView.windowSize` stays `600 × 580`, `OnboardingView.windowSize` stays `576 × 520`, `MenuBarView.popoverWidth` stays `360`; `SageShortcutRecorder` uses `140 × 28pt`, `SageRadius.defaultRadius` (`6pt`), `SageBorder.hairline` (`1pt`), `SageColors.surfaceContainerLowest`, `SageColors.primary` focus border, and `SageTypography.font(for: .monoSm)`. Preserve recent `main` modal invariants (`720668e`, `92eaa29`, `3c6c097`): `QuickNotePanel` must remain `.borderless` with zero `safeAreaInsets` (do not re-add `.titled`/`.closable`/`.fullSizeContentView` or `hostingView.safeAreaRegions = []`), `QuickNoteContentView.headerSection` must remain `internal` with zero header buttons and `[titleText, spacer, shortcutBadge]` right-aligned order (omitting `shortcutBadge` only when `.captureWithNote` is `nil`), and `QuickEditHighlightSheet` must keep zero header buttons/timestamps and exactly 2 footer action buttons (Cancel + Save Changes).
- **Trilingual parity**: Every new or updated user-facing string must be added identically across `en`, `zh-Hans`, and `zh-Hant`.

## Review Focus

1. **Non-global actions never leak to Carbon global hotkeys & `"disabled"` persists across reload**: Setting, disabling (`nil`), or resetting any of the 6 `.appWindow` / `.modalPanel` actions must produce 0 calls on `GlobalShortcutBacking`; disabling an action must persist `"disabled"` in `UserDefaults` so reloading a fresh `AppShortcutStore` returns `nil` instead of falling back to `defaultCombo`, while corrupt JSON falls back cleanly to `defaultCombo`. *(Pinned in Task 1)*
2. **Self-menu exclusion vs. reserved menu blocking & internal collision**: Re-recording an `.appWindow` action with its own currently bound key (e.g., pressing `⌘1` while editing `.toggleSidebar`) must validate as `.valid` (not `.blocked(.reservedMenuItem)`), while pressing any static system menu shortcut (`⌘Q`, `⌘,`, `⌘W`, `⌘Z`) returns `.blocked(.reservedMenuItem(...))`, and pressing another of the 8 actions' shortcuts returns `.blocked(.appShortcut(...))`. *(Pinned in Task 1 & Task 5)*
3. **Recorder teardown safety (no leaked monitor or stuck `KeyboardShortcuts.isEnabled == false`)**: Exiting `SageShortcutRecorderNSView` via `Esc`, `Tab`, outside mouse click, `NSWindow.didResignKeyNotification`, or detachment from window must always remove the local `NSEvent` monitor and restore `KeyboardShortcuts.isEnabled` to its pre-recording value. *(Pinned in Task 3)*
4. **Cleared (`nil`) shortcuts degrade cleanly without stray `()` or blank pills across all 3 locales**: Disabling any of the 8 shortcuts must omit badges and parenthesized shortcut hints cleanly across `MenuBarView`, `MainWindowView`, `SidebarView`, `HighlightListView`, `BoardGridView`, `ToastPanelController`, `QuickNotePanelController`, `QuickEditHighlightSheet`, and `OnboardingView` in `en`, `zh-Hans`, and `zh-Hant`. *(Pinned in Tasks 2, 4, 5, 6)*
5. **IME composition guard & Keypad Enter equivalence under custom panel bindings**: In `QuickNotePanelController`, `Esc` must still yield when `hasMarkedText == true`; changing `.quickSave` or `.quickSaveAndView` must make `resolveKeyAction` trigger on the custom combo and stop triggering on old defaults; any binding using `kVK_Return (36)` must also match `kVK_ANSI_KeypadEnter (76)` with identical normalized modifiers, and recording `KeypadEnter` normalizes to `kVK_Return`. *(Pinned in Tasks 1 & 6)*

## File Structure

- `Package.swift` — Add `"KeyboardShortcuts"` dependency to the `CaptureCoordinator` target.
- `Sources/CaptureCoordinator/AppShortcuts.swift` — `AppShortcutScope`, `AppShortcutAction`, `ShortcutKeyCombo`, `GlobalShortcutBacking`, `LiveGlobalShortcutBacking`, `ShortcutConflict`, `ShortcutValidationResult`, `MainMenuShortcutEntry`, `SystemShortcutProvider`, `MainMenuShortcutProvider`, `ShortcutConflictDetector`, `AppShortcutStore`.
- `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings` & `Sources/AppLocalization/L10n.swift` — Trilingual strings for shortcut groups, action titles/descriptions, recorder placeholders, reset button, conflict warnings/alerts, and parameterized shortcut hint formatters.
- `Sources/JustHighlightsUI/Views/SageShortcutRecorder.swift` — Unified Sage Archive AppKit/SwiftUI shortcut recorder (`SageShortcutRecorder` + `SageShortcutRecorderNSView`).
- `Sources/JustHighlightsUI/AppState.swift` & `Sources/JustHighlightsUI/LocalizationEnvironment.swift` — `AppState.shortcutStore` ownership, controller injection, and `.justHighlightsToggleBoardMode` notification name.
- `Sources/JustHighlightsUI/Views/SettingsView.swift` & `Sources/JustHighlightsUI/Views/OnboardingView.swift` — 3-group 8-action settings UI with live conflict badges + Reset to Defaults, and Onboarding Step 2 migration to `SageShortcutRecorder`.
- `Sources/JustHighlightsApp/JustHighlightsApp.swift` — Dynamic `WindowOpenCommands` observing `appState.shortcutStore` for all 4 `.appWindow` actions and managed-menu exclusion registration.
- `Sources/JustHighlightsUI/Views/{MainWindowView,SidebarView,HighlightListView,BoardGridView,MenuBarView}.swift` — Live `AppShortcutStore` bindings, `.justHighlightsToggleBoardMode` receiver, and dynamic badges/tooltips/empty states.
- `Sources/JustHighlightsUI/Panels/{ToastPanelController,QuickNotePanelController}.swift` & `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift` — Dynamic `.captureSilent`, `.quickSave`, and `.quickSaveAndView` matching and UI badges.
- `Tests/CaptureCoordinatorTests/AppShortcutsTests.swift`, `Tests/AppLocalizationTests/AppLocalizationTests.swift`, `Tests/JustHighlightsUITests/{SageShortcutRecorderTests,ShortcutsSettingsAndOnboardingTests,DynamicWindowShortcutsTests,DynamicPanelShortcutsTests}.swift` + updated assertions in existing UI test suites.

---

### Task 1: Shortcut Models, Isolated Store & Conflict Detector (`CaptureCoordinator`)

**Files:**
- Modify: `Package.swift:104-113`
- Create: `Sources/CaptureCoordinator/AppShortcuts.swift`
- Create: `Tests/CaptureCoordinatorTests/AppShortcutsTests.swift`

**Interfaces:**
- Consumes: `KeyboardShortcuts` (`KeyboardShortcuts.Name`, `KeyboardShortcuts.Key`, `KeyboardShortcuts.Shortcut`, `KeyboardShortcuts.getShortcut`, `KeyboardShortcuts.setShortcut`, `KeyboardShortcuts.reset`), `CaptureEngine` (`.captureSilent`, `.captureWithNote`), `Carbon.HIToolbox` (`CopySymbolicHotKeys`, `kVK_Return`, `kVK_ANSI_KeypadEnter`, `kVK_Escape`, `kVK_Tab`, `kVK_Delete`, `kVK_ForwardDelete`).
- Produces (in `Sources/CaptureCoordinator/AppShortcuts.swift`):
  - `public enum AppShortcutScope: String, Codable, Sendable, CaseIterable { case global, appWindow, modalPanel }`
  - `public enum AppShortcutAction: String, CaseIterable, Identifiable, Hashable, Sendable`:
    - Cases: `.captureSilent`, `.captureWithNote`, `.openMainWindow`, `.toggleSidebar`, `.toggleBoardMode`, `.focusSearch`, `.quickSave`, `.quickSaveAndView`
    - Properties: `public var id: String`, `public var scope: AppShortcutScope`, `public var defaultCombo: ShortcutKeyCombo`, `public static func actions(in scope: AppShortcutScope) -> [AppShortcutAction]`
  - `public struct ShortcutKeyCombo: Hashable, Codable, Sendable`:
    - Stored properties: `public let carbonKeyCode: Int`, `public let carbonModifiers: Int`
    - Initializers: `public init(carbonKeyCode: Int, carbonModifiers: Int)`, `public init(key: KeyboardShortcuts.Key, modifiers: NSEvent.ModifierFlags)`, `public init(shortcut: KeyboardShortcuts.Shortcut)`, `public init?(event: NSEvent)` (normalizes `kVK_ANSI_KeypadEnter` `76` → `kVK_Return` `36` and keeps only `[.command, .option, .control, .shift]`)
    - Computed & methods: `public var modifiers: NSEvent.ModifierFlags`, `public var keyboardShortcutValue: KeyboardShortcuts.Shortcut`, `public var isValidCustomShortcut: Bool`, `public var supportsSwiftUIBinding: Bool`, `@MainActor public var displayString: String`, `@MainActor public var swiftUIKeyboardShortcut: SwiftUI.KeyboardShortcut?`, `public func matches(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags) -> Bool`
  - `public protocol GlobalShortcutBacking: AnyObject` (`@MainActor`):
    - `func shortcut(for action: AppShortcutAction) -> ShortcutKeyCombo?`
    - `func setShortcut(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction)`
    - `func reset(_ action: AppShortcutAction)`
    - `func isDefault(_ action: AppShortcutAction) -> Bool`
  - `@MainActor public final class LiveGlobalShortcutBacking: GlobalShortcutBacking`
  - `@MainActor public final class InMemoryGlobalShortcutBacking: GlobalShortcutBacking` (useful for previews and `makeEphemeralDefault()`)
  - `public enum ShortcutConflict: Equatable, Sendable { case appShortcut(AppShortcutAction), reservedMenuItem(title: String), systemShortcut }`
  - `public enum ShortcutValidationResult: Equatable, Sendable { case valid, invalidCombination, blocked(ShortcutConflict), systemWarning }`
  - `public struct MainMenuShortcutEntry: Equatable, Sendable { public let title: String; public let combo: ShortcutKeyCombo; public let managedAction: AppShortcutAction? }`
  - `public struct ShortcutConflictDetector`:
    - `public typealias SystemShortcutsProvider = @Sendable () -> [ShortcutKeyCombo]`
    - `public typealias MainMenuEntriesProvider = @MainActor () -> [MainMenuShortcutEntry]`
    - `public init(systemShortcutsProvider: @escaping SystemShortcutsProvider = Self.liveSystemShortcuts, mainMenuEntriesProvider: @escaping MainMenuEntriesProvider = Self.liveMainMenuEntries)`
    - `@MainActor public func validate(_ candidate: ShortcutKeyCombo, for action: AppShortcutAction, currentBindings: [AppShortcutAction: ShortcutKeyCombo?]) -> ShortcutValidationResult`
    - `@MainActor public func scanConflicts(for currentBindings: [AppShortcutAction: ShortcutKeyCombo?]) -> [AppShortcutAction: [ShortcutConflict]]`
    - `public static func liveSystemShortcuts() -> [ShortcutKeyCombo]`
    - `@MainActor public static func liveMainMenuEntries() -> [MainMenuShortcutEntry]`
    - `@MainActor public static func registerManagedMenuTitles(_ titlesByAction: [AppShortcutAction: String])` (or tag-based identification via `NSMenuItem` titles/tags so live menu scanning marks the 4 app-managed menu items with `managedAction`)
  - `@MainActor public final class AppShortcutStore: ObservableObject`:
    - `@Published public private(set) var bindings: [AppShortcutAction: ShortcutKeyCombo?]`
    - `@Published public private(set) var conflicts: [AppShortcutAction: [ShortcutConflict]]`
    - `public init(defaults: UserDefaults = .standard, globalBacking: any GlobalShortcutBacking = LiveGlobalShortcutBacking(), conflictDetector: ShortcutConflictDetector = ShortcutConflictDetector())`
    - `public static func makeEphemeralDefault(conflictDetector: ShortcutConflictDetector = ShortcutConflictDetector(systemShortcutsProvider: { [] }, mainMenuEntriesProvider: { [] })) -> AppShortcutStore`
    - `public func combo(for action: AppShortcutAction) -> ShortcutKeyCombo?`
    - `public func displayString(for action: AppShortcutAction) -> String?`
    - `public func swiftUIShortcut(for action: AppShortcutAction) -> SwiftUI.KeyboardShortcut?`
    - `public var hasCustomOrDisabledBindings: Bool`
    - `public func validate(_ candidate: ShortcutKeyCombo, for action: AppShortcutAction) -> ShortcutValidationResult`
    - `public func set(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction)`
    - `public func reset(_ action: AppShortcutAction)`
    - `public func resetAll()`
    - `public func refreshConflicts()`

- [ ] **Step 1: Add `"KeyboardShortcuts"` dependency to `CaptureCoordinator` in `Package.swift`**

Edit `Package.swift` so target `"CaptureCoordinator"` includes `"KeyboardShortcuts"` in its `dependencies` array.

- [ ] **Step 2: Write failing unit tests in `Tests/CaptureCoordinatorTests/AppShortcutsTests.swift`**

Create `@Suite("App Shortcuts & Conflict Detection", .serialized)` (`@MainActor`) covering:
1. `defaultBindingsAndScopesMatchSpec()` — asserts all 8 `AppShortcutAction.allCases` map to exact scopes and default combos (`⌥⇧H`, `⌥⇧N`, `⌘0`, `⌘1`, `⌘2`, `⌘F`, `⌘↩`, `⇧⌘↩`), and `displayString` renders expected symbols.
2. `shortcutKeyComboNormalizationCodableReturnEquivalenceAndSwiftUI()` — asserts:
   - Modifiers strip `.capsLock`, `.numericPad`, `.function`, retaining only `[.command, .option, .control, .shift]`.
   - JSON encode/decode round-trips identically.
   - `matches(keyCode:modifierFlags:)` for `kVK_Return (36)` matches both `36` and `76` (`kVK_ANSI_KeypadEnter`), ignores `.capsLock`, and rejects extra modifiers.
   - `isValidCustomShortcut` rejects bare letter, `⇧+A`, `Esc`, `Tab`, bare `⌫`, and accepts `⌘1`, `⌥⇧H`, `⌃⌘F`, and `F5` without modifiers.
   - `swiftUIKeyboardShortcut` returns non-nil for letters, digits, Return, arrows, function keys, and `nil` for non-mappable keypad keys (e.g., `kVK_ANSI_Keypad5`).
3. `storeIsolatesNonGlobalShortcutsFromGlobalBackingAndPersistsThreeStates()` — injects isolated `UserDefaults(suiteName:)` and a spy `GlobalShortcutBacking` to assert:
   - Updating, disabling (`nil`), and resetting all 6 `.appWindow` / `.modalPanel` actions results in **0** `setShortcut` / `reset` calls on the spy `GlobalShortcutBacking`.
   - Updating, disabling, and resetting `.captureSilent` / `.captureWithNote` calls `GlobalShortcutBacking`.
   - Disabling `.toggleSidebar` writes `"disabled"` sentinel and reloading a brand-new `AppShortcutStore` with the same `UserDefaults` returns `nil` (does NOT revert to `⌘1`).
   - Corrupt JSON data stored under `justhighlights.shortcuts.focusSearch` falls back gracefully to default `⌘F`.
   - `hasCustomOrDisabledBindings` toggles `false → true → false` across edit and `resetAll()`.
4. `conflictDetectorEnforcesInternalReservedMenuAndSystemRules()` — injects mock system shortcuts (`[⌘Space, F12]`) and mock menu entries (`⌘Q` unmanaged, `⌘,` unmanaged, `⌘1` with `managedAction: .toggleSidebar`, `⌘2` with `managedAction: .toggleBoardMode`) to assert:
   - Pressing `⌘2` while editing `.toggleSidebar` returns `.blocked(.appShortcut(.toggleBoardMode))`.
   - Re-pressing `⌘1` while editing `.toggleSidebar` returns `.valid` (self-managed menu item excluded, NOT `.reservedMenuItem`).
   - Pressing `⌘Q` or `⌘,` returns `.blocked(.reservedMenuItem(...))`.
   - Pressing `⌘Space` returns `.systemWarning`.
   - Pressing `F12` (unmodified) returns `.valid` (whitelisted per `KeyboardShortcuts` convention).
   - Pressing an invalid combo (e.g. bare `A`, or non-SwiftUI keypad key on `.appWindow`/`.modalPanel`) returns `.invalidCombination`.
   - `scanConflicts` flags active system conflicts and internal collisions accurately on `store.conflicts` after `refreshConflicts()`.

- [ ] **Step 3: Run the new tests to verify RED failure**

Run: `swift test --filter AppShortcutsTests`
Expected: FAIL to compile (`AppShortcutAction`, `ShortcutKeyCombo`, `AppShortcutStore` not defined).

- [ ] **Step 4: Implement `Sources/CaptureCoordinator/AppShortcuts.swift`**

Implement all types and behaviors from the Interfaces block cleanly:
- Use `Carbon.HIToolbox`'s `CopySymbolicHotKeys` in `ShortcutConflictDetector.liveSystemShortcuts()`, filtering `kHISymbolicHotKeyEnabled == true` and excluding bare `F12` (`kVK_F12`, modifiers 0).
- In `liveMainMenuEntries()`, recursively walk `NSApp?.mainMenu` and tag entries matching registered managed titles/actions with `managedAction`; normalize uppercase `keyEquivalent` + `.shift` identically to `KeyboardShortcuts.Shortcut.menuItemWithMatchingShortcut`.
- In `AppShortcutStore`, observe `Notification.Name("KeyboardShortcuts_shortcutByNameDidChange")` only when using `LiveGlobalShortcutBacking` (not in ephemeral/isolated stores) to keep `.global` bindings synchronized if changed externally.
- Normalize `kVK_ANSI_KeypadEnter` (`76`) → `kVK_Return` (`36`) in `ShortcutKeyCombo.init?(event:)`.

- [ ] **Step 5: Run tests to verify GREEN**

Run: `swift test --filter AppShortcutsTests`
Expected: PASS (all 4 tests pass).

- [ ] **Step 6: Commit**

```bash
git add Package.swift Sources/CaptureCoordinator/AppShortcuts.swift Tests/CaptureCoordinatorTests/AppShortcutsTests.swift
git commit -m "feat(shortcuts): add AppShortcutStore, ShortcutKeyCombo, and conflict detector"
```

---

### Task 2: Trilingual Localization & Parameterized Shortcut Strings (`AppLocalization`)

**Files:**
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/L10n.swift`
- Modify: `Tests/AppLocalizationTests/AppLocalizationTests.swift`

**Interfaces:**
- Consumes: `AppLocalization.string(_:language:)` and `AppLocalization.format(_:language:_:)` in `Sources/AppLocalization/AppLocalization.swift`.
- Produces (in `Sources/AppLocalization/L10n.swift`):
  - `L10n.App.toggleBoardMode(language:)` (`"Toggle Focus Board"` / `"切换聚焦看板"` / `"切換聚焦看板"`)
  - `L10n.Settings`:
    - `shortcutsSection(language:)`, `resetShortcutsButton(language:)`
    - `globalShortcutsGroupTitle(language:)`, `globalShortcutsGroupSubtitle(language:)`
    - `windowShortcutsGroupTitle(language:)`, `windowShortcutsGroupSubtitle(language:)`
    - `panelShortcutsGroupTitle(language:)`, `panelShortcutsGroupSubtitle(language:)`
    - `openMainWindowShortcutLabel(language:)`, `openMainWindowShortcutDescription(language:)`
    - `toggleSidebarShortcutLabel(language:)`, `toggleSidebarShortcutDescription(language:)`
    - `toggleBoardModeShortcutLabel(language:)`, `toggleBoardModeShortcutDescription(language:)`
    - `focusSearchShortcutLabel(language:)`, `focusSearchShortcutDescription(language:)`
    - `quickSaveNoteShortcutLabel(language:)`, `quickSaveNoteShortcutDescription(language:)`
    - `quickSaveAndViewShortcutLabel(language:)`, `quickSaveAndViewShortcutDescription(language:)`
  - `L10n.ShortcutRecorder`:
    - `recordPlaceholder(language:)`, `pressPlaceholder(language:)`, `clearAccessibilityLabel(language:)`
    - `conflictSystemInline(language:)`, `conflictAppInline(_:language:)`, `conflictMenuInline(_:language:)`
    - `alertAppConflictTitle(_:language:)`, `alertMenuConflictTitle(_:language:)`
    - `alertSystemConflictTitle(language:)`, `alertSystemConflictMessage(language:)`, `alertUseAnywayButton(language:)`, `alertRecordAgainButton(language:)`
  - Parameterized updates (accepting `shortcut: String?` with clean `nil` fallback — never emitting `"()"`):
    - `L10n.Sidebar.toggleHideHelp(shortcut: String? = "⌘1", language: ResolvedLanguage? = nil)`
    - `L10n.Sidebar.toggleShowHelp(shortcut: String? = "⌘1", language: ResolvedLanguage? = nil)`
    - `L10n.Sidebar.shortcutHint(shortcut: String, language: ResolvedLanguage? = nil)`
    - `L10n.MainWindow.toggleViewModeHelp(shortcut: String? = "⌘2", language: ResolvedLanguage? = nil)`
    - `L10n.Board.returnToListButton(shortcut: String? = "⌘2", language: ResolvedLanguage? = nil)`
    - `L10n.MenuBar.recentHighlightsEmpty(shortcut: String? = "⌥⇧H", language: ResolvedLanguage? = nil)`
    - `L10n.HighlightList.emptyDescription(quickSaveShortcut: String? = "⌥⇧H", captureWithNoteShortcut: String? = "⌥⇧N", language: ResolvedLanguage? = nil)`
    - `L10n.QuickEdit.footerHint(saveShortcut: String? = "⌘↩", language: ResolvedLanguage? = nil)`
    - `L10n.QuickNote.saveAndViewHelp(shortcut: String? = "⇧⌘↩", language: ResolvedLanguage? = nil)`
    - `L10n.Onboarding.samplePassage(quickSaveShortcut: String? = "⌥⇧H", captureWithNoteShortcut: String? = "⌥⇧N", language: ResolvedLanguage? = nil)`

- [ ] **Step 1: Write failing localization tests in `Tests/AppLocalizationTests/AppLocalizationTests.swift`**

Update existing sidebar assertions (`⌘⌥S` → `⌘1`) and add tests covering:
1. All new `L10n.Settings`, `L10n.ShortcutRecorder`, and `L10n.App.toggleBoardMode` strings are non-empty and distinct across `en`, `zh-Hans`, `zh-Hant` (plus key parity check across all 3 `.lproj` files).
2. All parameterized shortcut helpers render exact custom shortcut strings when non-nil AND produce clean, grammatical fallback strings containing no `"()"` or double spaces when `shortcut == nil` across all 3 locales.

- [ ] **Step 2: Run tests to verify RED failure**

Run: `swift test --filter AppLocalizationTests`
Expected: FAIL (missing `L10n.ShortcutRecorder` / parameterized signatures / `⌘1` default).

- [ ] **Step 3: Update all three `Localizable.strings` files and `Sources/AppLocalization/L10n.swift`**

Add every new key to `en.lproj`, `zh-Hans.lproj`, and `zh-Hant.lproj`, update legacy `⌘⌥S` defaults to parameterized `%@` templates (with `⌘1` default parameter in `L10n`), and add `nil`-safe overloads/default arguments so callers compile cleanly during migration.

- [ ] **Step 4: Run tests to verify GREEN**

Run: `swift test --filter AppLocalizationTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/AppLocalization Tests/AppLocalizationTests/AppLocalizationTests.swift
git commit -m "feat(i18n): add trilingual shortcut settings, conflict warnings, and dynamic hint formatters"
```

---

### Task 3: Unified `SageShortcutRecorder` Control & `AppState` Store Wiring

**Files:**
- Create: `Sources/JustHighlightsUI/Views/SageShortcutRecorder.swift`
- Modify: `Sources/JustHighlightsUI/AppState.swift`
- Modify: `Sources/JustHighlightsUI/LocalizationEnvironment.swift`
- Create: `Tests/JustHighlightsUITests/SageShortcutRecorderTests.swift`

**Interfaces:**
- Consumes: `AppShortcutAction`, `ShortcutKeyCombo`, `ShortcutConflict`, `ShortcutValidationResult`, `AppShortcutStore` from Task 1; `L10n.ShortcutRecorder` from Task 2; `SageColors`, `SageNSColors`, `SageTypography`, `SageRadius`, `SageBorder` from `Theme/`.
- Produces:
  - In `Sources/JustHighlightsUI/LocalizationEnvironment.swift`:
    - `public static let justHighlightsToggleBoardMode = Notification.Name("justhighlights.toggleBoardMode")`
  - In `Sources/JustHighlightsUI/AppState.swift`:
    - `public let shortcutStore: AppShortcutStore` (injected via `AppState.init(..., shortcutStore: AppShortcutStore? = nil)`; in `makeConfigured` creates a shared `UserDefaults` instance or passes `.standard` to `AppShortcutStore(defaults: .standard, globalBacking: LiveGlobalShortcutBacking())`; when tests omit `shortcutStore` in `AppState.init`, defaults to `AppShortcutStore.makeEphemeralDefault()` so tests never touch `UserDefaults.standard` or Carbon hotkeys)
  - In `Sources/JustHighlightsUI/Views/SageShortcutRecorder.swift`:
    - `public struct SageShortcutRecorder: View`: `public init(action: AppShortcutAction, store: AppShortcutStore)`
    - `internal final class SageShortcutRecorderNSView: NSView`:
      - Fixed intrinsic size `140 × 28pt`
      - Testable hooks: `var isRecording: Bool`, `var displayedText: String`, `var isClearButtonVisible: Bool`, `var onAlertPresentation: ((RecorderAlertKind) -> RecorderAlertDecision)?` (defaults to real `NSAlert` when `nil`, allowing headless unit tests to assert blocked/warning prompts without blocking on modal sheets)
      - Methods: `func beginRecording()`, `func endRecording()`, `func handleKeyEvent(_ event: NSEvent) -> NSEvent?`, `func clearShortcut()`
    - `internal enum RecorderAlertKind: Equatable, Sendable { case appConflict(AppShortcutAction), menuConflict(String), systemConflict }`
    - `internal enum RecorderAlertDecision: Equatable, Sendable { case cancel, useAnyway }`

- [ ] **Step 1: Write failing tests in `Tests/JustHighlightsUITests/SageShortcutRecorderTests.swift`**

Create `@Suite("SageShortcutRecorder & Lifecycle Safety", .serialized)` (`@MainActor`) covering:
1. `recorderDisplaysCurrentComboPlaceholderAndUpdatesLanguageLive()` — verifies initial symbol (`⌘1`), empty placeholder (`Record Shortcut` / `点击录制` / `點擊錄製`) when cleared, and live language update on `appLanguage` change.
2. `recorderCapturesValidKeyClearsOnBackspaceAndCancelsOnEscape()` — hosts `SageShortcutRecorderNSView` in an `NSWindow`, enters recording, asserts `KeyboardShortcuts.isEnabled` / pause state toggles properly, tests `Esc` cancels without changing binding, `⌫` clears binding to `nil`, and valid key (`⌘⇧K`) updates `store` and exits recording.
3. `recorderBlocksInternalAndReservedMenuConflictsAndPromptsOnSystemConflict()` — injects `onAlertPresentation` on `SageShortcutRecorderNSView` to assert:
   - Recording another action's shortcut triggers `.appConflict(...)`, keeps original binding, and stays ready for re-recording.
   - Recording a reserved menu shortcut triggers `.menuConflict(...)` and rejects save.
   - Recording a system shortcut triggers `.systemConflict`: `.cancel` keeps old binding; `.useAnyway` saves the shortcut and marks `store.conflicts[action]` with `.systemShortcut`.
4. `recorderTearsDownMonitorAndResumesGlobalHotkeysOnWindowResignAndDetach()` — starts recording in a hosted `NSWindow`, verifies pause state is active, then posts `NSWindow.didResignKeyNotification` (and in a second pass removes view from window) and asserts `isRecording == false` and global shortcut pause state is restored to `false`.
5. `appStateExposesShortcutStoreAndForwardsDefaults()` — verifies `AppState` exposes `shortcutStore` and live `AppState` shares `UserDefaults` cleanly without cross-test contamination.

- [ ] **Step 2: Run the new tests to verify RED failure**

Run: `swift test --filter SageShortcutRecorderTests`
Expected: FAIL to compile (`SageShortcutRecorder`, `SageShortcutRecorderNSView`, `AppState.shortcutStore` not defined).

- [ ] **Step 3: Implement `SageShortcutRecorder.swift`, update `LocalizationEnvironment.swift` and `AppState.swift`**

- Implement `SageShortcutRecorderNSView` using `NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseUp, .rightMouseUp])` while recording, pausing global hotkeys via a ref-counted `ShortcutRecordingPauseCoordinator` built on public `KeyboardShortcuts.isEnabled` (saving/restoring the prior `isEnabled` value so overlapping transitions never corrupt it, without touching internal `KeyboardShortcuts.isPaused`).
- Style `SageShortcutRecorderNSView` strictly per Sage Archive specs (`140 × 28pt`, `6pt` radius, `1pt` border, `SageNSColors`, `monoSm` font, right-aligned `×` clear button hidden when empty, `SageColors.primary` border while recording).
- Wire `public let shortcutStore: AppShortcutStore` into `AppState` and add `.justHighlightsToggleBoardMode` to `LocalizationEnvironment.swift`.

- [ ] **Step 4: Run tests to verify GREEN**

Run: `swift test --filter SageShortcutRecorderTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/JustHighlightsUI/Views/SageShortcutRecorder.swift Sources/JustHighlightsUI/AppState.swift Sources/JustHighlightsUI/LocalizationEnvironment.swift Tests/JustHighlightsUITests/SageShortcutRecorderTests.swift
git commit -m "feat(ui): add SageShortcutRecorder and wire AppShortcutStore into AppState"
```

---

### Task 4: SettingsView 3-Group Shortcut Management & OnboardingView Recorder Migration

**Files:**
- Modify: `Sources/JustHighlightsUI/Views/SettingsView.swift`
- Modify: `Sources/JustHighlightsUI/Views/OnboardingView.swift`
- Modify: `Tests/JustHighlightsUITests/SecondaryViewsRedesignTests.swift`
- Modify: `Tests/JustHighlightsUITests/AppLocalizationViewTests.swift`
- Create: `Tests/JustHighlightsUITests/ShortcutsSettingsAndOnboardingTests.swift`

**Interfaces:**
- Consumes: `AppState.shortcutStore`, `SageShortcutRecorder`, `AppShortcutAction`, `AppShortcutScope`, `ShortcutConflict` from Tasks 1 & 3; `L10n.Settings` & `L10n.ShortcutRecorder` from Task 2.
- Produces:
  - `SettingsView`: 3 scoped shortcut cards (Global / Main Window / Floating Panels) rendering all 8 `SageShortcutRecorder` controls, Reset to Defaults button in section header, inline amber conflict banners per row, and automatic `shortcutStore.refreshConflicts()` on `.onAppear` and `NSWindow.didBecomeKeyNotification`.
  - `OnboardingView`: Step 2 renders 2 `SageShortcutRecorder` controls (`.captureSilent`, `.captureWithNote`) and dynamically interpolates their current shortcuts into the practice passage.

- [ ] **Step 1: Write failing tests in `Tests/JustHighlightsUITests/ShortcutsSettingsAndOnboardingTests.swift` and update `RecorderCocoa` expectations**

Create `@Suite("Settings & Onboarding Customizable Shortcuts", .serialized)` (`@MainActor`) covering:
1. `settingsViewRendersAllEightShortcutsInThreeGroupsWithin600x580WindowAcrossAllLanguages()` — hosts `SettingsView(appState:)` across `en`, `zh-Hans`, `zh-Hant`, verifies `600 × 580` frame, verifies all 8 shortcut labels and 3 group headings render, and counts exactly 8 `SageShortcutRecorderNSView` instances in the hosted view tree.
2. `settingsViewDisplaysInlineAmberConflictWarningAndResetsAllDefaults()` — injects a mock `SystemShortcutProvider` colliding with `.toggleSidebar`'s custom combo, calls `refreshConflicts()`, verifies the inline conflict message renders for that row, verifies Reset to Defaults restores all 8 bindings to default and clears custom state.
3. `onboardingStep2UsesSageShortcutRecorderAndReflectsCustomShortcutsInSamplePassage()` — advances hosted `OnboardingView` to Step 2, verifies 2 `SageShortcutRecorderNSView` instances, and verifies custom/disabled global shortcuts update the sample passage without stray `"()"`.
4. Update `SecondaryViewsRedesignTests.swift` and `AppLocalizationViewTests.swift` where they previously searched the hosted `NSView` hierarchy for `"RecorderCocoa"` to assert `SageShortcutRecorderNSView` (preserving live language-switch verification).

- [ ] **Step 2: Run tests to verify RED failure**

Run: `swift test --filter "ShortcutsSettingsAndOnboardingTests|SecondaryViewsRedesignTests|AppLocalizationViewTests"`
Expected: FAIL (SettingsView still shows 2 `KeyboardShortcuts.Recorder` controls; OnboardingView still uses `RecorderCocoa`).

- [ ] **Step 3: Update `SettingsView.swift` and `OnboardingView.swift`**

- Refactor `SettingsView.globalShortcutsSection` into `shortcutsSection` with section header + Reset to Defaults button (`disabled(!shortcutStore.hasCustomOrDisabledBindings)`) + 3 `groupedCard` subsections for `.global`, `.appWindow`, and `.modalPanel`.
- Add `shortcutRow(for action:)` rendering title, description, `SageShortcutRecorder(action: action, store: shortcutStore)`, and conditional inline conflict banner styled with `SageColors.secondaryContainer` / `SageColors.onSecondaryContainer` + `exclamationmark.triangle.fill`.
- Refresh conflicts on `.onAppear` and `NSWindow.didBecomeKeyNotification`.
- Replace both `KeyboardShortcuts.Recorder` controls in `OnboardingView` Step 2 with `SageShortcutRecorder` and pass live shortcuts into `L10n.Onboarding.samplePassage(...)`.

- [ ] **Step 4: Run tests to verify GREEN**

Run: `swift test --filter "ShortcutsSettingsAndOnboardingTests|SecondaryViewsRedesignTests|AppLocalizationViewTests"`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/JustHighlightsUI/Views/SettingsView.swift Sources/JustHighlightsUI/Views/OnboardingView.swift Tests/JustHighlightsUITests/ShortcutsSettingsAndOnboardingTests.swift Tests/JustHighlightsUITests/SecondaryViewsRedesignTests.swift Tests/JustHighlightsUITests/AppLocalizationViewTests.swift
git commit -m "feat(ui): add 8-shortcut settings section with conflict warnings and migrate onboarding recorder"
```

---

### Task 5: Dynamic Menu Commands & Main Window / MenuBar / Sidebar / List / Board Wiring

**Files:**
- Modify: `Sources/JustHighlightsApp/JustHighlightsApp.swift`
- Modify: `Sources/JustHighlightsUI/Views/MainWindowView.swift`
- Modify: `Sources/JustHighlightsUI/Views/SidebarView.swift`
- Modify: `Sources/JustHighlightsUI/Views/HighlightListView.swift`
- Modify: `Sources/JustHighlightsUI/Views/BoardGridView.swift`
- Modify: `Sources/JustHighlightsUI/Views/MenuBarView.swift`
- Modify: `Tests/JustHighlightsUITests/SidebarRedesignTests.swift`
- Modify: `Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`
- Create: `Tests/JustHighlightsUITests/DynamicWindowShortcutsTests.swift`

**Interfaces:**
- Consumes: `AppShortcutStore` (`displayString(for:)`, `swiftUIShortcut(for:)`), `ShortcutConflictDetector.registerManagedMenuTitles(_:)`, `.justHighlightsToggleBoardMode`, and parameterized `L10n` helpers from Tasks 1–3.
- Produces:
  - `WindowOpenCommands` in `JustHighlightsApp.swift`: observes `appState.shortcutStore`, dynamically binds `.openMainWindow`, `.toggleSidebar`, `.toggleBoardMode` (posting `.justHighlightsToggleBoardMode`), and `.focusSearch` via `.keyboardShortcut(shortcutStore.swiftUIShortcut(for: ...))`; registers all 4 localized menu item titles with `ShortcutConflictDetector` so self-recording never falsely flags `.reservedMenuItem`.
  - `SidebarView(vm:shortcutStore:)`, `HighlightListView(vm:shortcutStore:)`, `BoardGridView(vm:shortcutStore:)` — each defaults `shortcutStore: AppShortcutStore = .makeEphemeralDefault()` to preserve call-site compatibility.

- [ ] **Step 1: Write failing tests in `Tests/JustHighlightsUITests/DynamicWindowShortcutsTests.swift` and update legacy tests**

Create `@Suite("Dynamic Window & MenuBar Shortcuts", .serialized)` (`@MainActor`) covering:
1. `toggleBoardModeNotificationRespectsWindowCommandGuard()` — hosts `MainWindowContentView`, posts `.justHighlightsToggleBoardMode`, verifies `vm.viewMode` toggles `.list ↔ .board` when main window is active without an attached sheet, and is ignored when another window is key.
2. `mainWindowSidebarListBoardAndMenuBarReflectCustomAndClearedShortcutsAcrossLanguages()` — uses an isolated `AppShortcutStore`:
   - Verifies default state renders `⌘0`, `⌘1`, `⌘2`, `⌘F`, `⌥⇧H`, `⌥⇧N` in the expected views.
   - Mutates `.openMainWindow` → `⌘9`, `.toggleSidebar` → `⌥⌘1`, `.toggleBoardMode` → `⌥⌘2`, `.focusSearch` → `⇧⌘F`, `.captureSilent` → `⌃⇧H`, `.captureWithNote` → `⌃⇧N`, and verifies rendered strings across `MenuBarView`, `MainWindowView`, `SidebarView`, `HighlightListView`, and `BoardGridView` update dynamically in `en`, `zh-Hans`, `zh-Hant`.
   - Clears all 6 shortcuts to `nil` and asserts no stray `"()"`, no stale default symbols, and clean fallback copy across all 3 locales.
3. Update `SidebarRedesignTests.swift` (replace `resolvedCaptureShortcutDisplay(shortcut: nil)` test with `AppShortcutStore`-backed test verifying default `⌥⇧H`, custom formatting, and `nil` hiding) and `MainWindowLayoutAlignmentTests.swift` comment/label (`⌘⌥S` → `⌘1`).

- [ ] **Step 2: Run tests to verify RED failure**

Run: `swift test --filter "DynamicWindowShortcutsTests|SidebarRedesignTests|MainWindowLayoutAlignmentTests|SecondaryViewsRedesignTests"`
Expected: FAIL (hardcoded `⌘0`, `⌘⌥S`, `⌘2`, `⌘F` still present; `.justHighlightsToggleBoardMode` unhandled).

- [ ] **Step 3: Wire `AppShortcutStore` across `JustHighlightsApp.swift` and the 5 views**

- In `JustHighlightsApp.swift`: observe `appState.shortcutStore` in `WindowOpenCommands`; bind all 4 `.appWindow` buttons via `.keyboardShortcut(shortcutStore.swiftUIShortcut(for: ...))`; add `toggleBoardMode` button inside `CommandGroup(after: .sidebar)` (or alongside `.sidebar` in View menu) posting `.justHighlightsToggleBoardMode`; sync managed menu item titles to `ShortcutConflictDetector.registerManagedMenuTitles(...)` whenever language resolves.
- In `MainWindowView.swift`: add `.onReceive` for `.justHighlightsToggleBoardMode` guarded by `shouldHandleWindowCommand`; remove hardcoded `.keyboardShortcut("2", modifiers: .command)` on the toolbar toggle button; drive search `shortcutHint`, board button badge/tooltip, and collapsed sidebar tooltip from `appState.shortcutStore`; pass `shortcutStore: appState.shortcutStore` to `SidebarView`, `HighlightListView`, and `BoardGridView`.
- In `SidebarView.swift`, `HighlightListView.swift`, `BoardGridView.swift`, and `MenuBarView.swift`: accept/read `shortcutStore`, replace all hardcoded shortcut strings and manual `KeyboardShortcuts_shortcutByNameDidChange` observers with live `shortcutStore.displayString(for:)`, and omit badges/pills cleanly when `nil`.

- [ ] **Step 4: Run tests to verify GREEN**

Run: `swift test --filter "DynamicWindowShortcutsTests|SidebarRedesignTests|MainWindowLayoutAlignmentTests|SecondaryViewsRedesignTests"`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/JustHighlightsApp/JustHighlightsApp.swift Sources/JustHighlightsUI/Views/MainWindowView.swift Sources/JustHighlightsUI/Views/SidebarView.swift Sources/JustHighlightsUI/Views/HighlightListView.swift Sources/JustHighlightsUI/Views/BoardGridView.swift Sources/JustHighlightsUI/Views/MenuBarView.swift Tests/JustHighlightsUITests/DynamicWindowShortcutsTests.swift Tests/JustHighlightsUITests/SidebarRedesignTests.swift Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift
git commit -m "feat(ui): wire dynamic window and menu bar shortcuts across main workspace"
```

---

### Task 6: Floating Panels & Quick Edit Dynamic Shortcuts (`Toast`, `QuickNote`, `QuickEdit`) + Full Verification

**Files:**
- Modify: `Sources/JustHighlightsUI/Panels/ToastPanelController.swift`
- Modify: `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`
- Modify: `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift`
- Modify: `Sources/JustHighlightsUI/Views/BoardGridView.swift` (pass `shortcutStore` into `QuickEditHighlightSheet`)
- Modify: `Sources/JustHighlightsUI/AppState.swift` (pass `shortcutStore` into default `ToastPanelController` and `QuickNotePanelController`)
- Modify: `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`
- Modify: `Tests/JustHighlightsUITests/QuickNoteSaveAndViewTests.swift`
- Modify: `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`
- Create: `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift`

**Interfaces:**
- Consumes: `AppShortcutStore` (`combo(for:)`, `displayString(for:)`, `swiftUIShortcut(for:)`), `ShortcutKeyCombo.matches(keyCode:modifierFlags:)`, parameterized `L10n.QuickNote` / `L10n.QuickEdit` helpers from Tasks 1–3.
- Produces:
  - `ToastPanelController.init(shortcutStore: AppShortcutStore = .makeEphemeralDefault())`: displays `.captureSilent` live badge when non-nil, hides badge when `nil`.
  - `QuickNotePanelController.init(shortcutStore: AppShortcutStore = .makeEphemeralDefault())`:
    - `internal static func resolveKeyAction(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags, hasMarkedText: Bool, saveCombo: ShortcutKeyCombo? = AppShortcutAction.quickSave.defaultCombo, saveAndOpenCombo: ShortcutKeyCombo? = AppShortcutAction.quickSaveAndView.defaultCombo) -> QuickNoteKeyAction?`
    - `QuickNotePanel.performKeyEquivalent(with:)` reads live `shortcutStore.combo(for: .quickSave)` and `shortcutStore.combo(for: .quickSaveAndView)` on every key event.
    - `QuickNoteContentView` renders live header `.captureWithNote` badge and footer `.quickSave` / `.quickSaveAndView` labels (hiding each when `nil`).
  - `QuickEditHighlightSheet.init(detail:availableTags:shortcutStore:onSave:)` (defaults `shortcutStore: AppShortcutStore = .makeEphemeralDefault()`): binds `.keyboardShortcut(shortcutStore.swiftUIShortcut(for: .quickSave))` and dynamic footer hint.

- [ ] **Step 1: Write failing tests in `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift` and update existing panel tests**

Create `@Suite("Dynamic Panel & Sheet Shortcuts", .serialized)` (`@MainActor`) covering:
1. `quickNoteResolveKeyActionMatchesCustomCombosDisablesWhenNilAndPreservesIMEGuard()` — asserts:
   - Custom `.quickSave` (`⌘S`) triggers `.saveOnly` on `⌘S` and returns `nil` on legacy `⌘↩`.
   - Custom `.quickSaveAndView` (`⌥⌘Return`) triggers `.saveAndOpen` on both `kVK_Return (36)` and `kVK_ANSI_KeypadEnter (76)` with `[.option, .command]`.
   - When both `saveCombo` and `saveAndOpenCombo` are `nil`, neither `⌘↩` nor `⇧⌘↩` triggers save, while `Esc` still cancels (and still yields when `hasMarkedText == true`).
2. `quickNoteToastAndQuickEditViewsReflectCustomAndClearedShortcutsAcrossLanguages()` — verifies `ToastSavedView`, `QuickNoteContentView`, and `QuickEditHighlightSheet` render custom shortcut symbols when customized, and hide shortcut badges / omit save hint cleanly when cleared (`nil`) across `en`, `zh-Hans`, `zh-Hant`.
3. Update `FloatingPanelsRedesignTests.swift` (`resolvedCaptureShortcutDisplay` / `resolvedCaptureWithNoteShortcutDisplay` expectations) while keeping all existing `QuickNoteSaveAndViewTests` and `BoardAndQuickEditViewTests` assertions passing with defaults.

- [ ] **Step 2: Run tests to verify RED failure**

Run: `swift test --filter "DynamicPanelShortcutsTests|FloatingPanelsRedesignTests|QuickNoteSaveAndViewTests|BoardAndQuickEditViewTests"`
Expected: FAIL (`resolveKeyAction` ignores custom combos; views still render hardcoded `⌘↩` / `⇧⌘↩`).

- [ ] **Step 3: Implement dynamic bindings in `ToastPanelController.swift`, `QuickNotePanelController.swift`, `QuickEditHighlightSheet.swift`, `BoardGridView.swift`, and `AppState.swift`**

- Wire `shortcutStore` into `AppState`'s default `ToastPanelController(shortcutStore:)` and `QuickNotePanelController(shortcutStore:)`.
- Update `ToastSavedView` to make `shortcutText: String?` optional and hide `SageShortcutBadge` when `nil`.
- Update `QuickNotePanelController.resolveKeyAction` to delegate matching to `saveAndOpenCombo?.matches(...)` and `saveCombo?.matches(...)` (keeping `Esc` + `hasMarkedText` check first), and update `QuickNoteContentView` to observe `shortcutStore` for live header/footer badges and tooltips while strictly preserving `.borderless` panel style, `internal var headerSection`, zero header close button, and right-aligned `[titleText, spacer, shortcutBadge]` structure (conditionally omitting `SageShortcutBadge` when `.captureWithNote` is `nil`).
- Update `QuickEditHighlightSheet` to accept `shortcutStore`, apply `.keyboardShortcut(shortcutStore.swiftUIShortcut(for: .quickSave))`, and display `L10n.QuickEdit.footerHint(saveShortcut: shortcutStore.displayString(for: .quickSave), language: language)` while keeping zero header close button/timestamp and exactly 2 footer buttons (Cancel, Save Changes).

- [ ] **Step 4: Run targeted tests, then full test suite & app bundle build**

Run:
1. `swift test --filter "DynamicPanelShortcutsTests|FloatingPanelsRedesignTests|QuickNoteSaveAndViewTests|BoardAndQuickEditViewTests"` — Expected: PASS.
2. `swift test` — Expected: 100% PASS across all test targets (`AppLocalizationTests`, `CoreModelTests`, `StorageTests`, `CaptureEngineTests`, `CaptureCoordinatorTests`, `JustHighlightsUITests`).
3. `./scripts/bundle-app.sh` — Expected: Clean release/app bundle build succeeds with exit code 0.

- [ ] **Step 5: Commit**

```bash
git add Sources/JustHighlightsUI/Panels/ToastPanelController.swift Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift Sources/JustHighlightsUI/Views/BoardGridView.swift Sources/JustHighlightsUI/AppState.swift Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift Tests/JustHighlightsUITests/QuickNoteSaveAndViewTests.swift Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift
git commit -m "feat(ui): wire dynamic shortcuts into Toast, QuickNote panel, and QuickEdit sheet"
```
