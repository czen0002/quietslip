# Rename JustHighlights to Quietslip Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Perform a complete, clean rename of the macOS application from `JustHighlights` (`com.justhighlights.app`) to `Quietslip` (`io.github.czen0002.quietslip`) across SwiftPM modules, storage, settings, UI, localizations, bundle/release scripts, GitHub workflows, README, and tests.

**Architecture:** Split the rename into three strictly serial, independently green tasks: (1) SwiftPM package/modules/runtime identifiers and corresponding unit/UI tests, (2) App bundle `Info.plist` identity + all three localization `.strings` tables and localization assertions, and (3) build/packaging/release scripts, GitHub Actions workflows, `README.md`, and full end-to-end bundle/release verification. Every task ends with `swift test` passing cleanly.

**Tech Stack:** Swift 5.10+ (SwiftPM, SwiftUI, AppKit, GRDB, Swift Testing), Bash packaging/release scripts, GitHub Actions YAML.

**Spec:** `docs/superpowers/specs/2027-01-01-rename-to-quietslip-design.md`

## Global Constraints

- App name on macOS (Finder, Spotlight, Menu Bar, Dock, Window title, all three in-app locales) MUST always be `Quietslip` (never localized to Chinese in `InfoPlist.strings`).
- Chinese brand pairing `静摘` is used in `README.md` Chinese copy only, alongside `Quietslip`.
- `CFBundleIdentifier` MUST be `io.github.czen0002.quietslip`.
- `CFBundleExecutable` MUST be `QuietslipApp`.
- Default SQLite database path MUST be `~/Library/Application Support/Quietslip/library.sqlite` with **no** legacy `JustHighlights` directory migration.
- SwiftPM package name MUST be `Quietslip`, UI library `QuietslipUI`, executable `QuietslipApp`, UI test target `QuietslipUITests`.
- Historical `DEVLOG.md` entries and prior `docs/superpowers/` specs/plans MUST NOT be modified.
- All development happens strictly serially in `.worktrees/rename-quietslip` on branch `feat/rename-quietslip`.
- On CLT-only macOS machines without Xcode.app (where `MacOSX27.3.sdk` lacks `SwiftUIMacros`), run Swift tests with `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel` (inside sandboxed shells also add `CLANG_MODULE_CACHE_PATH=/tmp/clang-module-cache` and `--disable-sandbox`).

## Review Focus

- SwiftPM resource bundle filename coupling: changing Package name `JustHighlights` → `Quietslip` and target `JustHighlightsUI` → `QuietslipUI` silently renames generated bundles to `Quietslip_AppLocalization.bundle` and `Quietslip_QuietslipUI.bundle`; verified via `scripts/bundle-app.sh` execution and `BundlePackagingTests`.
- Reflection-based UI test type checks: several `QuietslipUITests` files inspect `typeName.hasPrefix("JustHighlightsUI.")` at runtime, which silently breaks if missed; verified by updating and executing all `QuietslipUITests`.
- macOS system-locale display name invariant: `AppSupport/Localizations/*.lproj/InfoPlist.strings` must NOT introduce `CFBundleDisplayName` or `CFBundleName` keys; verified by `BundlePackagingTests`.
- Release packaging & CI script parity: `scripts/bundle-app.sh`, `scripts/package-release.sh`, `.github/workflows/ci.yml`, and `.github/workflows/release.yml` must all reference identical `Quietslip.app` / `QuietslipApp` / `Quietslip-${TAG}-macos-arm64.{dmg,zip}` paths; verified by `bash scripts/test-release-workflow.sh` and real `./scripts/bundle-app.sh`.
- Zero leftover legacy identifiers outside historical docs: verified via case-insensitive `git grep` across the repository excluding `docs/` and `DEVLOG.md`.

---

### Task 1: Rename SwiftPM Package, Modules, Runtime Identifiers & Core/UI Tests

