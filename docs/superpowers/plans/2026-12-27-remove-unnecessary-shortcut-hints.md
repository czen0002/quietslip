# Remove Unnecessary UI Shortcut Hints Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove persistent and hover shortcut hints from 5 UI areas (Sidebar Footer, List View Subheader, Saved Toast, Quick Note & Quick Edit Modals, and Menu Bar Popover) while keeping all keyboard shortcut execution intact and deleting now-unused `AppLocalization` keys and dead view helpers.

**Architecture:** Execute in 3 strict serial tasks so every commit compiles and passes the full test suite: first remove shortcut hints in Main Window panes and Menu Bar Popover (Task 1), next remove shortcut badges/labels and dead view plumbing in Floating Panels and Sheets (Task 2), and finally delete now-unreferenced `L10n` APIs and three-language `.strings` keys while verifying the full app bundle (Task 3). All implementation happens in an isolated worktree on a dedicated feature branch (`feat/remove-unnecessary-shortcut-hints`).

**Tech Stack:** Swift 6 / SwiftUI / AppKit (`NSWindow`, `NSPanel`, `NSHostingController`), Swift Testing (`Testing`), `AppLocalization` (`.lproj/Localizable.strings`), `AppShortcutStore`.

**Spec:** `docs/superpowers/specs/2026-12-27-remove-unnecessary-shortcut-hints-design.md`

## Global Constraints

- Only the 5 approved UI areas lose shortcut hints: Sidebar Footer (`SidebarView`), List View Subheader (`HighlightListView`), Saved Toast (`ToastPanelController` / `ToastSavedView`), Quick Note & Quick Edit (`QuickNotePanelController` / `QuickNoteContentView` / `QuickEditHighlightSheet`), and Menu Bar Popover actions (`MenuBarView`).
- Explicitly preserved (DO NOT modify): Main Window top toolbar search field `shortcutHint` and Board/List toggle button shortcut + `.help(...)`; Board View subheader `Undo ⌘Z` badge, empty-state "Return to List" button, and footer drag hint; Sidebar toggle circular button `.help(...)` (`toggleHideHelp` / `toggleShowHelp`); Onboarding, empty-library guidance, Inspector multi-select merge text, and Settings shortcut recorder.
- All actual keyboard shortcut registration, conflict detection, and event dispatch (`Esc`, `.quickSave`, `.quickSaveAndView`, `.captureSilent`, `.captureWithNote`, `.toggleSidebar`, `.openMainWindow`, `⌘,`, `⌘Q`) must remain 100% functional.
- Sidebar footer must keep its `36pt` (`MainWindowLayout.paneFooterHeight`) height, `.sidebarFooterDivider` / `.sidebarFooterBar` geometry reporters, and horizontal alignment with `BoardGridView.boardFooterBar`.
- All localization removals must stay strictly synchronized across `en`, `zh-Hans`, and `zh-Hant` `.lproj/Localizable.strings` files.

## Review Focus

- **Sidebar footer height & alignment drift**: Removing left capture text and right `⌘,` must not change `sidebarFooterBar`'s `36pt` height or its horizontal divider/bar alignment with `boardFooterBar` across populated, empty, and cleared-shortcut states → pinned in Task 1 (`MainWindowLayoutAlignmentTests`).
- **Custom or cleared shortcut leakage**: Mutating `AppShortcutStore` to custom bindings (`⌃⇧H`, `⌃⇧N`, `⌥⌘1`, `⌘9`, `⌘S`, `⌥⌘↩`) or clearing to `nil` must never surface shortcut text in any of the 5 cleaned areas → pinned in Task 1 (`DynamicWindowShortcutsTests`) and Task 2 (`DynamicPanelShortcutsTests`).
- **Live keyboard shortcut regression in modals**: Removing `shortcutStore` from `QuickNoteContentView` and removing footer hint text from `QuickEditHighlightSheet` must not break `QuickNotePanel.performKeyEquivalent` or `QuickEditShortcutMonitor` for default, custom, or cleared shortcuts → pinned in Task 2 (`DynamicPanelShortcutsTests`).
- **Sidebar Settings button localization & tooltip**: The leading `⚙️ Settings` / `⚙️ 偏好设置` / `⚙️ 偏好設定` button must render in all 3 languages without `(⌘,)` in its `.help(...)` tooltip → pinned in Task 1 (`SidebarRedesignTests`).
- **Localization parity across 3 languages**: Deleting unused `L10n` methods and `.strings` entries must leave zero missing/extra keys across `en`, `zh-Hans`, and `zh-Hant` and zero dead references anywhere in `Sources/` or `Tests/` → pinned in Task 3 (`AppLocalizationTests`).

