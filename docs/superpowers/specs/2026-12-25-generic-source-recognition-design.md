# JustHighlights 通用来源识别与展示映射设计规格

- **日期**：2026-12-25
- **状态**：待评审
- **目标范围**：将 JustHighlights 的来源识别从“少数主流浏览器 + 6 个硬编码 PDF 应用”升级为能力驱动的通用架构（增强版方案 A + Safari A1），补齐任意本地文档路径提取、全本地文件书签追踪与重定位、通用浏览器 LaunchServices + Accessibility 兜底、窗口标题清洗，以及全应用统一的内容载体图标与格式标签映射。

---

## 1. 背景、实测依据与目标

### 1.1 现状痛点

当前代码存在 4 处结构性局限：

1. **本地文档路径被 6 个 PDF 应用白名单锁住**：只有 `PDFReaderAdapter`（Preview、PDF Expert、Skim、Zotero、Adobe Reader、Acrobat Pro）会读取 `AXDocument` 与 `proc_pidinfo`（且只过滤 `.pdf`）；其余应用落入 `GenericWindowAdapter`，`filePath` 恒为 `nil`。
2. **本地文件合并与书签追踪仅限 `.pdf`**：`URLNormalizer.canonicalKey`、`SQLiteHighlightRepository`（书签创建、移动自愈、去重、重定位）与 `LibraryFilePanels.choosePDFFile` 均硬编码门控 `kind == .pdf`。
3. **浏览器覆盖与降级不足**：白名单外浏览器（如 Zen、Orion、Dia）完全无法识别网址；Safari 与 Chromium 拒绝 AppleScript 自动化权限时直接丢弃 `url`；Safari 首次抓取必弹自动化权限框。
4. **标题清洗与展示维度耦合软件名**：仅剥离精确后缀 `- AppName`，未处理前缀应用名、版本号后缀与 Chrome Profile 后缀；本地文档在 UI 中按打开软件名展示而非文档格式。

### 1.2 真机实测依据（2026-12-25，macOS 27.3.1）

设计方案直接基于本机 7 款本地应用 + 4 款浏览器的真实探测数据：

- **本地应用实测**：
  - `Sublime Text`（`.txt`）：`AXDocument = file:///Users/.../sample3.txt`，`proc_pidinfo = 0`（读入内存即关闭 FD）→ 证明 `AXDocument` 是原生编辑器的决定性主通道。
  - `MacDown 3000`（`.md`）：`AXDocument` 与 `proc_pidinfo` 双命中；内部含 `AXWebArea(file://.../.macdown-preview-base)`。
  - `Readest`（`.epub`）：`AXTitle = "Readest - 血月"`，`AXDocument = nil`，`AXWebArea = tauri://localhost/reader?ids=...`，无 `.epub` FD → 客观边界为“应用名 + 清洗后书名”。
  - `Obsidian`（`.md`）：`AXTitle = "... - my-wiki - Obsidian 1.16.2"`，`AXDocument = ""`，无 `.md` FD → 客观边界为“应用名 + 去版本号后缀标题”。
  - `IntelliJ IDEA` / `Books`：`AXDocument = nil`，无单文件 FD → 优雅降级为应用名 + 窗口标题。
  - `Antigravity`：内部含 `AXWebArea(http://127.0.0.1:60614/...)` → 证明不可仅凭 `AXWebArea` 判为浏览器。
- **浏览器纯 AX 实验（方案 B 对比）实测**：
  - `Safari`：5/5 命中 `focused-webarea`，耗时 0.26–12.53ms（中位 0.44ms），URL 完整、标题干净 → 支持 **Safari A1（AX 优先零弹窗，AppleScript 兜底）**。
  - `Firefox`：4/4 命中 `focused-webarea`，耗时 0.39–1.99ms，URL 完整、标题干净。
  - `Google Chrome`：3/3 命中 `bfs-urlbar`（4.37–14.14ms，证实 Chromium 惰性无障碍树未暴露 `AXWebArea`），窗口标题带 `- Google Chrome – czen0002` → 证实 Chromium 仍需 AppleScript 优先，AX 仅作拒权兜底 + 清洗 Profile 后缀。
  - `Opera`：0/4 命中（`none`，URL 全部丢失）→ 证实不可放弃 AppleScript。
  - `LaunchServices`（`https://example.com`）：准确返回本机 Safari / Firefox / Opera / Chrome，另包含浏览器选择器 `Velja` → 证实 `GenericBrowserAdapter` 需校验实际提取到 `http/https` URL 才拦截，避免误判非浏览器工具窗口。

### 1.3 核心目标