**Files:**
- Modify: `Package.swift`
- Rename (via `git mv`):
  - `Sources/JustHighlightsUI/` → `Sources/QuietslipUI/`
  - `Sources/JustHighlightsApp/JustHighlightsApp.swift` → `Sources/QuietslipApp/QuietslipApp.swift`
  - `Tests/JustHighlightsUITests/` → `Tests/QuietslipUITests/`
- Modify: `Sources/Storage/DatabaseManager.swift`
- Modify: `Sources/CaptureCoordinator/AppSettings.swift`
- Modify: `Sources/CaptureCoordinator/AppShortcuts.swift`
- Modify: `Sources/QuietslipApp/QuietslipApp.swift`
- Modify: `Sources/QuietslipUI/AppState.swift`
- Modify: `Sources/QuietslipUI/LocalizationEnvironment.swift`
- Modify: `Sources/QuietslipUI/Views/HighlightInspectorView.swift`
- Modify: `Sources/QuietslipUI/Views/MainWindowView.swift`
- Modify: `Sources/QuietslipUI/Views/MenuBarView.swift`
- Modify: `Sources/QuietslipUI/Views/SidebarView.swift`
- Modify: `Tests/StorageTests/StorageCRUDTests.swift`, `Tests/StorageTests/LocalFileTrackerAndMigrationTests.swift`, `Tests/StorageTests/StorageLocalFileTrackingTests.swift`
- Modify: `Tests/CaptureCoordinatorTests/AppSettingsLanguageTests.swift`, `Tests/CaptureCoordinatorTests/AppShortcutsTests.swift`, `Tests/CaptureCoordinatorTests/CaptureCoordinatorTests.swift`
- Modify: `Tests/CaptureEngineTests/SourceResolverTests.swift`
- Modify: `Tests/QuietslipUITests/*.swift` (module imports, `QuietslipUI.` type prefixes, test suite/temp-dir prefixes, notification names)

**Interfaces:**
- Consumes: Existing `AppLocalization` strings (still unchanged in Task 1 so Task 2 can own all localization copy cleanly).
- Produces:
  - SwiftPM package `Quietslip` with products/targets `QuietslipUI`, `QuietslipApp`, `QuietslipUITests`
  - `DatabaseManager.defaultDatabaseURL()` returning `.../Library/Application Support/Quietslip/library.sqlite`
  - `AppSettings` keys `quietslip.settings.*` and `AppShortcuts` keys `quietslip.shortcuts.*` / ephemeral suite `io.github.czen0002.quietslip.shortcuts.ephemeral.*`
  - `Notification.Name`: `.quietslipFlushPendingEdits`, `.quietslipToggleSidebar`, `.quietslipToggleBoardMode`, `.quietslipFocusSearch`
  - `MainWindowView.topbarCoordinateSpace == "Quietslip.MainWindowTopbar"`
  - `QuietslipAppDelegate`, `QuietslipApp`, `Window("Quietslip", id: "main")`, `MenuBarExtra("Quietslip", systemImage: "highlighter")`, `MenuBarView` / `SidebarView` `Text("Quietslip")`

- [ ] **Step 1: Move directories and entry file via `git mv`**

Move:
- `Sources/JustHighlightsUI` → `Sources/QuietslipUI`
- `Sources/JustHighlightsApp` → `Sources/QuietslipApp`
- `Sources/QuietslipApp/JustHighlightsApp.swift` → `Sources/QuietslipApp/QuietslipApp.swift`
- `Tests/JustHighlightsUITests` → `Tests/QuietslipUITests`

- [ ] **Step 2: Update `Package.swift`**

Change package `name` to `"Quietslip"`, library product/target `"JustHighlightsUI"` → `"QuietslipUI"`, executable product/target `"JustHighlightsApp"` → `"QuietslipApp"`, and test target `"JustHighlightsUITests"` → `"QuietslipUITests"` (including all target dependency references).

