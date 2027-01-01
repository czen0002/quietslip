# Localized Brand Name and App Logo in UI Headers Implementation Plan

> **For agentic workers:** Follow the repository's `.agents/rules/rules.md` workflow: strict serial execution (Task 1 → Task 2 → Task 3), one fresh Implementer subagent (`inherit`) and one fresh Task Reviewer subagent (`inherit`) per task, pause for user confirmation after each task commit, and run a final whole-branch review after all tasks complete. Work exclusively inside the isolated worktree `.worktrees/localized-brand-header-and-logo` on branch `feat/localized-brand-header-and-logo`.

**Goal:** Localize the in-app brand display name across `en` (`Quietslip`), `zh-Hans` (`静摘`), and `zh-Hant` (`靜摘`), and replace the placeholder green `highlighter` SF Symbol badge with a bundled full-bleed app logo across `SidebarView`, `MenuBarView`, and `OnboardingView`.

**Architecture:** Add `app.display_name` (`L10n.App.displayName(language:)`) and update `onboarding.window_title` in `AppLocalization`; extend `scripts/generate-app-icon.sh` to emit a `256×256` full-bleed sRGB `Sources/QuietslipUI/Resources/BrandLogo.png` verified by `scripts/bundle-app.sh`; expose a cached `SageBrandAssets` + `SageBrandLogo` component in `QuietslipUI` and adopt it in `SidebarView`, `MenuBarView`, and `OnboardingView`.

**Tech Stack:** Swift 5.10+ (SwiftPM, SwiftUI, AppKit, CoreGraphics, ImageIO, Swift Testing), Bash (`scripts/generate-app-icon.sh`, `scripts/bundle-app.sh`).

**Spec:** `docs/superpowers/specs/2027-01-01-localized-brand-header-and-logo-design.md`

## Global Constraints

- Target platform: macOS 14.0+ (`Package.swift`), zero Xcode.app dependency, zero third-party image dependencies.
- In-app localized display names: `en = "Quietslip"`, `zh-Hans = "静摘"`, `zh-Hant = "靜摘"`.
- Localized onboarding welcome titles: `en = "Welcome to Quietslip"`, `zh-Hans = "欢迎使用静摘"`, `zh-Hant = "歡迎使用靜摘"`.
- Preserve OS bundle identity (`AppSupport/Info.plist` `CFBundleDisplayName` / `CFBundleName == "Quietslip"`, `InfoPlist.strings`), system-settings permission copy (`"Quietslip"`), `MenuBarExtra` status bar monochrome SF Symbol `"highlighter"`, `menubar.action.quit`, and `settings.header.subtitle`.
- When running `swift test` in CLT-only environments lacking SwiftUI in the default SDK, pass `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` if `/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk` exists and `xcode-select -p` is `/Library/Developer/CommandLineTools`.

## Review Focus

- Running `scripts/generate-app-icon.sh --brand-logo-output <tmp>` without `--output` must not touch `AppSupport/AppIcon.icns`, and passing `--output <tmp>` without `--brand-logo-output` must not touch `Sources/QuietslipUI/Resources/BrandLogo.png` (pinned in Task 2).
- Paths containing spaces and empty `--brand-logo-output` values must be handled cleanly or rejected with non-zero exit code (pinned in Task 2).
- `SageBrandLogo` must render a proportional green `highlighter` fallback without crashing or collapsing its frame if the bundled logo image is unavailable (pinned in Task 3).
- `SidebarView.brandIdentityRow` must preserve titlebar drag and double-click hit-test pass-through to `WindowTitlebarInteractionNSView` (verified via `MainWindowTitlebarInteractionTests` in Task 3).
- `SidebarView`, `MenuBarView`, and `OnboardingView` must update displayed brand text live when `appLanguage` switches among `.en`, `.zhHans`, and `.zhHant` without retaining stale English `"Quietslip"` text (pinned in Task 3).

---

### Task 1: Localize In-App Brand Display Name & Onboarding Welcome Title

**Files:**
- Modify: `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`
- Modify: `Sources/AppLocalization/L10n.swift`
- Test: `Tests/AppLocalizationTests/AppLocalizationTests.swift`
- Test: `Tests/QuietslipUITests/AppLocalizationViewTests.swift`

