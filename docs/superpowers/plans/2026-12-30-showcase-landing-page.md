# JustHighlights Showcase Landing Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (per `.agents/rules/rules.md`: strict serial Task 1 → Task 4 in an isolated worktree, fresh Implementer + fresh Reviewer per task, pause after each task for user confirmation, and final end-to-end branch review). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a single-file, self-contained, bilingual (`zh` / `en`) showcase landing page (`site/index.html`) for JustHighlights (v1.21.1) that communicates what the app is, what pain points it solves, and how to get started within 10 seconds, while remaining 100% portable to a standalone Git repository.

**Architecture:** All CSS, inline SVG artwork, bilingual dictionaries, and interactive Vanilla JS live inside `site/index.html` using a strict single-IIFE modular structure (`StorageSafe`, `ClipboardHelper`, `I18N`, `ThemeController`, `HeroSandbox`, `WorkspacePreview`, `QuickstartController`). An external, zero-dependency Node test harness (`scripts/verify-showcase-site.mjs`, using built-in `node:test`, `node:assert/strict`, and `node:vm`) drives TDD and verifies self-containment, i18n symmetry, pure logic, and state transitions without leaking any runtime dependency into `site/index.html`.

**Tech Stack:** Semantic HTML5, CSS Custom Properties (Sage Archive Light/Dark tokens), Vanilla ES6+ JavaScript (zero runtime dependencies), Node.js built-in test runner (`node --test`).

**Spec:** `docs/superpowers/specs/2026-12-30-showcase-landing-page-design.md`

## Global Constraints

- **Deliverable path:** `site/index.html` (single self-contained HTML file; copying it alone as `index.html` to a separate static-site repo must work with zero extra files).
- **Zero external runtime assets:** No `<script src>`, no external `<link rel="stylesheet">`, no remote web-font blocking links, no external `<img src="http...">`. App icon and favicon must be inline SVG faithfully matching `AppSupport/AppIconSource.png`.
- **Canonical outbound URLs:** All repo links must use full absolute URLs: `https://github.com/czen0002/just-highlights`, `https://github.com/czen0002/just-highlights/releases/latest`, and `https://github.com/czen0002/just-highlights/releases`.
- **Sage Archive color tokens:** Light mode (`#F9FAF6`, `#FFFFFF`, `#F3F4F0`, `#EDEEEA`, `#E7E9E5`, `#14422D`, `#2D5A43`, `#8B500B`, `#FFEEE1`, `#C27D38`, `#1A1C1A`, `#414943`, `#C0C9C1`, `#BA1A1A`) and Dark mode (`#111412`, `#0C0F0D`, `#1A1C1A`, `#1E201E`, `#282B28`, `#A1D1B4`, `#2D5A43`, `#FFB876`, `#4B2800`, `#E2E3DF`, `#C0C9C1`, `#414943`, `#FFB4AB`).
- **System editorial typography & restrained motion:** Serif display/quotes (`"New York", "Newsreader", "Iowan Old Style", "Songti SC", "STSong", Georgia, serif`), sans UI (`-apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", "Noto Sans CJK SC", system-ui, sans-serif`), mono shortcuts/code (`"SF Mono", ui-monospace, Menlo, Monaco, "Cascadia Mono", monospace` with `tabular-nums`); `120ms ease-out` state changes, `220ms cubic-bezier(0.2, 0, 0, 1)` surface enter, `150ms cubic-bezier(0.3, 0, 1, 1)` surface exit, honoring `prefers-reduced-motion`.
- **Bilingual symmetry:** `I18N.zh` and `I18N.en` must have 100% identical key sets, and every `data-i18n`, `data-i18n-aria`, `data-i18n-placeholder`, and `data-i18n-title` attribute must resolve to a defined key.
- **Product accuracy (v1.21.1):** Default shortcuts `⌥⇧H` / `⌥⇧N`, clipboard guard `org.nspasteboard.TransientType`, SQLite path `~/Library/Application Support/JustHighlights/library.sqlite`, Gatekeeper command `xattr -cr /Applications/JustHighlights.app`, fixed codesign tip `CODESIGN_IDENTITY="JustHighlights Dev" ./scripts/bundle-app.sh`, plain-text `Copy Text` (no Markdown markers), and timestamp-free Markdown export with YAML frontmatter.
- **Footprint & quality:** Single file target size ~60–95 KB uncompressed; zero console errors on HTTP and `file://`.