- [ ] **Step 3: Update storage path, settings/shortcut keys, notifications, and app/UI symbols**

- `Sources/Storage/DatabaseManager.swift`: change `.appendingPathComponent("JustHighlights", isDirectory: true)` to `.appendingPathComponent("Quietslip", isDirectory: true)`. Do not add legacy directory migration.
- `Sources/CaptureCoordinator/AppSettings.swift`: change `Keys` prefix from `justhighlights.settings.*` to `quietslip.settings.*`.
- `Sources/CaptureCoordinator/AppShortcuts.swift`: change ephemeral suite prefix to `"io.github.czen0002.quietslip.shortcuts.ephemeral.\(UUID().uuidString)"` and persistence key to `"quietslip.shortcuts.\(action.rawValue)"`.
- `Sources/QuietslipUI/LocalizationEnvironment.swift`: rename notification static constants to `quietslipFlushPendingEdits`, `quietslipToggleSidebar`, `quietslipToggleBoardMode`, `quietslipFocusSearch` with raw values `"quietslip.flushPendingEdits"`, `"quietslip.toggleSidebar"`, `"quietslip.toggleBoardMode"`, `"quietslip.focusSearch"`.
- Update all publishers/receivers in `Sources/QuietslipUI/AppState.swift`, `Sources/QuietslipUI/Views/HighlightInspectorView.swift`, `Sources/QuietslipUI/Views/MainWindowView.swift`, and `Sources/QuietslipApp/QuietslipApp.swift`.
- Update `Sources/QuietslipApp/QuietslipApp.swift` (`import QuietslipUI`, `QuietslipAppDelegate`, `QuietslipApp`, `Window("Quietslip", id: "main")`, `MenuBarExtra("Quietslip", systemImage: "highlighter")`), `Sources/QuietslipUI/AppState.swift` (`fatalError("Unable to initialize Quietslip database: \(error)")`), `Sources/QuietslipUI/Views/MainWindowView.swift` (`topbarCoordinateSpace = "Quietslip.MainWindowTopbar"`), `Sources/QuietslipUI/Views/MenuBarView.swift` (`Text("Quietslip")`), and `Sources/QuietslipUI/Views/SidebarView.swift` (`Text("Quietslip")`).

- [ ] **Step 4: Update module, storage, key, suite, and reflection references in tests**

- Update all `@testable import JustHighlightsUI` → `@testable import QuietslipUI` and `typeName.hasPrefix("JustHighlightsUI.")` → `typeName.hasPrefix("QuietslipUI.")` in `Tests/QuietslipUITests/`.
- Update `Tests/StorageTests/StorageCRUDTests.swift` default URL assertion to `/Library/Application Support/Quietslip/library.sqlite` and temp directory prefixes in `Tests/StorageTests/` and `Tests/CaptureEngineTests/SourceResolverTests.swift`.
- Update `justhighlights.settings.*` / `justhighlights.shortcuts.*` keys, `com.justhighlights.tests.*` / `justhighlights.tests.*` suite names, and temp directory prefixes in `Tests/CaptureCoordinatorTests/` and `Tests/QuietslipUITests/`.
- Note: Leave localized-copy string assertions (`"Welcome to JustHighlights"`, `"Quit JustHighlights"`, etc.) for Task 2 so Task 1 and Task 2 stay cleanly decoupled and independently passing.

- [ ] **Step 5: Run full test suite**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`
Expected: PASS (0 failures across all targets including `QuietslipUITests`).

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "refactor: rename Swift package, modules, storage path, and runtime identifiers to Quietslip"
```

---

### Task 2: Rename App Bundle Identity (`Info.plist`) & All Localization Tables

