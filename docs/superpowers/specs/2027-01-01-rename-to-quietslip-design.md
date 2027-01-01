# Rename JustHighlights to Quietslip Design Spec

**Date**: 2027-01-01
**Status**: Approved for Planning
**Scope**: Full, clean brand and technical rename of the native macOS application from **JustHighlights** (`com.justhighlights.app`) to **Quietslip** (`io.github.czen0002.quietslip`), covering SwiftPM package/modules, runtime identifiers, local storage path, `AppSupport` bundle metadata, all three localizations (`en`, `zh-Hans`, `zh-Hant`), packaging/CI/release workflows, `README.md`, and the automated test suite.

---

## 1. Confirmed Brand & Identity Decisions

| Item | Old Value | New Value |
| :--- | :--- | :--- |
| App Name (OS / Finder / Menu Bar / Spotlight / UI) | `JustHighlights` | `Quietslip` (always English across all OS locales) |
| Chinese Brand Pairing (docs / promo copy only) | — | `静摘` (used alongside `Quietslip` in Chinese README/release promo; never overrides `CFBundleDisplayName`) |
| Bundle Identifier (`CFBundleIdentifier`) | `com.justhighlights.app` | `io.github.czen0002.quietslip` |
| SwiftPM Package Name | `JustHighlights` | `Quietslip` |
| UI Library Product & Target | `JustHighlightsUI` | `QuietslipUI` |
| Executable Product & Target (`CFBundleExecutable`) | `JustHighlightsApp` | `QuietslipApp` |
| UI Test Target | `JustHighlightsUITests` | `QuietslipUITests` |
| SwiftPM Resource Bundles | `JustHighlights_AppLocalization.bundle`, `JustHighlights_JustHighlightsUI.bundle` | `Quietslip_AppLocalization.bundle`, `Quietslip_QuietslipUI.bundle` |
| Local SQLite Database Path | `~/Library/Application Support/JustHighlights/library.sqlite` | `~/Library/Application Support/Quietslip/library.sqlite` |
| Legacy Data Directory Migration | N/A | **Not required** (explicitly declined by user; fresh `Quietslip` directory only) |
| Local Self-Signed Dev Cert Example (`README.md`) | `JustHighlights Dev` | `Quietslip Dev` |
| Release Artifact Filenames | `JustHighlights-<tag>-macos-arm64.{dmg,zip}` | `Quietslip-<tag>-macos-arm64.{dmg,zip}` |
| DMG Volume Name | `JustHighlights <tag>` | `Quietslip <tag>` |

---

## 2. Runtime Identifier & Code Mapping

### 2.1 Directories & Swift Targets
- `Sources/JustHighlightsUI` → `Sources/QuietslipUI`
- `Sources/JustHighlightsApp` → `Sources/QuietslipApp`
  - `JustHighlightsApp.swift` → `QuietslipApp.swift`
  - `JustHighlightsAppDelegate` → `QuietslipAppDelegate`
  - `JustHighlightsApp` → `QuietslipApp`
- `Tests/JustHighlightsUITests` → `Tests/QuietslipUITests`

### 2.2 Storage, Settings, Shortcuts & Notifications
- `Sources/Storage/DatabaseManager.swift`: `appSupport.appendingPathComponent("Quietslip", isDirectory: true).appendingPathComponent("library.sqlite", isDirectory: false)`
- `Sources/CaptureCoordinator/AppSettings.swift`:
  - `quietslip.settings.cleanPDFLineBreaks`
  - `quietslip.settings.showDockIcon`
  - `quietslip.settings.hasCompletedOnboarding`
  - `quietslip.settings.languagePreference`
- `Sources/CaptureCoordinator/AppShortcuts.swift`:
  - Ephemeral suite prefix: `io.github.czen0002.quietslip.shortcuts.ephemeral.\(UUID().uuidString)`
  - Persistence key format: `quietslip.shortcuts.\(action.rawValue)`
- `Sources/QuietslipUI/LocalizationEnvironment.swift`:
  - `Notification.Name.quietslipFlushPendingEdits` (`"quietslip.flushPendingEdits"`)
  - `Notification.Name.quietslipToggleSidebar` (`"quietslip.toggleSidebar"`)
  - `Notification.Name.quietslipToggleBoardMode` (`"quietslip.toggleBoardMode"`)
  - `Notification.Name.quietslipFocusSearch` (`"quietslip.focusSearch"`)
