# Generic Source Recognition & Display Mapping Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Follow `.agents/rules/rules.md` (strictly serial Task 1 → Task 5, isolated worktree `.worktrees/feat-generic-source-recognition` on branch `feat/generic-source-recognition`, dual independent subagents per Task using `Model: inherit`, pause between Tasks for user confirmation, and final whole-branch global review). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace hardcoded 6-PDF / browser-only source whitelists with a capability-driven generic local document and browser source recognition pipeline, generalize bookmark-based local file tracking and relocation across all local files, clean real-world window titles (prefix app name, versioned suffix, browser profile suffix), and unify icons (`globe` / `doc.text` / `app`) and uppercase document format labels (`PDF`, `TXT`, `EPUB`, `MD`, `TEX`, etc.) across the entire app.

**Architecture:** Introduce `CoreModel.LocalDocumentFormat` and `SourceDisplayCategory` as the single source of truth for document-format detection, display labels, and icon categories, and generalize `URLNormalizer.canonicalKey` so any `.app` source with a `filePath` keys by `file:<standardizedPath>`. Upgrade `CaptureEngine` with cross-browser `AccessibilityClient.browserAXPageInfo(pid:)`, Safari A1 (AX-first, AppleScript fallback), Chromium AppleScript→AX fallback, LaunchServices-backed `GenericBrowserAdapter` with optional fall-through, generalized `ProcessOpenFileInspector`, and unified `GenericLocalSourceAdapter` (L1 `AXDocument` → L2 window-title explicit path → L3 generalized open-file matching). Lift `kind == .pdf` gates in `Storage.SQLiteHighlightRepository` to `kind != .web` (zero DB migration), and propagate unified three-category icons and generic file relocation (`NSOpenPanel`) through `AppLocalization` and `JustHighlightsUI`.

**Tech Stack:** Swift 5.10+ (`-Xswiftc -strict-concurrency=complete`), SwiftPM (Apple Command Line Tools with `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk`), `Foundation`, `ApplicationServices` (AX), `AppKit` (`NSWorkspace`, `NSOpenPanel`), `Darwin`/`libproc` (`proc_pidinfo`), `GRDB.swift`, SwiftUI, Swift Testing (`import Testing`).

**Spec:** `docs/superpowers/specs/2026-12-25-generic-source-recognition-design.md`

---

## Global Constraints

- **Platform & distribution:** macOS 14.0+ minimum; non-sandboxed standalone distribution; zero new system permission types; no AppleScript calls to unknown/non-whitelisted apps.
- **Database compatibility:** Zero new GRDB migrations; `SourceKind` remains `.web` / `.pdf` / `.app` (`rawValue` unchanged); reuse existing `v2_source_file_bookmark` (`sources.file_bookmark BLOB`).
- **PDF line-break cleaning boundary:** Only `source.kind == .pdf` triggers `PDFTextCleaner`; non-PDF local documents (`.txt`, `.tex`, `.md`, `.epub`, etc.) keep `kind == .app` so original line breaks are preserved.
- **Three-category display rule (app-wide):**
  - Web (`.web`) → `globe` icon + `"Web Browser"` label.
  - Common text/document files (`.pdf` or `filePath` matching `LocalDocumentFormat.extensionToDisplayLabel`) → `doc.text` icon + uppercase format label (`"PDF"`, `"TXT"`, `"EPUB"`, `"MD"`, `"TEX"`, etc.).
  - Remaining sources (apps without local files like Readest / Obsidian / Books, or non-text local files like `.png`) → `app` icon + actual `appName`.
- **Title immutability on file move/relocate:** Bookmark auto-heal, move re-capture unification, and manual file relocation must preserve existing `source.title`.
- **Localization parity:** New user-facing panel title `"panels.choose_local_file.title"` must exist in `en` (`"Choose Local File"`), `zh-Hans` (`"选择本地文件"`), and `zh-Hant` (`"選擇本機檔案"`).
- **Build & test verification:** Every Task must pass `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test -Xswiftc -strict-concurrency=complete` with **0 Swift compiler warnings** in project targets (`Sources/` and `Tests/`). Final Task must also pass `./scripts/bundle-app.sh`.
- **Dependency direction:** Strictly `JustHighlightsApp` → `JustHighlightsUI` → `CaptureCoordinator` → (`CaptureEngine`, `Storage`) → `CoreModel`; `CoreModel` imports `Foundation` only.

## Review Focus

1. **Non-browser title containing app name in the middle (e.g. `"Meeting - Notes - Draft"` in Apple Notes):** Browser multi-profile suffix stripping (`- <App> – <Profile>`) must be opt-in (`stripProfileSuffix: true`, browser adapters only) so non-browser document titles are never over-stripped. → Pinned in **Task 2**.
2. **Non-browser `https` URL handler (e.g. `Velja` browser picker) with no active web page:** `GenericBrowserAdapter.resolveIfApplicable` must return `nil` when `browserAXPageInfo.url == nil` so `SourceResolver` falls through to `GenericLocalSourceAdapter` instead of misclassifying Velja's settings window as `Web Browser`. → Pinned in **Task 2**.
3. **Preview opening a non-PDF file (`.png`) or `AXDocument` pointing to a workspace directory:** Preview with `AXDocument = /Users/czen/diagram.png` must resolve to `kind == .app` (not `.pdf`, `displayAppName == "Preview"`, `displayCategory == .app`); an existing directory path in `AXDocument` must be ignored as `nil`. → Pinned in **Task 2** & **Task 3**.
4. **Runtime internal files vs iCloud user documents in `ProcessOpenFileInspector`:** `filterCandidateDocumentPaths` must reject internal `.log`/`.json`/`.sqlite` files and `~/Library/Application Support/...` / `~/Library/Containers/...` while explicitly preserving `~/Library/Mobile Documents/...` user documents (`.pdf`, `.md`, `.txt`, `.epub`, `.tex`). → Pinned in **Task 3**.
5. **Cross-editor move & re-capture unification for non-PDF files:** Capturing a `.md`/`.txt` file in MacDown 3000, moving/renaming it on disk, and re-capturing it in Sublime Text must unify via `fileBookmark` into the original source (preserving `source.title`) and detect duplicate quotes across the move. → Pinned in **Task 4**.

---

## File Structure