---

### Task 1: Remove Shortcut Hints from Sidebar Footer, List Subheader, and Menu Bar Popover

**Files:**
- Modify: `Sources/JustHighlightsUI/Views/SidebarView.swift:473-525`
- Modify: `Sources/JustHighlightsUI/Views/HighlightListView.swift:145-174`
- Modify: `Sources/JustHighlightsUI/Views/MenuBarView.swift:186-248`
- Test: `Tests/JustHighlightsUITests/SidebarRedesignTests.swift`
- Test: `Tests/JustHighlightsUITests/DynamicWindowShortcutsTests.swift`
- Test: `Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`
- Test: `Tests/JustHighlightsUITests/SecondaryViewsRedesignTests.swift`

**Interfaces:**
- Consumes: `L10n.MenuBar.settings(language:)`, `MainWindowLayout.paneFooterHeight`, `SageTypography.labelMd`, `SageColors.onSurface` / `SageColors.onSurfaceVariant`
- Produces:
  - `SidebarView.footerBar` with leading `⚙️ <Settings>` button (`L10n.MenuBar.settings`) and `.help(Text(verbatim: L10n.MenuBar.settings(language: language)))`, zero shortcut strings.
  - `HighlightListView.streamSubheader` without trailing sidebar shortcut hint.
  - `MenuBarView.actionRow(title:systemImage:action:)` without `shortcut:` parameter or trailing shortcut label.

- [ ] **Step 1: Update tests to assert absence of shortcut hints in Sidebar Footer, List Subheader, and Menu Bar Popover (RED)**

Update the following test suites so they fail against the current code:
1. `Tests/JustHighlightsUITests/SidebarRedesignTests.swift`:
   - Replace `footerCaptureShortcutDisplayReflectsStoreDefaultCustomAndCleared()` with `footerShowsSettingsLabelWithoutShortcutHintsAcrossStoreStates()`: for default (`⌥⇧H`), custom (`⇧⌘K`), and cleared (`nil`) `.captureSilent` bindings across `[.en, .zhHans, .zhHant]`, assert `renderedStrings.contains(L10n.MenuBar.settings(language: lang))`, `!renderedStrings.contains("⌘,")`, `!renderedStrings.contains(where: { $0.contains("⌘,") })`, `!renderedStrings.contains(where: { $0.contains("⌥⇧H") || $0.contains(customDisplay) })`.
   - In `sidebarViewRendersLocalizedSectionsBrandAndEmptyFilterState()`: replace the `footerCaptureShortcut` and `"⌘,"` expectations with `#expect(renderedStrings.contains(L10n.MenuBar.settings(language: lang)))`, `#expect(!renderedStrings.contains("⌘,"))`, and `#expect(!renderedStrings.contains(where: { $0.contains(expectedShortcut) }))`.