## Review Focus

1. **macOS Option-key special characters (`⌥⇧H` / `⌥⇧N`)**: On macOS browsers, holding Option alters `event.key` (e.g. `Ó`, `˜`); shortcut handlers must inspect `event.code` (`'KeyH'`, `'KeyN'`) and ignore keystrokes when focus is inside `<input>`, `<textarea>`, or `[contenteditable]`. (Pinned in Task 2.)
2. **Restricted `file://` storage & clipboard APIs**: Direct Finder opens may block `localStorage` (`SecurityError`) or omit `navigator.clipboard`; `StorageSafe` must fall back to an in-memory map and `ClipboardHelper` must fall back to a temporary `<textarea>` + `document.execCommand('copy')` without throwing. (Pinned in Task 1.)
3. **Quick Note Cancel parity (`⌥⇧N` vs Toast `Add Note`)**: Pressing `Esc` / `Cancel` after `⌥⇧N` must discard the unsubmitted capture, whereas pressing `Esc` / `Cancel` after clicking `Add Note` on the silent Toast must preserve the already-saved highlight body. (Pinned in Task 2.)
4. **Mid-session language toggle after Board merge**: Switching `zh` ↔ `en` while two Focus Board cards are merged must keep the active tab, active filter, merged state, and Undo stack intact while re-rendering every text/note/tag cleanly in the new language. (Pinned in Task 3.)
5. **Cross-source merge guard & touch/keyboard merge parity**: Attempting to merge cards from different sources must leave state unchanged and surface the localized rejection notice; non-drag users (touch / keyboard) must be able to merge same-source cards and undo via explicit controls. (Pinned in Task 3.)

---

## File Structure

| File | Responsibility |
| :--- | :--- |
| `site/index.html` | Single self-contained showcase webpage: Sage Archive CSS, inline SVG App Icon & favicon, semantic 5-section layout, and modular Vanilla JS IIFE (`StorageSafe`, `ClipboardHelper`, `I18N`, `ThemeController`, `HeroSandbox`, `WorkspacePreview`, `QuickstartController`). |
| `scripts/verify-showcase-site.mjs` | Zero-dependency Node verification suite (`node --test`) validating self-containment, outbound URLs, i18n key symmetry, pure utility/state-machine logic (evaluated inside `node:vm` from an exported test hook or extracted inline module helpers), accessibility landmarks, and file-size budget. |

> **Testability Seam Design:** Keep `site/index.html` strictly free of global pollution in normal browser execution (`window` stays clean). Inside the inline `<script>` IIFE, expose internal pure/controller constructors only when `typeof globalThis.__JH_TEST_HOOK__ === 'function'` (a no-op check in every real browser, zero bytes of dead runtime state, while letting `scripts/verify-showcase-site.mjs` execute the exact production `<script>` block inside a `node:vm` sandbox and receive `{ StorageSafe, ClipboardHelper, I18N, ThemeController, cleanPDFText, createHeroSandboxState, createWorkspaceState }` directly).

---

### Task 1: Page Shell, Sage Archive Styling, Inline App Icon, Bilingual i18n Core & Quickstart

**Files:**
- Create: `site/index.html`
- Create: `scripts/verify-showcase-site.mjs`

**Interfaces:**
- Produces in `site/index.html` inline `<script>` (exposed to test hook `globalThis.__JH_TEST_HOOK__` when defined):
  - `StorageSafe`: `{ get(key: string): string | null, set(key: string, value: string): void }`
  - `ClipboardHelper`: `{ copy(text: string): Promise<boolean> }`
  - `I18N`: `{ zh: Record<string, string>, en: Record<string, string>, resolveInitialLang(stored: string | null, navLang: string): 'zh' | 'en', t(lang: 'zh' | 'en', key: string, params?: Record<string, string | number>): string }`
  - `ThemeController`: `{ resolveInitialTheme(stored: string | null, prefersDark: boolean): 'light' | 'dark' }`
  - Internal pub/sub inside the IIFE: `onLanguageChange(cb: (lang: 'zh' | 'en') => void): void` (invoked whenever `I18N` switches language)