```text
Sources/
├── CoreModel/
│   ├── LocalDocumentFormat.swift                      # Create: SourceDisplayCategory, LocalDocumentFormat extension tables & helpers
│   ├── Models.swift                                   # Modify: Source & CapturedSource displayCategory, localDocumentFormatLabel, displayAppName
│   └── URLNormalizer.swift                            # Modify: canonicalKey generates file:<standardized> for .app with filePath
├── CaptureEngine/
│   ├── AccessibilityClient.swift                      # Modify: BrowserAXPageInfo, browserAXPageInfo(pid:), directory guard in focusedWindowDocumentPath
│   ├── SourceAdapter.swift                            # Modify: resolveIfApplicable default method; title prefix/version/profile cleaning
│   ├── BrowserAdapters.swift                          # Modify: BrowserAppRegistry, LiveBrowserAppRegistry, Safari A1, Chromium AX fallback, GenericBrowserAdapter
│   ├── ProcessOpenFileInspector.swift                 # Modify: openDocumentFilePaths(pid:) & generalized filterCandidateDocumentPaths
│   ├── PDFAndGenericAdapters.swift                    # Modify: unified GenericLocalSourceAdapter (L1 AXDocument → L2 title path → L3 open files)
│   └── SourceResolver.swift                           # Modify: optional fall-through dispatch + default adapter pipeline
├── Storage/
│   └── SQLiteHighlightRepository.swift                # Modify: lift kind == .pdf bookmark/tracking gates to kind != .web
├── AppLocalization/
│   ├── L10n.swift                                     # Modify: L10n.Panels.chooseLocalFileTitle
│   └── Resources/{en,zh-Hans,zh-Hant}.lproj/
│       └── Localizable.strings                        # Modify: add panels.choose_local_file.title
└── JustHighlightsUI/
    ├── ViewModels/
    │   └── LibraryViewModel.swift                     # Modify: SourceDisplayCategory.symbolName, Source/CapturedSource displaySymbolName, LibraryFilePanels.chooseLocalFile
    ├── Views/
    │   ├── HighlightInspectorView.swift               # Modify: displaySymbolName + chooseLocalFile(restrictToPDF: source.kind == .pdf)
    │   ├── SidebarView.swift                          # Modify: displaySymbolName
    │   ├── MainWindowView.swift                       # Modify: displaySymbolName
    │   ├── HighlightListView.swift                    # Modify: displaySymbolName
    │   ├── BoardGridView.swift                        # Modify: displaySymbolName
    │   └── QuickEditHighlightSheet.swift              # Modify: displaySymbolName
    └── Panels/
        ├── ToastPanelController.swift                 # Modify: use SourceDisplayCategory (globe / doc.text / app)
        └── QuickNotePanelController.swift             # Modify: use SourceDisplayCategory (globe / doc.text / app)
Tests/
├── CoreModelTests/
│   ├── CoreModelUtilitiesTests.swift                  # Modify: Task 1 tests for LocalDocumentFormat, displayCategory/displayAppName, .app file canonicalKey
│   └── HighlightMergerAndMarkdownTests.swift          # Modify: Task 1 tests for PDF/MD/app frontmatter app: output & YAML escaping
├── CaptureEngineTests/
│   └── SourceResolverTests.swift                      # Modify: Task 2 & Task 3 tests (browsers, title cleaning, generic local files, inspector filtering)
├── StorageTests/
│   └── StorageLocalFileTrackingTests.swift            # Modify: Task 4 tests for non-PDF bookmark tracking, move auto-merge, cross-editor dedup, relocate
├── AppLocalizationTests/
│   └── AppLocalizationTests.swift                     # Modify: Task 5 localization coverage for chooseLocalFileTitle
└── JustHighlightsUITests/
    ├── FloatingPanelsRedesignTests.swift              # Modify: Task 5 panel icon tests & ToastSavedView call sites
    ├── DynamicPanelShortcutsTests.swift               # Modify: Task 5 update ToastSavedView call sites to sourceDisplayCategory
    └── PDFFileTrackingUITests.swift                   # Modify: Task 5 UI display symbol/label & non-PDF relocation tests
```

---

### Task 1: `CoreModel` — `LocalDocumentFormat`, `SourceDisplayCategory`, Unified Display Properties & `URLNormalizer`

**Files:**
- Create: `Sources/CoreModel/LocalDocumentFormat.swift`
- Modify: `Sources/CoreModel/Models.swift:1-155`
- Modify: `Sources/CoreModel/URLNormalizer.swift:44-70`
- Test: `Tests/CoreModelTests/CoreModelUtilitiesTests.swift`
- Test: `Tests/CoreModelTests/HighlightMergerAndMarkdownTests.swift`

**Interfaces:**
- Consumes: Existing `CoreModel.SourceKind`, `CoreModel.Source`, `CoreModel.CapturedSource`, `CoreModel.URLNormalizer`, `CoreModel.MarkdownExporter`
- Produces:
  - `public enum SourceDisplayCategory: Equatable, Hashable, Sendable { case web, document, app }`
  - `public enum LocalDocumentFormat`:
    - `public static let extensionToDisplayLabel: [String: String]`
    - `public static let processInspectableExtensions: Set<String>`
    - `public static func normalizedExtension(forFilePath filePath: String?) -> String?`
    - `public static func displayLabel(forFilePath filePath: String?) -> String?`
    - `public static func isPDF(filePath: String?) -> Bool`
  - `Source.localDocumentFormatLabel: String?`, `Source.displayCategory: SourceDisplayCategory`, `Source.displayAppName: String`
  - `CapturedSource.localDocumentFormatLabel: String?`, `CapturedSource.displayCategory: SourceDisplayCategory`, `CapturedSource.displayAppName: String`
  - `URLNormalizer.canonicalKey(kind:url:filePath:appBundleID:cleanedTitle:)` returning `"file:<standardized>"` for both `.pdf` and `.app` when `filePath` is non-empty

- [ ] **Step 1: Write failing unit tests in `Tests/CoreModelTests/CoreModelUtilitiesTests.swift` and `Tests/CoreModelTests/HighlightMergerAndMarkdownTests.swift`**