2. `Tests/JustHighlightsUITests/DynamicWindowShortcutsTests.swift`:
   - In Phase 1 (default), Phase 2 (custom), and Phase 4 (cleared):
     - For `MenuBarView`: assert `#expect(!rendered.contains("⌘0"))`, `#expect(!rendered.contains("⌘9"))`, `#expect(!rendered.contains("⌘,"))`, `#expect(!rendered.contains("⌘Q"))` while preserving `L10n.MenuBar.recentHighlightsEmpty(shortcut: ...)` assertions.
     - For `SidebarView`: keep `toggleHideHelp` assertions; replace `footerCaptureShortcut` and `"⌘,"` expectations with `#expect(sidebar.contains(L10n.MenuBar.settings(language: lang)))`, `#expect(!sidebar.contains("⌘,"))`, `#expect(!sidebar.contains(where: { $0.contains("⌘,") }))`, and `#expect(!sidebar.contains(where: { $0.contains("⌥⇧H") || $0.contains("⌃⇧H") }))`.
     - For `HighlightListView`: remove `L10n.Sidebar.shortcutHint(...)` expectations and assert `#expect(!list.contains(where: { $0.contains("⌘1") || $0.contains("⌥⌘1") }))` while preserving `emptyDescription` and empty-library capture shortcut expectations.
3. `Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift`:
   - Around line 1277, replace `#expect(listStrings.contains(L10n.Sidebar.shortcutHint(language: .en)))` with `#expect(!listStrings.contains(where: { $0.contains("⌘1") }))`.
   - Keep `boardSubheaderAndFooterAlignWithListAndSidebarAcrossStates()` verifying `36pt` `sidebarFooterBar` and divider alignment with `boardFooterBar`.
4. `Tests/JustHighlightsUITests/SecondaryViewsRedesignTests.swift`:
   - In `menuBarViewRendersSageArchiveLayoutAcrossLanguages()`: replace `#expect(rendered.contains("⌘0"))`, `#expect(rendered.contains("⌘,"))`, `#expect(rendered.contains("⌘Q"))` with `#expect(!rendered.contains("⌘0"))`, `#expect(!rendered.contains("⌘,"))`, `#expect(!rendered.contains("⌘Q"))` (and update test display name accordingly).

- [ ] **Step 2: Run targeted UI tests to confirm RED**

Run: `swift test --filter "SidebarRedesignTests|DynamicWindowShortcutsTests|MainWindowLayoutAlignmentTests|SecondaryViewsRedesignTests"`
Expected: FAIL because Sidebar Footer, List Subheader, and Menu Bar Popover still render the old shortcut texts.

- [ ] **Step 3: Implement UI cleanup in `SidebarView.swift`, `HighlightListView.swift`, and `MenuBarView.swift` (GREEN)**

1. `Sources/JustHighlightsUI/Views/SidebarView.swift` (`footerBar`, lines 473–525):
   - Remove the `if let captureShortcut = shortcutStore.displayString(for: .captureSilent)` block.
   - Move the Settings `Button` to the leading side of the `HStack`, followed by `Spacer(minLength: SageSpacing.gutterSM)`.
   - Inside the Settings button label: keep `Image(systemName: "gearshape").font(.system(size: 13, weight: .medium))` and replace `Text("⌘,")` with:
     ```swift
     Text(L10n.MenuBar.settings(language: language))
         .sageText(.labelMd)
         .lineLimit(1)
     ```
   - Update `.help(...)` to `.help(Text(verbatim: L10n.MenuBar.settings(language: language)))` (removing `(⌘,)`).
   - Keep `.padding(.horizontal, SageSpacing.gutterMD)`, `.frame(height: MainWindowLayout.paneFooterHeight)`, `.background(SageColors.surfaceContainerLow)`, `.reportWorkspacePaneHeaderFrame(.sidebarFooterDivider)`, and `.reportWorkspacePaneHeaderFrame(.sidebarFooterBar)` intact.
2. `Sources/JustHighlightsUI/Views/HighlightListView.swift` (`streamSubheader`, lines 145–174):
   - Remove the trailing `if let sidebarShortcut = shortcutStore.displayString(for: .toggleSidebar)` block.
   - Keep `LibraryHeaderTitleView`, highlight count text, `Spacer(minLength: SageSpacing.gutterSM)`, padding, height, and background unchanged.
