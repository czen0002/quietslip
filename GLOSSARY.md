# Quietslip

A local-first macOS reading capture and organization app that collects passages from browsers, local documents, and desktop applications for review and export.

## Language

### Core Domain

**Slip** (`zh-Hans`: 摘录 / `zh-Hant`: 摘錄):
A single saved reading record containing a captured **Quote**, an optional **Note**, optional **Tags**, and its **Source**.
_Avoid_: Highlight, excerpt, card, 高亮, 卡片

**Quote** (`zh-Hans`: 原文 / `zh-Hant`: 原文):
The original text selected and captured from a **Source** inside a **Slip**, excluding the user's **Note**, **Tags**, and **Source** metadata.
_Avoid_: Captured passage, text, body text, 捕获摘录, 擷取摘錄, 正文, 內文

**Note** (`zh-Hans`: 批注 / `zh-Hant`: 批註):
Optional commentary or thoughts written by the user on a **Slip**.
_Avoid_: Annotation, comment, 笔记, 筆記

**Noted / Unnoted** (`zh-Hans`: 已批注 / 未批注 / `zh-Hant`: 已批註 / 未批註):
Filter states distinguishing **Slips** that contain a **Note** from those that do not.
_Avoid_: Annotated, Unannotated

**Source** (`zh-Hans`: 来源 / `zh-Hant`: 來源):
The originating web page, local document, or desktop application from which one or more **Slips** were captured.
_Avoid_: Source group, document source, 来源分组, 來源分組, 文档来源, 文件來源

**Tag** (`zh-Hans`: 标签 / `zh-Hant`: 標籤):
A user-defined keyword attached to a **Slip** for cross-**Source** categorization and filtering.

### Capture & Modes

**Capture** (`zh-Hans`: 捕获 / `zh-Hant`: 擷取):
The act of extracting selected text and its **Source** from another application to create a **Slip**.
_Avoid_: Grab, clip, 抓取, 试抓, 試抓

**Quick Save** (`zh-Hans`: 静默快存 / `zh-Hant`: 靜默快存):
A global **Capture** mode that saves a **Slip** immediately without stealing focus from the active application.
_Avoid_: Silent save, 静默保存, 靜默儲存

**Capture with Note** (`zh-Hans`: 捕获并批注 / `zh-Hant`: 擷取並批註):
A global **Capture** mode that opens a floating panel so the user can add a **Note** and **Tags** before saving the **Slip**.
_Avoid_: Capture with a note, 捕获并添加批注, 擷取並新增批註

### Product & Workspace

**Quietslip** (`zh-Hans` brand display: 静摘 / `zh-Hant` brand display: 靜摘):
The application itself. Brand display surfaces (app header and onboarding welcome title) use the localized name (`静摘` / `靜摘`), while operational, menu, and system-facing copy uses `Quietslip`.

**Library** (`zh-Hans`: 资料库 / `zh-Hant`: 資料庫):
The user's local collection of saved **Slips**, **Sources**, and **Tags**, as well as the local storage path that holds it.

**Main Window** (`zh-Hans`: 主窗口 / `zh-Hant`: 主視窗):
The primary application window used to browse, search, organize, and export the **Library**; window-opening and jump-to-**Slip** actions refer to the **Main Window**.

**List View** (`zh-Hans`: 列表视图 / `zh-Hant`: 列表檢視):
The three-column layout displaying **Slips** in a vertical list alongside the **Sidebar** and **Inspector**.
_Avoid_: List Mode, 列表模式

**Board View** (`zh-Hans`: 看板视图 / `zh-Hant`: 看板檢視):
The multi-column grid layout for scanning, drag-merging, and quick-editing **Slips**.
_Avoid_: Focus Board, Focus Board mode, 聚焦看板, 聚焦看板模式

**Sidebar** (`zh-Hans`: 侧边栏 / `zh-Hant`: 側邊欄):
The left navigation column for filtering **Slips** by **Noted / Unnoted** state, **Source**, and **Tag**.
_Avoid_: 边栏, 邊欄

**Inspector** (`zh-Hans`: 详情栏 / `zh-Hant`: 詳情欄):
The right detail panel for viewing and editing a selected **Slip**'s **Quote**, **Note**, **Tags**, and **Source** metadata.
_Avoid_: 右侧详情栏, 右側詳情欄

**Settings** (`zh-Hans`: 设置 / `zh-Hant`: 設定):
The application configuration window for shortcuts, language, appearance, permissions, and local storage.
_Avoid_: Preferences, 偏好设置, 偏好設定

**Toast** (`zh-Hans`: 轻提示 / `zh-Hant`: 輕提示):
The non-focus-stealing floating notification shown in the top-right corner after **Quick Save** or status events.
_Avoid_: Notification, 通知, Toast（中文文案中）