- **通用本地文档识别**：所有原生/规范 macOS 应用（不限软件名与扩展名）自动获取本地文档路径、`file:` 合并键、书签追踪、缺失提示与通用文件重定位。
- **PDF 断行清洗边界清晰**：任意应用只要识别出 `.pdf` 路径即自动归为 `.pdf` 并启用 PDF 断行清洗；`.txt` / `.tex` / `.md` / `.epub` 等非 PDF 文件保持 `.app`，绝不误做 PDF 断行清洗。
- **增强型浏览器管线**：Safari 零弹窗优先（A1）；Chromium/Opera AppleScript 优先 + 拒权自动降级 AX；Firefox 及 LaunchServices 发现的任意其他浏览器零弹窗走通用 AX。
- **全应用统一内容载体展示**：图标保留 `globe` / `doc.text` / `app` 三类；网页统一 `Web Browser` + `globe`；常用文本/文档文件统一大写格式名（`PDF`、`TXT`、`EPUB`、`MD`、`TEX` 等）+ `doc.text`；其余纯应用显示实际应用名 + `app`。
- **零数据库迁移**：保持 `SourceKind` 为 `.web` / `.pdf` / `.app` 三种，沿用现有 `v2_source_file_bookmark` 表结构，向后完全兼容。

---

## 2. 架构总览与模块边界

维持既有 5 层单向依赖：`CoreModel` ← `CaptureEngine` / `Storage` ← `CaptureCoordinator` ← `JustHighlightsUI`。

- **`CoreModel`**：
  - 新增 `LocalDocumentFormat`（常用文本/文档扩展名集合与大写格式标签映射）；
  - 新增 `SourceDisplayCategory`（`.web` / `.document` / `.app`）；
  - `Source` 与 `CapturedSource` 提供统一的 `displayCategory`、`displayAppName`、`localDocumentFormatLabel`；
  - `URLNormalizer.canonicalKey` 对 `.app` 且带有效 `filePath` 的来源同样生成 `file:<standardizedPath>`。
- **`CaptureEngine`**：
  - `AccessibilityClient` 扩展 `BrowserAXPageInfo` 与 `browserAXPageInfo(pid:)`（支持跨浏览器 `focused-webarea` + `bfs-webarea` / `bfs-urlbar`），并在 `LiveAccessibilityClient.focusedWindowDocumentPath(pid:)` 中过滤目录路径；
  - `SourceAdapter` 增加可选匹配入口 `resolveIfApplicable(...) -> CapturedSource?`（默认实现委托给 `resolve(...)`，保持测试与外部实现兼容）；
  - `BrowserAdapters.swift`：新增 `BrowserAppRegistry` / `LiveBrowserAppRegistry`（LaunchServices 发现 + 30 秒缓存），升级 `SafariAdapter`（A1）、`ChromiumAdapter`（AppleScript 优先 + AX 降级）、`FirefoxAdapter`（复用通用 AX），新增 `GenericBrowserAdapter`（有 `http/https` URL 才拦截，否则回退本地适配器）；
  - `ProcessOpenFileInspector.swift`：泛化为支持多文档扩展名（`openDocumentFilePaths(pid:)`），保留旧方法签名作兼容转发；
  - `PDFAndGenericAdapters.swift`：升级窗口标题清洗（支持前缀应用名、版本号后缀、多 Profile 后缀），用统一的 `GenericLocalSourceAdapter` 承载 `AXDocument` → 标题显式路径 → 泛化 `ProcessOpenFileInspector` 三级探测（保留旧类型别名或薄包装仅在必要时兼容，无冗余重复实现）。
- **`Storage`**：
  - `SQLiteHighlightRepository` 解除 `hasDuplicateHighlight`、`upsertSource`、`resolveLocalFile`、`updateSourceMetadata` 中的 `kind == .pdf` 门控，改为基于本地 `filePath` / `fileBookmark` 通用驱动。
- **`JustHighlightsUI` & `AppLocalization`**：
  - 全视图与悬浮面板切换为基于 `SourceDisplayCategory` 的统一三类图标（`globe` / `doc.text` / `app`）；
  - `LibraryFilePanels` 将 `choosePDFFile` 泛化为 `chooseLocalFile(initialPath:restrictToPDF:)`，补齐三语本地化文案；
  - `HighlightInspectorView` 在非 PDF 本地文件缺失重定位时放开文件类型过滤。

---

## 3. `CoreModel` 详细设计

### 3.1 `LocalDocumentFormat` 与 `SourceDisplayCategory`

新增 `Sources/CoreModel/LocalDocumentFormat.swift`（纯 `Foundation`，`Sendable`）：