3. `Sources/JustHighlightsUI/Views/MenuBarView.swift` (`actionsSection` & `actionRow`, lines 186–248):
   - Remove `shortcut:` arguments from all 3 `actionRow` calls (`openMainWindow`, `settings`, `quit`).
   - Change `private func actionRow(title: String, systemImage: String, action: @escaping () -> Void) -> some View` to remove the `shortcut: String?` parameter and the trailing `if let shortcut, !shortcut.isEmpty { Text(shortcut)... }` block. Keep `Spacer()` so the full row stays left-aligned and clickable across its entire width.

- [ ] **Step 4: Run targeted tests and full `swift test` to verify GREEN**

Run: `swift test`
Expected: PASS (all targets and tests green).

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/JustHighlightsUI/Views/SidebarView.swift \
        Sources/JustHighlightsUI/Views/HighlightListView.swift \
        Sources/JustHighlightsUI/Views/MenuBarView.swift \
        Tests/JustHighlightsUITests/SidebarRedesignTests.swift \
        Tests/JustHighlightsUITests/DynamicWindowShortcutsTests.swift \
        Tests/JustHighlightsUITests/MainWindowLayoutAlignmentTests.swift \
        Tests/JustHighlightsUITests/SecondaryViewsRedesignTests.swift
git commit -m "refactor(ui): remove shortcut hints from sidebar footer, list header, and menu bar"
```

---

### Task 2: Remove Shortcut Hints from Saved Toast, Quick Note Panel, and Quick Edit Sheet

**Files:**
- Modify: `Sources/JustHighlightsUI/Panels/ToastPanelController.swift:45-145,290-360`
- Modify: `Sources/JustHighlightsUI/AppState.swift:95-102`
- Modify: `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift:380-396,570-635,730-755,960-1005`
- Modify: `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift:275-305`
- Test: `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`
- Test: `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift`
- Test: `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`
- Test: `Tests/JustHighlightsUITests/CJKQuoteTopClippingTests.swift`

**Interfaces:**
- Consumes: `L10n.QuickNote.saveAndViewHelp(shortcut: nil, language:)` (temporary until simplified in Task 3), `QuickNotePanelController.shortcutStore` (preserved for live keyDown dispatch), `QuickEditShortcutMonitor` (preserved for live `.quickSave` key handling).
- Produces:
  - `ToastPanelController.init()` (no `shortcutStore` parameter, no `lastSavedShortcutText` property).
  - `ToastSavedView.init(quote:sourceTitle:sourceDisplayCategory:onOpen:onAnnotate:onUndo:onHoverChanged:)` (no `shortcutText` parameter, no `SageShortcutBadge`).
  - `QuickNoteContentView.init(draft:initialQuoteExpanded:onSave:onSaveAndOpen:onCancel:onPreferredHeightChange:)` (no `shortcutStore` or `shortcutText` parameters, no header badge, no footer button shortcut texts, shortcut-free Save & View `.help(...)`).
  - `QuickEditHighlightSheet.footerSection` with right-aligned Cancel and Save Changes buttons and no left-side shortcut hint text.

- [ ] **Step 1: Update floating panel & sheet tests to assert absence of shortcut hints while keeping live shortcut execution tests (RED)**

Update the following test suites:
1. `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`:
   - In the first test (lines 32–65): remove `ToastPanelController(shortcutStore:)` and `lastSavedShortcutText` checks; construct `ToastPanelController()` and `ToastSavedView(...)` without `shortcutText:` and assert rendered strings do not contain `"⌥⇧H"` or `customCombo.displayString` and `containsShortcutBadge(in: ..., language: .en) == false`.
   - In `toastSavedViewRendersLocalizedCopyAcrossLanguages()`: construct `ToastSavedView` without `shortcutText:`, remove `#expect(rendered.contains(shortcut))`, and assert `#expect(!rendered.contains("⌥⇧H"))` and `#expect(containsShortcutBadge(in: view, language: lang) == false)`.
   - Update other `ToastSavedView(...)` calls (lines 218, 792) to drop `shortcutText:`.
   - In `quickNoteContentViewRendersLocalizedCopyAndExpandableQuoteAcrossLanguages()` (lines 373–430): construct `QuickNoteContentView` without `shortcutText:`, assert `#expect(!collapsedStrings.contains("⌥⇧N"))`, `#expect(!collapsedStrings.contains("Esc"))`, `#expect(!collapsedStrings.contains("⌘↩"))`, `#expect(!collapsedStrings.contains("⇧⌘↩"))`, `#expect(containsShortcutBadge(in: collapsedView, language: lang) == false)`, and assert `headerElements == [.titleText, .spacer]`.
   - Update `QuickNoteContentView(...)` calls at lines 462, 473 to drop `shortcutText:`.