- `Sources/QuietslipUI/Views/MainWindowView.swift`:
  - `topbarCoordinateSpace = "Quietslip.MainWindowTopbar"`
- `Sources/QuietslipUI/Views/MenuBarView.swift` & `SidebarView.swift`:
  - Brand wordmark `Text("Quietslip")`
- `Sources/QuietslipUI/AppState.swift`:
  - Database init failure message: `"Unable to initialize Quietslip database: \(error)"`

### 2.3 App Bundle Metadata & Localizations
- `AppSupport/Info.plist`:
  - `CFBundleDisplayName` = `Quietslip`
  - `CFBundleExecutable` = `QuietslipApp`
  - `CFBundleIdentifier` = `io.github.czen0002.quietslip`
  - `CFBundleName` = `Quietslip`
  - `NSAppleEventsUsageDescription` = `"Quietslip 需要读取浏览器当前标签页的网址和标题，以便自动归类你的阅读高亮。"`
- `AppSupport/Localizations/{en,zh-Hans,zh-Hant}.lproj/InfoPlist.strings`:
  - Replace `JustHighlights` with `Quietslip` in `NSAppleEventsUsageDescription`.
  - Do **not** add `CFBundleDisplayName` or `CFBundleName` overrides so macOS always renders `Quietslip`.
- `Sources/AppLocalization/Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings`:
  - Replace all `JustHighlights` occurrences with `Quietslip` across all three locales.

### 2.4 Scripts, Workflows & Documentation
- `scripts/bundle-app.sh`:
  - `APP_NAME="Quietslip"`, `EXECUTABLE_NAME="QuietslipApp"`
  - Validate `Quietslip_AppLocalization.bundle` and `Quietslip_QuietslipUI.bundle`
  - Print `open build/Quietslip.app`
- `scripts/generate-app-icon.sh`:
  - Temp directory prefix `quietslip-app-icon.XXXXXX`
- `scripts/package-release.sh`:
  - Default `--app-bundle` = `build/Quietslip.app`, executable `Contents/MacOS/QuietslipApp`
  - Artifact names `Quietslip-${TAG}-macos-arm64.dmg` and `Quietslip-${TAG}-macos-arm64.zip`
  - Staged bundle `Quietslip.app`, volume name `Quietslip ${TAG}`
- `scripts/test-release-workflow.sh`:
  - Update all mock bundle fixtures, bundle ID (`io.github.czen0002.quietslip.test`), executable (`QuietslipApp`), DMG/ZIP names, CI codesign verification check, and release notes `xattr -cr /Applications/Quietslip.app` assertion.
- `.github/workflows/ci.yml`:
  - `codesign --verify --deep --strict build/Quietslip.app`
- `.github/workflows/release.yml`:
  - `Quietslip-${TAG}-macos-arm64.dmg`, `Quietslip-${TAG}-macos-arm64.zip`, `Quietslip.app`, `xattr -cr /Applications/Quietslip.app`
- `README.md`:
  - Heading `# Quietslip（静摘）` with bilingual description
  - Update storage path, `Quietslip.app`, `Quietslip Dev`, and commands

---

## 3. Explicitly Out of Scope (Preserved Unchanged)

- Historical entries in `DEVLOG.md` (an entry for this rename is appended only upon branch completion).
- Historical design specs and implementation plans under `docs/superpowers/` written prior to this rename.
- External GitHub repository URLs / remote rename on GitHub (performed by user outside local git history).
- No automatic migration from `~/Library/Application Support/JustHighlights/`.

---

## 4. Verification Criteria

1. Full `swift test` passes with zero failures.
2. `./scripts/bundle-app.sh` produces a valid, signed `build/Quietslip.app` containing `Contents/MacOS/QuietslipApp`, `Contents/Resources/Quietslip_AppLocalization.bundle`, `Contents/Resources/Quietslip_QuietslipUI.bundle`, and `Info.plist` declaring `CFBundleIdentifier == io.github.czen0002.quietslip` and `CFBundleDisplayName == Quietslip`.
3. `codesign --verify --deep --strict build/Quietslip.app` passes.
4. `bash scripts/test-release-workflow.sh` passes end-to-end.
5. `git grep -in "justhighlights\|just-highlights\|just_highlights" -- ':!docs/' ':!DEVLOG.md'` returns zero matches.