Add / update assertions covering:
1. `localDocumentFormatMappingAndInspectableSubset`:
   - `LocalDocumentFormat.displayLabel(forFilePath: "/a/book.PDF") == "PDF"`
   - `LocalDocumentFormat.displayLabel(forFilePath: "/a/note.txt") == "TXT"` and `"/a/note.text" == "TXT"`
   - `LocalDocumentFormat.displayLabel(forFilePath: "/a/guide.markdown") == "MD"` and `"/a/guide.md" == "MD"` and `"/a/guide.mkd" == "MD"`
   - `LocalDocumentFormat.displayLabel(forFilePath: "/a/book.epub") == "EPUB"`
   - `LocalDocumentFormat.displayLabel(forFilePath: "/a/paper.tex") == "TEX"` and `"/a/paper.latex" == "TEX"`
   - `LocalDocumentFormat.displayLabel(forFilePath: "/a/main.swift") == "SWIFT"`
   - `LocalDocumentFormat.displayLabel(forFilePath: "/a/photo.png") == nil`, `"/a/noext" == nil`, `nil == nil`
   - `LocalDocumentFormat.isPDF(filePath: "/a/Paper.PDF") == true`, `isPDF(filePath: "/a/Paper.txt") == false`
   - `LocalDocumentFormat.processInspectableExtensions` contains `"pdf"`, `"epub"`, `"txt"`, `"md"`, `"tex"`, `"docx"` and excludes `"log"`, `"json"`, `"xml"`, `"sql"`, `"js"`, `"css"`.
2. `sourceDisplayAppNameAndCategoryMatrix` (updating existing `sourceDisplayAppName`):
   - `.web` (`Google Chrome`, `Safari`) → `displayCategory == .web`, `displayAppName == "Web Browser"`, `localDocumentFormatLabel == nil`
   - `.pdf` with path `/Users/u/Book.pdf` AND `.pdf` with `filePath == nil` → `displayCategory == .document`, `displayAppName == "PDF"`, `localDocumentFormatLabel == "PDF"`
   - `.app` (`Sublime Text`) with `filePath: "/Users/u/sample3.txt"` → `displayCategory == .document`, `displayAppName == "TXT"`
   - `.app` (`MacDown 3000`) with `filePath: "/Users/u/guide.md"` → `displayCategory == .document`, `displayAppName == "MD"`
   - `.app` (`Readest`) with `filePath: nil` → `displayCategory == .app`, `displayAppName == "Readest"`
   - `.app` (`Preview`) with `filePath: "/Users/u/photo.png"` → `displayCategory == .app`, `displayAppName == "Preview"`
   - Same rules verified on `CapturedSource`.
3. `canonicalKeysForAppWithAndWithoutFilePath` (extending `canonicalKeys`):
   - `URLNormalizer.canonicalKey(kind: .app, url: nil, filePath: "/Users/test/Docs/../Docs/sample3.txt", appBundleID: "com.sublimetext.4", cleanedTitle: "sample3.txt") == "file:/Users/test/Docs/sample3.txt"`
   - `URLNormalizer.canonicalKey(kind: .app, url: nil, filePath: "   ", appBundleID: "com.bilingify.readest", cleanedTitle: "血月") == "app:com.bilingify.readest:血月"`