2. `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift`:
   - In `floatingPanelsAndQuickEditReflectCustomAndClearedShortcutsAcrossLanguages()` (lines 375–560):
     - Construct `ToastPanelController()` and `ToastSavedView(...)` without `shortcutStore:`/`shortcutText:`; assert `containsShortcutBadge(in: toastView, language: lang) == false` and no default/custom shortcut symbols appear.
     - Construct `QuickNoteContentView(...)` without `shortcutStore:`; assert `containsShortcutBadge(in: quickNoteView, language: lang) == false`, `headerElements == [.titleText, .spacer]`, `L10n.QuickNote.saveAndViewHelp(shortcut: nil, language: lang)` is present, and none of `defaultSymbols + customSymbols + ["Esc"]` appear in rendered strings.
     - For `QuickEditHighlightSheet` (with custom and cleared `shortcutStore`): assert `L10n.App.cancel(language: lang)` and `L10n.QuickEdit.saveChanges(language: lang)` are present, and none of `defaultSymbols + customSymbols + ["Esc", "·"]` appear in rendered strings, while keeping the hosted 2-footer-button geometry assertions.
   - In `appStateWiresSharedShortcutStoreToToastAndQuickNoteControllers()` (lines 562–640): rename/adjust to focus on `QuickNotePanelController` live `performKeyEquivalent` wiring (removing the two `appState.toastController.lastSavedShortcutText` assertions while keeping all `QuickNotePanelController` custom-binding and cleared-binding `performKeyEquivalent` tests intact).
3. `Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift`:
   - Around line 364: replace `#expect(rendered.contains(L10n.QuickEdit.footerHint(language: lang)))` with `#expect(!rendered.contains(where: { $0.contains("Esc") || $0.contains("⌘↩") }))`.
4. `Tests/JustHighlightsUITests/CJKQuoteTopClippingTests.swift`:
   - Around line 255: update `QuickNoteContentView(...)` to drop `shortcutText:`.

- [ ] **Step 2: Run targeted panel/sheet tests to confirm RED**

Run: `swift test --filter "FloatingPanelsRedesignTests|DynamicPanelShortcutsTests|BoardAndQuickEditViewTests|CJKQuoteTopClippingTests"`
Expected: FAIL (compile error on removed parameters / assertion failures because badges and shortcut texts are still rendered).

- [ ] **Step 3: Implement cleanup in `ToastPanelController.swift`, `AppState.swift`, `QuickNotePanelController.swift`, and `QuickEditHighlightSheet.swift` (GREEN)**

