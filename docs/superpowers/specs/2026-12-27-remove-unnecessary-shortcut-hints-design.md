# Remove Unnecessary UI Shortcut Hints Design

**Date**: 2026-12-27
**Status**: Approved for Planning
**Scope**: Remove redundant persistent shortcut hints and matching hover shortcut hints across 5 UI areas (Sidebar Footer, List View Subheader, Saved Toast, Quick Note & Quick Edit Modals, and Menu Bar Popover), while keeping all actual keyboard shortcut behavior intact and cleaning up unused localization keys and dead view helpers.

---

## 1. Problem & Goal

Several secondary UI areas currently display persistent keyboard shortcut badges or inline keycap labels (e.g., `Capture ⌥⇧H`, `⌘,`, `Sidebar: ⌘1`, `Esc`, `⌘↩`, `⇧⌘↩`, `⌘Q`) that add visual clutter without improving everyday readability.

This change cleans up those 5 areas so the UI remains focused on primary content and actions, while preserving:
- All live global, window, and modal keyboard shortcut execution.
- High-value shortcut hints explicitly kept by the user (Main Window top toolbar search/board controls and Board View undo badge).
- Sidebar footer height (`36pt`, `MainWindowLayout.paneFooterHeight`) and horizontal divider alignment with the Board View footer bar.

---

## 2. Detailed UI Changes

### 2.1 Sidebar Footer (`Sources/JustHighlightsUI/Views/SidebarView.swift`)

- **Remove**:
  - Left-side capture shortcut text (`L10n.Sidebar.footerCaptureShortcut(...)`).
  - Right-side `Text("⌘,")` next to the gear icon inside the Settings button.
  - `(⌘,)` suffix in the Settings button `.help(...)` tooltip.
- **Replace with**:
  - Preserve the `VStack` containing the hairline `.sidebarFooterDivider` and the `36pt` (`MainWindowLayout.paneFooterHeight`) `.sidebarFooterBar` background container and geometry preference reporters.
  - Place the Settings button on the **leading (left)** edge of the `HStack`, followed by `Spacer(minLength: SageSpacing.gutterSM)`.
  - Render the Settings button label as `Image(systemName: "gearshape")` (`13pt`, `.medium`) + `Text(L10n.MenuBar.settings(language: language))` (`Settings` / `偏好设置` / `偏好設定`) styled with `.sageText(.labelMd)` (inheriting the hover-aware foreground style `isSettingsHovered ? SageColors.onSurface : SageColors.onSurfaceVariant`, `.lineLimit(1)`), preserving the existing hover animation and `contentShape(Rectangle())`.
  - Update `.help(...)` to `Text(verbatim: L10n.MenuBar.settings(language: language))` (no `(⌘,)`), keeping `.accessibilityLabel(Text(verbatim: L10n.MenuBar.settings(language: language)))`.
- **Keep**:
  - `topWindowChromeRow` sidebar hide button `.help(...)` (`L10n.Sidebar.toggleHideHelp(shortcut: ...)`), so `SidebarView` retains its `shortcutStore` property.

### 2.2 List View Subheader (`Sources/JustHighlightsUI/Views/HighlightListView.swift`)

- **Remove**:
  - Trailing `Text(L10n.Sidebar.shortcutHint(shortcut: sidebarShortcut, language: language))` in `streamSubheader`.
- **Keep**:
  - Left-aligned `LibraryHeaderTitleView` and highlight count (`L10n.MainWindow.highlightCount`), `Spacer(minLength: SageSpacing.gutterSM)` (to preserve leading alignment and header layout), `MainWindowLayout.paneHeaderHeight`, and `SageColors.surfaceContainerLow` background.
  - `shortcutStore` on `HighlightListView` (still required by `emptyStateView` for `.emptyLibrary` guidance).

### 2.3 Saved Toast Panel (`Sources/JustHighlightsUI/Panels/ToastPanelController.swift`, `Sources/JustHighlightsUI/AppState.swift`)

