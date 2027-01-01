# Localized Brand Name and App Logo in UI Headers Design Spec

- **Date**: 2027-01-01
- **Status**: Approved for Planning
- **Scope**: Localize the in-app brand display name across English (`Quietslip`), Simplified Chinese (`静摘`), and Traditional Chinese (`靜摘`), and replace the placeholder green `highlighter` SF Symbol badge with the actual Quietslip app logo across the three brand headers: `SidebarView`, `MenuBarView`, and `OnboardingView`.

---

## 1. Background & Goals

Currently, the three top-level brand headers in `QuietslipUI` hardcode the English string `"Quietslip"` (or `"欢迎使用 Quietslip"` / `"歡迎使用 Quietslip"` in `OnboardingView`) and render a `24×24` or `44×44` green rounded rectangle containing the SF Symbol `"highlighter"`:

- `Sources/QuietslipUI/Views/SidebarView.swift` (`brandIdentityRow`)
- `Sources/QuietslipUI/Views/MenuBarView.swift` (`headerSection`)
- `Sources/QuietslipUI/Views/OnboardingView.swift` (`headerSection`)

Meanwhile, the application already has a full-bleed `1024×1024` brand icon source (`AppSupport/AppIconSource.png`) and supports instant in-app switching across `en`, `zh-Hans`, and `zh-Hant` via `Environment(\.appLanguage)` and `AppLocalization`.

### Goals

1. **Localized in-app brand name**: Switch the displayed brand name dynamically with the active `ResolvedLanguage`:
   - `en` → `"Quietslip"`
   - `zh-Hans` → `"静摘"`
   - `zh-Hant` → `"靜摘"`
2. **Localized onboarding welcome title**: Align `onboarding.window_title` with the localized brand name (`"Welcome to Quietslip"`, `"欢迎使用静摘"`, `"歡迎使用靜摘"`).
3. **Real app logo in all three brand headers**: Replace the placeholder `highlighter` badge in `SidebarView`, `MenuBarView`, and `OnboardingView` with a shared `SageBrandLogo` component backed by a dedicated, full-bleed `256×256` sRGB PNG (`Sources/QuietslipUI/Resources/BrandLogo.png`) derived from `AppSupport/AppIconSource.png`.
4. **Deterministic tests & bundle verification**: Keep `BrandLogo.png` bundled in `Quietslip_QuietslipUI.bundle` (`Bundle.module`), verified before codesign in `scripts/bundle-app.sh`, reproducible via `scripts/generate-app-icon.sh`, and covered by unit/UI tests across all three locales.

---

## 2. Non-Goals (Preserved Unchanged)

- **OS bundle name stays English**: `AppSupport/Info.plist` (`CFBundleDisplayName` / `CFBundleName`) and `AppSupport/Localizations/*.lproj/InfoPlist.strings` continue to keep `"Quietslip"` so Finder, Dock, Spotlight, and macOS System Settings remain consistent.
- **System permission copy keeps `"Quietslip"`**: Strings instructing the user to find the app inside macOS System Settings (e.g., `settings.accessibility.not_granted_description`, `onboarding.accessibility.not_granted_description`) keep `"Quietslip"` because macOS displays `CFBundleDisplayName`.
- **Other body/menu copy unchanged**: `settings.header.subtitle`, `menubar.action.quit`, `Window("Quietslip", id: "main")`, and `MenuBarExtra("Quietslip", systemImage: "highlighter")` remain unchanged.
- **Menu bar status item icon unchanged**: The macOS status bar icon in `MenuBarExtra` stays the monochrome template SF Symbol `"highlighter"`.
- **No `NSApp.applicationIconImage` or `AppIcon.icns` in UI**: `AppIcon.icns` embeds ~10% transparent HIG margins per side plus a drop shadow, which shrinks and softens small `24×24` UI icons and degrades to a generic icon under `swift test`.

---

## 3. Detailed Design

### 3.1 Localization (`AppLocalization`)

1. **New key `app.display_name`** in all three string tables:
   - `Sources/AppLocalization/Resources/en.lproj/Localizable.strings`:
     ```strings
     "app.display_name" = "Quietslip";
     ```
   - `Sources/AppLocalization/Resources/zh-Hans.lproj/Localizable.strings`:
     ```strings
     "app.display_name" = "静摘";
     ```
   - `Sources/AppLocalization/Resources/zh-Hant.lproj/Localizable.strings`:
     ```strings
     "app.display_name" = "靜摘";
     ```