```swift
public enum SourceDisplayCategory: Equatable, Hashable, Sendable {
    case web
    case document
    case app
}

public enum LocalDocumentFormat {
    /// 常用文本与文档扩展名（小写，不含前导点）到大写展示标签的映射。
    public static let extensionToDisplayLabel: [String: String] = [
        // 电子书与阅读文档
        "pdf": "PDF",
        "epub": "EPUB",
        "mobi": "MOBI",
        "azw3": "AZW3",
        "fb2": "FB2",
        "djvu": "DJVU",
        // 纯文本、标记语言与办公文档
        "txt": "TXT",
        "text": "TXT",
        "md": "MD",
        "markdown": "MD",
        "mkd": "MD",
        "tex": "TEX",
        "latex": "TEX",
        "rtf": "RTF",
        "doc": "DOC",
        "docx": "DOCX",
        "pages": "PAGES",
        "org": "ORG",
        "rst": "RST",
        "adoc": "ADOC",
        "asciidoc": "ADOC",
        "html": "HTML",
        "htm": "HTML",
        "xhtml": "HTML",
        // 结构化文本与数据
        "csv": "CSV",
        "tsv": "TSV",
        "json": "JSON",
        "yaml": "YAML",
        "yml": "YAML",
        "toml": "TOML",
        "xml": "XML",
        // 常见源码文本
        "swift": "SWIFT",
        "py": "PY",
        "js": "JS",
        "jsx": "JSX",
        "ts": "TS",
        "tsx": "TSX",
        "go": "GO",
        "rs": "RS",
        "java": "JAVA",
        "kt": "KT",
        "kts": "KTS",
        "c": "C",
        "cc": "CC",
        "cpp": "CPP",
        "cxx": "CXX",
        "h": "H",
        "hpp": "HPP",
        "m": "M",
        "mm": "MM",
        "rb": "RB",
        "php": "PHP",
        "sh": "SH",
        "zsh": "ZSH",
        "bash": "BASH",
        "sql": "SQL",
        "css": "CSS",
        "scss": "SCSS",
        "less": "LESS",
        "ini": "INI",
        "conf": "CONF",
        "log": "LOG"
    ]

    /// 进程打开文件扫描（proc_pidinfo）的高置信度文档扩展名子集：
    /// 排除 .log / .json / .xml / .sql / .js / .css 等常被应用自身打开的运行期内部文件。
    public static let processInspectableExtensions: Set<String> = [
        "pdf", "epub", "mobi", "azw3", "fb2", "djvu",
        "txt", "text", "md", "markdown", "mkd",
        "tex", "latex", "rtf", "doc", "docx", "pages",
        "org", "rst", "adoc", "asciidoc"
    ]

    public static func normalizedExtension(forFilePath filePath: String?) -> String? {
        guard let raw = filePath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        let ext = (raw as NSString).pathExtension
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return ext.isEmpty ? nil : ext
    }

    public static func displayLabel(forFilePath filePath: String?) -> String? {
        guard let ext = normalizedExtension(forFilePath: filePath) else {
            return nil
        }
        return extensionToDisplayLabel[ext]
    }

    public static func isPDF(filePath: String?) -> Bool {
        normalizedExtension(forFilePath: filePath) == "pdf"
    }
}
```

### 3.2 `Source` 与 `CapturedSource` 统一展示属性

在 `Sources/CoreModel/Models.swift` 中为 `Source` 与 `CapturedSource` 提供一致的计算属性：

- **`localDocumentFormatLabel: String?`**：
  - 若 `kind == .web` → `nil`；
  - 若 `kind == .pdf` → `LocalDocumentFormat.displayLabel(forFilePath: filePath) ?? "PDF"`（若 `.pdf` 来源无路径仍显示 `"PDF"`）；
  - 其余（`.app`）→ `LocalDocumentFormat.displayLabel(forFilePath: filePath)`。
- **`displayCategory: SourceDisplayCategory`**：
  - `kind == .web` → `.web`；
  - `localDocumentFormatLabel != nil` → `.document`；
  - 其余 → `.app`。
- **`displayAppName: String`**：
  - `kind == .web` → `Source.webBrowserAppName`（`"Web Browser"`）；
  - `let format = localDocumentFormatLabel` → `format`（例如 `"PDF"`、`"TXT"`、`"EPUB"`、`"MD"`、`"TEX"`）；
  - 其余 → `appName`（例如 `"Readest"`、`"Obsidian"`、`"Books"`）。

> **Markdown 导出一致性**：`MarkdownExporter` 已直接写入 `app: \(yamlQuoted(source.displayAppName))`，因此导出 frontmatter 将自动与 UI 展示一致（网页为 `"Web Browser"`、PDF 为 `"PDF"`、Markdown 为 `"MD"`、纯应用为实际应用名）。

### 3.3 `URLNormalizer.canonicalKey` 泛化

修改 `Sources/CoreModel/URLNormalizer.swift`：

```swift
case .pdf, .app:
    if let filePath {
        let trimmedPath = filePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPath.isEmpty {
            let standardized = (trimmedPath as NSString).standardizingPath
            return "file:\(standardized)"
        }
    }
    return "app:\(appBundleID):\(cleanedTitle)"
```

效果：同一本地文件无论用 Sublime Text、MacDown 3000 还是 TextEdit 打开，均生成相同的 `file:<standardizedPath>` 归并键并自动合并为同一来源；无 `filePath` 的纯应用来源维持原有 `app:<bundleID>:<cleanedTitle>`。

---

## 4. `CaptureEngine` 详细设计

### 4.1 `AccessibilityClient` 增强

1. 新增 `BrowserAXPageInfo: Equatable, Sendable`：
   ```swift
   public struct BrowserAXPageInfo: Equatable, Sendable {
       public let url: String?
       public let title: String?

       public init(url: String?, title: String?) {
           self.url = url
           self.title = title
       }
   }
   ```