4. Update `HighlightMergerAndMarkdownTests.sourceExportEdgeCases`:
   - Verify `.pdf` exports `app: "PDF"`;
   - Add a `.app` with `.md` `filePath` assertion verifying `app: "MD"` and a `.app` without `filePath` (`appName: "App \"Pro\"\tReader"`) verifying YAML escaping `app: "App \"Pro\"\tReader"`.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter CoreModelTests -Xswiftc -strict-concurrency=complete`
Expected: FAIL (missing `LocalDocumentFormat`, `SourceDisplayCategory`, `displayCategory`, and `.app` `file:` canonical key mismatch).

- [ ] **Step 3: Implement `LocalDocumentFormat.swift`, `Models.swift`, and `URLNormalizer.swift`**

- Create `Sources/CoreModel/LocalDocumentFormat.swift` with exact `SourceDisplayCategory`, `extensionToDisplayLabel`, `processInspectableExtensions`, `normalizedExtension(forFilePath:)`, `displayLabel(forFilePath:)`, and `isPDF(filePath:)` specified in Spec §3.1.
- Update `Sources/CoreModel/Models.swift` so both `Source` and `CapturedSource` implement `localDocumentFormatLabel`, `displayCategory`, and `displayAppName` per Spec §3.2.
- Update `Sources/CoreModel/URLNormalizer.swift` `canonicalKey` to combine `case .pdf, .app:` per Spec §3.3.

- [ ] **Step 4: Run `CoreModelTests` (and full `swift test`) to verify GREEN**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter CoreModelTests -Xswiftc -strict-concurrency=complete`
Expected: PASS with 0 compiler warnings in project targets.

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/CoreModel/LocalDocumentFormat.swift Sources/CoreModel/Models.swift Sources/CoreModel/URLNormalizer.swift Tests/CoreModelTests/CoreModelUtilitiesTests.swift Tests/CoreModelTests/HighlightMergerAndMarkdownTests.swift
git commit -m "feat(core): add generic document format mapping and app file canonical keys"
```

---

### Task 2: `CaptureEngine` — Enhanced Title Cleaning, Generic Browser AX Extraction & Browser Adapters (Safari A1 / Chromium Fallback / Generic LaunchServices)

**Files:**
- Modify: `Sources/CaptureEngine/AccessibilityClient.swift:1-215`
- Modify: `Sources/CaptureEngine/SourceAdapter.swift:41-125`
- Modify: `Sources/CaptureEngine/BrowserAdapters.swift:1-165`
- Modify: `Sources/CaptureEngine/SourceResolver.swift:1-48`
- Test: `Tests/CaptureEngineTests/SourceResolverTests.swift`

**Interfaces:**
- Consumes: `CoreModel.Source.webBrowserAppName`, `CoreModel.URLNormalizer` (Task 1)
- Produces:
  - `CaptureEngine.BrowserAXPageInfo(url: String?, title: String?)` (`Equatable`, `Sendable`)
  - `AccessibilityClient.browserAXPageInfo(pid: pid_t) -> BrowserAXPageInfo` (with default extension bridging `firefoxAddressBarURL(pid:)` so existing stubs remain compatible)
  - `SourceAdapter.resolveIfApplicable(app:ax:scriptRunner:) -> CapturedSource?` (with default extension returning `resolve(...)`)
  - `SourceAdapterUtilities.cleanWindowTitle(_:strippingAppNames:stripProfileSuffix:fallback:)` and `cleanWindowTitleOptional(_:strippingAppNames:stripProfileSuffix:)` (default `stripProfileSuffix: Bool = false`)
  - `CaptureEngine.BrowserAppRegistry: Sendable` (`func isBrowser(bundleID: String) -> Bool`) & `LiveBrowserAppRegistry`
  - `CaptureEngine.GenericBrowserAdapter: SourceAdapter, Sendable`
  - Updated `SourceResolver.makeDefault(ax:scriptRunner:openFileInspector:browserRegistry:)` (default `browserRegistry: any BrowserAppRegistry = LiveBrowserAppRegistry()`)

- [ ] **Step 1: Write failing unit tests in `Tests/CaptureEngineTests/SourceResolverTests.swift`**

Add / update tests covering:
1. `safariAdapterPrefersAXWithoutInvokingAppleScript`:
   - `StubAX` returning `browserAXPageInfo: BrowserAXPageInfo(url: "https://go.dev/doc/modules/major-version", title: "Developing a major version update")` with `RecordingScript`;
   - Assert `safari.kind == .web`, `safari.url == "https://go.dev/doc/modules/major-version"`, `safari.title == "Developing a major version update"`, `safari.canonicalKey == "web:https://go.dev/doc/modules/major-version"`, AND **`script.callCount == 0`** (zero Automation prompt!).
2. `safariAdapterFallsBackToAppleScriptWhenAXHasNoURL`:
   - `StubAX` returning `browserAXPageInfo(url: nil, title: nil)` with `RecordingScript(output: "https://swift.org/evolution/?ref=hn#proposals\nSwift Evolution Proposals")`;
   - Assert AppleScript is invoked once (`script.callCount == 1`), returning the script URL & title; when script also returns `nil`, degrades cleanly to cleaned window title.
3. `chromiumAdapterFallsBackToAXAndCleansProfileSuffixOnScriptDenial`:
   - `StubAX(windowTitle: "Developing a major version update - The Go Programming Language - Google Chrome – czen0002", browserPageInfo: BrowserAXPageInfo(url: "https://go.dev/doc/modules/major-version", title: nil))` with `StubScript(output: nil)`;
   - Assert `kind == .web`, `url == "https://go.dev/doc/modules/major-version"`, `title == "Developing a major version update - The Go Programming Language"`, `canonicalKey == "web:https://go.dev/doc/modules/major-version"`.
   - Also verify when AppleScript succeeds, AX `browserAXPageInfo` is not used to override script URL/title.
4. `genericBrowserAdapterHandlesUnlistedBrowserWithURLAndFallsThroughWithoutURL`:
   - Inject stub `BrowserAppRegistry` returning `true` for `"app.zen-browser.zen"` and `"com.sindresorhus.Velja"`;
   - For Zen Browser with `browserAXPageInfo(url: "https://example.com/article?utm_source=x", title: "Zen Article")`: assert `kind == .web`, `appName == "Web Browser"`, `url == "https://example.com/article?utm_source=x"`, `title == "Zen Article"`, `canonicalKey == "web:https://example.com/article"`, and `script.callCount == 0`.
   - **Review Focus #2**: For Velja (`"com.sindresorhus.Velja"`) with `windowTitle: "Preferences — Velja"` and `browserAXPageInfo(url: nil, title: nil)`: assert `GenericBrowserAdapter` returns `nil` and `SourceResolver` falls through to local adapter, producing `kind == .app`, `appName == "Velja"`, `title == "Preferences"`, `url == nil`.
5. `titleCleaningHandlesPrefixVersionSuffixAndBrowserGatedProfileSuffix`:
   - Prefix app name: `"Readest - 血月"` with `["Readest"]` → `"血月"`; `"Readest — Chapter 1"` → `"Chapter 1"`;
   - Versioned suffix: `"Timeouts, retries and backoff with jitter - my-wiki - Obsidian 1.16.2"` with `["Obsidian"]` → `"Timeouts, retries and backoff with jitter - my-wiki"`; `"Note — App v2.0.1-beta.1"` with `["App"]` → `"Note"`;
   - Profile suffix (`stripProfileSuffix: true`): `"Docs - Google Chrome – czen0002"` with `["Google Chrome"]` → `"Docs"`;
   - **Review Focus #1**: Profile suffix disabled (`stripProfileSuffix: false`, default): `"Meeting - Notes - Draft"` with `["Notes"]` remains `"Meeting - Notes - Draft"` (NOT truncated to `"Meeting"`!).
6. **Review Focus #3 (directory guard in `LiveAccessibilityClient`)**:
   - Create a real temporary directory URL, pass its path to `LiveAccessibilityClient.validateDocumentPath(_:)` (internal helper called by `focusedWindowDocumentPath(pid:)`), and assert directories return `nil` while a real temporary file returns the decoded path.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter SourceResolverTests -Xswiftc -strict-concurrency=complete`
Expected: FAIL (missing `BrowserAXPageInfo`, `BrowserAppRegistry`, `GenericBrowserAdapter`, `stripProfileSuffix`, Safari A1 behavior).

- [ ] **Step 3: Implement browser AX extraction, title cleaning, `BrowserAppRegistry`, and updated browser adapters**

- `Sources/CaptureEngine/AccessibilityClient.swift`:
  - Add `BrowserAXPageInfo` and `AccessibilityClient.browserAXPageInfo(pid:)` with default extension bridging `firefoxAddressBarURL(pid:)`.
  - Implement `LiveAccessibilityClient.browserAXPageInfo(pid:)` (Path 1 focused-element walk-up to `AXWebArea` returning `AXURL` + `AXTitle`; Path 2 priority-queued window BFS returning `AXWebArea` `AXURL`/`AXTitle` or known browser URL bar across Firefox/Safari/Chromium/localized descriptions). Delegate `firefoxAddressBarURL(pid:)` to `browserAXPageInfo(pid:).url`.
  - Add `internal static func validateDocumentPath(_ path: String) -> String?` rejecting existing directories (`FileManager.default.fileExists(atPath:isDirectory:)` where `exists && isDir.boolValue`) and call it inside `focusedWindowDocumentPath(pid:)`.
- `Sources/CaptureEngine/SourceAdapter.swift`:
  - Add `resolveIfApplicable(app:ax:scriptRunner:) -> CapturedSource?` with default extension returning `resolve(...)`.
  - Upgrade `SourceAdapterUtilities.cleanWindowTitleOptional(_:strippingAppNames:stripProfileSuffix:)` per Spec §4.4 (exact suffix → versioned suffix → opt-in browser profile suffix → leading prefix).