**Files:**
- Modify: `AppSupport/Info.plist`
- Modify: `AppSupport/Localizations/en.lproj/InfoPlist.strings`
- Modify: `AppSupport/Localizations/zh-Hans.lproj/InfoPlist.strings`
- Modify: `AppSupport/Localizations/zh-Hant.lproj/InfoPlist.strings`
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift`
- Test: `Tests/AppLocalizationTests/BundlePackagingTests.swift`
- Test: `Tests/CaptureCoordinatorTests/AppShortcutsTests.swift`
- Test: `Tests/QuietslipUITests/AppLocalizationViewTests.swift`, `Tests/QuietslipUITests/DynamicWindowShortcutsTests.swift`, and any other UI tests asserting localized app name strings

**Interfaces:**
- Consumes: `QuietslipUI` and `QuietslipApp` executable product from Task 1.
- Produces:
  - `AppSupport/Info.plist` with `CFBundleDisplayName == "Quietslip"`, `CFBundleName == "Quietslip"`, `CFBundleExecutable == "QuietslipApp"`, `CFBundleIdentifier == "io.github.czen0002.quietslip"`
  - Localized `InfoPlist.strings` (`en`, `zh-Hans`, `zh-Hant`) containing `NSAppleEventsUsageDescription` referencing `Quietslip` and **no** `CFBundleDisplayName`/`CFBundleName` overrides
  - Localized `Localizable.strings` (`en`, `zh-Hans`, `zh-Hant`) referencing `Quietslip` everywhere

- [ ] **Step 1: Update `BundlePackagingTests.swift` and localization tests with `Quietslip` expectations (TDD red)**

In `Tests/AppLocalizationTests/BundlePackagingTests.swift`:
- Assert `CFBundleDisplayName == "Quietslip"`, `CFBundleName == "Quietslip"`, `CFBundleExecutable == "QuietslipApp"`, `CFBundleIdentifier == "io.github.czen0002.quietslip"` in `AppSupport/Info.plist`.
- Assert `NSAppleEventsUsageDescription` uses `Quietslip` across `en`, `zh-Hans`, `zh-Hant`, and assert `CFBundleDisplayName` and `CFBundleName` are **absent** from all three `InfoPlist.strings` files (enforcing always-English OS display name).
- Keep the `bundle-app.sh` assertion untouched in Task 2 (Task 3 updates `bundle-app.sh` and that assertion together).
- Update localized string expectations in `Tests/AppLocalizationTests/AppLocalizationTests.swift`, `Tests/CaptureCoordinatorTests/AppShortcutsTests.swift`, and `Tests/QuietslipUITests/` (`"Quietslip"` instead of `"JustHighlights"`).

- [ ] **Step 2: Run targeted localization tests to verify failure before updating resources**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel --filter AppLocalizationTests`
Expected: FAIL on `Info.plist`, `InfoPlist.strings`, and `Localizable.strings` assertions.

- [ ] **Step 3: Update `AppSupport/Info.plist`, `InfoPlist.strings`, and `Localizable.strings`**

- Update `AppSupport/Info.plist` keys: `CFBundleDisplayName`, `CFBundleExecutable`, `CFBundleIdentifier`, `CFBundleName`, `NSAppleEventsUsageDescription`.
- Update `AppSupport/Localizations/{en,zh-Hans,zh-Hant}.lproj/InfoPlist.strings` replacing `JustHighlights` with `Quietslip`.
- Update `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings` replacing all `JustHighlights` occurrences with `Quietslip`.