2. `AccessibilityClient` 协议新增 `func browserAXPageInfo(pid: pid_t) -> BrowserAXPageInfo`，提供默认协议扩展回退调用 `firefoxAddressBarURL(pid:)` + `LiveAccessibilityClient.extractBrowserURL(from:)`，确保既有测试 stub 零破坏。
3. `LiveAccessibilityClient.browserAXPageInfo(pid:)`：
   - **Path 1（主通道）**：从 `kAXFocusedUIElementAttribute` 向上最多走 40 步找 `AXWebArea`，读取 `kAXURLAttribute`（仅接受合法 `http://` / `https://` URL，拒绝 `file://`、`tauri://`、`data:`、`about:` 等）及非空 `kAXTitleAttribute`。
   - **Path 2（窗口 BFS 兜底）**：以 `kAXFocusedWindowAttribute ?? kAXMainWindowAttribute ?? appElement` 为根，最多访问 600 节点、最大深度 12，永不深入 `AXWebArea` DOM 子树、延后 `AXTabGroup`；遇到 `AXWebArea` 且有合法 `http/https` URL 立即返回；遇到 `AXTextField` / `AXComboBox` 时识别多浏览器地址栏标识（Firefox `urlbar-input`/`urlbar`、Safari `WEB_BROWSER_ADDRESS_AND_SEARCH_FIELD`、Chromium/通用 `"address and search"`/`"address bar"`/`"location"`/`"omnibox"`/`"地址"`/`"網址"` 及 `inToolbar` 字段），经 `extractBrowserURL(from:)` 提取合法 URL。
   - **本地回环过滤策略**：仅对 `GenericBrowserAdapter`（非白名单未知 `https` 处理器）或全浏览器一致处理——注意用户有时确实会在 Chrome/Firefox/Safari 中浏览 `http://localhost:3000` 开发文档，而 `Antigravity` 并非 LaunchServices 注册的 `https` 浏览器（根本不会进入 `GenericBrowserAdapter`），因此保持 `extractHTTPURL` / `extractBrowserURL` 支持真实浏览器内的 `localhost` 页面，靠 **LaunchServices 浏览器归属判定** 隔离 Electron/Tauri 应用的内嵌 WebView。
4. `LiveAccessibilityClient.focusedWindowDocumentPath(pid:)` 目录过滤：
   - 解码 `AXDocument` 得到绝对路径 `decoded` 后，若磁盘上存在该路径且为目录（`FileManager.default.fileExists(atPath: decoded, isDirectory: &isDir)` 且 `isDir.boolValue == true`），忽略该目录并继续检查下一候选窗口，避免把工程目录误当文档文件。

### 4.2 `SourceAdapter` 与 `SourceResolver` 可选落空机制

- `SourceAdapter` 新增：
  ```swift
  func resolveIfApplicable(
      app: FrontmostAppInfo,
      ax: any AccessibilityClient,
      scriptRunner: any AppleScriptRunner
  ) -> CapturedSource?
  ```
  默认实现为 `return resolve(app: app, ax: ax, scriptRunner: scriptRunner)`。
- `SourceResolver.resolve(app:)` 按顺序遍历所有 `adapter.canHandle(bundleID: app.bundleID)` 为 `true` 的适配器，取第一个 `resolveIfApplicable(...)` 返回非 `nil` 的结果；全部返回 `nil` 时调用 `fallback.resolve(...)`。
- 默认适配器顺序（`SourceResolver.makeDefault`）：
  1. `SafariAdapter()`
  2. `ChromiumAdapter()`
  3. `FirefoxAdapter()`
  4. `GenericBrowserAdapter(registry: browserRegistry)`
  5. `GenericLocalSourceAdapter(openFileInspector: openFileInspector)`（同时作为 `fallback`）

### 4.3 浏览器适配器行为规格

1. **`SafariAdapter`（A1：AX 优先，AppleScript 兜底）**：
   - `canHandle`: `bundleID == "com.apple.Safari"`。
   - 第一步：调用 `ax.browserAXPageInfo(pid: app.pid)`。若 `pageInfo.url != nil`，直接采用 `url = pageInfo.url` 与 `title = pageInfo.title ?? cleanedWindowTitle`，**完全不调用 `scriptRunner`**（零自动化弹窗）。
   - 第二步（仅当 `pageInfo.url == nil`）：执行现有 Safari AppleScript 读取 `URL of front document` 与 `name of front document`，合并 `url = parsed.url` 与 `title = parsed.title ?? pageInfo.title ?? cleanedWindowTitle`。
2. **`ChromiumAdapter`（AppleScript 优先，AX 降级兜底）**：
   - `canHandle`: 保留 9 个 Chromium/Opera `bundleID`。
   - 第一步：执行现有 Chromium AppleScript 读取 `URL` 和 `title` of `active tab of front window`。
   - 第二步：若 `parsed.url == nil`（如用户拒绝自动化权限或脚本失败），自动调用 `ax.browserAXPageInfo(pid: app.pid)` 补救 `url` 和 `title`；最终 `url = parsed.url ?? axPageInfo?.url`，`title = parsed.title ?? axPageInfo?.title ?? cleanedWindowTitle`。
