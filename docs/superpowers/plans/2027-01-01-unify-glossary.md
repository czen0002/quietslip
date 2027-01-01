# Unify Application Glossary Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Unify all user-facing terminology across tri-lingual localization files (`en`, `zh-Hans`, `zh-Hant`), macOS permission descriptions, documentation, and tests to strictly match `GLOSSARY.md`, without renaming internal Swift types or SQLite schema.

**Architecture:** All user-facing copy in Quietslip flows through `AppLocalization`'s three `Localizable.strings` tables, `AppSupport/Info.plist` + `InfoPlist.strings`, and `README.md`. We update the localization tables first and lock them down with an automated glossary-compliance test suite in `AppLocalizationTests`, then update downstream `StorageTests` / `QuietslipUITests` string assertions, and finally unify bundle metadata (`Info.plist` / `InfoPlist.strings`) and `README.md` with full `swift test` and `./scripts/bundle-app.sh` verification.

**Tech Stack:** Swift 5.10+, Swift Testing (`Testing` framework), SwiftPM (`AppLocalization`, `Storage`, `QuietslipUI`), macOS `.lproj` `.strings` bundles, `scripts/bundle-app.sh`.

**Spec:** [GLOSSARY.md](../../../GLOSSARY.md)

## Global Constraints

- Follow [GLOSSARY.md](../../../GLOSSARY.md) verbatim across all three locales (`en`, `zh-Hans`, `zh-Hant`):
  - **Slip**: `Slip` / `摘录` / `摘錄` (avoid `Highlight`, `excerpt`, `card`, `高亮`, `卡片` — including in Board View).
  - **Quote**: `Quote` / `原文` / `原文` (avoid `Captured Passage`, `text`, `body text`, `捕获摘录`, `擷取摘錄`, `正文`, `內文`).
  - **Note**: `Note` / `批注` / `批註` (avoid `Annotation`, `comment`, `笔记`, `筆記`).
  - **Noted / Unnoted**: `Noted` & `Unnoted` / `已批注` & `未批注` / `已批註` & `未批註` (avoid `Annotated`, `Unannotated`).
  - **Source**: `Source` / `来源` / `來源` (avoid `source group`, `document source`, `来源分组`, `來源分組`, `文档来源`, `文件來源`).
  - **Tag**: `Tag` / `标签` / `標籤`.
  - **Capture**: `Capture` / `捕获` / `擷取` (avoid `grab`, `clip`, `抓取`, `试抓`, `試抓`).
  - **Quick Save**: `Quick Save` / `静默快存` / `靜默快存` (avoid `silent save`, `静默保存`, `靜默儲存`).
  - **Capture with Note**: `Capture with Note` / `捕获并批注` / `擷取並批註` (avoid `capture with a note`, `捕获并添加批注`, `擷取並新增批註`).
  - **Quietslip**: Display brand headers (`app.display_name`, `onboarding.window_title`) keep localized `静摘` / `靜摘`; operational, menu, and system-facing copy keeps `Quietslip`.
  - **Library**: `Library` / `资料库` / `資料庫` — content collection and storage path only (`sidebar.section.library`, `settings.storage.path_label`).
  - **Main Window**: `Main Window` / `主窗口` / `主視窗` — all window-opening and jump-to-slip actions (`app.open_main_window`, `menubar.action.open_main_window`, `settings.shortcut.open_main_window*`, `settings.shortcut.quick_save_and_view*`, `quick_note.action.save_and_view_help`, `toast.saved.open_help`).
  - **List View** / **Board View**: `List View` & `Board View` / `列表视图` & `看板视图` / `列表檢視` & `看板檢視` (avoid `List Mode`, `Focus Board`, `Focus Board mode`, `列表模式`, `聚焦看板`, `聚焦看板模式`).
  - **Sidebar** / **Inspector**: `Sidebar` & `Inspector` / `侧边栏` & `详情栏` / `側邊欄` & `詳情欄` (avoid `边栏`, `邊欄`, `右侧详情栏`, `右側詳情欄`).
  - **Settings**: `Settings` / `设置` / `設定` (avoid `Preferences`, `偏好设置`, `偏好設定`).
  - **Toast**: `Toast` / `轻提示` / `輕提示` (avoid `Notification`, `通知`, and untranslated `Toast` in Chinese copy).