- [ ] **Step 4: Run full test suite**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`
Expected: PASS (0 failures).

- [ ] **Step 5: Commit**

```bash
git add AppSupport Sources/AppLocalization Tests
git commit -m "feat(brand): switch bundle identity and localizations to Quietslip (io.github.czen0002.quietslip)"
```

---

### Task 3: Rename Build/Packaging/Release Scripts, GitHub Workflows & README + End-to-End Verification

**Files:**
- Modify: `scripts/bundle-app.sh`
- Modify: `scripts/generate-app-icon.sh`
- Modify: `scripts/package-release.sh`
- Modify: `scripts/test-release-workflow.sh`
- Modify: `.github/workflows/ci.yml`
- Modify: `.github/workflows/release.yml`
- Modify: `README.md`
- Test: `Tests/AppLocalizationTests/BundlePackagingTests.swift` (bundle script assertion)

**Interfaces:**
- Consumes: `QuietslipApp` executable, `Quietslip_AppLocalization.bundle`, `Quietslip_QuietslipUI.bundle`, and `AppSupport/Info.plist` from Tasks 1–2.
- Produces:
  - `build/Quietslip.app` assembled and signed by `./scripts/bundle-app.sh`
  - `Quietslip-<tag>-macos-arm64.{dmg,zip}` + `SHA256SUMS.txt` packaged by `./scripts/package-release.sh`
  - CI & Release workflows aligned to `Quietslip`
  - Updated `README.md` introducing `Quietslip（静摘）`

- [ ] **Step 1: Update `BundlePackagingTests.swift` bundle-script assertion and `scripts/test-release-workflow.sh` expectations (TDD red)**

- In `Tests/AppLocalizationTests/BundlePackagingTests.swift`, update the expected bundle names in `bundleScriptReferencesLocalizationsAndValidation` to `Quietslip_AppLocalization.bundle` and `Quietslip_QuietslipUI.bundle`.
- In `scripts/test-release-workflow.sh`, update all `JustHighlights` / `JustHighlightsApp` / `com.justhighlights.test` references to `Quietslip` / `QuietslipApp` / `io.github.czen0002.quietslip.test`.

- [ ] **Step 2: Run tests to verify failure before updating scripts/workflows**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel --filter BundlePackagingTests` and `bash scripts/test-release-workflow.sh`
Expected: FAIL on old `JustHighlights` script/workflow references.

- [ ] **Step 3: Update scripts, GitHub Actions workflows, and `README.md`**

- `scripts/bundle-app.sh`: `APP_NAME="Quietslip"`, `EXECUTABLE_NAME="QuietslipApp"`, check `Quietslip_AppLocalization.bundle` and `Quietslip_QuietslipUI.bundle`, update comments and final `open build/Quietslip.app` message.
- `scripts/generate-app-icon.sh`: change temp dir prefix to `quietslip-app-icon.XXXXXX`.
- `scripts/package-release.sh`: update default `APP_BUNDLE`, usage text, `Contents/MacOS/QuietslipApp`, `DMG_NAME`, `ZIP_NAME`, staged `Quietslip.app`, and `-volname "Quietslip ${TAG}"`.
- `.github/workflows/ci.yml`: update codesign verification path to `build/Quietslip.app`.
- `.github/workflows/release.yml`: update `DMG_PATH`, `ZIP_PATH`, installation instructions (`Quietslip.app`, `xattr -cr /Applications/Quietslip.app`).
- `README.md`: update heading to `# Quietslip（静摘）`, update database path (`~/Library/Application Support/Quietslip/library.sqlite`), `Quietslip.app`, `Quietslip Dev` cert instructions, and all commands.

- [ ] **Step 4: Run full verification suite**

Run:
1. `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --no-parallel`
2. `./scripts/bundle-app.sh && codesign --verify --deep --strict build/Quietslip.app`
3. Verify `plutil -extract CFBundleIdentifier raw build/Quietslip.app/Contents/Info.plist` outputs `io.github.czen0002.quietslip` and `CFBundleDisplayName` outputs `Quietslip`.
4. `bash scripts/test-release-workflow.sh`
5. `git grep -in "justhighlights\|just-highlights\|just_highlights" -- ':!docs/' ':!DEVLOG.md'` (Expected: 0 matches, exit code 1).

- [ ] **Step 5: Commit**

```bash
git add scripts .github README.md Tests/AppLocalizationTests/BundlePackagingTests.swift
git commit -m "chore(release): update bundle scripts, CI/release workflows, and README for Quietslip"
```