3. **`FirefoxAdapter`（零弹窗 AX）**：
   - `canHandle`: 保留 3 个 Firefox `bundleID`。
   - 调用 `ax.browserAXPageInfo(pid: app.pid)`，`url = pageInfo.url`，`title = pageInfo.title ?? cleanedWindowTitle`。
4. **`GenericBrowserAdapter`（LaunchServices 通用浏览器兜底）**：
   - 依赖协议 `BrowserAppRegistry`（默认实现 `LiveBrowserAppRegistry` 调用 `NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!)` 获取所有已注册 `https` 处理器的 `bundleIdentifier`，内存缓存 30 秒，失败时返回空集合）。
   - `canHandle(bundleID:)`: `registry.isBrowser(bundleID: bundleID)`。
   - `resolveIfApplicable(...)`: 调用 `ax.browserAXPageInfo(pid: app.pid)`；**仅当 `pageInfo.url != nil` 时返回 `.web` `CapturedSource`**（`appName = Source.webBrowserAppName`、`title = pageInfo.title ?? cleanedWindowTitle`、`canonicalKey = "web:\(normalizedURL)"`）；若 `pageInfo.url == nil` 则返回 `nil`，交由下游 `GenericLocalSourceAdapter` 处理（确保 Velja 等注册了 `https` 但非网页浏览器的工具窗口绝不误判为 `.web`）。

### 4.4 窗口标题清洗增强（`SourceAdapterUtilities`）

升级 `cleanWindowTitleOptional(_:strippingAppNames:)`，按以下确定性顺序清洗：

1. 对输入去首尾空白；若为空返回 `nil`。
2. 构造去重后的 `uniqueNames`（去除空白项）。
3. 若标题本身等于任一 `name` 或 `"<sep_prefix><name>"`（如 `"- Notes"`），返回 `nil`。
4. **尾部剥离**（遍历 `uniqueNames` 与分隔符 `[" — ", " - ", " – "]`）：
   - **精确后缀**：`"<title><sep><name>"` → 取 `<title>`；
   - **带版本号后缀**：`"<title><sep><name> <version>"`（其中 `<version>` 匹配 `^[vV]?[0-9]+(\.[0-9]+){1,3}(-[A-Za-z0-9.]+)?$`，如 `"Obsidian 1.16.2"`）→ 取 `<title>`；
   - **带多 Profile 后缀（仅浏览器适配器显式开启 `stripProfileSuffix: true`）**：`"<title><sep1><name><sep2><profile>"`（其中 `<sep1>`、`<sep2>` 均属于 `[" — ", " - ", " – "]` 且 `<profile>` 非空不含分隔符，如 `"... - Google Chrome – czen0002"`）→ 取 `<title>`。非浏览器通用应用默认关闭该规则，避免误裁形如 `"Meeting - Notes - Draft"` 的普通文档标题。
5. **头部剥离**（若尾部未命中，遍历 `uniqueNames` 与分隔符 `[" — ", " - ", " – "]`）：
   - 前缀匹配 `"<name><sep><rest>"`（如 `"Readest - 血月"`）→ 取 `<rest>`。
6. 若剥离结果为空或仍等于任一 `name`，返回 `nil`；否则返回清洗后的非空标题。

### 4.5 泛化 `ProcessOpenFileInspector`

修改 `Sources/CaptureEngine/ProcessOpenFileInspector.swift`：

- `ProcessOpenFileInspecting` 协议新增 `func openDocumentFilePaths(pid: pid_t) -> [String]`，并保留默认扩展让仅实现 `openPDFFilePaths(pid:)` 的旧测试 stub 自动兼容（默认实现返回 `openPDFFilePaths(pid:)`）。
- `LiveProcessOpenFileInspector.filterCandidateDocumentPaths(_:allowedExtensions:)`：
  - 必须以 `/` 开头并标准化；
  - 扩展名（小写）必须命中 `allowedExtensions`（默认 `LocalDocumentFormat.processInspectableExtensions`）；
  - 排除噪声路径：
    - 前缀 `/System/`、`/usr/`、`/bin/`、`/sbin/`、`/dev/`、`/private/`、`/Library/`；
    - 包含 `.app/Contents/`、`.framework/`；
    - 用户 `~/Library/` 下**仅允许** `~/Library/Mobile Documents/`（保留 iCloud Drive 文档），其余 `/Library/Caches/`、`/Library/Application Support/`、`/Library/Containers/`、`/Library/Group Containers/`、`/Library/Logs/`、`/Library/Preferences/`、`/Library/Saved Application State/` 全部排除；
    - 路径组件包含常见隐藏工具/缓存目录（`.git`、`.Trash`、`.Trashes`、`.m2`、`.gradle`、`.sdkman`、`.cache`、`node_modules`）排除；
  - 去重保序返回。
- 保留 `filterCandidatePDFPaths(_:)` 作为 `filterCandidateDocumentPaths(_:allowedExtensions: ["pdf"])` 的兼容包装，保证现有测试平滑过渡。