- `Sources/CaptureEngine/BrowserAdapters.swift`:
  - Add `BrowserAppRegistry` and `LiveBrowserAppRegistry` (LaunchServices `NSWorkspace.shared.urlsForApplications(toOpen:)` with 30s `OSAllocatedUnfairLock` cache, empty set fallback on failure).
  - Update `SafariAdapter` (A1: `browserAXPageInfo` first; invoke AppleScript only when `pageInfo.url == nil`).
  - Update `ChromiumAdapter` (AppleScript first; invoke `browserAXPageInfo` only when `parsed.url == nil`; pass `stripProfileSuffix: true` for fallback window title).
  - Update `FirefoxAdapter` (use `browserAXPageInfo(pid:)` + `stripProfileSuffix: true`).
  - Add `GenericBrowserAdapter` (`resolveIfApplicable` returns `nil` when `pageInfo.url == nil`; `resolve` returns `.web` fallback if called directly).
- `Sources/CaptureEngine/SourceResolver.swift`:
  - Update `resolve(app:)` to iterate all adapters matching `canHandle(bundleID:)` and return the first non-`nil` `resolveIfApplicable(...)`, falling back to `fallback.resolve(...)`.
  - Add `GenericBrowserAdapter(registry: browserRegistry)` before `PDFReaderAdapter` in `makeDefault(...)`.

- [ ] **Step 4: Run `CaptureEngineTests` (and verify no regressions in `CaptureCoordinatorTests`)**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter CaptureEngineTests -Xswiftc -strict-concurrency=complete`
Expected: PASS with 0 compiler warnings in project targets.

- [ ] **Step 5: Commit Task 2**

```bash
git add Sources/CaptureEngine/AccessibilityClient.swift Sources/CaptureEngine/SourceAdapter.swift Sources/CaptureEngine/BrowserAdapters.swift Sources/CaptureEngine/SourceResolver.swift Tests/CaptureEngineTests/SourceResolverTests.swift
git commit -m "feat(capture): add Safari AX-first, Chromium AX fallback, generic browser adapter, and enhanced title cleaning"
```

---

### Task 3: `CaptureEngine` — Generalized `ProcessOpenFileInspector` & Unified `GenericLocalSourceAdapter`

**Files:**
- Modify: `Sources/CaptureEngine/ProcessOpenFileInspector.swift:1-125`
- Modify: `Sources/CaptureEngine/PDFAndGenericAdapters.swift:1-187`
- Modify: `Sources/CaptureEngine/SourceResolver.swift:1-48`
- Test: `Tests/CaptureEngineTests/SourceResolverTests.swift`

**Interfaces:**
- Consumes: `CoreModel.LocalDocumentFormat` (Task 1), `SourceAdapter.resolveIfApplicable` & enhanced `SourceAdapterUtilities.cleanWindowTitleOptional` (Task 2)
- Produces:
  - `ProcessOpenFileInspecting.openDocumentFilePaths(pid: pid_t) -> [String]` (default extension delegates to `openPDFFilePaths(pid:)` for backward compatibility)
  - `LiveProcessOpenFileInspector.filterCandidateDocumentPaths(_ paths: [String], allowedExtensions: Set<String> = LocalDocumentFormat.processInspectableExtensions) -> [String]`
  - `CaptureEngine.GenericLocalSourceAdapter: SourceAdapter, Sendable`:
    - `public static let legacyPDFReaderBundleIDs: Set<String>` (the original 6 PDF reader bundle IDs for nil-path compatibility)
    - `public init(openFileInspector: any ProcessOpenFileInspecting = LiveProcessOpenFileInspector(), isExistingRegularFile: @escaping @Sendable (String) -> Bool = GenericLocalSourceAdapter.defaultIsExistingRegularFile)`
    - `internal static func matchOpenDocumentPath(candidates: [String], cleanedWindowTitle: String?, allowedExtensions: Set<String> = LocalDocumentFormat.processInspectableExtensions) -> String?`
  - `SourceResolver.makeDefault(...)` using `GenericLocalSourceAdapter` as the unified local & fallback adapter (removing duplicated `PDFReaderAdapter` + `GenericWindowAdapter` split; keep thin deprecated/internal compatibility forwarding only if needed, or migrate existing tests cleanly to `GenericLocalSourceAdapter`).

- [ ] **Step 1: Write failing unit tests in `Tests/CaptureEngineTests/SourceResolverTests.swift`**

Add / update tests covering:
1. `genericLocalAdapterExtractsAXDocumentForAnyNativeAppAndClassifiesKindByExtension`:
   - Sublime Text (`com.sublimetext.4`) with `windowTitle: "sample3.txt"`, `docPath: "/Users/czen/Downloads/sample3.txt"` → `kind == .app`, `filePath == "/Users/czen/Downloads/sample3.txt"`, `canonicalKey == "file:/Users/czen/Downloads/sample3.txt"`, `displayAppName == "TXT"`, `displayCategory == .document`, inspector `callCount == 0`.
   - Unlisted PDF reader (`com.foxitsoftware.FoxitPDFReader`) with `docPath: "/Users/czen/Papers/paper.pdf"` → `kind == .pdf`, `filePath == "/Users/czen/Papers/paper.pdf"`, `canonicalKey == "file:/Users/czen/Papers/paper.pdf"`.
   - **Review Focus #3**: Preview (`com.apple.Preview`) with `windowTitle: "diagram.png - Preview"`, `docPath: "/Users/czen/diagram.png"` → `kind == .app` (NOT `.pdf`!), `filePath == "/Users/czen/diagram.png"`, `canonicalKey == "file:/Users/czen/diagram.png"`, `displayAppName == "Preview"`, `displayCategory == .app`.
   - Legacy PDF reader (`com.apple.Preview`) with `docPath: nil`, `openDocumentFilePaths: []`, `windowTitle: "Unsaved Draft.pdf - Preview"` → retains `kind == .pdf`, `filePath == nil`, `canonicalKey == "app:com.apple.Preview:Unsaved Draft.pdf"`.
2. `genericLocalAdapterResolvesExplicitWindowTitleFilePathWhenExistsOnDisk`:
   - Sublime Text with `docPath: nil`, `windowTitle: "~/Downloads/notes.tex •"`, injected `isExistingRegularFile` returning `true` for expanded `.../Downloads/notes.tex` → resolves `filePath`, `kind == .app`, `canonicalKey == "file:..."`, skips `openFileInspector`.
   - When `isExistingRegularFile` returns `false`, ignores title path and proceeds to L3 / fallback.
   - Paths under `/System/`, `/usr/`, `/private/`, `/Library/Caches/` are rejected even if `isExistingRegularFile` returns `true`.
3. `genericLocalAdapterMatchesGeneralizedOpenDocumentFilesAndDisambiguatesMultiTab`:
   - MacDown 3000 (`app.macdown.macdown3000`) with `docPath: nil`, `windowTitle: "philosophy-of-software-design-chapter-guide.md"`, `openDocumentFilePaths: ["/Users/czen/Documents/NoteBookLM/philosophy-of-software-design-chapter-guide.md"]` → resolves path, `kind == .app`, `canonicalKey == "file:/Users/czen/Documents/NoteBookLM/philosophy-of-software-design-chapter-guide.md"`.
   - Multi-tab `.md` / `.epub` / `.pdf` matching by exact filename, exact stem (stripping `.md` / `.epub` / `.tex` / `.pdf` generically, not hardcoded `.pdf`), longest suffix-delimited prefix, Unicode NFD/NFC normalization, and ambiguous duplicate filenames returning `nil`.
4. **Review Focus #4 (`filterCandidateDocumentPaths`)**:
   - Excludes `/System/...`, `/usr/...`, `/private/var/...`, `.app/Contents/...`, `/Users/czen/Library/Application Support/obsidian/obsidian.log`, `/Users/czen/Library/Application Support/com.bilingify.readest/Readest/statistics.db`, `/Users/czen/Library/Containers/com.apple.iBooksX/Data/Documents/BKLibrary/a.md`, `/Users/czen/Library/Caches/.../a.pdf`, `/Users/czen/.git/HEAD.txt`, `/Users/czen/project/node_modules/pkg/README.md`, `/Users/czen/app/debug.log`, `/Users/czen/app/config.json`.
   - Preserves `/Users/czen/Library/Mobile Documents/com~apple~CloudDocs/notes.md`, `/Users/czen/Library/Mobile Documents/3L68KQB4HG~com~readdle~CommonDocuments/Documents/Book.pdf`, `/Users/czen/Documents/chapter.tex`, `/Users/czen/Books/novel.epub`, `/Volumes/External/readme.txt`.
5. `readestAndObsidianGracefulDegradationWithCleanedTitles`:
   - Readest (`com.bilingify.readest`, `windowTitle: "Readest - 血月"`, `docPath: nil`, `openDocumentFilePaths: []`) → `kind == .app`, `title == "血月"`, `filePath == nil`, `canonicalKey == "app:com.bilingify.readest:血月"`.
   - Obsidian (`md.obsidian`, `windowTitle: "Timeouts - my-wiki - Obsidian 1.16.2"`, `docPath: nil`, `openDocumentFilePaths: []`) → `kind == .app`, `title == "Timeouts - my-wiki"`, `filePath == nil`.

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter SourceResolverTests -Xswiftc -strict-concurrency=complete`
Expected: FAIL (missing `openDocumentFilePaths`, `filterCandidateDocumentPaths`, `GenericLocalSourceAdapter`).

