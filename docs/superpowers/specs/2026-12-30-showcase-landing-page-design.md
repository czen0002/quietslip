# JustHighlights Showcase Landing Page Design

**Date**: 2026-12-30
**Status**: Approved for Planning
**Scope**: Build a single-file, self-contained, bilingual (zh-Hans / en) showcase landing page (`site/index.html`) for the open-source macOS app **JustHighlights** (v1.21.1), engineered to communicate **what it is**, **what pain points it solves**, and **how to get started** within 10 seconds, while remaining 100% portable to a standalone Git repository.

---

## 1. Problem, Goal & Success Criteria

Visitors landing on an open-source desktop utility page typically decide within **10 seconds** whether the app fits their workflow and is trustworthy enough to try. JustHighlights has distinctive native macOS advantages (non-intrusive global capture, lossless clipboard restoration, automatic PDF line-break/hyphen repair, automatic source grouping, Focus Board drag-to-merge with lossless undo, local SQLite + Markdown export), which are hard to feel from plain README bullets alone.

### Core Success Criteria
1. **0–3 seconds (What it is)**: Above-the-fold Hero makes the category, platform, and privacy posture immediately unmistakable (`Native macOS 14+ · Local SQLite · Open Source`) alongside an immediately clickable live capture sandbox.
2. **3–7 seconds (Pain points solved)**: A scannable 4-card problem-to-solution comparison plus an interactive Sage Archive workspace preview (List View, Focus Board drag-to-merge, Markdown export) lets visitors verify the workflow without downloading first.
3. **7–10 seconds (How to get started)**: A 3-step quickstart gives a direct GitHub Releases path (with copyable `xattr -cr` Gatekeeper guidance and 2-step Accessibility setup) plus a toggleable Source Build path.
4. **Zero-dependency portability**: Delivered as a single self-contained HTML file (`site/index.html`) that works identically when opened locally via `file://` (offline) or copied as `index.html` into the root of any standalone GitHub Pages / Cloudflare Pages / Vercel repository.

---

## 2. Delivery Boundary & Technical Constraints

- **Output file**: `site/index.html` inside the current repository for development, automated verification, and review. When deploying to a separate static-site repository, the user copies `site/index.html` to the target repo root as `index.html` with zero extra files required.
- **Zero external runtime assets**:
  - All CSS and JavaScript are inlined in `site/index.html`.
  - No CDN scripts, no external stylesheet links, no remote web-font blocking links, and no external image URLs.
  - Brand app icon is rendered via an inline vector `<svg>` faithfully reproducing `AppSupport/AppIconSource.png` (deep forest green rounded squircle, warm parchment sheet, dark forest text lines, warm brass highlight bar, and fountain pen nib), also encoded as an SVG Data URI `<link rel="icon">`.
- **Canonical outbound links**: All links pointing to the open-source repository use full absolute URLs so they remain valid under any hosting domain or `file://`:
  - Repository: `https://github.com/czen0002/just-highlights`
  - Latest Release: `https://github.com/czen0002/just-highlights/releases/latest`
  - All Releases: `https://github.com/czen0002/just-highlights/releases`
- **Target footprint**: Single file kept clean and lightweight (~60–95 KB uncompressed).

---

## 3. Page Architecture & 10-Second Reading Flow

The page uses **Approach A (Editorial Showcase + Live Hero Sandbox)** organized into a sticky top navigation bar and 5 tightly scoped sections:

1. **Sticky Top Navigation (`56px`)**
   - Left: Inline SVG App Icon + `JustHighlights` wordmark + version pill (`v1.21.1`).
   - Center (desktop): 3 anchor links (`痛点对比 / Why`, `功能预览 / Workspace`, `快速上手 / Quickstart`).
   - Right: Bilingual toggle (`中 / EN`), Light/Dark theme toggle, and GitHub repository icon link.