**Interfaces:**
- Consumes: `AppLocalization.string(_:language:)`, `ResolvedLanguage`
- Produces:
  - `L10n.App.displayName(language: ResolvedLanguage? = nil) -> String`
  - Updated `L10n.Onboarding.windowTitle(language: ResolvedLanguage? = nil) -> String` values (`"Welcome to Quietslip"`, `"欢迎使用静摘"`, `"歡迎使用靜摘"`)

- [ ] **Step 1: Write the failing localization tests**

In `Tests/AppLocalizationTests/AppLocalizationTests.swift`, add assertions for `L10n.App.displayName(language:)` (in all three locales) and update the existing `L10n.Onboarding.windowTitle` assertions around lines 205–207:

```swift
#expect(L10n.App.displayName(language: .en) == "Quietslip")
#expect(L10n.App.displayName(language: .zhHans) == "静摘")
#expect(L10n.App.displayName(language: .zhHant) == "靜摘")
```

```swift
#expect(L10n.Onboarding.windowTitle(language: .zhHans) == "欢迎使用静摘")
#expect(L10n.Onboarding.windowTitle(language: .zhHant) == "歡迎使用靜摘")
#expect(L10n.Onboarding.windowTitle(language: .en) == "Welcome to Quietslip")
```

In `Tests/QuietslipUITests/AppLocalizationViewTests.swift`, update lines 160 and 253 to expect `"欢迎使用静摘"` and `"歡迎使用靜摘"` (and keep line 221 expecting `"Welcome to Quietslip"`).

- [ ] **Step 2: Run tests to verify failure (RED)**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter AppLocalizationTests`
Expected: FAIL (compile error because `L10n.App.displayName` does not exist yet, and `onboarding.window_title` mismatches).

- [ ] **Step 3: Add `app.display_name`, update `onboarding.window_title`, and implement `L10n.App.displayName`**

1. Add `"app.display_name"` under `/* App & Common Actions */` in all three `Localizable.strings`:
   - `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`: `"app.display_name" = "Quietslip";`
   - `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`: `"app.display_name" = "静摘";`
   - `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`: `"app.display_name" = "靜摘";`
2. Update `"onboarding.window_title"` in:
   - `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings` → `"欢迎使用静摘"`
   - `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings` → `"歡迎使用靜摘"`
   - Keep `en.lproj/Localizable.strings` as `"Welcome to Quietslip"`.
3. Add `public static func displayName(language: ResolvedLanguage? = nil) -> String` to `L10n.App` in `Sources/AppLocalization/L10n.swift` calling `AppLocalization.string("app.display_name", language: language)`.

- [ ] **Step 4: Run full test suite to verify pass (GREEN)**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test`
Expected: PASS (all targets green, zero failures).

- [ ] **Step 5: Commit**

```bash
git add Sources/AppLocalization/L10n.swift \
  Sources/AppLocalization/Resources/en.lproj/Localizable.strings \
  Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings \
  Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings \
  Tests/AppLocalizationTests/AppLocalizationTests.swift \
  Tests/QuietslipUITests/AppLocalizationViewTests.swift
git commit -m "feat(l10n): add localized app display name and update onboarding welcome title"
```

---

### Task 2: Brand Logo Asset Pipeline, Generation Script & Bundle Verification

**Files:**
- Modify: `scripts/generate-app-icon.sh`
- Create: `Sources/QuietslipUI/Resources/BrandLogo.png`
- Modify: `scripts/bundle-app.sh`
- Test: `Tests/AppLocalizationTests/AppIconPackagingTests.swift`

**Interfaces:**
- Consumes: `AppSupport/AppIconSource.png` (`1024×1024` full-bleed PNG)
- Produces:
  - `Sources/QuietslipUI/Resources/BrandLogo.png` (`256×256` full-bleed opaque sRGB PNG bundled via `Quietslip_QuietslipUI.bundle`)
  - CLI option `--brand-logo-output <path>` in `scripts/generate-app-icon.sh`
  - Pre-codesign verification of `BrandLogo.png` inside `Quietslip_QuietslipUI.bundle` in `scripts/bundle-app.sh`

- [ ] **Step 1: Write failing asset, generator, and bundle verification tests**

