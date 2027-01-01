import AppKit
import AppLocalization
import CaptureCoordinator
import CaptureEngine
import CoreModel
import Foundation
import KeyboardShortcuts
import Storage
import SwiftUI
import Testing
@testable import QuietslipUI

@Suite("Brand Header & Logo", .serialized)
@MainActor
struct BrandHeaderAndLogoTests {
    @Test("Bundled BrandLogo.png loads from QuietslipUI module bundle at 256×256 pixels")
    func brandLogoAssetLoadsFromModuleBundle() throws {
        let url = try #require(
            SageBrandAssets.brandLogoURL,
            "Expected BrandLogo.png to be present in QuietslipUI Bundle.module"
        )
        #expect(url.lastPathComponent == "BrandLogo.png")
        #expect(FileManager.default.fileExists(atPath: url.path))

        let image = try #require(
            SageBrandAssets.brandLogoImage,
            "Expected SageBrandAssets.brandLogoImage to load from BrandLogo.png"
        )
        let cgImage = try #require(
            image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            "Expected BrandLogo.png NSImage to decode into a CGImage"
        )
        #expect(cgImage.width == 256)
        #expect(cgImage.height == 256)
    }

    @Test("SageBrandLogo renders bundled image and fallback state with exact frame sizes")
    func sageBrandLogoRendersBundledAndFallbackStates() {
        _ = NSApplication.shared

        let logo24 = SageBrandLogo(size: 24, cornerRadius: SageRadius.defaultRadius)
        #expect(logo24.resolvedImage != nil)
        let host24 = NSHostingController(rootView: logo24)
        let size24 = host24.view.fittingSize
        #expect(abs(size24.width - 24) <= 1, "Expected 24pt width, got \(size24.width)")
        #expect(abs(size24.height - 24) <= 1, "Expected 24pt height, got \(size24.height)")

        let logo44 = SageBrandLogo(size: 44, cornerRadius: 10)
        #expect(logo44.resolvedImage != nil)
        let host44 = NSHostingController(rootView: logo44)
        let size44 = host44.view.fittingSize
        #expect(abs(size44.width - 44) <= 1, "Expected 44pt width, got \(size44.width)")
        #expect(abs(size44.height - 44) <= 1, "Expected 44pt height, got \(size44.height)")

        let fallbackLogo = SageBrandLogo(
            size: 24,
            cornerRadius: SageRadius.defaultRadius,
            usesBundledImage: false
        )
        #expect(fallbackLogo.resolvedImage == nil)
        let fallbackHost = NSHostingController(rootView: fallbackLogo)
        let fallbackSize = fallbackHost.view.fittingSize
        #expect(abs(fallbackSize.width - 24) <= 1, "Expected fallback 24pt width, got \(fallbackSize.width)")
        #expect(abs(fallbackSize.height - 24) <= 1, "Expected fallback 24pt height, got \(fallbackSize.height)")
    }

    @Test("SidebarView, MenuBarView, and OnboardingView switch localized brand names live and render SageBrandLogo")
    func sidebarMenuBarAndOnboardingRenderLocalizedBrandNamesAndBrandLogoLive() throws {
        let previousLanguage = AppLocalization.activeLanguage
        let previousShortcutsCode = KeyboardShortcuts.localizationLanguageCode
        defer {
            AppLocalization.setActiveLanguage(previousLanguage)
            KeyboardShortcuts.localizationLanguageCode = previousShortcutsCode
        }

        let (appState, repo, cleanup) = try makeAppState(isAccessibilityTrusted: true)
        defer { cleanup() }

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let sidebarWindow = makeHostedWindow(
            rootView: BrandLocalizedAppStateHost(appState: appState) {
                SidebarView(vm: vm, shortcutStore: appState.shortcutStore)
                    .frame(width: MainWindowLayout.sidebarWidth, height: 720)
            },
            size: NSSize(width: MainWindowLayout.sidebarWidth, height: 720)
        )
        defer { sidebarWindow.close() }

        let menuBarWindow = makeHostedWindow(
            rootView: BrandLocalizedAppStateHost(appState: appState) {
                MenuBarView(appState: appState)
            },
            size: NSSize(width: 400, height: 480)
        )
        defer { menuBarWindow.close() }

        let onboardingWindow = makeHostedWindow(
            rootView: BrandLocalizedAppStateHost(appState: appState) {
                OnboardingView(appState: appState)
            },
            size: OnboardingView.windowSize
        )
        defer { onboardingWindow.close() }

        let cases: [(preference: AppLanguagePreference, resolved: ResolvedLanguage, brandName: String, onboardingTitle: String)] = [
            (.en, .en, "Quietslip", "Welcome to Quietslip"),
            (.zhHans, .zhHans, "静摘", "欢迎使用静摘"),
            (.zhHant, .zhHant, "靜摘", "歡迎使用靜摘")
        ]

        for testCase in cases {
            appState.settings.languagePreference = testCase.preference
            #expect(appState.resolvedLanguage == testCase.resolved)

            renderWindow(sidebarWindow)
            renderWindow(menuBarWindow)
            renderWindow(onboardingWindow)

            // SidebarView
            let sidebarInspection = inspectViewTree(
                for: SidebarView(vm: vm, shortcutStore: appState.shortcutStore),
                language: appState.resolvedLanguage
            )
            #expect(sidebarInspection.strings.contains(testCase.brandName))
            if testCase.resolved != .en {
                #expect(!sidebarInspection.strings.contains("Quietslip"))
            }
            let sidebarLogo = try #require(
                sidebarInspection.brandLogos.first,
                "Expected SageBrandLogo in SidebarView header (\(testCase.resolved.rawValue))"
            )
            #expect(sidebarLogo.size == 24)
            #expect(sidebarLogo.cornerRadius == SageRadius.defaultRadius)
            #expect(sidebarLogo.resolvedImage != nil)

            // MenuBarView
            let menuBarInspection = inspectViewTree(
                for: MenuBarView(appState: appState),
                language: appState.resolvedLanguage
            )
            #expect(menuBarInspection.strings.contains(testCase.brandName))
            #expect(menuBarInspection.strings.contains(L10n.MenuBar.quit(language: testCase.resolved)))
            if testCase.resolved != .en {
                #expect(!menuBarInspection.strings.contains("Quietslip"))
            }
            let menuBarLogo = try #require(
                menuBarInspection.brandLogos.first,
                "Expected SageBrandLogo in MenuBarView header (\(testCase.resolved.rawValue))"
            )
            #expect(menuBarLogo.size == 24)
            #expect(menuBarLogo.cornerRadius == SageRadius.defaultRadius)
            #expect(menuBarLogo.resolvedImage != nil)

            // OnboardingView
            let onboardingInspection = inspectViewTree(
                for: OnboardingView(appState: appState),
                language: appState.resolvedLanguage
            )
            #expect(onboardingInspection.strings.contains(testCase.onboardingTitle))
            if testCase.resolved != .en {
                #expect(!onboardingInspection.strings.contains("Welcome to Quietslip"))
            }
            let onboardingLogo = try #require(
                onboardingInspection.brandLogos.first,
                "Expected SageBrandLogo in OnboardingView header (\(testCase.resolved.rawValue))"
            )
            #expect(onboardingLogo.size == 44)
            #expect(onboardingLogo.cornerRadius == 10)
            #expect(onboardingLogo.resolvedImage != nil)
        }
    }

    // MARK: - Helpers

    private struct ViewTreeInspection {
        var strings = Set<String>()
        var brandLogos: [SageBrandLogo] = []
    }

    private func makeAppState(
        isAccessibilityTrusted: Bool
    ) throws -> (AppState, SQLiteHighlightRepository, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let suiteName = "quietslip.tests.brandheader.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(
            defaults: defaults,
            systemPreferredLanguagesProvider: { ["en-US"] },
            launchPreferredLanguages: ["en-US"]
        )
        let stubAX = BrandHeaderStubAccessibilityClient(trusted: isAccessibilityTrusted)
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: BrandHeaderStubFrontmostAppProvider(),
            textExtractor: BrandHeaderStubTextExtractor(),
            sourceResolver: BrandHeaderStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/brand-header-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: BrandHeaderStubHotkeyService(),
            canRelaunchApplication: false
        )
        return (appState, repo, { defaults.removePersistentDomain(forName: suiteName) })
    }

    private func makeHostedWindow<Content: View>(
        rootView: Content,
        size: NSSize
    ) -> NSWindow {
        _ = NSApplication.shared
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sceneBridgingOptions = .all
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = hostingController
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        window.setContentSize(size)
        window.orderBack(nil)
        renderWindow(window)
        return window
    }

    private func renderWindow(_ window: NSWindow) {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
    }

    private func inspectViewTree<V: View>(
        for view: @autoclosure () -> V,
        language: ResolvedLanguage
    ) -> ViewTreeInspection {
        AppLocalization.withLanguage(language) {
            var inspection = ViewTreeInspection()
            walkSwiftUIValue(view(), depth: 0, into: &inspection)
            return inspection
        }
    }

    private func walkSwiftUIValue(_ value: Any, depth: Int, into inspection: inout ViewTreeInspection) {
        guard depth < 120 else { return }

        if let logo = value as? SageBrandLogo {
            inspection.brandLogos.append(logo)
            return
        }

        if value is Text {
            extractStringsInsideText(value, depth: 0, into: &inspection.strings)
            return
        }

        if value is AppState
            || value is AppSettings
            || value is AppShortcutStore
            || value is LibraryViewModel
            || value is Image
            || value is Color {
            return
        }

        if let forEach = value as? any BrandHeaderForEachInspectable {
            forEach.inspectBrandHeaderElements { elementView in
                walkSwiftUIValue(elementView, depth: depth + 1, into: &inspection)
            }
            return
        }

        if let view = value as? any View {
            if expandCompositeViewIfNeeded(view, depth: depth, into: &inspection) {
                return
            }
        }

        let mirror = Mirror(reflecting: value)
        for child in mirror.children {
            if child.label == "action"
                || child.label == "onSelect"
                || child.label == "onTap"
                || child.label == "onDismiss"
                || child.label == "onCancel"
                || child.label == "onConfirm" {
                continue
            }
            walkSwiftUIValue(child.value, depth: depth + 1, into: &inspection)
        }
    }

    private func expandCompositeViewIfNeeded<V: View>(
        _ view: V,
        depth: Int,
        into inspection: inout ViewTreeInspection
    ) -> Bool {
        guard V.Body.self != Never.self else { return false }
        let typeName = String(reflecting: V.self)
        guard typeName.hasPrefix("QuietslipUI.") else { return false }
        walkSwiftUIValue(view.body, depth: depth + 1, into: &inspection)
        return true
    }

    private func extractStringsInsideText(_ value: Any, depth: Int, into result: inout Set<String>) {
        guard depth < 24 else { return }
        if let text = value as? String, !text.isEmpty {
            result.insert(text)
            return
        }
        for child in Mirror(reflecting: value).children {
            extractStringsInsideText(child.value, depth: depth + 1, into: &result)
        }
    }
}

@MainActor
private struct BrandLocalizedAppStateHost<Content: View>: View {
    @ObservedObject var appState: AppState
    let content: () -> Content

    var body: some View {
        content()
            .environment(\.appLanguage, appState.resolvedLanguage)
    }
}

private protocol BrandHeaderForEachInspectable {
    @MainActor func inspectBrandHeaderElements(into visitor: (Any) -> Void)
}

extension ForEach: BrandHeaderForEachInspectable {
    @MainActor func inspectBrandHeaderElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}

private struct BrandHeaderStubAccessibilityClient: AccessibilityClient, Sendable {
    let trusted: Bool
    func isTrusted() -> Bool { trusted }
    func requestTrustPrompt() -> Bool { trusted }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct BrandHeaderStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct BrandHeaderStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct BrandHeaderStubSourceResolver: SourceResolving, Sendable {
    func resolve(app: FrontmostAppInfo) -> CapturedSource {
        CapturedSource(
            kind: .app,
            title: app.name,
            url: nil,
            filePath: nil,
            appName: app.name,
            appBundleID: app.bundleID,
            canonicalKey: "app:\(app.bundleID):\(app.name)"
        )
    }
}

private struct BrandHeaderStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