- **Strict scope boundary**: Do **NOT** rename internal Swift symbols (`Highlight`, `L10n` method names, localization keys in `.strings`, `AnnotationScope`, etc.) and do **NOT** modify SQLite tables, columns, or migrations.
- **Format specifier & key parity**: All three `Localizable.strings` files must retain identical key sets and identical `printf`/positional format specifiers (`%@`, `%d`, `%1$@`, `%2$d`, etc.).
- **CLT SDK compatibility**: If `swift test` fails due to missing SwiftUI in CLT default SDK, run with `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test`.

## Review Focus

1. **Pluralization & positional formatters in `en` / `zh-Hans` / `zh-Hant`**: Replacing `highlight`/`highlights` with `slip`/`slips` and `card`/`cards` with `slip`/`slips` across `_one`/`_other` and `%1$@`/`%2$d` keys must preserve exact singular/plural grammar and positional indices (pinned in Task 1's `AppLocalizationTests`).
2. **Chinese measure words (`条` vs `則`) and natural phrasing**: `zh-Hans` uses `条` (`%d 条摘录`, `这条摘录`) and `zh-Hant` uses `則` (`%d 則摘錄`, `這則摘錄`); avoid unnatural mechanical replacements such as `左侧侧边栏` or `试捕` (pinned in Task 1's spot checks and compliance guard).
3. **Subtle English verb/noun leaks**: Avoid leaving lowercase `highlight` (e.g., `"passages you highlight"` in onboarding sample passage), `annotation filter` in filtered empty state, `text` in `"Copy Text"` / `"copy text"` / `"edit its text"`, or `Preferences` in Settings subtitle (pinned in Task 1's automated glossary compliance guard across all keys).
4. **Layout & truncation safety with updated copy**: Changing `Annotated` → `Noted`, `Unannotated` → `Unnoted`, `All Highlights` → `All Slips`, `Copy Text` → `Copy Quote`, `Captured Passage` → `Quote`, `Open Library` → `Open Main Window` must not break chip intrinsic widths, inspector layout tests, or titlebar alignment tests (verified in Task 2 via full `swift test`).
5. **macOS `Info.plist` vs `InfoPlist.strings` parity**: `AppSupport/Info.plist` fallback `NSAppleEventsUsageDescription` and all three `AppSupport/Localizations/*.lproj/InfoPlist.strings` must use `slips` / `摘录` / `摘錄` while keeping `CFBundleDisplayName` and `CFBundleName` untouched as `Quietslip` (pinned in Task 3's `BundlePackagingTests` and `./scripts/bundle-app.sh`).

---

### Task 1: Unify Tri-Lingual `Localizable.strings` and Add Automated Glossary Compliance Guard

**Files:**
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift`

**Interfaces:**
- Consumes: Existing `L10n` keys and helper signatures in `Sources/AppLocalization/L10n.swift` (unchanged).
- Produces: Glossary-compliant localized strings for all keys across `en`, `zh-Hans`, `zh-Hant`, plus an automated `glossaryComplianceAcrossAllLocalizationTables` test in `AppLocalizationTests.swift` guarding against term regressions.

- [ ] **Step 1: Update `AppLocalizationTests.swift` spot checks and add the automated glossary compliance test (RED)**

Update the existing literal string assertions in `Tests/AppLocalizationTests/AppLocalizationTests.swift` to match the canonical terms from `GLOSSARY.md` (`Slip`/`摘录`/`摘錄`, `Quote`/`原文`, `Note`/`批注`/`批註`, `Noted`/`Unnoted`, `Open Main Window`/`打开主窗口`/`開啟主視窗`, `List View`/`Board View`, `Settings`/`设置`/`設定`, `Inspector`/`详情栏`/`詳情欄`, `Toast`/`轻提示`/`輕提示`, `Capture`/`捕获`/`擷取`, `Quick Save`/`静默快存`, `Capture with Note`/`捕获并批注`/`擷取並批註`).

Add a new `@Test("All localization tables comply with GLOSSARY.md terminology rules")` test (`allLocalizationTablesComplyWithGlossary`) that iterates every `(key, value)` in `en`, `zh-Hans`, and `zh-Hant` and asserts:
- In `en`:
  - No case-insensitive occurrence of `"highlight"`, `"annotation"`, `"annotated"`, `"unannotated"`, `"focus board"`, `"captured passage"`, `"preferences"`, `"open library"`, `"list mode"`, `"copy text"`, `"view in library"`, `"in library"`, `"quick save"` mismatch (`"quick save"` allowed, `"silent save"` forbidden), `"capture with a note"`, or standalone word `"card"` / `"cards"` (regex `\bcards?\b`).
  - Specific canonical checks:
    - `main_window.search.placeholder` == `"Search slips, #tags…"`
    - `inspector.section.quote` == `"Quote"`
    - `inspector.section.note` == `"Note"`
    - `inspector.action.copy_text` == `"Copy Quote"`
    - `highlight_list.menu.copy_text` == `"Copy Quote"`
    - `menubar.recent.click_to_copy` == `"Click to copy quote"`
    - `sidebar.all_highlights` == `"All Slips"`
    - `sidebar.annotated` == `"Noted"`
    - `sidebar.unannotated` == `"Unnoted"`
    - `menubar.action.open_main_window` == `"Open Main Window"`
    - `settings.shortcut.quick_save_and_view` == `"Save & View in Main Window"`
    - `settings.header.subtitle` == `"Quietslip · Settings"`
    - `app.menu.toggle_board_mode` == `"Toggle Board View"`
    - `board.card_count_one` == `"%d slip"` and `board.card_count_other` == `"%d slips"`
    - `board.empty.return_to_list` == `"Return to List View"`
    - `toast.saved.title` == `"Slip Saved"`
- In `zh-Hans`:
  - No occurrence of `"高亮"`, `"聚焦看板"`, `"偏好设置"`, `"捕获摘录"`, `"试抓"`, `"抓取"`, `"正文"`, `"卡片"`, `"列表模式"`, `"右侧详情栏"`, `"资料库边栏"`, `"资料库主窗口"`, `"打开资料库"`, `"在资料库查看"`, `"来源分组"`, `"文档来源"`, `"静默保存"`, `"捕获并添加批注"`, `"Toast"`, `"笔记"`.
  - Specific canonical checks:
    - `app.display_name` == `"静摘"`, `onboarding.window_title` == `"欢迎使用静摘"`, `menubar.action.quit` == `"退出 Quietslip"`
    - `settings.header.title` == `"设置"`, `settings.header.subtitle` == `"Quietslip · 设置"`, `menubar.action.settings` == `"设置"`
    - `sidebar.section.library` == `"资料库"`, `settings.storage.path_label` == `"SQLite 资料库路径"`
    - `menubar.action.open_main_window` == `"打开主窗口"`, `settings.shortcut.quick_save_and_view` == `"保存并在主窗口查看"`
    - `inspector.section.quote` == `"原文"`, `inspector.action.copy_text` == `"复制原文"`, `highlight_list.menu.copy_text` == `"复制原文"`, `menubar.recent.click_to_copy` == `"点击复制原文"`
    - `main_window.inspector.hide_help` == `"隐藏详情栏"`, `main_window.inspector.show_help` == `"显示详情栏"`
    - `board.card_count_one` == `"%d 条摘录"`, `board.empty.return_to_list` == `"返回列表视图"`
    - `onboarding.shortcuts.quick_save_description` contains `"轻提示"`
    - `onboarding.practice.captured_badge` == `"捕获成功"`
- In `zh-Hant`:
  - No occurrence of `"高亮"`, `"聚焦看板"`, `"偏好設定"`, `"擷取摘錄"`, `"試抓"`, `"抓取"`, `"內文"`, `"卡片"`, `"列表模式"`, `"右側詳情欄"`, `"資料庫邊欄"`, `"資料庫主視窗"`, `"開啟資料庫"`, `"在資料庫檢視"`, `"來源分組"`, `"文件來源"`, `"靜默儲存"`, `"擷取並新增批註"`, `"Toast"`, `"通知"`, `"筆記"`.
  - Specific canonical checks mirroring `zh-Hans` in Traditional Chinese (`靜摘`, `設定`, `資料庫`, `主視窗`, `原文`, `複製原文`, `詳情欄`, `則摘錄`, `返回列表檢視`, `輕提示`, `擷取成功`).

- [ ] **Step 2: Run `AppLocalizationTests` to verify the new assertions fail (RED)**

Run: `swift test --filter AppLocalizationTests`
Expected: FAIL on the updated terminology spot checks and `allLocalizationTablesComplyWithGlossary`.

- [ ] **Step 3: Update all three `Localizable.strings` files to match `GLOSSARY.md` (GREEN)**

Update every affected value (keeping all keys and format specifiers intact) across:
- `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`

Key copy specifications to pin unambiguously:
- **Comments/section headers** in `.strings` files may also be updated to match the glossary for readability (`/* 摘录列表 */`, `/* 看板视图 */`, `/* 详情栏 */`, `/* 轻提示 */`, `/* 设置 */`, etc.).
- **Settings & shortcuts**:
  - `settings.header.title`: `"Settings"` / `"设置"` / `"設定"`
  - `settings.header.subtitle`: `"Quietslip · Settings"` / `"Quietslip · 设置"` / `"Quietslip · 設定"`
  - `settings.shortcut.open_main_window_description`: `"Bring the Quietslip main window to front"` / `"呼出并聚焦 Quietslip 主窗口"` / `"喚出並聚焦 Quietslip 主視窗"`
  - `settings.shortcut.toggle_sidebar_description`: `"Show or hide the sidebar"` / `"显示或隐藏侧边栏"` / `"顯示或隱藏側邊欄"`
  - `settings.shortcut.toggle_board_mode`: `"Toggle Board View"` / `"切换看板视图"` / `"切換看板檢視"`
  - `settings.shortcut.toggle_board_mode_description`: `"Switch between List View and Board View"` / `"在列表视图与看板视图之间切换"` / `"在列表檢視與看板檢視之間切換"`
  - `settings.shortcut.focus_search`: `"Search Slips"` / `"搜索摘录"` / `"搜尋摘錄"`
  - `settings.shortcut.quick_save_and_view`: `"Save & View in Main Window"` / `"保存并在主窗口查看"` / `"儲存並在主視窗檢視"`
  - `settings.shortcut.quick_save_and_view_description`: `"Save in Quick Note and jump to the slip in the main window"` / `"保存快捷批注并跳转到主窗口查看该摘录"` / `"儲存快速批註並跳轉至主視窗檢視此摘錄"`
  - `app.menu.toggle_board_mode`: `"Toggle Board View"` / `"切换看板视图"` / `"切換看板檢視"`
  - `app.menu.search_highlights`: `"Search Slips…"` / `"搜索摘录…"` / `"搜尋摘錄…"`
- **Onboarding**:
  - `onboarding.subtitle`: `"Set up in two steps to capture slips and notes seamlessly from any app."` / `"两步完成配置，在任意应用中无感捕获摘录与批注。"` / `"兩步驟完成設定，在任意應用程式中無感擷取摘錄與批註。"`
  - `onboarding.step.shortcuts_and_practice`: `"2. Shortcuts & Practice"` / `"2. 快捷键与捕获体验"` / `"2. 快速鍵與擷取體驗"`
  - `onboarding.accessibility.description`: `"Quietslip needs Accessibility permission to read your selected text and detect its source. Everything stays local on your Mac and is never uploaded."` / `"Quietslip 需要辅助功能权限以读取当前应用的选中文本与来源。本应用纯本地运行，绝不上传任何文本数据。"` / `"Quietslip 需要輔助使用權限以讀取目前應用程式的選取文字與來源。本應用程式純本機執行，絕不上傳任何文字資料。"`
  - `onboarding.accessibility.automation_tip`: `en` unchanged; `zh-Hans`: `"提示：从浏览器捕获网页 URL 时，macOS 会在首次捕获时按需询问自动化权限，无需在此提前配置。"`; `zh-Hant`: `"提示：從瀏覽器擷取網頁 URL 時，macOS 會在首次擷取時按需詢問自動化權限，無需在此提前設定。"`
  - `onboarding.shortcuts.title`: `"Confirm Shortcuts & Try Capturing"` / `"确认全局快捷键并体验捕获"` / `"確認全域快速鍵並體驗擷取"`
  - `onboarding.shortcuts.quick_save_description`: `"Save immediately with a non-intrusive toast in the top-right corner"` / `"立即保存并在右上角弹出不抢焦点的轻提示"` / `"立即儲存並在右上角彈出不搶焦點的輕提示"`
  - `onboarding.practice.prompt`: `"Sample text (select any text below and press a shortcut to try)"` / `"示例文本（请用鼠标划选其中任意文字并按快捷键体验捕获）"` / `"範例文字（請用滑鼠選取其中任意文字並按快速鍵體驗擷取）"`
  - `onboarding.practice.captured_badge`: `"Captured!"` / `"捕获成功"` / `"擷取成功"`
  - `onboarding.practice.sample_passage*`: replace `highlight` / `高亮` with `save` (verb) + `slip capture` (`en`) / `摘录捕获` (`zh-Hans`) / `摘錄擷取` (`zh-Hant`).
- **Menu Bar**:
  - `menubar.recent.title`: `"Recent Slips"` / `"最近摘录"` / `"最近摘錄"`
  - `menubar.recent.click_to_copy`: `"Click to copy quote"` / `"点击复制原文"` / `"點擊複製原文"`
  - `menubar.recent.empty`: `"No slips yet. Configure a Quick Save shortcut in Settings to capture."` / `"暂无摘录，请在设置中配置静默快存快捷键进行捕获"` / `"尚無摘錄，請在設定中設定靜默快存快速鍵進行擷取"`
  - `menubar.recent.empty_with_shortcut`: `"No slips yet. Select text and press %@ to capture."` / `"暂无摘录，选中文本后按 %@ 捕获"` / `"尚無摘錄，選取文字後按 %@ 擷取"`
  - `menubar.action.open_main_window`: `"Open Main Window"` / `"打开主窗口"` / `"開啟主視窗"`
  - `menubar.action.settings`: `"Settings"` / `"设置"` / `"設定"`
- **Main Window, Sidebar, List, Board, Inspector, Quick Edit, Quick Note, Toast, Notices, Storage Errors, Undo**:
  - Consistently apply all `GLOSSARY.md` terms across every remaining key (`Slip`/`摘录`/`摘錄`, `Quote`/`原文`, `Note`/`批注`/`批註`, `Noted`/`Unnoted`, `List View`/`Board View`, `Inspector`/`详情栏`/`詳情欄`, `Quick Save`/`Capture with Note`, `Main Window`/`主窗口`/`主視窗`, `Settings`/`设置`/`設定`).
  - `highlight_list.empty.description*`:
    - `en`: `"Select text in any app and press %1$@ for Quick Save, or %2$@ for Capture with Note."` / `"Select text in any app and press %@ for Quick Save."` / `"Select text in any app and press %@ for Capture with Note."` / `"Configure a global capture shortcut in Settings, then select text in any app to save slips."`
    - `zh-Hans`: `"在其他应用中选中文本后，按 %1$@ 静默快存，或按 %2$@ 捕获并批注。"` / `"在其他应用中选中文本后，按 %@ 静默快存。"` / `"在其他应用中选中文本后，按 %@ 捕获并批注。"` / `"请在设置中配置全局捕获快捷键，然后在任意应用中选中文本以保存摘录。"`
    - `zh-Hant`: `"在其他應用程式中選取文字後，按 %1$@ 靜默快存，或按 %2$@ 擷取並批註。"` / `"在其他應用程式中選取文字後，按 %@ 靜默快存。"` / `"在其他應用程式中選取文字後，按 %@ 擷取並批註。"` / `"請在設定中設定全域擷取快速鍵，然後在任意應用程式中選取文字以儲存摘錄。"`
  - `inspector.action.go_to_source_help`: `"Jump to this slip's source"` / `"跳转到所属来源"` / `"跳至所屬來源"`

- [ ] **Step 4: Run `AppLocalizationTests` to verify all localization and glossary compliance tests pass (GREEN)**

Run: `swift test --filter AppLocalizationTests`
Expected: PASS (note: `BundlePackagingTests` still tests old `Info.plist` / `InfoPlist.strings` until Task 3, so it remains green here too).

- [ ] **Step 5: Commit Task 1**

```bash
git add Sources/AppLocalization/Resources Tests/AppLocalizationTests/AppLocalizationTests.swift
git commit -m "feat(l10n): unify tri-lingual copy to match GLOSSARY.md"
```

---

### Task 2: Update Downstream Storage & UI Tests and Verify Full `swift test` Suite

**Files:**
- Modify: `Tests/StorageTests/StorageLocalizationTests.swift`
- Modify: `Tests/StorageTests/StorageSearchTests.swift`
- Modify: `Tests/StorageTests/StorageLocalFileTrackingTests.swift`
- Modify: `Tests/QuietslipUITests/AppLocalizationViewTests.swift`
- Modify: `Tests/QuietslipUITests/LibraryViewModelAndBoardTests.swift`
- Modify: `Tests/QuietslipUITests/PDFFileTrackingUITests.swift`
- Modify: `Tests/QuietslipUITests/SageShortcutRecorderTests.swift`
- Check & modify if needed: any other test file in `Tests/` that fails when running full `swift test` due to updated localized copy.

**Interfaces:**
- Consumes: Updated `Localizable.strings` from Task 1 via `L10n` / `StorageError` / SwiftUI views.
- Produces: 100% green `swift test` across all test targets (`AppLocalizationTests`, `CoreModelTests`, `CaptureEngineTests`, `CaptureCoordinatorTests`, `StorageTests`, `QuietslipUITests`).

- [ ] **Step 1: Run full `swift test` to surface every downstream test broken by Task 1's glossary updates (RED)**

Run: `swift test` (with `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` if needed in CLT-only environment)
Expected: FAIL only on outdated literal UI string assertions in `StorageTests` and `QuietslipUITests`.

- [ ] **Step 2: Update affected assertions in `StorageTests` and `QuietslipUITests` (GREEN)**

Update the literal expected strings to match the canonical glossary copy (never relax layout assertions or weaken tests):
- `Tests/StorageTests/StorageLocalizationTests.swift`:
  - `"找不到指定的摘录记录"` / `"找不到指定的摘錄紀錄"` / `"The specified slip could not be found."`
- `Tests/StorageTests/StorageSearchTests.swift`:
  - `"找不到指定的摘录记录"`
- `Tests/StorageTests/StorageLocalFileTrackingTests.swift`:
  - `"该本地文件已对应另一个来源，请在左侧使用「合并到其他来源…」整合摘录"`
- `Tests/QuietslipUITests/AppLocalizationViewTests.swift`:
  - Settings strings: `"设置"` (zh-Hans), `"設定"` (zh-Hant), `"Settings"` (en).
  - Inspector strings: `"复制原文"` / `"複製原文"` / `"Copy Quote"`, `"原文"` / `"原文"` / `"Quote"`, `"批注"` / `"批註"` / `"Note"`, plus negative assertions verifying old strings (`"复制正文"`, `"捕获摘录"`, `"Copy Text"`, `"Captured Passage"`) do not appear.
- `Tests/QuietslipUITests/LibraryViewModelAndBoardTests.swift`:
  - `"仅支持合并同一来源的摘录"`, `"保存摘录失败：找不到指定的摘录记录"`, `"删除摘录失败："`, `"定位摘录失败："`.
- `Tests/QuietslipUITests/PDFFileTrackingUITests.swift`:
  - `duplicateCanonicalKeyNotice = "该本地文件已对应另一个来源，请在左侧使用「合并到其他来源…」整合摘录"`.
- `Tests/QuietslipUITests/SageShortcutRecorderTests.swift`:
  - `AppShortcutAction.toggleBoardMode.localizedTitle(language: .zhHans) == "切换看板视图"`.
- Fix any additional literal string assertion surfaced by Step 1 (if any). Do NOT change internal Swift type names or non-localized fixture text unless it asserts on `L10n` output.

- [ ] **Step 3: Run full `swift test` to verify every test suite passes (GREEN)**

Run: `swift test`
Expected: PASS across all test suites with 0 failures (including `MainWindowLayoutAlignmentTests`, `ListSplitViewAndInspectorLayoutTests`, `BoardAndQuickEditViewTests`, `FloatingPanelsRedesignTests`).

- [ ] **Step 4: Commit Task 2**

```bash
git add Tests/StorageTests Tests/QuietslipUITests
git commit -m "test: align storage and UI test assertions with unified glossary"
```

---

### Task 3: Unify `Info.plist`, `InfoPlist.strings`, `README.md`, and Verify App Bundle

**Files:**
- Modify: `AppSupport/Info.plist`
- Modify: `AppSupport/Localizations/en.lproj/InfoPlist.strings`
- Modify: `AppSupport/Localizations/zh-Hans.lproj/InfoPlist.strings`
- Modify: `AppSupport/Localizations/zh-Hant.lproj/InfoPlist.strings`
- Modify: `Tests/AppLocalizationTests/BundlePackagingTests.swift`
- Modify: `README.md`

**Interfaces:**
- Consumes: Finalized `GLOSSARY.md` rules and green `Localizable.strings` from Tasks 1–2.
- Produces: Glossary-aligned macOS permission descriptions, updated `README.md`, passing `BundlePackagingTests`, and a verified `.app` bundle built by `./scripts/bundle-app.sh`.

- [ ] **Step 1: Update `BundlePackagingTests.swift` expected permission strings (RED)**

Update expected `NSAppleEventsUsageDescription` strings in `Tests/AppLocalizationTests/BundlePackagingTests.swift`:
- `en`: `"Quietslip needs to read the URL and title of your active browser tab to automatically organize your reading slips."`
- `zh-Hans` (and `Info.plist` fallback): `"Quietslip 需要读取浏览器当前标签页的网址和标题，以便自动归类你的阅读摘录。"`
- `zh-Hant`: `"Quietslip 需要讀取瀏覽器目前分頁的網址與標題，以便自動歸類你的閱讀摘錄。"`

Also verify `CFBundleDisplayName` and `CFBundleName` remain `"Quietslip"` and are not overridden in `InfoPlist.strings`.

- [ ] **Step 2: Run `BundlePackagingTests` to verify it fails (RED)**

Run: `swift test --filter BundlePackagingTests`
Expected: FAIL on old `reading highlights` / `阅读高亮` / `閱讀高亮` strings.

- [ ] **Step 3: Update `Info.plist`, `InfoPlist.strings`, and `README.md` (GREEN)**

- Update `NSAppleEventsUsageDescription` in `AppSupport/Info.plist` and `AppSupport/Localizations/{en,zh-Hans,zh-Hant}.lproj/InfoPlist.strings` to the exact values pinned in Step 1.
- Update `README.md` prose to align with `GLOSSARY.md`:
  - Subtitle: `阅读摘录与批注工具` / `capturing reading slips and notes`
  - Features & checklist: replace `高亮` with `摘录`, `笔记` with `批注`, `聚焦看板` with `看板视图`, `卡片` with `摘录`, `Toast` with `轻提示`, `抓取` with `捕获`, `静默保存` with `静默快存`, `Copy Text` / `高亮纯文本` / `高亮正文` with `Copy Quote` / `摘录原文`, `Export MD` with `Export Markdown` / `导出 Markdown`.
  - Keep CLI commands, code signing steps, file paths (`library.sqlite`, `Quietslip.app`), and technical terms (`Accessibility API`, `FTS5`, `Markdown`) intact.

- [ ] **Step 4: Run full `swift test` and `./scripts/bundle-app.sh` verification (GREEN)**

Run:
```bash
swift test && ./scripts/bundle-app.sh
```
Expected: All Swift tests pass with 0 failures and `./scripts/bundle-app.sh` completes cleanly, verifying bundled `InfoPlist.strings` and resource bundles inside `build/Quietslip.app`.

- [ ] **Step 5: Commit Task 3**

```bash
git add AppSupport/Info.plist AppSupport/Localizations Tests/AppLocalizationTests/BundlePackagingTests.swift README.md
git commit -m "docs(l10n): unify InfoPlist permission copy and README with glossary"
```