In `Tests/AppLocalizationTests/AppIconPackagingTests.swift`, add tests covering:
1. `pregeneratedBrandLogoPNGExistsAndIs256OpaqueSquare`:
   - `Sources/QuietslipUI/Resources/BrandLogo.png` exists, `CGImageSourceGetType` is `"public.png"`, dimensions are `256×256`.
   - Decoded RGBA buffer has `alpha == 255` at all four corners `(0, 0)`, `(255, 0)`, `(0, 255)`, `(255, 255)` and center `(128, 128)`.
2. `generateAppIconScriptProducesBrandLogoWithoutMutatingDefaultICNS`:
   - Run `scripts/generate-app-icon.sh` with `--input AppSupport/AppIconSource.png --brand-logo-output <tmp>/logo out/BrandLogo.png` (path with space, no `--output`).
   - Assert exit code `0`, output is a valid `256×256` opaque PNG (corners & center `alpha == 255`), and `AppSupport/AppIcon.icns` modification timestamp / bytes are untouched.
   - Also run with both `--output <tmp>/logo out/AppIcon.icns` and `--brand-logo-output <tmp>/logo out/BrandLogoBoth.png` and assert both artifacts are valid.
   - Assert existing `--output <tmp>/only.icns` (without `--brand-logo-output`) does not mutate `Sources/QuietslipUI/Resources/BrandLogo.png`.
3. `generateAppIconScriptRejectsEmptyBrandLogoOutputFlag`:
   - Passing `["--brand-logo-output", ""]` or trailing `["--brand-logo-output"]` exits non-zero.
4. `bundleScriptValidatesBundledBrandLogoBeforeSigning`:
   - `scripts/bundle-app.sh` verifies `BrandLogo.png` inside `${UI_RESOURCE_BUNDLE}/Contents/Resources/` before invoking `codesign --force --deep --sign`.

- [ ] **Step 2: Run `AppIconPackagingTests` to verify failure (RED)**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter AppIconPackagingTests`
Expected: FAIL (`BrandLogo.png` missing, `--brand-logo-output` rejected as unknown argument, `bundle-app.sh` missing `BrandLogo.png` check).

- [ ] **Step 3: Implement `--brand-logo-output` in `scripts/generate-app-icon.sh`, generate `BrandLogo.png`, and update `scripts/bundle-app.sh`**

1. In `scripts/generate-app-icon.sh`:
   - Update `usage()` to document `[--brand-logo-output <path>]`.
   - Track `OUTPUT_EXPLICIT=0`, `BRAND_LOGO_EXPLICIT=0`, `PREVIEW_EXPLICIT=0`.
   - Parse `--brand-logo-output <path>` (reject missing/empty argument with stderr message + `exit 1`).
   - Output selection rules:
     - If `OUTPUT_EXPLICIT == 0 && BRAND_LOGO_EXPLICIT == 0 && PREVIEW_EXPLICIT == 0`: generate both `AppSupport/AppIcon.icns` and `Sources/QuietslipUI/Resources/BrandLogo.png`.
     - If `OUTPUT_EXPLICIT == 1` or `PREVIEW_EXPLICIT == 1`: generate ICNS (to `OUTPUT_PATH` if `OUTPUT_EXPLICIT == 1`, or preview only) and generate brand logo ONLY if `BRAND_LOGO_EXPLICIT == 1`.
     - If `BRAND_LOGO_EXPLICIT == 1 && OUTPUT_EXPLICIT == 0 && PREVIEW_EXPLICIT == 0`: generate ONLY the `256×256` full-bleed sRGB PNG directly from `--input` using `CGInterpolationQuality.high` into a staged temp file and atomically `mv -f` to `BRAND_LOGO_OUTPUT_PATH` (skipping `.iconset`/`iconutil` and never touching `AppSupport/AppIcon.icns`).
   - Ensure the Swift render script validates square `>= 1024×1024` input before writing any output, and scales `sourceImage` directly (full-bleed, no squircle mask/shadow/margin) into a `256×256` sRGB `CGContext` with `context.interpolationQuality = .high`.
2. Run `./scripts/generate-app-icon.sh --brand-logo-output Sources/QuietslipUI/Resources/BrandLogo.png` to generate the tracked asset.
3. In `scripts/bundle-app.sh`, right after the bundled font check and before `codesign`, add a check requiring `BrandLogo.png` inside `${UI_RESOURCE_BUNDLE}/Contents/Resources/BrandLogo.png` (or `${UI_RESOURCE_BUNDLE}/Contents/Resources/Resources/BrandLogo.png`), printing a clear error to stderr and exiting `1` if missing.

- [ ] **Step 4: Run tests to verify pass (GREEN)**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter AppIconPackagingTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add scripts/generate-app-icon.sh \
  scripts/bundle-app.sh \
  Sources/QuietslipUI/Resources/BrandLogo.png \
  Tests/AppLocalizationTests/AppIconPackagingTests.swift
git commit -m "feat(assets): add BrandLogo.png generation and pre-codesign bundle verification"
```