1. `Sources/JustHighlightsUI/Panels/ToastPanelController.swift`:
   - Remove `lastSavedShortcutText`, `private let shortcutStore: AppShortcutStore`, and the `shortcutStore` parameter from `ToastPanelController.init()` (make it `public init() {}`).
   - Remove `shortcutText` computation in `showSaved(...)`, `lastSavedShortcutText = nil` in `showNotice(...)` and `dismiss()`.
   - Remove `let shortcutText: String?`, `resolvedShortcutText`, and `if let badgeText = resolvedShortcutText { SageShortcutBadge(badgeText) }` from `ToastSavedView` (`headerRow` keeps icon, saved title, and trailing `Spacer(minLength: SageSpacing.gutterSM)`).
2. `Sources/JustHighlightsUI/AppState.swift`:
   - Update line 98 to `self.toastController = toastController ?? ToastPanelController()`.
3. `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`:
   - In `present(...)` (line 385): stop passing `shortcutStore:` into `QuickNoteContentView(...)`, while keeping `QuickNotePanelController.shortcutStore` and `panel.onSaveShortcut` / `panel.onSaveAndOpenShortcut` / `panel.saveShortcutCombo` / `panel.saveAndOpenShortcutCombo` intact.
   - In `QuickNoteContentView`: remove `@ObservedObject private var shortcutStore`, `private let shortcutTextOverride`, init parameters `shortcutStore:` and `shortcutText:`, and computed properties `resolvedCaptureShortcutText`, `resolvedSaveShortcutText`, `resolvedSaveAndOpenShortcutText`.
   - In `headerSection`: remove `if let badgeText = resolvedCaptureShortcutText { SageShortcutBadge(badgeText) }` (keep icon, title, and `Spacer(minLength: SageSpacing.gutterSM)`).
   - In `footerSection`:
     - Cancel button: render `Text(L10n.App.cancel(language: language))` only (remove `Text("Esc")`).
     - Save & View button: render `Text(L10n.QuickNote.saveAndViewButton(language: language))` only (remove `saveAndOpenShortcut` text) and use `.help(L10n.QuickNote.saveAndViewHelp(shortcut: nil, language: language))`.
     - Save button: render `Text(L10n.App.save(language: language))` only (remove `saveShortcut` text).
4. `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift`:
   - In `footerSection` (lines 278–305): remove the leading `Text(L10n.QuickEdit.footerHint(...))` block, keeping `Spacer(minLength: SageSpacing.gutterSM)` and the trailing `HStack` containing Cancel (`.keyboardShortcut(.cancelAction)`) and Save Changes buttons. Keep `shortcutStore` and `QuickEditShortcutMonitor` untouched.

- [ ] **Step 4: Run full `swift test` to verify GREEN**

Run: `swift test`
Expected: PASS (all targets and tests green).

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/JustHighlightsUI/Panels/ToastPanelController.swift \
        Sources/JustHighlightsUI/AppState.swift \
        Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift \
        Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift \
        Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift \
        Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift \
        Tests/JustHighlightsUITests/BoardAndQuickEditViewTests.swift \
        Tests/JustHighlightsUITests/CJKQuoteTopClippingTests.swift
git commit -m "refactor(ui): remove shortcut hints from toast, quick note, and quick edit panels"
```

---

### Task 3: Clean Up Dead `AppLocalization` APIs, Three-Language `.strings` Keys, and Verify App Bundle

**Files:**
- Modify: `Sources/AppLocalization/L10n.swift:592-606,1049-1122`
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Modify: `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift` (update `saveAndViewHelp` call site)
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift`
- Test: `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift`

**Interfaces:**
- Consumes: Clean UI call sites from Tasks 1 & 2 (no remaining callers of `L10n.Sidebar.shortcutHint`, `L10n.Sidebar.footerCaptureShortcut`, `L10n.QuickEdit.footerHint`, `L10n.QuickNote.footerHint`, or `saveAndViewHelp(shortcut:)`).
- Produces:
  - Simplified `L10n.QuickNote.saveAndViewHelp(language: ResolvedLanguage? = nil) -> String`.
  - Synchronized `en`, `zh-Hans`, and `zh-Hant` `.strings` tables with all 10 dead keys removed.