- [ ] **Step 3: Implement generalized `ProcessOpenFileInspector` and unified `GenericLocalSourceAdapter`**

- `Sources/CaptureEngine/ProcessOpenFileInspector.swift`:
  - Import `CoreModel`; add `func openDocumentFilePaths(pid: pid_t) -> [String]` to `ProcessOpenFileInspecting` with default extension returning `openPDFFilePaths(pid:)`.
  - Implement `openDocumentFilePaths(pid:)` and `filterCandidateDocumentPaths(_:allowedExtensions:)` per Spec §4.5 (strict path/dir/extension exclusions while allowing `~/Library/Mobile Documents/`).
  - Keep `filterCandidatePDFPaths(_:)` forwarding to `filterCandidateDocumentPaths(_:allowedExtensions: ["pdf"])` and `openPDFFilePaths(pid:)` filtering to `.pdf`.
- `Sources/CaptureEngine/PDFAndGenericAdapters.swift`:
  - Implement `GenericLocalSourceAdapter` per Spec §4.6:
    - Clean window title via `cleanWindowTitleOptional(rawWindowTitle, strippingAppNames: [app.name])`.
    - L1: `ax.focusedWindowDocumentPath(pid: app.pid)` (trimmed non-empty).
    - L2: explicit window-title path (strip optional trailing `" •"`, require leading `/` or `~/`, expand tilde + standardize, reject system/cache prefixes, validate via injected `isExistingRegularFile`).
    - L3: `openFileInspector.openDocumentFilePaths(pid: app.pid)` matched via `matchOpenDocumentPath(candidates:cleanedWindowTitle:)` (generic stem extraction via `(fileName as NSString).deletingPathExtension` instead of hardcoded `.pdf`, plus Tier 1/2/3 rules).
    - Kind classification: `filePath` ending in `.pdf` → `.pdf`; non-PDF `filePath` → `.app`; `filePath == nil` and `legacyPDFReaderBundleIDs.contains(app.bundleID)` → `.pdf`; else `.app`.
    - Title fallback: `cleanedWindowTitle ?? nonEmptyBasename(filePath) ?? app.name`.
  - Remove duplicated resolution logic from `PDFReaderAdapter` / `GenericWindowAdapter` (keep thin forwarding or remove cleanly after migrating tests in `SourceResolverTests.swift`).
- `Sources/CaptureEngine/SourceResolver.swift`:
  - Wire `GenericLocalSourceAdapter(openFileInspector: openFileInspector)` as both the terminal adapter and `fallback`.