- Produces DOM containers consumed by later tasks:
  - Hero Sandbox mount inside Hero right column: `#hero-sandbox` (with scenario tabs, clipboard guard pill, reading pane `#sandbox-reading-pane`, action buttons, toast host `#sandbox-toast-host`, quick-note popover host `#sandbox-note-host`, and capture result host `#sandbox-result-host`).
  - Workspace Preview mount inside `#workspace`: `#workspace-shell` (with view tabs `[data-workspace-tab="list"|"board"|"markdown"]`, `#workspace-body`, and `#workspace-footer-bar`).
  - Language switcher button `#lang-toggle`, theme toggle `#theme-toggle`, Quickstart tabs `[data-install-tab="releases"|"source"]`, and copy buttons `[data-copy-target="<id>"]`.

- [ ] **Step 1: Write failing tests in `scripts/verify-showcase-site.mjs` for Task 1**

Create `scripts/verify-showcase-site.mjs` using `node:test`, `node:assert/strict`, `node:fs`, and `node:vm` with tests covering:
1. `site/index.html` exists and contains zero external runtime dependencies:
   - No `<script[^>]+src=`
   - No `<link[^>]+rel=["']stylesheet["']`
   - No `<img[^>]+src=["']https?:`
   - Contains inline `<link rel="icon" href="data:image/svg+xml` and inline `<svg` app icon.
2. Inline `<script>` blocks parse cleanly with `new vm.Script(...)` and execute cleanly in a minimal DOM stub with `globalThis.__JH_TEST_HOOK__` capturing exported modules.
3. Canonical landmarks & exact spec links/strings exist in HTML:
   - Section IDs `#why`, `#workspace`, `#quickstart`
   - URLs `https://github.com/czen0002/just-highlights`, `https://github.com/czen0002/just-highlights/releases/latest`
   - Exact quickstart strings: `xattr -cr /Applications/JustHighlights.app`, `./scripts/bundle-app.sh`, `CODESIGN_IDENTITY="JustHighlights Dev"`, `~/Library/Application Support/JustHighlights/library.sqlite`, `v1.21.1`.
4. `I18N` symmetry & DOM coverage:
   - `Object.keys(I18N.zh).sort()` deep-equals `Object.keys(I18N.en).sort()`, and count > 60.
   - Every `data-i18n`, `data-i18n-aria`, `data-i18n-placeholder`, and `data-i18n-title` value extracted from `site/index.html` exists in both `I18N.zh` and `I18N.en`.
   - `I18N.resolveInitialLang(null, 'zh-CN') === 'zh'`, `I18N.resolveInitialLang(null, 'en-US') === 'en'`, `I18N.resolveInitialLang('en', 'zh-CN') === 'en'`.
5. Review Focus #2 — `StorageSafe` and `ClipboardHelper` fallbacks:
   - When `localStorage.getItem` / `setItem` throws `SecurityError`, `StorageSafe.set('k', 'v')` and `StorageSafe.get('k') === 'v'` succeed via in-memory fallback without throwing.
   - When `navigator.clipboard` is undefined, `ClipboardHelper.copy('xattr -cr ...')` falls back to temporary `<textarea>` + `document.execCommand('copy')` and resolves `true`.
6. `ThemeController.resolveInitialTheme`: respects stored override (`'dark'`/`'light'`), otherwise follows `prefersDark`.

- [ ] **Step 2: Run verification suite to confirm RED**

Run: `node --test scripts/verify-showcase-site.mjs`
Expected: FAIL (`ENOENT` because `site/index.html` does not exist yet).

- [ ] **Step 3: Implement `site/index.html` shell, Sage Archive CSS, SVG icon, 5-section layout, and core JS modules**