2. **New accessor in `Sources/AppLocalization/L10n.swift`** under `L10n.App`:
   ```swift
   public static func displayName(language: ResolvedLanguage? = nil) -> String {
       AppLocalization.string("app.display_name", language: language)
   }
   ```
3. **Updated `onboarding.window_title`** in Chinese string tables:
   - `en.lproj/Localizable.strings`: `"Welcome to Quietslip"` (unchanged)
   - `zh-Hans.lproj/Localizable.strings`: `"欢迎使用静摘"`
   - `zh-Hant.lproj/Localizable.strings`: `"歡迎使用靜摘"`

### 3.2 Brand Logo Asset & Generation Script

1. **Asset path & format**: `Sources/QuietslipUI/Resources/BrandLogo.png`
   - Generated directly from `AppSupport/AppIconSource.png` (`1024×1024` full-bleed PNG) using CoreGraphics sRGB RGBA context with `CGInterpolationQuality.high`.
   - Exact size: `256×256` px (covers `24pt` and `44pt` at 1x/2x/3x Retina with crisp downsampling and small binary footprint).
   - Full-bleed opaque image (no HIG transparent padding or outer shadow; corner pixels `alpha == 255`).
   - Automatically included in `Quietslip_QuietslipUI.bundle` via `Package.swift`'s existing `.process("Resources")` rule on `QuietslipUI`.
2. **Script extension (`scripts/generate-app-icon.sh`)**:
   - Add optional CLI flag `--brand-logo-output <path>`.
   - Track whether `--output` or `--brand-logo-output` was explicitly passed:
     - When **neither** `--output` nor `--brand-logo-output` is specified (default repo regeneration run), write both `AppSupport/AppIcon.icns` and `Sources/QuietslipUI/Resources/BrandLogo.png`.
     - When `--output <path>` is passed without `--brand-logo-output`, write only `<path>` (and optional `--preview-png`) so isolated tests never mutate tracked repository assets.
     - When `--brand-logo-output <path>` is passed without `--output` (and without `--preview-png`), write only the `256×256` full-bleed PNG to `<path>` without overwriting `AppSupport/AppIcon.icns`.
     - When both `--output` and `--brand-logo-output` are passed, write each artifact to its specified path.
   - Reject empty `--brand-logo-output` values with a clear stderr message and non-zero exit code.
3. **Bundle verification (`scripts/bundle-app.sh`)**:
   - Before `codesign`, verify `BrandLogo.png` is present inside `${UI_RESOURCE_BUNDLE}/Contents/Resources/BrandLogo.png` (matching the existing font verification block). Fail with a clear stderr error if missing.

### 3.3 Shared Brand Logo Component (`Sources/QuietslipUI/Theme/SageBrandLogo.swift`)

Create a focused, self-contained file `Sources/QuietslipUI/Theme/SageBrandLogo.swift` with two types:

1. **`SageBrandAssets`** (public enum):
   - `public static var brandLogoURL: URL?` — looks up `BrandLogo.png` in `Bundle.module` (`subdirectory: nil`, with fallback `subdirectory: "Resources"`).
   - `public static let brandLogoImage: NSImage?` — loads and caches the `NSImage` once from `brandLogoURL` (avoiding repeated disk reads on re-renders).
2. **`SageBrandLogo`** (public SwiftUI `View`):
   - Initializer:
     ```swift
     public init(
         size: CGFloat,
         cornerRadius: CGFloat,
         imageOverride: NSImage? = nil,
         usesBundledImage: Bool = true
     )
     ```
     (Default usage is simply `SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius)`; `imageOverride` / `usesBundledImage: false` allow unit tests to exercise both the loaded-image branch and the fallback branch deterministically without mutating bundle resources.)
   - Resolved image: `imageOverride ?? (usesBundledImage ? SageBrandAssets.brandLogoImage : nil)`.
   - When image is available:
     ```swift
     Image(nsImage: image)
         .resizable()
         .interpolation(.high)
         .aspectRatio(contentMode: .fill)
         .frame(width: size, height: size)
         .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
         .accessibilityHidden(true)
     ```
   - Fallback (only if image is `nil`):
     - Renders the previous green `RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)` filled with `SageColors.primary` and centered `Image(systemName: "highlighter")` sized proportionally (`size * 0.52`, medium weight, `SageColors.onPrimary`), also with `.accessibilityHidden(true)`.

### 3.4 View Integrations