- [ ] **Step 4: Run `CaptureEngineTests` and `CaptureCoordinatorTests` to verify GREEN**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "CaptureEngineTests|CaptureCoordinatorTests" -Xswiftc -strict-concurrency=complete`
Expected: PASS with 0 compiler warnings in project targets.

- [ ] **Step 5: Commit Task 3**

```bash
git add Sources/CaptureEngine/ProcessOpenFileInspector.swift Sources/CaptureEngine/PDFAndGenericAdapters.swift Sources/CaptureEngine/SourceResolver.swift Tests/CaptureEngineTests/SourceResolverTests.swift
git commit -m "feat(capture): generalize open-file inspection and unify local document source resolution"
```

---

### Task 4: `Storage` — Generalized Local File Bookmark Tracking, Move Auto-Merge & Metadata Sync

**Files:**
- Modify: `Sources/Storage/SQLiteHighlightRepository.swift:18-105, 488-655, 1025-1155`
- Test: `Tests/StorageTests/StorageLocalFileTrackingTests.swift`

**Interfaces:**
- Consumes: `CoreModel.URLNormalizer.canonicalKey` (Task 1), existing `Storage.LocalFileTracking` / `LiveLocalFileTracker`
- Produces: Unchanged `HighlightRepository` protocol signatures, now honoring bookmark creation, move/rename self-heal, cross-editor re-capture unification, duplicate checking, metadata path edit/clear sync, and manual relocation for **all** `kind != .web` sources with local `filePath` / `fileBookmark`.

- [ ] **Step 1: Write failing tests in `Tests/StorageTests/StorageLocalFileTrackingTests.swift`**

Add tests using real temporary files (`FileManager.default.temporaryDirectory`) covering:
1. `nonPDFFileCaptureCreatesBookmarkAndSelfHealsOnMoveAndRename`:
   - Save a `.txt` highlight (`kind: .app`, `appName: "Sublime Text"`, `filePath: origURL.path`, `canonicalKey: "file:\(origURL.path)"`, `title: "My Notes"`).
   - Assert stored `source.fileBookmark != nil`.
   - Move & rename the `.txt` file to another temp subfolder (`movedURL`).
   - Call `resolveLocalFile(sourceID:)` → returns `.relocated(oldPath: ..., newPath: ...)` where `isSameFile(newPath, movedURL.path)` is `true`; fetched source has updated `filePath`, `canonicalKey == "file:\(newPath)"`, refreshed `fileBookmark`, and **unchanged `title == "My Notes"`**.
2. **Review Focus #5 (`crossEditorNonPDFMoveReCaptureUnifiesAndDeduplicates`)**:
   - Capture quote `"Q1"` from `guide.md` in MacDown 3000 (`kind: .app`, `appBundleID: "app.macdown.macdown3000"`, `title: "Design Guide"`).
   - Move & rename `guide.md` to `subdir/architecture.md`.
   - Verify `hasDuplicateHighlight` with a new `CapturedSource` from Sublime Text (`appBundleID: "com.sublimetext.4"`, `filePath: movedPath`, `canonicalKey: "file:\(movedPath)"`) for quote `"Q1"` returns **`true`**!
   - Capture a new quote `"Q2"` from Sublime Text at `movedPath` → assert it merges into the **same** `source.id` (total sources == 1, highlights == 2, `title` remains `"Design Guide"`, `filePath` and `canonicalKey` updated to `movedPath`).
3. `nonPDFAtomicReplaceRefreshesBookmarkAndDeleteReportsMissing`:
   - Replace `.tex` file atomically at same path (new inode) → `resolveLocalFile` returns `.available` and silently refreshes `fileBookmark` without changing `updatedAt`.
   - Delete `.tex` file → `resolveLocalFile` returns `.missing(lastKnownPath:)` while highlights remain intact.
4. `nonPDFManualRelocateAndMetadataEditAndClearPath`:
   - `relocateSourceFile(id:newPath:)` on a `.md` `.app` source updates `filePath`, `fileBookmark`, `canonicalKey == "file:<newPath>"`, preserving `title`; colliding with another `.app` source's `file:` key throws `StorageError.duplicateSourceCanonicalKey`.
   - `updateSourceMetadata` on an `.app` source changing `filePath` to a new `.txt` path updates `file_bookmark` and `canonical_key`; clearing `filePath` to `nil` clears `file_bookmark` and falls back `canonical_key` to `"app:<bundleID>:<title>"` (preserving old key on collision).

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter StorageLocalFileTrackingTests -Xswiftc -strict-concurrency=complete`
Expected: FAIL (currently `kind == .pdf` gates prevent `.app` sources from creating bookmarks, auto-merging on move, deduplicating across moves, or syncing metadata `file_bookmark` / `canonical_key`).

- [ ] **Step 3: Generalize `SQLiteHighlightRepository.swift` per Spec §5**

In `Sources/Storage/SQLiteHighlightRepository.swift`:
- `hasDuplicateHighlight(for:quote:)`: change `source.kind == .pdf` → `source.kind != .web` and SQL `WHERE kind = 'pdf' AND file_bookmark IS NOT NULL` → `WHERE kind != 'web' AND file_bookmark IS NOT NULL`.
- `updateSourceMetadata(id:title:url:filePath:)`: change `if existing.kind == .pdf` → `if existing.kind != .web` and compute `URLNormalizer.canonicalKey(kind: existing.kind, ...)` (instead of hardcoded `.pdf`) for both non-nil and nil fallback keys.
- `resolveLocalFile(sourceID:)`: change `if source.kind == .pdf` → `if source.kind != .web` in the `.available` bookmark refresh branch.
- `upsertSource(db:from:timestamp:)`:
  - Step 1 (exact `canonical_key` hit): `if existing.kind != .web` for lazy bookmark creation;
  - Step 2 (bookmark move/rename unification): `if captured.kind != .web` and SQL `WHERE kind != 'web' AND file_bookmark IS NOT NULL ORDER BY updated_at DESC`;
  - Step 3 (new source): `if captured.kind != .web` for initial bookmark creation.

- [ ] **Step 4: Run all `StorageTests` to verify GREEN**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter StorageTests -Xswiftc -strict-concurrency=complete`
Expected: PASS with 0 compiler warnings in project targets.

- [ ] **Step 5: Commit Task 4**

```bash
git add Sources/Storage/SQLiteHighlightRepository.swift Tests/StorageTests/StorageLocalFileTrackingTests.swift
git commit -m "feat(storage): generalize local file bookmark tracking and move unification to all non-web sources"
```

---

### Task 5: `AppLocalization` & `JustHighlightsUI` — Unified Three-Category Icons, Uppercase Format Labels & Generic File Relocation Panel

**Files:**
- Modify: `Sources/AppLocalization/L10n.swift:1300-1320`
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Modify: `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift:75-90, 1015-1031`
- Modify: `Sources/JustHighlightsUI/Views/HighlightInspectorView.swift:665-875`
- Modify: `Sources/JustHighlightsUI/Views/SidebarView.swift:808-825, 1230-1248`
- Modify: `Sources/JustHighlightsUI/Views/MainWindowView.swift:305-320, 860-875`
- Modify: `Sources/JustHighlightsUI/Views/HighlightListView.swift:528-545`
- Modify: `Sources/JustHighlightsUI/Views/BoardGridView.swift:294-308`
- Modify: `Sources/JustHighlightsUI/Views/QuickEditHighlightSheet.swift:98-112`
- Modify: `Sources/JustHighlightsUI/Panels/ToastPanelController.swift:8-20, 90-115, 300-390`
- Modify: `Sources/JustHighlightsUI/Panels/QuickNotePanelController.swift:110-150, 755-775`
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift`
- Test: `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`
- Test: `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift`
- Test: `Tests/JustHighlightsUITests/PDFFileTrackingUITests.swift`