Create `site/index.html` adhering strictly to the spec:
- Head: UTF-8, viewport, title, meta description, SVG data-URI favicon reproducing `AppSupport/AppIconSource.png`, and tiny inline pre-paint theme script reading `jh-showcase-theme` (wrapped in `try/catch`) / `prefers-color-scheme` to set `document.documentElement.dataset.theme` before body renders.
- `<style>` organized in the 6 spec sections with exact Light (`:root` / `[data-theme="light"]`) and Dark (`[data-theme="dark"]`) Sage Archive tokens, editorial typography stack, hairline borders, `120ms`/`220ms`/`150ms` motion tokens, `@media (prefers-reduced-motion: reduce)`, and responsive breakpoints (`<= 960px`, `<= 680px`).
- Body markup:
  - Sticky `56px` nav with inline vector App Icon SVG (`#1F6344` squircle, `#F8F7F2` sheet, `#264133` lines, `#BD7B33` highlight bar + pen nib), `JustHighlights` wordmark, `v1.21.1` pill, 3 nav anchors (`#why`, `#workspace`, `#quickstart`), `中 / EN` language button, Light/Dark theme button, and GitHub SVG icon link.
  - **Hero** (`5fr : 6fr` desktop grid): left column with eyebrow pill (`macOS 14+ · Native Swift · Open Source`), serif headline, 2-line pitch, primary `Download for macOS` button (`releases/latest`), secondary `View on GitHub` button, quiet `#quickstart` anchor, and 3 trust anchors; right column containing `#hero-sandbox` structural placeholder ready for Task 2.
  - **#why (4 Pain Points → Solutions Matrix)**: `2×2` grid contrasting (1) context-switching vs `⌥⇧H` / `⌥⇧N` silent capture, (2) clipboard pollution vs AX + `org.nspasteboard.TransientType` lossless restore, (3) PDF broken lines/hyphens vs automatic `PDFTextCleaner`, (4) scattered extensions & cloud lock-in vs auto-grouped local `library.sqlite` + Markdown export.
  - **#workspace**: Sage Archive macOS window frame with 3-tab bar (`List View ⌘1`, `Focus Board ⌘2`, `Markdown Export`) and `#workspace-body` / `#workspace-footer-bar` structural containers ready for Task 3.
  - **#quickstart**: 3-step cards — Step 1 with Releases (default, primary CTA + copyable `xattr -cr /Applications/JustHighlights.app`) vs Build from Source (`git clone` / `cd just-highlights` / `./scripts/bundle-app.sh && open build/JustHighlights.app` + `<details>` tip for `CODESIGN_IDENTITY="JustHighlights Dev" ./scripts/bundle-app.sh`); Step 2 with 2-step Accessibility guide & local-only privacy promise; Step 3 with `⌥⇧H` / `⌥⇧N` keycaps, customizable shortcut note, and `~/Library/Application Support/JustHighlights/library.sqlite`.
  - **Footer**: Local SQLite path transparency, `macOS 14.0 Sonoma+`, app language support (`简体中文 / 繁體中文 / English`), GitHub & Releases links.
- `<script>` IIFE implementing `StorageSafe`, `ClipboardHelper`, `I18N` (complete `zh` & `en` dictionaries covering all sections including Task 2 & Task 3 static labels, plus `applyI18N(lang)` updating `<html lang>`, `document.title`, `meta[name="description"]`, and all `data-i18n*` elements), `ThemeController`, and `QuickstartController` (tab switching + copy-to-clipboard button feedback), plus the conditional `globalThis.__JH_TEST_HOOK__` invocation.

- [ ] **Step 4: Run verification suite to confirm GREEN**

Run: `node --test scripts/verify-showcase-site.mjs`
Expected: PASS (all Task 1 tests green).

- [ ] **Step 5: Commit Task 1**

```bash
git add site/index.html scripts/verify-showcase-site.mjs
git commit -m "feat(site): add self-contained Sage Archive page shell, i18n core, and quickstart"
```

---