### 4.6 统一本地文档适配器（`GenericLocalSourceAdapter`）

替换原 `PDFReaderAdapter` + `GenericWindowAdapter` 的割裂分发，由 `GenericLocalSourceAdapter` 统一处理所有非浏览器前台应用：

1. **窗口标题清洗**：`cleanedWindowTitle = cleanWindowTitleOptional(rawWindowTitle, strippingAppNames: [app.name])`。
2. **三级本地文件路径解析（命中即停）**：
   - **L1 — `AXDocument`**：读取 `ax.focusedWindowDocumentPath(pid: app.pid)`，去首尾空白且非空则直接采用（零扩展名限制，不调用 `openFileInspector`）。
   - **L2 — 窗口标题显式路径**：若 `cleanedWindowTitle`（去除可选尾随未保存圆点 `" •"` 后）整体以 `/` 或 `~/` 开头，经 `expandingTildeInPath` + `standardizingPath` 规范化，并通过可注入的 `isExistingRegularFile: @Sendable (String) -> Bool` 校验（默认检查 `FileManager.default.fileExists` 且 `!isDirectory`，且排除 `/System/`、`/usr/`、`/private/`、`/Library/Caches/`），命中则采纳。不从标题中间做模糊截断，避免带空格或括号的合法路径被误拆。
   - **L3 — 泛化 `ProcessOpenFileInspector`**：调用 `openFileInspector.openDocumentFilePaths(pid: app.pid)`，按 3 级标题匹配算法选出唯一匹配路径：
     - **Tier 1**：规范化（NFC + 小写）窗口标题精确等于候选文件名或去扩展名主干名（多候选命中同名不同目录时返回 `nil` 防歧义）；
     - **Tier 2**：规范化窗口标题以 `filename` 或 `stem` + 分隔符（`[" (", " [", " — ", " - ", " – "]`）开头，取最长前缀且唯一命中；
     - **Tier 3**：仅当候选列表恰好只有 **1** 个文件时兜底返回该唯一候选（兼容 PDF 内部元数据标题与文件名不一致或标题为空的场景）。
3. **`SourceKind` 判定规则**：
   - 若解析出 `filePath`：
     - `LocalDocumentFormat.isPDF(filePath: filePath)` 为 `true` → `.pdf`；
     - 否则 → `.app`（确保非 PDF 文本文件不触发 PDF 断行清洗，也避免 Preview 打开 `.png`/`.jpg` 误判 `.pdf`）。
   - 若 `filePath == nil`：
     - 若 `app.bundleID` 属于 `legacyPDFReaderBundleIDs`（既有 6 个专用 PDF 阅读器，兼容未保存草稿或无路径 PDF）→ `.pdf`；
     - 否则 → `.app`。
4. **标题回退与 `canonicalKey`**：
   - 标题优先 `cleanedWindowTitle`，若为 `nil` 则取 `filePath` 的 `lastPathComponent`（非空），最后回退 `app.name`。
   - `canonicalKey = URLNormalizer.canonicalKey(kind: kind, url: nil, filePath: filePath, appBundleID: app.bundleID, cleanedTitle: title)`。

---

## 5. `Storage` 详细设计（全本地文件追踪泛化）

不新增数据库迁移（复用 `v2_source_file_bookmark` 的 `sources.file_bookmark` 列）。在 `Sources/Storage/SQLiteHighlightRepository.swift` 中解除所有 `kind == .pdf` 门控：

1. **`hasDuplicateHighlight(for:quote:)`**：
   - 将 `capturedPDFPath` 泛化为 `capturedLocalPath`：只要 `source.kind != .web`，规范化 `source.filePath`；
   - 精确 `canonical_key` 未命中且 `capturedLocalPath != nil` 时，查询 SQL 改为：
     ```sql
     SELECT id, file_path, file_bookmark
     FROM sources
     WHERE kind != 'web' AND file_bookmark IS NOT NULL
     ORDER BY updated_at DESC
     ```
   - 沿用现有路径快筛 + `resolveBookmark` + `isSameFile` 判定，实现对任意移动/重命名后的本地文件精确去重。
2. **`upsertSource(db:from:timestamp:)`**：
   - **步骤 1（精确 `canonical_key` 命中）**：只要 `existing.kind != .web`、`mergedBookmark == nil` 且 `mergedFilePath` 非空，惰性补建 `fileBookmark`。
   - **步骤 2（Bookmark 移动/重命名自愈归并）**：只要 `captured.kind != .web` 且 `captured.filePath` 规范化非空，查询 `WHERE kind != 'web' AND file_bookmark IS NOT NULL ORDER BY updated_at DESC`；命中同一文件时原地更新 `file_path`、`canonical_key`、`file_bookmark`、`updated_at`（**保持 `title`、`id`、`created_at` 不变**）。
   - **步骤 3（新建来源）**：只要 `captured.kind != .web` 且 `captured.filePath` 非空，生成初始 `fileBookmark` 写入。