2. **Section 1 — Split Hero + Live Capture Sandbox (0–3s)**
   - Desktop layout: balanced 2-column grid (`5fr : 6fr`, `max-width: 1160px`), designed to fit comfortably above the fold on `1280×800` and `1440×900` screens. Mobile (`< 960px`): single-column vertical stack with headline + primary CTAs first, followed by the sandbox.
   - Left column:
     - Platform/open-source eyebrow pill (`macOS 14+ · Native Swift · Open Source`).
     - Editorial serif headline (`划词即存，不打断每一次深读` / `Capture highlights anywhere, without breaking your flow`).
     - Concise 2-line value proposition explaining cross-app capture (browsers, PDFs, any macOS app), automatic source grouping, and pure local storage.
     - Primary & secondary CTAs: Primary button `下载 macOS 版` / `Download for macOS` (direct link to `https://github.com/czen0002/just-highlights/releases/latest`), secondary button `查看源码` / `View on GitHub` (direct link to `https://github.com/czen0002/just-highlights`), and a quiet inline anchor below (`3 步快速上手 ↓` / `3-step quickstart ↓` → `#quickstart`).
     - 3 compact trust anchors with `tabular-nums`/icons: `原生 SwiftUI + AppKit`, `本地 SQLite + FTS5`, `零账号 · 零订阅 · 零上传`.
   - Right column: Interactive **Live Capture Sandbox** (detailed in Section 5).
3. **Section 2 — 4 Pain Points → Solutions Matrix (3–6s)**
   - `2×2` grid on desktop (`1` column on mobile) using hairline-bordered Sage Archive cards (`8px` radius, `1px solid var(--outline-variant)`).
   - Each card contrasts a familiar reading pain point (muted, brief) against JustHighlights' concrete mechanism (Forest Sage / Warm Brass accent + clean inline icon):
     1. **Context-switching breaks flow** → Global silent capture (`⌥⇧H`) + non-focus-stealing Toast; optional instant note (`⌥⇧N`).
     2. **Copy-paste overwrites clipboard & pollutes history** → Accessibility API primary extraction + lossless clipboard backup/restore marked with `org.nspasteboard.TransientType`.
     3. **PDF copy produces broken lines & split hyphens** → Automatic `PDFTextCleaner` repairs hard line breaks and hyphenated words (`knowl-\nedge` → `knowledge`) while preserving paragraphs and CJK spacing.
     4. **Highlights scattered across extensions & cloud lock-in** → Auto-grouped by browser/PDF/app source into one local `library.sqlite` file with one-click Markdown export for Obsidian, Logseq, or any editor.
4. **Section 3 — Sage Archive Workspace Preview (6–8s)**
   - Interactive native-feel app window shell with a 3-tab segmented switcher:
     - `列表管理 (⌘1)` / `List View (⌘1)`
     - `聚焦看板 (⌘2)` / `Focus Board (⌘2)`
     - `Markdown 导出` / `Markdown Export`
   - Detailed interaction contract in Section 6.
5. **Section 4 — 3-Step Quickstart (8–10s)**
   - 3 horizontal step cards on desktop (stacked on mobile), detailed in Section 8.
6. **Section 5 — Minimal Footer**
   - Transparent local storage path (`~/Library/Application Support/JustHighlights/library.sqlite`), system requirement (`macOS 14.0 Sonoma+`), supported app languages (`简体中文 / 繁體中文 / English`), and GitHub / Releases links.

---

## 4. Sage Archive Visual & Typography System

Strictly derived from `docs/stitch-redesign/sage_archive_design_system.md` so the showcase webpage feels like a natural editorial extension of the native app.

### 4.1 Color Tokens