### Task 2: Hero Live Capture Sandbox (`cleanPDFText`, Selection & Keyboard Triggers, Toast & Quick Note)

**Files:**
- Modify: `site/index.html`
- Modify: `scripts/verify-showcase-site.mjs`

**Interfaces:**
- Consumes from Task 1: `I18N`, `#hero-sandbox` container slots, Sage Archive CSS tokens, and language-change hook (`onLanguageChange` callback list inside the IIFE so HeroSandbox re-renders active sample copy on `zh` ↔ `en` switch).
- Produces (exposed to `globalThis.__JH_TEST_HOOK__` alongside Task 1 exports):
  - `cleanPDFText(raw: string): string`
  - `createHeroSandboxState()`: pure state controller with methods:
    - `setScenario(id: 'pdf' | 'web')`
    - `triggerSilentCapture(selectedRaw?: string)` -> `{ item, cleaned, raw, clipboardProtected: true }`
    - `triggerQuickNoteCapture(selectedRaw?: string)` -> opens modal with `origin: 'hotkey'`
    - `openNoteFromToast()` -> opens modal with `origin: 'toast'` for latest saved highlight
    - `saveQuickNote(noteText: string, tagsRaw: string)` -> commits highlight (if `hotkey`) or updates latest highlight (if `toast`) with parsed `#tags`
    - `cancelQuickNote()` -> discards unsaved capture if `origin === 'hotkey'`, preserves highlight if `origin === 'toast'`
    - `undoLastCapture()` -> removes the latest saved highlight and clears toast
    - `shouldHandleGlobalShortcut(event: { altKey, shiftKey, code, targetTagName, isContentEditable }): 'silent' | 'quicknote' | null`
    - `getState()` -> current `{ scenario, captures, activeToast, modal, showRawDiff }`

- [ ] **Step 1: Add failing tests for Task 2 to `scripts/verify-showcase-site.mjs`**

Add tests covering:
1. `cleanPDFText`:
   - Rejoins hyphenated English word across line breaks (`"inter-\nrupting deep\nreading"` → `"interrupting deep reading"`).
   - Normalizes `\r\n` and preserves `\n\n` paragraph breaks (`"Para one.\r\n\r\nPara\ntwo."` → `"Para one.\n\nPara two."`).
   - Joins single newline between CJK characters without inserting a space (`"本地优先的\n阅读工具"` → `"本地优先的阅读工具"`).
   - Joins single newline adjacent to Latin/digits with a single space (`"SQLite\nFTS5"` → `"SQLite FTS5"`).
   - Trims leading/trailing whitespace and returns `""` for empty input.