---

### Task 3: Shared `SageBrandLogo` Component & Localized Header Integration (`SidebarView`, `MenuBarView`, `OnboardingView`)

**Files:**
- Create: `Sources/QuietslipUI/Theme/SageBrandLogo.swift`
- Modify: `Sources/QuietslipUI/Views/SidebarView.swift` (`brandIdentityRow`)
- Modify: `Sources/QuietslipUI/Views/MenuBarView.swift` (`headerSection`)
- Modify: `Sources/QuietslipUI/Views/OnboardingView.swift` (`headerSection`)
- Create: `Tests/QuietslipUITests/BrandHeaderAndLogoTests.swift`
- Modify: `Tests/QuietslipUITests/SidebarRedesignTests.swift`
- Modify: `Tests/QuietslipUITests/SecondaryViewsRedesignTests.swift`

**Interfaces:**
- Consumes:
  - `L10n.App.displayName(language:)` (Task 1)
  - `L10n.Onboarding.windowTitle(language:)` (Task 1)
  - `Sources/QuietslipUI/Resources/BrandLogo.png` via `Bundle.module` (Task 2)
- Produces:
  - `public enum SageBrandAssets` with `public static var brandLogoURL: URL?` and `public static let brandLogoImage: NSImage?`
  - `public struct SageBrandLogo: View` with `public init(size: CGFloat, cornerRadius: CGFloat, imageOverride: NSImage? = nil, usesBundledImage: Bool = true)`

- [ ] **Step 1: Write failing UI & component tests**

1. Create `Tests/QuietslipUITests/BrandHeaderAndLogoTests.swift` (`@Suite("Brand Header & Logo", .serialized)`, `@MainActor`) with tests:
   - `brandLogoAssetLoadsFromModuleBundle`:
     - `#require(SageBrandAssets.brandLogoURL)` exists and ends with `"BrandLogo.png"`.
     - `#require(SageBrandAssets.brandLogoImage)` has `cgImage` dimensions `256×256`.
   - `sageBrandLogoRendersBundledAndFallbackStates`:
     - Host `SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius)` and `SageBrandLogo(size: 44, cornerRadius: 10)` and verify fitting size matches `24×24` / `44×44` and `resolvedImage != nil`.
     - Host `SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius, usesBundledImage: false)` and verify `resolvedImage == nil` and fitting size still matches `24×24`.
   - `sidebarMenuBarAndOnboardingRenderLocalizedBrandNamesAndBrandLogoLive`:
     - For `SidebarView`, `MenuBarView`, and `OnboardingView`:
       - Verify live switching across `.en` → `.zhHans` → `.zhHant` renders `"Quietslip"` / `"静摘"` / `"靜摘"` (in `SidebarView` & `MenuBarView`) and `"Welcome to Quietslip"` / `"欢迎使用静摘"` / `"歡迎使用靜摘"` (in `OnboardingView`), and does NOT contain stale `"Quietslip"` in `SidebarView` or `OnboardingView` title when switched to Chinese. (Note: in `MenuBarView`, `"退出 Quietslip"` / `"結束 Quietslip"` intentionally stays in the quit row, so assert the exact brand header token `"静摘"` / `"靜摘"` is present and exact standalone `"Quietslip"` text node is absent in Chinese.)
       - Inspect the SwiftUI view hierarchy (mirroring existing view-tree inspection helpers in `QuietslipUITests`) to verify `SageBrandLogo` is present in `SidebarView`, `MenuBarView`, and `OnboardingView` headers.
2. Update `Tests/QuietslipUITests/SidebarRedesignTests.swift` line 540: replace `#expect(renderedStrings.contains("Quietslip"))` with `#expect(renderedStrings.contains(L10n.App.displayName(language: lang)))`.
3. Update `Tests/QuietslipUITests/SecondaryViewsRedesignTests.swift` line 66: replace `#expect(rendered.contains("Quietslip"))` with `#expect(rendered.contains(L10n.App.displayName(language: lang)))`.