- [ ] **Step 1: Update localization tests and verify dead-key absence assertions (RED)**

1. `Tests/AppLocalizationTests/AppLocalizationTests.swift`:
   - Remove assertions calling the deleted methods `L10n.Sidebar.shortcutHint`, `L10n.Sidebar.footerCaptureShortcut`, `L10n.QuickEdit.footerHint`, and `L10n.QuickNote.footerHint`.
   - Update `L10n.QuickNote.saveAndViewHelp` assertions (around lines 774–787 and 872–874) to call `L10n.QuickNote.saveAndViewHelp(language: ...)` with no `shortcut:` argument and verify exact shortcut-free strings in `en`, `zh-Hans`, and `zh-Hant`:
     - `.en`: `"Save and view this highlight in the main window"`
     - `.zhHans`: `"保存并在主窗口查看该高亮"`
     - `.zhHant`: `"儲存並在主視窗檢視此高亮"`
   - Add an assertion (or verify via the existing key-parity test) that none of the 10 removed keys exist in any `.lproj/Localizable.strings` table:
     `sidebar.shortcut_hint`, `sidebar.shortcut_hint_no_shortcut`, `sidebar.footer.capture_shortcut`, `quick_edit.footer.hint`, `quick_edit.footer.hint_with_shortcut`, `quick_note.footer.hint`, `quick_note.footer.hint_save_only`, `quick_note.footer.hint_view_only`, `quick_note.footer.hint_no_shortcuts`, `quick_note.action.save_and_view_help_with_shortcut`.
2. `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift`:
   - Update `L10n.QuickNote.saveAndViewHelp(shortcut: nil, language: lang)` to `L10n.QuickNote.saveAndViewHelp(language: lang)`.

- [ ] **Step 2: Run `AppLocalizationTests` to confirm RED**

Run: `swift test --filter AppLocalizationTests`
Expected: FAIL because the 10 removed keys are still present in `.lproj/Localizable.strings` (or `saveAndViewHelp` still returns default shortcut `"⇧⌘↩"` when called without `shortcut:`).

- [ ] **Step 3: Remove dead `L10n` APIs and `.strings` keys, and update `QuickNotePanelController.swift` (GREEN)**

1. `Sources/AppLocalization/L10n.swift`:
   - Remove `L10n.Sidebar.shortcutHint(...)` and `L10n.Sidebar.footerCaptureShortcut(...)`.
   - Remove `L10n.QuickEdit.footerHint(...)`.
   - Remove `L10n.QuickNote.footerHint(...)`.
   - Simplify `L10n.QuickNote.saveAndViewHelp(language: ResolvedLanguage? = nil) -> String` to return `AppLocalization.string("quick_note.action.save_and_view_help", language: language)`.
2. Remove the exact 10 keys listed in Step 1 from all three files:
   - `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
   - `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
   - `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
3. `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`:
   - Update `.help(L10n.QuickNote.saveAndViewHelp(shortcut: nil, language: language))` to `.help(L10n.QuickNote.saveAndViewHelp(language: language))`.

- [ ] **Step 4: Run full `swift test` and `./scripts/bundle-app.sh` to verify GREEN**

Run:
```bash
swift test && ./scripts/bundle-app.sh
```
Expected: All unit/UI tests PASS with 0 failures and `./scripts/bundle-app.sh` produces a clean app bundle with 0 errors.

- [ ] **Step 5: Commit Task 3**

```bash
git add Sources/AppLocalization/L10n.swift \
        Sources/AppLocalization/Resources/en.lproj/Localizable.strings \
        Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings \
        Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings \
        Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift \
        Tests/AppLocalizationTests/AppLocalizationTests.swift \
        Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift
git commit -m "refactor(l10n): remove unused shortcut hint localization keys and simplify saveAndViewHelp"
```