2. `createHeroSandboxState` capture & Quick Note flows (including Review Focus #3):
   - `triggerSilentCapture()` in `'pdf'` scenario cleans raw text, appends a capture grouped under the PDF source, sets `activeToast`, and returns `clipboardProtected: true`.
   - `undoLastCapture()` removes the newly saved highlight and clears `activeToast`.
   - `triggerQuickNoteCapture()` followed by `cancelQuickNote()` leaves `captures.length` unchanged (does NOT save on cancel).
   - `triggerQuickNoteCapture()` followed by `saveQuickNote("Key insight", "#local-first #pdf")` saves 1 capture with note `"Key insight"` and tags `["local-first", "pdf"]`.
   - `triggerSilentCapture()` → `openNoteFromToast()` → `cancelQuickNote()` keeps the saved highlight intact with empty note.
   - `triggerSilentCapture()` → `openNoteFromToast()` → `saveQuickNote("Great quote", "reading, #notes")` attaches note and normalized tags `["reading", "notes"]` to the existing capture without duplicating it.
3. Review Focus #1 — `shouldHandleGlobalShortcut`:
   - `{ altKey: true, shiftKey: true, code: 'KeyH', targetTagName: 'BODY', isContentEditable: false }` → `'silent'`.
   - `{ altKey: true, shiftKey: true, code: 'KeyN', targetTagName: 'DIV', isContentEditable: false }` → `'quicknote'`.
   - Returns `null` when `targetTagName` is `'INPUT'` or `'TEXTAREA'` or `isContentEditable` is `true`, or when modifiers don't match.

- [ ] **Step 2: Run verification suite to confirm Task 2 tests FAIL**

Run: `node --test scripts/verify-showcase-site.mjs`
Expected: FAIL (`cleanPDFText` / `createHeroSandboxState` undefined).

- [ ] **Step 3: Implement Hero Live Capture Sandbox UI, CSS, and JS in `site/index.html`**

- Add Sandbox styles to `<style>` section 4: macOS window dots, Clipboard Guard status pill with gentle success pulse, scenario segmented toggle (`PDF Paper` / `Web Article`), reading pane with warm brass (`--secondary-container`) default pre-selected highlight mark, action bar (`⌥⇧H` / `⌥⇧N`), floating top-right Sage Archive Toast (positioned inside sandbox, `2500ms` auto-dismiss with hover/focus pause & resume), floating Quick Note popover (`⌘↩` Save, `Esc` Cancel), and captured result card with source group badge and toggleable Raw vs. Cleaned PDF preview.
- Implement `cleanPDFText(raw)`, `createHeroSandboxState()`, and DOM bindings (`HeroSandbox`) inside the IIFE:
  - Read `window.getSelection()` only if both `anchorNode` and `focusNode` reside inside `#sandbox-reading-pane` and trimmed length >= 4; otherwise capture the active scenario's pre-highlighted passage.
  - Wire `keydown` listener using `shouldHandleGlobalShortcut` (matching `event.code` `'KeyH'` / `'KeyN'` so macOS Option symbols work) and Quick Note modal `⌘↩` / `Ctrl+Enter` / `Esc` shortcuts.
  - Subscribe to language changes so scenario samples, Toast, modal labels, and capture source badges re-render cleanly in `zh` or `en`.

- [ ] **Step 4: Run verification suite to confirm GREEN**

Run: `node --test scripts/verify-showcase-site.mjs`
Expected: PASS (all Task 1 + Task 2 tests green).

- [ ] **Step 5: Commit Task 2**

```bash
git add site/index.html scripts/verify-showcase-site.mjs
git commit -m "feat(site): add interactive Hero live capture sandbox with PDF cleanup and toast"
```

---

### Task 3: Sage Archive Workspace Preview (List View, Focus Board Merge/Undo & Markdown Export)

**Files:**
- Modify: `site/index.html`
- Modify: `scripts/verify-showcase-site.mjs`

**Interfaces:**
- Consumes from Task 1: `I18N`, `ClipboardHelper`, `#workspace-shell` / `#workspace-body` / `#workspace-footer-bar`, and language-change subscription inside the IIFE.
- Produces (exposed to `globalThis.__JH_TEST_HOOK__` alongside Task 1 & Task 2 exports):
  - `createWorkspaceState(initialLang?: 'zh' | 'en')`: pure state controller with methods:
    - `setLang(lang: 'zh' | 'en')` (re-localizes seeded items by stable IDs while preserving `activeTab`, `filter`, `selectedSourceId`, `selectedTag`, `searchQuery`, merged pairs, and `undoStack`)
    - `setTab(tab: 'list' | 'board' | 'markdown')`
    - `setFilter(filter: 'all' | 'annotated' | 'unannotated')`
    - `setSourceFilter(sourceId: string | null)`
    - `setTagFilter(tag: string | null)`
    - `setSearchQuery(query: string)`
    - `selectHighlight(id: string)`
    - `getVisibleHighlights()` -> filtered array of materialized highlight objects `{ id, sourceId, sourceTitle, sourceType, text, note, tags, mergedFromIds }`
    - `getCopyPlainText(id: string)` -> returns strictly plain highlight `text` (no `>`, no note, no tags, no source title)
    - `mergeCards(draggedId: string, targetId: string)` -> `{ ok: true, mergedId }` if same `sourceId` (joining `text` with `\n\n`, joining distinct non-empty notes with `\n`, unioning unique tags, pushing lossless snapshot onto `undoStack`), or `{ ok: false, errorKey: 'workspace.board.crossSourceError' }` if `sourceId` differs (without mutating state)
    - `undoMerge()` -> `{ ok: boolean }` restoring exact pre-merge card definitions
    - `canUndo()` -> `boolean`
    - `generateMarkdown()` -> YAML frontmatter (`title`, `source`, `highlights_count`) + clean highlight blocks with optional note/tags, **no** timestamps
    - `getState()`

- [ ] **Step 1: Add failing tests for Task 3 to `scripts/verify-showcase-site.mjs`**

Add tests covering:
1. Initial dataset structure: 3 highlights across 2 sources (2 in Source A, 1 in Source B), with at least 1 annotated and 1 unannotated highlight and shared/distinct tags.
2. Orthogonal List View filters + live search:
   - `setFilter('annotated')` returns only highlights with non-empty notes; `setFilter('unannotated')` returns only highlights with empty notes.
   - Combining `setSourceFilter` + `setTagFilter` + `setSearchQuery` (both Chinese query in `zh` mode and English query in `en` mode) filters accurately.
3. `getCopyPlainText(id)` returns strictly the highlight body without Markdown `>`, note text, `#tag`, or source title.
4. Focus Board same-source merge & lossless Undo:
   - Merging the 2 Source A highlights returns `{ ok: true }`, reduces total highlights from 3 to 2, joins their texts with `\n\n`, combines notes cleanly, and unions tags without duplicates.
   - `canUndo()` is `true`; `undoMerge()` returns `{ ok: true }`, restores total highlights to 3 with exact original texts, notes, and tags, and resets `canUndo()` to `false`.
5. Review Focus #5 — Cross-source merge rejection:
   - Merging a Source A highlight onto the Source B highlight returns `{ ok: false, errorKey: 'workspace.board.crossSourceError' }`, leaves highlight count at 3, and keeps `canUndo()` `false`.
6. Review Focus #4 — Mid-session language switch preserves merge & undo state:
   - Start in `'zh'`, switch to `'board'`, merge the 2 Source A cards, call `setLang('en')`: `activeTab` remains `'board'`, highlight count remains `2`, merged card text is rendered in English (joined with `\n\n`, zero leftover Chinese from seeded copy), and `undoMerge()` still restores all 3 English cards cleanly.
7. `generateMarkdown()`:
   - Contains YAML frontmatter (`---`, `title:`, `source:`, `highlights_count:`), reflects current merged state (count updates from 2 to 1 for Source A after merge), and contains zero timestamp patterns (e.g. no `YYYY-MM-DD HH:mm`).

- [ ] **Step 2: Run verification suite to confirm Task 3 tests FAIL**

Run: `node --test scripts/verify-showcase-site.mjs`
Expected: FAIL (`createWorkspaceState` undefined).

- [ ] **Step 3: Implement Sage Archive Workspace Preview UI, CSS, and JS in `site/index.html`**

- Add Workspace Preview styles to `<style>` section 5: macOS chrome bar with 3-tab switcher (`列表管理 ⌘1`, `聚焦看板 ⌘2`, `Markdown 导出`), collapsible sidebar + stream + inspector 3-column List View (`grid-template-columns` collapsing gracefully on narrow viewports), Focus Board multi-column card grid with `1.5px solid var(--primary)` drop-target ring and inline `Drop to merge` / `松手合并` badge, `36px` bottom bar with `Undo Merge (⌘Z)` button and cross-source rejection alert pill, and Markdown `<pre><code>` preview pane with `Copy Markdown` button.
- Implement `createWorkspaceState(initialLang)` and DOM controller `WorkspacePreview` inside the IIFE:
  - Wire List View filter pills, source rows, tag chips, live search input, item selection, and `Copy Text` button (via `ClipboardHelper`).
  - Wire Focus Board HTML5 Drag & Drop (`dragstart`, `dragover`, `dragleave`, `drop`, `dragend`) AND explicit accessible/touch button (`合并同源卡片` / `Merge same-source`) on mergeable cards so mobile/keyboard users get identical merge behavior.
  - Wire `⌘Z` / `Ctrl+Z` shortcut when Focus Board tab is active (ignoring inputs/textareas) and the footer Undo button.
  - Wire Markdown Export tab to live-render `generateMarkdown()` and `Copy Markdown` button.
  - Subscribe to `I18N` language changes by calling `workspace.setLang(lang)` and re-rendering without losing state.

- [ ] **Step 4: Run verification suite to confirm GREEN**

Run: `node --test scripts/verify-showcase-site.mjs`
Expected: PASS (all Task 1 + Task 2 + Task 3 tests green).

- [ ] **Step 5: Commit Task 3**

```bash
git add site/index.html scripts/verify-showcase-site.mjs
git commit -m "feat(site): add interactive Sage Archive workspace preview with board merge and markdown export"
```

---

### Task 4: Accessibility Polish, Size/Integrity Audit & Live Browser Verification

**Files:**
- Modify: `site/index.html` (only targeted fixes/polish surfaced during audit)
- Modify: `scripts/verify-showcase-site.mjs` (final accessibility, semantics, and size-budget assertions)

**Interfaces:**
- Consumes: Complete `site/index.html` from Tasks 1–3.
- Produces: Verified, production-ready `site/index.html` passing automated static/logic/a11y checks and live desktop/mobile/`file://` browser inspection.

- [ ] **Step 1: Add final accessibility, semantics, and size-budget assertions to `scripts/verify-showcase-site.mjs`**

Add tests asserting:
1. Uncompressed size of `site/index.html` is within reasonable single-file bounds (`> 15 KB` and `< 120 KB`).
2. Required ARIA & semantic attributes exist: `<main>`, `<header>`, `<footer>`, `role="tablist"`, `role="tab"`, `aria-selected`, `aria-live="polite"` (for Toast/status notices), and `@media (prefers-reduced-motion: reduce)` CSS rule.
3. No leftover `TODO` / `FIXME` / `console.log` / `TBD` markers inside `site/index.html`.
4. All internal `<a href="#...">` anchor targets resolve to matching `id="..."` attributes in `site/index.html`.

- [ ] **Step 2: Run automated verification suite**

Run: `node --test scripts/verify-showcase-site.mjs`
Expected: Identify any gaps (RED) or confirm all pass (GREEN). Fix any failing assertions in `site/index.html` cleanly and re-run until 100% PASS.

- [ ] **Step 3: Perform live browser verification (Desktop `1440×900`, Mobile `390×844`, Light/Dark, `zh`/`en`, and `file://`)**

Inspect `site/index.html` in a real browser (both via local static server and directly via `file://` path) and verify:
- Zero console errors and zero failed network requests.
- Desktop `1440×900`: Hero headline, CTAs, trust anchors, and interactive Capture Sandbox fit above the fold cleanly with zero horizontal overflow.
- Mobile `390×844`: Single-column layout has zero horizontal overflow (`document.documentElement.scrollWidth <= window.innerWidth`), readable text, and usable touch-friendly Board merge + Undo.
- End-to-end interactive check in both `zh` and `en` and both Light and Dark themes:
  - Hero `⌥⇧H` silent capture → Toast appears, pauses on hover, `Add Note` / `Undo` work, Clipboard Guard confirms intact, PDF raw/cleaned toggle works.
  - Hero `⌥⇧N` capture → `Esc` cancels without saving; `⌘↩` saves with note & tags.
  - Workspace List filters, live search, and `Copy Text` (plain text only).
  - Workspace Focus Board merge (drag or button), cross-source rejection notice, `⌘Z` Undo, mid-merge language toggle, and Markdown Export live sync + copy.
  - Quickstart Releases/Source tab toggle and command copy buttons.
- Apply any visual/UX refinements spotted during inspection and re-run `node --test scripts/verify-showcase-site.mjs`.

- [ ] **Step 4: Commit Task 4 (if any polish/test additions were made)**

```bash
git add site/index.html scripts/verify-showcase-site.mjs
git commit -m "chore(site): add final a11y audit checks and visual polish"
```