- **Remove**:
  - `SageShortcutBadge(badgeText)` from `ToastSavedView.headerRow`.
  - `shortcutText: String?` stored property, initializer parameter, and `resolvedShortcutText` computed property on `ToastSavedView`.
  - `lastSavedShortcutText` property, `shortcutStore` stored property, and `shortcutText` lookup inside `ToastPanelController.showSaved(...)` / `showNotice(...)` / `dismiss()`.
  - Simplify `ToastPanelController.init()` (remove unused `shortcutStore: AppShortcutStore? = nil` parameter) and update `AppState.init` to construct `ToastPanelController()`.
- **Keep**:
  - Toast icon, saved title, quote preview, source row, footer action buttons (`Annotate`, `Undo`), click-to-open `.help(L10n.Toast.openHighlightHelp(language: language))`, hover pause, and auto-dismiss timing.

### 2.4 Quick Note Panel (`Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift`)

- **Remove**:
  - `SageShortcutBadge(badgeText)` from `QuickNoteContentView.headerSection`.
  - Inline shortcut texts from `QuickNoteContentView.footerSection` buttons:
    - Cancel button: remove `Text("Esc")` → keep `Text(L10n.App.cancel(language: language))`.
    - Save & View button: remove `if let saveAndOpenShortcut { Text(saveAndOpenShortcut) }` → keep `Text(L10n.QuickNote.saveAndViewButton(language: language))`.
    - Save button: remove `if let saveShortcut { Text(saveShortcut) }` → keep `Text(L10n.App.save(language: language))`.
  - Shortcut suffix in the Save & View button tooltip: use `L10n.QuickNote.saveAndViewHelp(language: language)` (without shortcut).
  - Dead view-only plumbing in `QuickNoteContentView`: remove `shortcutStore`, `shortcutTextOverride` / `shortcutText` init parameter, `resolvedCaptureShortcutText`, `resolvedSaveShortcutText`, and `resolvedSaveAndOpenShortcutText`.
- **Keep**:
  - `QuickNotePanelController.shortcutStore` and its `init(shortcutStore:)`, plus live `QuickNotePanel` keyDown handling (`Esc` cancel, `.quickSave`, `.quickSaveAndView`).
  - Dynamic panel height measurement (`QuickNoteHeightTracker` measuring header, body, footer).

### 2.5 Quick Edit Sheet (`Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift`)

- **Remove**:
  - Left-side `Text(L10n.QuickEdit.footerHint(...))` in `footerSection`.
- **Keep**:
  - `Spacer(minLength: SageSpacing.gutterSM)` before the trailing action buttons so `Cancel` and `Save Changes` remain right-aligned in the `footerSection`.
  - `.keyboardShortcut(.cancelAction)` on `Cancel`.
  - `shortcutStore` and `QuickEditShortcutMonitor` handling `.quickSave`.

### 2.6 Menu Bar Popover (`Sources/JustHighlightsUI/Views/MenuBarView.swift`)

- **Remove**:
  - Trailing shortcut texts on all 3 rows in `actionsSection`:
    - Open Library (`shortcutStore.displayString(for: .openMainWindow)`)
    - Settings (`"⌘,"`)
    - Quit (`"⌘Q"`)
  - Unused `shortcut: String?` parameter and trailing `Text(shortcut)` branch from `actionRow(...)`.
- **Keep**:
  - `shortcutStore` on `MenuBarView` (still used by `recentHighlightsEmpty` when the library has no highlights yet).
  - `360pt` popover width, header status pill, recent highlights click-to-copy rows, and all 3 action buttons.

---

## 3. Explicitly Preserved Areas (Out of Scope)

The following shortcut hints and behaviors are intentionally untouched:
- **Main Window Top Command Bar** (`MainWindowView.swift`): search field `shortcutHint` badge (`⌘F`) and Board/List toggle button inline shortcut (`⌘B`) + `.help(...)`.
- **Board View** (`BoardGridView.swift`): subheader `SageShortcutBadge(L10n.Board.undoBadge)` (`Undo ⌘Z` / `撤销 ⌘Z` / `復原 ⌘Z`), board empty-state "Return to List" button, and board footer drag hint.
- **Sidebar Toggle Icon Buttons**: `SidebarView.topWindowChromeRow` (`toggleHideHelp`) and `MainWindowView.collapsedLeadingControls` (`toggleShowHelp`) tooltips.
- **Onboarding, Empty States, Inspector Multi-Select Merge Description, and Settings Shortcut Recorder**.
- **All keyboard shortcut registration, conflict detection, and event dispatch**.