| View | Section | Icon Change | Title Change | Preserved Behavior |
| :--- | :--- | :--- | :--- | :--- |
| `Sources/QuietslipUI/Views/SidebarView.swift` | `brandIdentityRow` | `SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius)` | `Text(L10n.App.displayName(language: language))` | `.sageText(.titleLg, color: SageColors.onSurface)`, `.lineLimit(1)`, `.allowsHitTesting(false)` for titlebar drag/double-click |
| `Sources/QuietslipUI/Views/MenuBarView.swift` | `headerSection` | `SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius)` | `Text(L10n.App.displayName(language: language))` | `.sageText(.titleMd, color: SageColors.onSurface)` |
| `Sources/QuietslipUI/Views/OnboardingView.swift` | `headerSection` | `SageBrandLogo(size: 44, cornerRadius: 10)` | `Text(L10n.Onboarding.windowTitle(language: language))` (updated strings) | `.sageText(.titleLg, color: SageColors.onSurface)`, live language switcher updates |

---

## 4. Architecture & Data Flow

```text
AppSupport/AppIconSource.png (1024×1024 source of truth)
   └─ scripts/generate-app-icon.sh
        ├─ AppSupport/AppIcon.icns (macOS HIG squircle + shadow)
        └─ Sources/QuietslipUI/Resources/BrandLogo.png (256×256 full-bleed)
             └─ SwiftPM Quietslip_QuietslipUI.bundle (Bundle.module)
                  └─ SageBrandAssets.brandLogoImage (cached NSImage)
                       └─ SageBrandLogo(size:cornerRadius:)
                            ├─ SidebarView.brandIdentityRow (24×24, r=6)
                            ├─ MenuBarView.headerSection (24×24, r=6)
                            └─ OnboardingView.headerSection (44×44, r=10)

AppState.resolvedLanguage → Environment(\.appLanguage)
   ├─ L10n.App.displayName(language:) → SidebarView, MenuBarView
   └─ L10n.Onboarding.windowTitle(language:) → OnboardingView
```

---

## 5. Testing & Verification Plan

1. **Localization tests (`Tests/AppLocalizationTests/AppLocalizationTests.swift`)**:
   - Assert `L10n.App.displayName(language:)` returns `"Quietslip"` (`.en`), `"静摘"` (`.zhHans`), `"靜摘"` (`.zhHant`).
   - Update `L10n.Onboarding.windowTitle(language:)` assertions to `"Welcome to Quietslip"` (`.en`), `"欢迎使用静摘"` (`.zhHans`), `"歡迎使用靜摘"` (`.zhHant`).
2. **Asset & packaging tests (`Tests/AppLocalizationTests/AppIconPackagingTests.swift`)**:
   - Assert `Sources/QuietslipUI/Resources/BrandLogo.png` exists, is `public.png`, dimensions are `256×256`, and all four corners + center are fully opaque (`alpha == 255`).
   - Assert `scripts/generate-app-icon.sh --input AppSupport/AppIconSource.png --output <tmp>/AppIcon.icns --brand-logo-output <tmp>/BrandLogo.png` succeeds and produces a valid `256×256` full-bleed opaque PNG.
   - Assert `--brand-logo-output` with empty value is rejected with non-zero exit code.
   - Assert `scripts/bundle-app.sh` checks `BrandLogo.png` inside `Quietslip_QuietslipUI.bundle` before `codesign`.
3. **UI tests (`Tests/QuietslipUITests/`)**:
   - Verify `SageBrandAssets.brandLogoURL` and `SageBrandAssets.brandLogoImage` resolve cleanly from `Bundle.module` with `256×256` pixel dimensions.
   - Verify `SageBrandLogo` renders without crashing in both bundled-image mode and fallback mode (`usesBundledImage: false`).
   - Update `SidebarRedesignTests.swift` and `AppLocalizationViewTests.swift` (and add `MenuBarView` localized brand header assertions) to confirm:
     - `SidebarView` renders `"Quietslip"` / `"静摘"` / `"靜摘"` per language and switches live.
     - `MenuBarView` renders `"Quietslip"` / `"静摘"` / `"靜摘"` per language and switches live.
     - `OnboardingView` renders `"Welcome to Quietslip"` / `"欢迎使用静摘"` / `"歡迎使用靜摘"` per language and switches live.
     - `SidebarView`, `MenuBarView`, and `OnboardingView` contain `SageBrandLogo` in their headers (not the legacy hardcoded `highlighter` badge when the bundled logo is present).
   - Confirm existing `MainWindowTitlebarInteractionTests` still pass (titlebar drag/double-click through `brandIdentityRow`).
4. **End-to-end build & signature check**:
   - `swift test` (with CLT SDKROOT auto-detection if needed) passes 100%.
   - `./scripts/bundle-app.sh` succeeds and `codesign --verify --deep --strict build/Quietslip.app` passes.