**Interfaces:**
- Consumes: `CoreModel.SourceDisplayCategory`, `Source.displayCategory`, `Source.displayAppName`, `CapturedSource.displayCategory` (Task 1); generalized `SQLiteHighlightRepository` (Task 4)
- Produces:
  - `L10n.Panels.chooseLocalFileTitle(language: ResolvedLanguage? = nil) -> String`
  - `SourceDisplayCategory.symbolName: String` (`"globe"` / `"doc.text"` / `"app"`)
  - `Source.displaySymbolName: String`, `CapturedSource.displaySymbolName: String`
  - `LibraryFilePanels.chooseLocalFile(initialPath: String?, restrictToPDF: Bool) -> URL?` (keeping `choosePDFFile` forwarding if referenced)
  - `ToastSavedView` and `QuickNoteDraft` carrying `sourceDisplayCategory: SourceDisplayCategory` and rendering `sourceDisplayCategory.symbolName`

- [ ] **Step 1: Write failing tests in `AppLocalizationTests.swift`, `FloatingPanelsRedesignTests.swift`, and `PDFFileTrackingUITests.swift`**

Add / update tests covering:
1. `AppLocalizationTests`: assert `L10n.Panels.chooseLocalFileTitle(language: .en) == "Choose Local File"`, `.zhHans == "选择本地文件"`, `.zhHant == "選擇本機檔案"`.
2. `FloatingPanelsRedesignTests`:
   - Assert `SourceDisplayCategory.web.symbolName == "globe"`, `.document.symbolName == "doc.text"`, `.app.symbolName == "app"`;
   - Assert a `CapturedPayload` / `HighlightDetail` for Sublime Text `.txt` (`kind: .app`, `filePath: "/Users/u/sample3.txt"`) yields `QuickNoteDraft.sourceDisplayCategory == .document` (`symbolName == "doc.text"`); Readest without path yields `.app` (`symbolName == "app"`); web yields `.web` (`symbolName == "globe"`).
3. `PDFFileTrackingUITests`:
   - Verify `Source.displaySymbolName` and `Source.displayAppName` across web, PDF, `.txt`, `.md`, `.epub`, `.tex`, and pure app (Readest / Obsidian / Books) sources;
   - Verify `LibraryViewModel` tracks `.missing` → `relocateSourceFile` → `.available` lifecycle and `openLocalFile` / `revealLocalFileInFinder` auto-heal for a non-PDF `.md` / `.txt` `.app` source;
   - Verify `LibraryFilePanels.allowedContentTypes(restrictToPDF: true) == [.pdf]` and `LibraryFilePanels.allowedContentTypes(restrictToPDF: false).isEmpty` (extract a small pure helper on `LibraryFilePanels` so panel filter configuration is unit-testable without blocking on `NSOpenPanel.runModal()`).

- [ ] **Step 2: Run targeted tests to verify RED**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter "AppLocalizationTests|FloatingPanelsRedesignTests|PDFFileTrackingUITests" -Xswiftc -strict-concurrency=complete`
Expected: FAIL (missing `chooseLocalFileTitle`, `SourceDisplayCategory.symbolName`, `displaySymbolName`, `QuickNoteDraft.sourceDisplayCategory`, `LibraryFilePanels.allowedContentTypes`).

- [ ] **Step 3: Implement localization keys, unified icon/label adoption, and generic file relocation panel**

- `Sources/AppLocalization/L10n.swift` & `Resources/{en,zh-Hans,zh-Hant}.lproj/Localizable.strings`: add `panels.choose_local_file.title` and `L10n.Panels.chooseLocalFileTitle(language:)`.
- `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift`:
  - Add `SourceDisplayCategory.symbolName`, `Source.displaySymbolName`, `CapturedSource.displaySymbolName` (keep `SourceKind.sidebarSymbolName` intact for any existing layout test helper compatibility).
  - Add `LibraryFilePanels.allowedContentTypes(restrictToPDF:)` and `LibraryFilePanels.chooseLocalFile(initialPath:restrictToPDF:)` (have `choosePDFFile(initialPath:)` forward to `chooseLocalFile(initialPath: initialPath, restrictToPDF: true)`).
- Switch all icon call sites to `displaySymbolName`:
  - `HighlightInspectorView.swift` (source card icon + relocate button calling `LibraryFilePanels.chooseLocalFile(initialPath: lastKnownPath, restrictToPDF: source.kind == .pdf)`).
  - `SidebarView.swift`, `MainWindowView.swift`, `HighlightListView.swift`, `BoardGridView.swift`, `QuickEditHighlightSheet.swift`.
- `ToastPanelController.swift` & `QuickNotePanelController.swift`:
  - Update `ToastSavedView` and `QuickNoteDraft` to store `sourceDisplayCategory: SourceDisplayCategory` (derived from `detail.source.displayCategory` / `payload.source.displayCategory`) and render `Image(systemName: sourceDisplayCategory.symbolName)`. Preserve all recent invariants from `v1.15.1–v1.17.0` (borderless `QuickNotePanel`, no header close button or timestamp in `QuickNotePanel` / `QuickEditHighlightSheet`, optional `ToastSavedView.shortcutText: String?` and dynamic shortcut bindings). Update existing `ToastSavedView(...)` initializer call sites in `ToastPanelController.swift`, `Tests/JustHighlightsUITests/FloatingPanelsRedesignTests.swift`, and `Tests/JustHighlightsUITests/DynamicPanelShortcutsTests.swift` accordingly.

- [ ] **Step 4: Run full test suite and bundle verification**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test -Xswiftc -strict-concurrency=complete`
Expected: ALL tests across ALL targets (`CoreModelTests`, `CaptureEngineTests`, `CaptureCoordinatorTests`, `StorageTests`, `AppLocalizationTests`, `JustHighlightsUITests`) PASS with 0 warnings in project targets.

Run: `./scripts/bundle-app.sh`
Expected: Exits 0 and outputs `==> Bundle ready: .../build/JustHighlights.app`.

- [ ] **Step 5: Commit Task 5**

```bash
git add Sources/AppLocalization Sources/JustHighlightsUI Tests/AppLocalizationTests Tests/JustHighlightsUITests
git commit -m "feat(ui): unify source category icons, uppercase document format labels, and generic local file relocation"
```