| Semantic Token | Light Mode (Default) | Dark Mode | Role |
| :--- | :--- | :--- | :--- |
| `--bg` / `--surface` | `#F9FAF6` | `#111412` | Mineral paper page canvas |
| `--surface-lowest` | `#FFFFFF` | `#0C0F0D` | Active cards, reading canvas |
| `--surface-low` | `#F3F4F0` | `#1A1C1A` | Top bar, sidebar, muted chrome |
| `--surface-container` | `#EDEEEA` | `#1E201E` | Code blocks, inactive pills |
| `--surface-high` | `#E7E9E5` | `#282B28` | Hover surfaces, dividers |
| `--primary` | `#14422D` | `#A1D1B4` | Primary buttons, active focus |
| `--on-primary` | `#FFFFFF` | `#063824` | Text/icons on primary fill |
| `--primary-container` | `#2D5A43` | `#2D5A43` | Primary hover / active container |
| `--on-primary-container` | `#9FCFB2` | `#9FCFB2` | Accent text inside primary container |
| `--secondary` | `#8B500B` | `#FFB876` | Highlighter accents, tags |
| `--secondary-container` | `#FFEEE1` | `#4B2800` | Highlight mark fill, warm pill bg |
| `--on-secondary-container` | `#6B3B00` | `#FFBC7F` | Text inside warm highlight pills |
| `--brass` | `#C27D38` | `#FFB876` | Pen/quote stripe accent |
| `--text` | `#1A1C1A` | `#E2E3DF` | Primary ink |
| `--text-muted` | `#414943` | `#C0C9C1` | Secondary prose & metadata |
| `--outline` | `#717973` | `#8B938C` | Subtle controls |
| `--outline-variant` | `#C0C9C1` | `#414943` | `1px` hairline borders |
| `--error` | `#BA1A1A` | `#FFB4AB` | Cross-source merge rejection cue |

### 4.2 Typography & Motion
- **Display & Quotes (`--font-serif`)**: `"New York", "Newsreader", "Iowan Old Style", "Songti SC", "STSong", Georgia, serif`
- **UI & Body (`--font-sans`)**: `-apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", "Noto Sans CJK SC", system-ui, sans-serif`
- **Code, Paths & Shortcuts (`--font-mono`)**: `"SF Mono", ui-monospace, Menlo, Monaco, "Cascadia Mono", monospace` with `font-variant-numeric: tabular-nums` on counts and keycaps.
- **Elevation & Radius**: Tonal surface steps + `1px solid var(--outline-variant)` hairlines; soft shadow reserved strictly for floating Toast and Quick Note popover. Radii: `6px` controls/inputs, `8px` cards, `12px` window shells, `9999px` pills.
- **Motion**: `120ms ease-out` for hover/state changes; `220ms cubic-bezier(0.2, 0, 0, 1)` for Toast/modal entry; `150ms cubic-bezier(0.3, 0, 1, 1)` for exit. Respect `@media (prefers-reduced-motion: reduce)` by disabling transforms/animations.

---

## 5. Interactive Module 1: Hero Live Capture Sandbox

The Hero right column is a self-contained macOS reading frame that lets visitors experience JustHighlights' core capture loop in 3 seconds.

### 5.1 Built-in Sample Scenarios
A compact segmented toggle inside the sandbox switches between two realistic source documents (each fully localized for `zh` and `en`):
1. **PDF Paper (Default)** — e.g. `Designing_Local_First_Tools.pdf` (`PDF Expert`), containing realistic PDF copy artifacts: broken hard line breaks mid-sentence and split English hyphens (e.g. `knowl-\nedge`, `inter-\nrupting`) plus CJK line-wrap breaks in Chinese mode.
2. **Web Article** — e.g. `How to Take Smart Notes` (`Arc` / `Safari` with canonical URL displayed in the mini address bar).

### 5.2 Capture Flow & State Machine
- **Clipboard Guard Pill (top bar of sandbox)**: Permanently displays an existing user clipboard item (e.g., `meeting-link.com/q4` marked `Protected` / `受保护`). Upon every capture, it pulses subtly with a confirmation badge (`原剪贴板完好无损` / `Clipboard untouched`) to demonstrate lossless restoration.
- **Triggering Capture**:
  - **One-click default**: A pre-selected passage is highlighted in warm brass (`--secondary-container`) so clicking `⌥⇧H 静默捕获` (`Silent Capture`) or `⌥⇧N 捕获并批注` (`Capture + Note`) works immediately with zero friction.
  - **Real text selection**: Visitors can drag-select any substring inside the sample reading pane; the sandbox reads `window.getSelection()` constrained to the reading container and captures that exact selection (falling back cleanly to the highlighted sample passage if nothing is selected).
  - **Desktop keyboard support**: Pressing `Alt+Shift+H` (`⌥⇧H`) or `Alt+Shift+N` (`⌥⇧N`) while focus is not inside a text input triggers the corresponding sandbox action (using `event.code === 'KeyH'` / `'KeyN'` so macOS Option-key special characters like `Ó`/`˜` still match reliably).