3. **`resolveLocalFile(sourceID:)`**：
   - 在路径可访问分支，将 `if source.kind == .pdf` 改为 `if source.kind != .web`，对所有本地文件按需补建或刷新过期/原子替换后的 `fileBookmark`（不更新 `updated_at`）；
   - 路径失效分支已不限 `kind`，自动沿用 Bookmark 自愈并同步更新 `canonical_key`。
4. **`updateSourceMetadata(id:title:url:filePath:)`**：
   - 将 `if existing.kind == .pdf` 改为 `if existing.kind != .web`：
     - 若规范化 `filePath` 变更且新路径非空：重新计算 `file:<newPath>` 归并键、检查 `duplicateSourceCanonicalKey` 冲突、同步写入新 `file_path` / `file_bookmark` / `canonical_key`；
     - 若规范化 `filePath` 被清空为 `nil`：清空 `file_path = NULL` 与 `file_bookmark = NULL`，回退 `app:<bundleID>:<title>`（冲突时保留原 `canonical_key`）；
     - 若 `filePath` 未变更：仅更新 `title`、`url`、`updated_at` 与 FTS。
5. **`relocateSourceFile(id:newPath:)`**：
   - 已有实现调用 `URLNormalizer.canonicalKey(kind: existing.kind, ...)`，随着 `URLNormalizer` 泛化，自动支持所有本地文件手动重定位与冲突检测。

---

## 6. `JustHighlightsUI` & `AppLocalization` 详细设计

### 6.1 统一三类图标映射

在 `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift`（以及 `ToastPanelController.swift`）提供基于 `SourceDisplayCategory` 的统一图标映射：

```swift
extension SourceDisplayCategory {
    var symbolName: String {
        switch self {
        case .web:
            return "globe"
        case .document:
            return "doc.text"
        case .app:
            return "app"
        }
    }
}

extension Source {
    var displaySymbolName: String {
        displayCategory.symbolName
    }
}

extension CapturedSource {
    var displaySymbolName: String {
        displayCategory.symbolName
    }
}
```

全应用同步切换以下所有展示位置：
- `HighlightInspectorView`（来源元数据卡片图标改用 `source.displaySymbolName`，右侧标签沿用 `source.displayAppName`）
- `SidebarView`（来源列表行图标、合并目标菜单图标改用 `source.displaySymbolName`）
- `MainWindowView`（当前筛选来源头部与过滤胶囊图标改用 `source.displaySymbolName`）
- `HighlightListView`（列表行来源图标改用 `detail.source.displaySymbolName`）
- `BoardGridView`（看板卡片来源图标改用 `detail.source.displaySymbolName`）
- `QuickEditHighlightSheet`（快速编辑弹窗图标改用 `detail.source.displaySymbolName`）
- `ToastPanelController` 与 `QuickNotePanelController`（将原仅传递 `sourceKind: SourceKind` 升级为同时携带或传递 `displayCategory: SourceDisplayCategory`，使用 `displayCategory.symbolName` 即 `globe` / `doc.text` / `app`，确保抓取瞬间悬浮提示与快捷笔记弹窗也对 `.txt`/`.md`/`.epub`/`.tex` 显示 `doc.text`）。

### 6.2 通用本地文件选择器（`LibraryFilePanels`）与本地化

1. 在 `Sources/JustHighlightsUI/ViewModels/LibraryViewModel.swift` 中新增：
   ```swift
   static func chooseLocalFile(initialPath: String?, restrictToPDF: Bool) -> URL? {
       let panel = NSOpenPanel()
       panel.title = restrictToPDF ? L10n.Panels.choosePDFTitle() : L10n.Panels.chooseLocalFileTitle()
       panel.prompt = L10n.Panels.choosePrompt()
       panel.canChooseFiles = true
       panel.canChooseDirectories = false
       panel.allowsMultipleSelection = false
       panel.allowedContentTypes = restrictToPDF ? [.pdf] : []
       if let directoryURL = initialDirectoryURL(for: initialPath) {
           panel.directoryURL = directoryURL
       }
       return panel.runModal() == .OK ? panel.url : nil
   }
   ```
   保留 `choosePDFFile(initialPath:)` 转发到 `chooseLocalFile(initialPath: initialPath, restrictToPDF: true)`（或统一在调用点传入 `restrictToPDF: source.kind == .pdf`）。
2. `HighlightInspectorView` 的「重新定位…」按钮改为调用 `LibraryFilePanels.chooseLocalFile(initialPath: lastKnownPath, restrictToPDF: source.kind == .pdf)`；缺失状态校验、打开文件、编辑路径与 `canGoToSource` 原逻辑已覆盖 `!filePath.isEmpty`，无需破坏性改动。
3. `AppLocalization` 三语新增 `panels.choose_local_file.title`：
   - `en`: `"Choose Local File"`
   - `zh-Hans`: `"选择本地文件"`
   - `zh-Hant`: `"選擇本機檔案"`
   并同步在 `L10n.Panels` 暴露 `chooseLocalFileTitle(language:)`。

---

## 7. 测试与验收策略

### 7.1 自动化测试（TDD）