---

## 4. Dead Localization & API Cleanup (`AppLocalization`)

Following the repository convention established in commit `1238fc6`, remove localization methods and `.strings` keys that no longer have any UI callers across `en`, `zh-Hans`, and `zh-Hant`:

| Module / File | Removed API / Keys | Replacement / Notes |
| :--- | :--- | :--- |
| `L10n.Sidebar` | `shortcutHint(shortcut:language:)` | Remove `sidebar.shortcut_hint` and `sidebar.shortcut_hint_no_shortcut` from all 3 `.strings` files. |
| `L10n.Sidebar` | `footerCaptureShortcut(_:language:)` | Remove `sidebar.footer.capture_shortcut` from all 3 `.strings` files. |
| `L10n.QuickEdit` | `footerHint(saveShortcut:language:)` | Remove `quick_edit.footer.hint` and `quick_edit.footer.hint_with_shortcut` from all 3 `.strings` files. |
| `L10n.QuickNote` | `footerHint(saveShortcut:saveAndViewShortcut:language:)` | Remove `quick_note.footer.hint`, `quick_note.footer.hint_save_only`, `quick_note.footer.hint_view_only`, and `quick_note.footer.hint_no_shortcuts` from all 3 `.strings` files. |
| `L10n.QuickNote` | `shortcut:` parameter of `saveAndViewHelp(language:)` | Simplify to `saveAndViewHelp(language: ResolvedLanguage? = nil) -> String` backed by `quick_note.action.save_and_view_help`; remove `quick_note.action.save_and_view_help_with_shortcut` from all 3 `.strings` files. |

---

## 5. Testing & Verification Strategy

1. **Localization tests (`Tests/AppLocalizationTests/AppLocalizationTests.swift`)**:
   - Remove assertions for deleted `L10n` methods (`Sidebar.shortcutHint`, `Sidebar.footerCaptureShortcut`, `QuickEdit.footerHint`, `QuickNote.footerHint`) and update `QuickNote.saveAndViewHelp` tests to verify the shortcut-free tooltip in all 3 languages (`en`, `zh-Hans`, `zh-Hant`).
2. **UI rendering & behavior tests (`Tests/JustHighlightsUITests/`)**:
   - **`SidebarRedesignTests.swift` & `DynamicWindowShortcutsTests.swift`**: verify Sidebar footer renders `L10n.MenuBar.settings` in all 3 languages and does **not** render `Capture …` or `⌘,`, and List View subheader does **not** render `Sidebar: …` under default, custom, and cleared shortcut states.
   - **`MainWindowLayoutAlignmentTests.swift`**: remove assertion expecting `Sidebar.shortcutHint` in List View, and keep/verify `36pt` `sidebarFooterBar` height and vertical alignment with `boardFooterBar` and `sidebarFooterDivider` / `boardFooterDivider`.
   - **`FloatingPanelsRedesignTests.swift` & `DynamicPanelShortcutsTests.swift`**: update `ToastSavedView` / `ToastPanelController` / `QuickNoteContentView` / `QuickEditHighlightSheet` tests to verify no shortcut badges or inline shortcut labels (`Esc`, `⌘↩`, `⇧⌘↩`, custom combos) are rendered, while preserving all behavioral tests confirming live `QuickNotePanel` and `QuickEditHighlightSheet` keyboard shortcuts still fire on default, custom, and cleared bindings.
   - **`BoardAndQuickEditViewTests.swift`**: verify `QuickEditHighlightSheet` renders `Cancel` and `Save Changes` without any footer shortcut hint text across all 3 languages.
   - **`SecondaryViewsRedesignTests.swift`**: verify `MenuBarView` renders Open Library, Settings, and Quit across all 3 languages without rendering `⌘,`, `⌘Q`, or the Open Library shortcut string.
   - **`CJKQuoteTopClippingTests.swift`**: update `QuickNoteContentView(...)` call site if signature changes.
3. **Full verification**:
   - Run `swift test` and confirm 100% pass.
   - Run `./scripts/bundle-app.sh` and confirm clean app bundle build.