- [ ] **Step 2: Run UI tests to verify failure (RED)**

Run: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test --filter BrandHeaderAndLogoTests`
Expected: FAIL (`SageBrandAssets` and `SageBrandLogo` not defined).

- [ ] **Step 3: Implement `SageBrandLogo.swift` and update `SidebarView`, `MenuBarView`, and `OnboardingView`**

1. Create `Sources/QuietslipUI/Theme/SageBrandLogo.swift`:
   - `public enum SageBrandAssets`:
     - `public static var brandLogoURL: URL?` checking `Bundle.module.url(forResource: "BrandLogo", withExtension: "png")` then `Bundle.module.url(forResource: "BrandLogo", withExtension: "png", subdirectory: "Resources")`.
     - `public static let brandLogoImage: NSImage?` loaded once from `brandLogoURL`.
   - `public struct SageBrandLogo: View`:
     - Stored properties: `size: CGFloat`, `cornerRadius: CGFloat`, `imageOverride: NSImage?`, `usesBundledImage: Bool`.
     - `internal var resolvedImage: NSImage?` returning `imageOverride ?? (usesBundledImage ? SageBrandAssets.brandLogoImage : nil)`.
     - Renders `Image(nsImage:)` with `.resizable().interpolation(.high).aspectRatio(contentMode: .fill).frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)).accessibilityHidden(true)` when `resolvedImage != nil`.
     - Fallback when `resolvedImage == nil`: `RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(SageColors.primary).frame(width: size, height: size).overlay { Image(systemName: "highlighter").font(.system(size: max(10, round(size * 0.52)), weight: .medium)).foregroundStyle(SageColors.onPrimary) }.accessibilityHidden(true)`.
2. Update `Sources/QuietslipUI/Views/SidebarView.swift` (`brandIdentityRow`):
   - Replace the `24×24` `RoundedRectangle` + `highlighter` overlay with `SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius)`.
   - Replace `Text("Quietslip")` with `Text(L10n.App.displayName(language: language))`.
   - Keep `.sageText(.titleLg, color: SageColors.onSurface)`, `.lineLimit(1)`, padding, and `.allowsHitTesting(false)`.
3. Update `Sources/QuietslipUI/Views/MenuBarView.swift` (`headerSection`):
   - Replace the `24×24` `ZStack` + `highlighter` badge with `SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius)`.
   - Replace `Text("Quietslip")` with `Text(L10n.App.displayName(language: language))`.
   - Keep `.sageText(.titleMd, color: SageColors.onSurface)`.
4. Update `Sources/QuietslipUI/Views/OnboardingView.swift` (`headerSection`):
   - Replace the `44×44` `ZStack` + `highlighter` badge with `SageBrandLogo(size: 44, cornerRadius: 10)`.
   - Keep `Text(L10n.Onboarding.windowTitle(language: language))` (now localized via Task 1).

- [ ] **Step 4: Run full verification suite (GREEN)**

Run:
1. `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test`
   Expected: PASS (100% pass across all targets, including `BrandHeaderAndLogoTests`, `SidebarRedesignTests`, `SecondaryViewsRedesignTests`, `AppLocalizationViewTests`, `MainWindowTitlebarInteractionTests`, `AppLocalizationTests`, `AppIconPackagingTests`).
2. `./scripts/bundle-app.sh`
   Expected: PASS (`Bundle ready: .../build/Quietslip.app`).
3. `codesign --verify --deep --strict build/Quietslip.app`
   Expected: exit code `0`, no errors.

- [ ] **Step 5: Commit**

```bash
git add Sources/QuietslipUI/Theme/SageBrandLogo.swift \
  Sources/QuietslipUI/Views/SidebarView.swift \
  Sources/QuietslipUI/Views/MenuBarView.swift \
  Sources/QuietslipUI/Views/OnboardingView.swift \
  Tests/QuietslipUITests/BrandHeaderAndLogoTests.swift \
  Tests/QuietslipUITests/SidebarRedesignTests.swift \
  Tests/QuietslipUITests/SecondaryViewsRedesignTests.swift
git commit -m "feat(ui): use localized brand name and app logo across sidebar, menu bar, and onboarding headers"
```