1. **`CoreModelTests`**：
   - `LocalDocumentFormat` 大小写映射、扩展名别名（`markdown→MD`、`latex→TEX`、`text→TXT`）、未知/非文本扩展名（如 `.png` / `.dmg` / 无扩展名）返回 `nil`；
   - `Source` / `CapturedSource` 的 `displayCategory` 与 `displayAppName` 全矩阵验证（`.web` → `Web Browser`/`.web`、`.pdf` 有/无路径 → `PDF`/`.document`、`.app` + `.txt`/`.md`/`.epub`/`.tex` → 大写格式名/`.document`、`.app` 无路径或 `.png` → `appName`/`.app`）；
   - `URLNormalizer.canonicalKey` 对 `.app` 带 `filePath` 生成 `file:<standardizedPath>`，无路径回退 `app:<bundleID>:<title>`；
   - `MarkdownExporter` 更新 PDF 与本地文档的 `app:` frontmatter 断言。
2. **`CaptureEngineTests`**：
   - **Safari A1**：`AXWebArea` 成功时直接返回 URL/标题且 `scriptRunner` 调用次数为 **0**；`AXWebArea` 失败时回退调用 Safari AppleScript；
   - **Chromium 降级**：AppleScript 成功时零 AX 降级；AppleScript 返回 `nil`（拒权）时自动降级 AX 拿到 URL，并验证 `- Google Chrome – czen0002` 标题后缀清洗；
   - **GenericBrowserAdapter**：LaunchServices 命中未列入白名单浏览器且拿到 `https` URL → `.web` / `Web Browser`；LaunchServices 命中但无 URL（如 Velja 设置窗）→ 返回 `nil` 交由本地适配器处理（不误判 `.web`）；
   - **窗口标题清洗**：覆盖前缀应用名（`Readest - 血月` → `血月`）、版本号后缀（`... - Obsidian 1.16.2` → `...`）、Chrome Profile 后缀（`... - Google Chrome – czen0002` → `...`）及既有边界；
   - **GenericLocalSourceAdapter**：
     - 任意应用（如 Sublime Text、MacDown 3000、TextEdit、Foxit PDF）通过 `AXDocument` 识别路径与正确 `kind`（`.pdf` vs `.app`）；
     - Preview 打开 `.png` 时因扩展名非 `.pdf` 不误判 `.pdf`；
     - L2 窗口标题显式路径解析（命中存在文件 vs 不存在路径忽略）；
     - L3 泛化 `ProcessOpenFileInspector` 过滤系统/缓存/应用内部 `.log`/`.json` 并保留 iCloud `Mobile Documents` 下的 `.pdf`/`.md`/`.epub`/`.txt`，验证多标签精确匹配、最长前缀匹配、防歧义与单候选兜底。
3. **`StorageTests`**：
   - 非 PDF 本地文件（`.txt` / `.md` / `.tex`）真实临时文件测试：捕获即生成 `fileBookmark`、同盘移动/重命名后 `resolveLocalFile` 返回 `.relocated` 且保持 `title` 不变；
   - 跨编辑器移动后再次捕获（如 MacDown 捕获 → 移动文件 → Sublime Text 捕获）自动归并到原来源不分裂、防重复高亮；
   - 手动编辑/清空 `.app` 本地文件路径同步更新/清空 `fileBookmark` 与 `canonical_key`；
   - `relocateSourceFile` 支持非 PDF 文件重定位及重复路径冲突拦截。
4. **`JustHighlightsUITests` & `AppLocalizationTests`**：
   - 验证 Sidebar / List / Board / Inspector / QuickEdit / Toast / QuickNote 对网页、`PDF`、`TXT`、`MD`、`EPUB` 与纯应用来源的图标（`globe` / `doc.text` / `app`）与大写格式标签；
   - 验证 `chooseLocalFile` 面板在三语下的标题本地化键存在且无缺失。

### 7.2 真机端到端验收清单

- [ ] **Safari（A1）**：划词抓取高亮时**不弹出**自动化权限框，URL 与标题完整正确。
- [ ] **Chrome / Opera / Firefox**：抓取同一网页均准确拿到 URL、归并到同一来源；Chrome 在拒权测试下仍可通过 AX 拿到 URL 且标题不含 Profile 后缀。
- [ ] **Sublime Text（`.txt` / `.tex`）& MacDown 3000（`.md`）**：自动拿到完整磁盘路径，侧栏/列表/检查器/悬浮提示显示 `doc.text` 图标与 `TXT` / `TEX` / `MD` 大写标签，原文换行不被 PDF 断行清洗破坏；移动文件后再次捕获或打开文件自动跟随不分裂；删除文件后显示缺失态并可通过通用选择器重新定位。
- [ ] **Readest（`.epub`）& Obsidian（`.md`）**：不产生错误路径，图标为 `app`，右侧显示实际应用名，标题自动去除 `Readest - ` 前缀与 `- Obsidian 1.16.2` 版本号后缀。
- [ ] **全量测试与打包**：在独立功能 worktree 中执行 `swift test` 全绿且 `./scripts/bundle-app.sh` 打包成功。