- **Silent Capture (`⌥⇧H`)**:
  - Runs the pure `cleanPDFText(raw)` helper when in PDF mode: normalizes `\r\n`/`\r` to `\n`, preserves `\n\n` paragraph breaks, rejoins hyphenated Latin word breaks (`([A-Za-z])-\n([A-Za-z])` → `$1$2`), removes single `\n` between CJK characters without extra spaces, and replaces remaining single `\n` with a single space.
  - Adds the captured highlight to the sandbox result slot (and keeps a latest-capture count grouped under the same source).
  - Slides in a non-focus-stealing Sage Archive **Toast** at the top-right of the sandbox: auto-dismisses after `2500ms`, **pauses timer on pointer hover**, and exposes **`Add Note` / `添加批注`** and **`Undo` / `撤销`** buttons.
- **Quick Note (`⌥⇧N` or Toast `Add Note`)**:
  - Opens a floating Quick Note popover inside the sandbox with a note `<textarea>` and `#tag` input.
  - `⌘↩` / `Ctrl+Enter` or `Save` commits the highlight + note + parsed `#tags`.
  - `Esc` or `Cancel` matches real JustHighlights semantics: when opened via `⌥⇧N`, cancelling discards the unsubmitted capture; when opened from the silent Toast's `Add Note`, cancelling preserves the already-saved highlight body.
- **Before/After Cleanup Feedback**:
  - In PDF mode, the captured result card shows the cleaned quote plus a subtle toggleable or inline indicator (`PDF 断行与连字符已修复` / `PDF line breaks & hyphens repaired`) showing raw vs. cleaned preview on demand so visitors immediately understand the value.

---

## 6. Interactive Module 2: Sage Archive Workspace Preview

A realistic macOS window mockup styled with Sage Archive tokens, featuring 3 interactive modes driven by a dedicated in-memory demo dataset (3 pre-seeded highlights across 2 sources: 2 highlights from Source A and 1 highlight from Source B). Keeping this dataset separate from the Hero sandbox guarantees the Focus Board merge demo always starts in a predictable 2-same-source + 1-cross-source state.

### 6.1 List View (`⌘1`, Default)
- **Collapsible Sidebar**: Filter pills matching v1.21.1 orthogonal filters (`All`, `Annotated`, `Unannotated`), `Sources` list with counts, and `Tags` pills (`#local-first`, `#reading`, `#workflow`). Clicking any filter narrows the middle stream immediately.
- **Middle Highlight Stream**: Live Chinese/English search input (case-insensitive substring match simulating FTS5 + short-query fallback) and selectable highlight cards showing quote excerpt, note indicator, and source label.
- **Right Inspector**: Full quote, editable note preview, tags, `Open Source` badge, and working **`Copy Text`** button (copies plain highlight body only—no Markdown blockquote `>` or metadata—matching JustHighlights' exact `Copy Text` behavior, with brief `Copied` feedback).

### 6.2 Focus Board (`⌘2`)
- Auto-collapses the sidebar and switches to a responsive multi-column card grid showing the 3 demo cards (clearly labeled with their source badge: 2 cards from the same source, 1 card from a different source).
- **Same-source Drag-and-Drop Merge**:
  - Dragging Card A over same-source Card B highlights Card B with a `1.5px` Forest Sage border and displays an inline drop cue (`松手合并` / `Drop to merge`).
  - Dropping merges the two cards in order joined by a blank line (`\n\n`), concatenating distinct notes and computing the union of tags.
  - A Sage Archive bottom bar displays the status and a working **`撤销合并 (⌘Z)` / `Undo Merge (⌘Z)`** action (also triggered by pressing `⌘Z` / `Ctrl+Z` when the Board tab is active and no input is focused), which losslessly restores both original cards with their exact original text, notes, and tags.
- **Cross-source Guard**:
  - Attempting to drag a card onto a different-source card rejects the merge and displays an inline error-tinted notice (`仅支持合并同一来源的高亮` / `Only highlights from the same source can be merged`).
- **Touch / Keyboard Accessibility Parity**:
  - Because HTML5 Drag & Drop is unreliable on mobile touchscreens and unusable via keyboard alone, each same-source mergeable card also provides a subtle, always-reachable button (`合并同源卡片` / `Merge same-source` on touch/small screens or keyboard focus) that executes the exact same merge + undo pipeline.

### 6.3 Markdown Export Preview
- Live-renders the Markdown output derived from the current workspace state (so merging cards in Focus Board immediately reflects in the Markdown output!).
- Output format matches JustHighlights' actual `MarkdownExporter` (including YAML frontmatter with `title`, `source`, `highlights_count` and clean highlight blocks with optional note/tags, **without** per-highlight timestamps per v1.5 spec).
- Includes a working **`Copy Markdown`** button with copied confirmation.

---

## 7. Bilingual Internationalization (`zh` / `en`)

- **Supported locales**: `zh` (Simplified Chinese) and `en` (English).
- **Initial locale resolution**:
  1. Stored preference in `localStorage` (`jh-showcase-lang`), wrapped in `try/catch`.
  2. Browser locale (`navigator.language` starting with `zh` → `zh`, otherwise `en`).
- **Complete synchronization**:
  - Static DOM text uses `data-i18n="<key>"`; accessible labels/placeholders/titles use `data-i18n-aria="<key>"`, `data-i18n-placeholder="<key>"`, `data-i18n-title="<key>"`.
  - Switching language immediately updates `<html lang>`, `document.title`, `meta[name="description"]`, all static nodes, Hero sandbox sample documents, Workspace demo cards, active Toasts, and button labels. Workspace items are keyed by stable IDs so switching language preserves the active tab, active filter, and Focus Board merged/unmerged state while re-rendering localized copy cleanly.
  - **Strict symmetry rule**: `I18N.zh` and `I18N.en` MUST contain the exact same key set, and every `data-i18n*` attribute in the HTML MUST resolve to a defined key.

---

## 8. Quickstart Section & Footer

### 8.1 3-Step Quickstart Cards
- **Step 1 — Install (`安装应用` / `Install`)**:
  - Segmented Tab 1 (**GitHub Releases**, default):
    - Prominent download CTA linking to `https://github.com/czen0002/just-highlights/releases/latest`.
    - Concise Gatekeeper note for unsigned open-source macOS apps with a one-click copyable command:
      ```bash
      xattr -cr /Applications/JustHighlights.app
      ```
  - Segmented Tab 2 (**Build from Source** / **源码构建**):
    - Copyable 3-line terminal block:
      ```bash
      git clone https://github.com/czen0002/just-highlights.git
      cd just-highlights
      ./scripts/bundle-app.sh && open build/JustHighlights.app
      ```
    - Compact expandable `<details>` tip for fixed local codesigning (`CODESIGN_IDENTITY="JustHighlights Dev" ./scripts/bundle-app.sh`) so macOS retains Accessibility permission across rebuilds.
- **Step 2 — Grant Accessibility (`2 步完成授权` / `2-Step Permission`)**:
  - Brief guidance matching the app's native 2-step onboarding (`System Settings → Privacy & Security → Accessibility → Enable JustHighlights`).
  - Explicit local-first privacy commitment: permission is used solely to read selected text and source window metadata locally—zero telemetry, zero network requests.
- **Step 3 — Capture Anywhere (`记住两个快捷键` / `Two Shortcuts`)**:
  - Keycap pairs for `⌥⇧H` (Silent Save) and `⌥⇧N` (Capture & Note), noting shortcuts are fully customizable in Settings, and displaying the transparent local storage location (`~/Library/Application Support/JustHighlights/library.sqlite`).

---

## 9. Single-File Internal Architecture & Fallback Handling

Even within a single `site/index.html`, code is structured into clean, readable boundaries so each responsibility is isolated and verifiable:

### 9.1 CSS Architecture
1. `/* 1. Design Tokens (Sage Archive Light & Dark) */`
2. `/* 2. Reset, Base & Editorial Typography */`
3. `/* 3. Page Shell, Sticky Nav & Shared Components */`
4. `/* 4. Hero & Live Capture Sandbox */`
5. `/* 5. Pain-Point Matrix, Workspace Preview & Quickstart */`
6. `/* 6. Responsive Breakpoints (<=960px, <=680px) & Reduced Motion */`

### 9.2 JavaScript Architecture (Single Strict IIFE, Zero Globals)
1. **`StorageSafe`**: Thin `try/catch` wrapper around `localStorage` with in-memory fallback (handles private browsing or strict `file://` origins without throwing).
2. **`ClipboardHelper`**: Uses `navigator.clipboard.writeText` when available and falls back to an offscreen `<textarea>` + `document.execCommand('copy')` so one-click copy buttons work reliably even on `file://` or non-HTTPS origins.
3. **`I18N`**: Symmetrical `zh` and `en` dictionaries, `t(key, params)` interpolation, and DOM sync controller.
4. **`ThemeController`**: Detects `prefers-color-scheme`, persists user override (`jh-showcase-theme`), updates `data-theme="light" | "dark"` on `<html>` (plus an inline head script before body paint to prevent flash of wrong theme).
5. **`HeroSandbox`**: Pure `cleanPDFText(text)` utility, scenario switcher, text-selection & keyboard (`⌥⇧H` / `⌥⇧N`) listeners, Toast auto-dismiss timer with hover pause, and Quick Note modal state machine.
6. **`WorkspacePreview`**: Manages List/Board/Markdown tabs, orthogonal filters + live search, `Copy Text`, Board drag-and-drop + button merge, cross-source rejection banner, lossless Undo stack (`⌘Z`), and Markdown generator.
7. **`QuickstartController`**: Handles Releases/Source tab switching and copy-command button feedback states.

---

## 10. Verification & Acceptance Criteria

Before marking implementation complete, verify both via automated checks (executed externally via node/python during verification without modifying the single-file deliverable) and live browser inspection:

1. **Self-containment & Static Integrity**:
   - Confirm `site/index.html` contains zero external `<script src>`, `<link rel="stylesheet">`, or remote `<img src="http...">` references.
   - Confirm inline `<script>` parses cleanly with zero JS syntax errors.
   - Confirm all anchor targets (`#why`, `#workspace`, `#quickstart`) exist and all GitHub outbound URLs use full `https://github.com/czen0002/just-highlights...` paths.
2. **i18n & Logic Verification**:
   - Assert exact key parity between `I18N.zh` and `I18N.en` (0 missing/extra keys).
   - Assert every `data-i18n`, `data-i18n-aria`, `data-i18n-placeholder`, and `data-i18n-title` attribute in the DOM exists in the dictionary.
   - Unit-check `cleanPDFText` (hyphenated line break, hard newline merge, paragraph preservation, CJK line-wrap cleanup) and Board merge/undo/cross-source rejection logic.
3. **Browser & Visual Inspection**:
   - Open `site/index.html` via local HTTP and via `file://` in a browser with zero console errors.
   - Verify desktop (`1440×900`) above-the-fold composition: headline, CTAs, trust anchors, and Hero sandbox are visible cleanly without clipping or horizontal overflow.
   - Verify mobile (`390×844`): clean single-column flow, readable typography, no horizontal overflow, touch-accessible Board merge and undo.
   - Verify end-to-end interactions in both `zh` and `en`, and in both Light and Dark themes: Hero capture (`⌥⇧H` & `⌥⇧N`), Toast hover-pause / Add Note / Undo, List search & filter & `Copy Text`, Board merge & cross-source rejection & `⌘Z` Undo, Markdown preview & copy, Quickstart tab switch & command copy.
