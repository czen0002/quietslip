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

@Suite("MenuBar, Onboarding & Settings Sage Archive Redesign", .serialized)
@MainActor
struct SecondaryViewsRedesignTests {
    // MARK: - MenuBarView

    @Test("MenuBarView renders 360pt Sage Archive popover with brand casing, Ready badge, and shortcut-free action rows across all languages")
    func menuBarViewRendersSageArchiveLayoutAcrossLanguages() throws {
        let (trustedState, repo, cleanupTrusted) = try makeAppState(
            isAccessibilityTrusted: true
        )
        defer { cleanupTrusted() }

        let source = CapturedSource(
            kind: .web,
            title: "Tools for Thought & Quiet Margins",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tools"
        )
        _ = try repo.saveCaptured(
            CapturedPayload(
                quote: "Good tools disappear into the rhythm of thought.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "",
            tagNames: []
        )
        trustedState.refreshLibraryState()

        let (untrustedState, _, cleanupUntrusted) = try makeAppState(
            isAccessibilityTrusted: false
        )
        defer { cleanupUntrusted() }

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let menuBarView = MenuBarView(appState: trustedState)
            let window = makeHostedWindow(
                rootView: menuBarView.environment(\.appLanguage, lang),
                size: NSSize(width: 400, height: 480)
            )
            defer { window.close() }

            let fittingWidth = window.contentView?.fittingSize.width ?? 0
            #expect(
                abs(fittingWidth - 360) <= 2,
                "Expected MenuBarView width to be 360pt, got \(fittingWidth)pt in \(lang.rawValue)"
            )

            let rendered = collectSwiftUITextStrings(for: menuBarView, language: lang)
            #expect(rendered.contains(L10n.App.displayName(language: lang)))
            #expect(!rendered.contains("quietslip"))
            #expect(rendered.contains(L10n.MenuBar.accessibilityGranted(language: lang)))
            #expect(rendered.contains(L10n.MenuBar.recentHighlightsTitle(language: lang)))
            #expect(rendered.contains(L10n.MenuBar.clickToCopyHint(language: lang)))
            #expect(rendered.contains("Good tools disappear into the rhythm of thought."))
            #expect(rendered.contains("Tools for Thought & Quiet Margins"))
            #expect(rendered.contains(L10n.MenuBar.openMainWindow(language: lang)))
            #expect(rendered.contains(L10n.MenuBar.settings(language: lang)))
            #expect(rendered.contains(L10n.MenuBar.quit(language: lang)))
            #expect(!rendered.contains("⌘0"))
            #expect(!rendered.contains("⌘,"))
            #expect(!rendered.contains("⌘Q"))

            let untrustedRendered = collectSwiftUITextStrings(
                for: MenuBarView(appState: untrustedState),
                language: lang
            )
            #expect(untrustedRendered.contains(L10n.MenuBar.accessibilityNotGranted(language: lang)))
            #expect(untrustedRendered.contains(L10n.MenuBar.recentHighlightsEmpty(language: lang)))
        }
    }

    // MARK: - OnboardingView & AppState.presentOnboarding()

    @Test("OnboardingView uses 576×520 layout, renders localized steps, and styles SelectableSampleTextView with Newsreader")
    func onboardingViewUses576x520AndNewsreaderSamplePassage() throws {
        let previousLanguage = AppLocalization.activeLanguage
        let previousShortcutsCode = KeyboardShortcuts.localizationLanguageCode
        defer {
            AppLocalization.setActiveLanguage(previousLanguage)
            KeyboardShortcuts.localizationLanguageCode = previousShortcutsCode
        }

        let (appState, _, cleanup) = try makeAppState(
            isAccessibilityTrusted: false
        )
        defer { cleanup() }

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let onboarding = OnboardingView(appState: appState)
            let hostingController = NSHostingController(
                rootView: onboarding.environment(\.appLanguage, lang)
            )
            let fittingSize = hostingController.view.fittingSize
            #expect(
                abs(fittingSize.width - 576) <= 2,
                "Expected OnboardingView width 576pt, got \(fittingSize.width)pt"
            )
            #expect(
                abs(fittingSize.height - 520) <= 2,
                "Expected OnboardingView height 520pt, got \(fittingSize.height)pt"
            )

            let step1Strings = collectSwiftUITextStrings(for: onboarding, language: lang)
            #expect(step1Strings.contains(L10n.Onboarding.windowTitle(language: lang)))
            for removedSubtitle in [
                "Set up in two steps to capture slips and notes seamlessly from any app.",
                "两步完成配置，在任意应用中无感保存摘录与批注。",
                "兩步驟完成設定，在任意應用程式中無感儲存摘錄與批註。"
            ] {
                #expect(
                    !step1Strings.contains(removedSubtitle),
                    "OnboardingView must not render removed subtitle '\(removedSubtitle)' in \(lang.rawValue)"
                )
            }
            #expect(step1Strings.contains(OnboardingView.stepBadgeTitle(for: .accessibility, language: lang)))
            #expect(step1Strings.contains(OnboardingView.stepBadgeTitle(for: .shortcutsAndPractice, language: lang)))
            #expect(!OnboardingView.stepBadgeTitle(for: .accessibility, language: lang).hasPrefix("1. "))
            #expect(!OnboardingView.stepBadgeTitle(for: .shortcutsAndPractice, language: lang).hasPrefix("2. "))
            #expect(step1Strings.contains(L10n.Onboarding.accessibilityTitle(language: lang)))
            #expect(step1Strings.contains(L10n.Onboarding.accessibilityNotGrantedTitle(language: lang)))
            #expect(step1Strings.contains(L10n.Onboarding.openSystemSettingsButton(language: lang)))
            #expect(step1Strings.contains(L10n.Onboarding.automationTip(language: lang)))
            #expect(step1Strings.contains(L10n.Onboarding.nextButton(language: lang)))
            #expect(!step1Strings.contains("quietslip"))
        }

        // Hosted Step 1 -> Step 2 transition across ALL 3 languages:
        // verify Newsreader font, adaptive onSurface color, unclipped header/footer/sample bounds, and Finish action.
        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let (langState, _, cleanupLang) = try makeAppState(isAccessibilityTrusted: false)
            defer { cleanupLang() }

            switch lang {
            case .en:
                langState.settings.languagePreference = .en
            case .zhHans:
                langState.settings.languagePreference = .zhHans
            case .zhHant:
                langState.settings.languagePreference = .zhHant
            }

            var didDismiss = false
            let window = makeHostedWindow(
                rootView: OnboardingView(appState: langState, onDismiss: {
                    didDismiss = true
                })
                .environment(\.appLanguage, lang),
                size: NSSize(width: 576, height: 520)
            )
            defer { window.close() }

            let nextButtonProxy = try #require(
                hostedBottomRightActionProxy(in: window),
                "Expected Next button in hosted OnboardingView footer (\(lang.rawValue))"
            )
            clickViewCenter(nextButtonProxy, in: window)
            renderWindow(window, duration: 0.12)

            let sampleTextView = try #require(
                hostedSampleTextView(in: window),
                "Expected SelectableSampleTextView NSTextView in OnboardingView Step 2 (\(lang.rawValue))"
            )
            #expect(sampleTextView.string == L10n.Onboarding.samplePassage(language: lang))

            let fontName = sampleTextView.font?.fontName ?? ""
            #expect(
                fontName.localizedCaseInsensitiveContains("Newsreader"),
                "Expected SelectableSampleTextView font to use bundled Newsreader, got '\(fontName)' (\(lang.rawValue))"
            )
            #expect(sampleTextView.textColor == SageNSColors.onSurface)
            #expect(hostedRecorderCount(in: window) == 2)

            let contentView = try #require(window.contentView)
            let contentBounds = contentView.bounds

            // 1. Header language switcher is a full-height bordered SwiftUI button (no stripped NSPopUpButton)
            //    with a passive anchor NSView, matching KeyViewProxy, and strictly inside 576×520 bounds
            #expect(
                descendants(of: contentView, matching: NSPopUpButton.self).isEmpty,
                "OnboardingView must not bridge language switcher to a stripped NSPopUpButton (\(lang.rawValue))"
            )
            let anchorView = try #require(
                descendants(of: contentView, matching: OnboardingLanguageMenuAnchorNSView.self).first(where: {
                    $0.bounds.width > 0 && $0.bounds.height > 0
                }),
                "Expected passive OnboardingLanguageMenuAnchorNSView behind language switcher button (\(lang.rawValue))"
            )
            #expect(anchorView.hitTest(NSPoint(x: anchorView.bounds.midX, y: anchorView.bounds.midY)) == nil)
            #expect(anchorView.isAccessibilityElement() == false)
            let anchorFrame = anchorView.convert(anchorView.bounds, to: nil)
            #expect(
                anchorFrame.height >= 24,
                "Expected bordered language switcher button height >= 24pt in \(lang.rawValue), got \(anchorFrame.height)pt"
            )
            #expect(
                contentBounds.contains(anchorFrame),
                "Step 2 header language switcher anchor clipped in \(lang.rawValue): \(anchorFrame) vs \(contentBounds)"
            )
            let headerControlProxy = try #require(
                hostedHeaderLanguageSwitcherProxy(in: window),
                "Expected bordered language switcher KeyViewProxy in OnboardingView header (\(lang.rawValue))"
            )
            let headerControlFrame = headerControlProxy.convert(headerControlProxy.bounds, to: nil)
            #expect(
                headerControlFrame.height >= 24,
                "Expected bordered language switcher button height >= 24pt in \(lang.rawValue), got \(headerControlFrame.height)pt"
            )
            #expect(
                abs(headerControlFrame.minX - anchorFrame.minX) <= 1
                    && abs(headerControlFrame.minY - anchorFrame.minY) <= 1
                    && abs(headerControlFrame.width - anchorFrame.width) <= 1
                    && abs(headerControlFrame.height - anchorFrame.height) <= 1,
                "Expected passive anchor NSView frame \(anchorFrame) to match language switcher button frame \(headerControlFrame) (\(lang.rawValue))"
            )
            #expect(
                contentBounds.contains(headerControlFrame),
                "Step 2 header control clipped in \(lang.rawValue): \(headerControlFrame) vs \(contentBounds)"
            )
            #expect(OnboardingView.languageSwitcherAccessibilityIdentifier == "onboarding.languageSwitcher")

            // 2. Step 2 footer has two distinct visible bottom-row buttons (Back on left, Finish on right),
            //    both strictly inside contentBounds.
            let footerCandidateProxies = hostedActionProxies(in: window).filter { view in
                String(describing: type(of: view)).contains("KeyViewProxy")
                    && view.convert(view.bounds, to: nil).maxY < contentBounds.midY
            }
            let lowestMinY = try #require(
                footerCandidateProxies.map { $0.convert($0.bounds, to: nil).minY }.min(),
                "Expected footer action proxies in Step 2 (\(lang.rawValue))"
            )
            let bottomRowProxies = footerCandidateProxies
                .filter { abs($0.convert($0.bounds, to: nil).minY - lowestMinY) <= 10 }
                .sorted { lhs, rhs in
                    lhs.convert(lhs.bounds, to: nil).minX < rhs.convert(rhs.bounds, to: nil).minX
                }
            #expect(
                bottomRowProxies.count == 2,
                "Expected exactly 2 buttons (Back & Finish) on Step 2 footer row in \(lang.rawValue), found \(bottomRowProxies.count): \(bottomRowProxies.map { $0.convert($0.bounds, to: nil) })"
            )
            let backProxy = try #require(bottomRowProxies.first)
            let finishProxy = try #require(bottomRowProxies.last)
            let backFrame = backProxy.convert(backProxy.bounds, to: nil)
            let finishFrame = finishProxy.convert(finishProxy.bounds, to: nil)

            #expect(
                abs(backFrame.minY - finishFrame.minY) <= 4,
                "Expected Back and Finish on the same footer row in \(lang.rawValue): back=\(backFrame), finish=\(finishFrame)"
            )
            #expect(
                finishFrame.minX > backFrame.maxX + 100,
                "Expected distinct Back (left) and Finish (right) buttons in \(lang.rawValue): back=\(backFrame), finish=\(finishFrame)"
            )
            #expect(
                contentBounds.contains(backFrame),
                "Step 2 Back button clipped in \(lang.rawValue): \(backFrame) vs \(contentBounds)"
            )
            #expect(
                contentBounds.contains(finishFrame),
                "Step 2 Finish button clipped in \(lang.rawValue): \(finishFrame) vs \(contentBounds)"
            )

            // 3. Sample passage enclosingScrollView sits strictly inside contentBounds,
            //    cleanly above footer buttons and below header control.
            let sampleScrollView = try #require(
                sampleTextView.enclosingScrollView,
                "Expected enclosing NSScrollView for SelectableSampleTextView (\(lang.rawValue))"
            )
            let sampleScrollFrame = sampleScrollView.convert(sampleScrollView.bounds, to: nil)
            #expect(
                contentBounds.contains(sampleScrollFrame),
                "Step 2 sample scroll view clipped in \(lang.rawValue): \(sampleScrollFrame) vs \(contentBounds)"
            )
            #expect(
                sampleScrollFrame.minY >= finishFrame.maxY + 12,
                "Step 2 sample scroll view too close to or overlapping footer in \(lang.rawValue): sample=\(sampleScrollFrame), finish=\(finishFrame)"
            )
            #expect(
                sampleScrollFrame.maxY <= headerControlFrame.minY,
                "Step 2 sample scroll view overlaps header in \(lang.rawValue): sample=\(sampleScrollFrame), header=\(headerControlFrame)"
            )

            // If an outer ScrollView wraps the middle step content, verify Step 2 fits without needing to scroll.
            for scrollView in descendants(of: contentView, matching: NSScrollView.self)
                where scrollView !== sampleScrollView {
                if let documentView = scrollView.documentView {
                    #expect(
                        documentView.bounds.height <= scrollView.contentView.bounds.height + 1,
                        "Step 2 middle content overflows outer ScrollView in \(lang.rawValue): docHeight=\(documentView.bounds.height) vs viewportHeight=\(scrollView.contentView.bounds.height)"
                    )
                }
            }

            // 4. Clicking Step 2 Finish completes onboarding and invokes onDismiss
            #expect(langState.settings.hasCompletedOnboarding == false)
            #expect(didDismiss == false)
            clickViewCenter(finishProxy, in: window)
            renderWindow(window)
            #expect(
                langState.settings.hasCompletedOnboarding == true,
                "Expected clicking Step 2 Finish to set hasCompletedOnboarding = true (\(lang.rawValue))"
            )
            #expect(
                didDismiss == true,
                "Expected clicking Step 2 Finish to invoke onDismiss (\(lang.rawValue))"
            )
        }
    }

    @Test("AppState.presentOnboarding configures 576×520 transparent-titlebar Sage header window across initial open, dismiss/reuse, live language switch, and Light & Dark mode")
    func presentOnboardingConfigures576x520TransparentTitlebarWindow() throws {
        let previousLanguage = AppLocalization.activeLanguage
        let previousShortcutsCode = KeyboardShortcuts.localizationLanguageCode
        defer {
            AppLocalization.setActiveLanguage(previousLanguage)
            KeyboardShortcuts.localizationLanguageCode = previousShortcutsCode
        }

        _ = NSApplication.shared
        let (appState, _, cleanup) = try makeAppState(isAccessibilityTrusted: false)
        defer {
            appState.dismissOnboardingWindow()
            cleanup()
        }

        appState.settings.languagePreference = .en
        appState.presentOnboarding()

        let expectedEnglishTitle = L10n.Onboarding.windowTitle(language: .en)
        let onboardingWindow = try #require(
            NSApp.windows.first(where: { $0.title == expectedEnglishTitle && $0.isVisible }),
            "Expected visible onboarding NSWindow titled '\(expectedEnglishTitle)'"
        )
        defer { onboardingWindow.orderOut(nil) }

        let initialContentSize = onboardingWindow.contentRect(forFrameRect: onboardingWindow.frame).size
        #expect(
            abs(initialContentSize.width - 576) <= 2,
            "Expected onboarding NSWindow content width 576pt, got \(initialContentSize.width)pt"
        )
        #expect(
            abs(initialContentSize.height - 520) <= 2,
            "Expected onboarding NSWindow content height 520pt, got \(initialContentSize.height)pt"
        )
        #expect(onboardingWindow.title == expectedEnglishTitle)
        #expect(onboardingWindow.titleVisibility == .hidden)
        #expect(onboardingWindow.titlebarAppearsTransparent == true)
        #expect(onboardingWindow.titlebarSeparatorStyle == .none)
        #expect(onboardingWindow.backgroundColor == SageNSColors.surfaceContainerLow)
        #expect(onboardingWindow.styleMask.contains(.titled))
        #expect(onboardingWindow.styleMask.contains(.closable))
        #expect(!onboardingWindow.styleMask.contains(.fullSizeContentView))

        // Pixel-level titlebar vs header color continuity on the real AppState.presentOnboarding() window
        // in BOTH Light Mode (.aqua) and Dark Mode (.darkAqua).
        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            onboardingWindow.appearance = NSAppearance(named: appearanceName)
            renderWindow(onboardingWindow, duration: 0.1)

            let themeFrame = try #require(
                onboardingWindow.contentView?.superview,
                "Expected themeFrame superview for AppState onboarding window in \(appearanceName.rawValue)"
            )
            let themeHeight = themeFrame.bounds.height
            let titlebarPoint = NSPoint(x: 300, y: themeHeight - 14)
            let headerPoint = NSPoint(x: 300, y: themeHeight - 42)

            let titlebarPixel = try #require(
                sampleSRGBPixel(in: themeFrame, at: titlebarPoint),
                "Expected titlebar pixel sample for AppState onboarding window in \(appearanceName.rawValue)"
            )
            let headerPixel = try #require(
                sampleSRGBPixel(in: themeFrame, at: headerPoint),
                "Expected header pixel sample for AppState onboarding window in \(appearanceName.rawValue)"
            )

            let maxDiff = max(
                abs(titlebarPixel.r - headerPixel.r),
                abs(titlebarPixel.g - headerPixel.g),
                abs(titlebarPixel.b - headerPixel.b)
            )
            #expect(
                maxDiff <= 0.01,
                "Expected seamless AppState onboarding titlebar/header color in \(appearanceName.rawValue), got titlebar=(\(titlebarPixel.r), \(titlebarPixel.g), \(titlebarPixel.b)) vs header=(\(headerPixel.r), \(headerPixel.g), \(headerPixel.b)), maxDiff=\(maxDiff)"
            )
            if appearanceName == .aqua {
                #expect(titlebarPixel.r > 0.85, "Expected bright Light Mode onboarding titlebar/header, got r=\(titlebarPixel.r)")
            } else {
                #expect(titlebarPixel.r < 0.25, "Expected dark Dark Mode onboarding titlebar/header, got r=\(titlebarPixel.r)")
            }
        }

        // Dismiss -> tamper with cached NSWindow chrome -> verify detached observer does not fight it ->
        // re-open via reuse branch and verify all chrome properties are restored.
        appState.dismissOnboardingWindow()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))

        onboardingWindow.titleVisibility = .visible
        onboardingWindow.titlebarAppearsTransparent = false
        onboardingWindow.titlebarSeparatorStyle = .automatic
        onboardingWindow.backgroundColor = .systemRed
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        #expect(onboardingWindow.titleVisibility == .visible, "Expected detached onboarding observer not to mutate dismissed window")
        #expect(onboardingWindow.titlebarAppearsTransparent == false, "Expected detached onboarding observer not to mutate dismissed window")
        #expect(onboardingWindow.titlebarSeparatorStyle == .automatic, "Expected detached onboarding observer not to mutate dismissed window")

        appState.presentOnboarding()
        renderWindow(onboardingWindow)

        let reusedContentSize = onboardingWindow.contentRect(forFrameRect: onboardingWindow.frame).size
        #expect(abs(reusedContentSize.width - 576) <= 2)
        #expect(abs(reusedContentSize.height - 520) <= 2)
        #expect(onboardingWindow.title == expectedEnglishTitle)
        #expect(onboardingWindow.titleVisibility == .hidden)
        #expect(onboardingWindow.titlebarAppearsTransparent == true)
        #expect(onboardingWindow.titlebarSeparatorStyle == .none)
        #expect(onboardingWindow.backgroundColor == SageNSColors.surfaceContainerLow)

        // Live language switch while onboarding window is open updates window.title
        // without disturbing transparent titlebar chrome or hidden title visibility.
        for (preference, resolved) in [
            (AppLanguagePreference.zhHans, ResolvedLanguage.zhHans),
            (AppLanguagePreference.zhHant, ResolvedLanguage.zhHant),
            (AppLanguagePreference.en, ResolvedLanguage.en)
        ] {
            appState.settings.languagePreference = preference
            renderWindow(onboardingWindow)

            #expect(onboardingWindow.title == L10n.Onboarding.windowTitle(language: resolved))
            #expect(onboardingWindow.titleVisibility == .hidden)
            #expect(onboardingWindow.titlebarAppearsTransparent == true)
            #expect(onboardingWindow.titlebarSeparatorStyle == .none)
            #expect(onboardingWindow.backgroundColor == SageNSColors.surfaceContainerLow)
        }
    }

    @Test("OnboardingView hides redundant titled window titlebar text, auto-restores chrome via KVO, detaches cleanly, and blends titlebar/header in Light & Dark mode")
    func onboardingViewHidesHostWindowTitlebarAndBlendsHeaderChrome() throws {
        _ = NSApplication.shared
        let (appState, _, cleanup) = try makeAppState(isAccessibilityTrusted: false)
        defer { cleanup() }

        let styleMasks: [(label: String, mask: NSWindow.StyleMask, expectsFullSizeContentView: Bool)] = [
            ("titled", [.titled, .closable], false),
            ("fullSizeContentView", [.titled, .closable, .fullSizeContentView], true)
        ]

        for variant in styleMasks {
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: OnboardingView.windowSize),
                styleMask: variant.mask,
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.title = L10n.Onboarding.windowTitle(language: .en)
            defer { window.close() }

            #expect(window.titleVisibility == .visible)
            #expect(window.titlebarAppearsTransparent == false)

            let hostingController = NSHostingController(
                rootView: OnboardingView(appState: appState)
                    .environment(\.appLanguage, .en)
            )
            hostingController.sceneBridgingOptions = .all
            window.contentViewController = hostingController
            window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
            if variant.expectsFullSizeContentView {
                let titlebarInset = max(0, window.frame.height - window.contentLayoutRect.height)
                window.setContentSize(
                    NSSize(
                        width: OnboardingView.windowSize.width,
                        height: OnboardingView.windowSize.height + titlebarInset
                    )
                )
            } else {
                window.setContentSize(OnboardingView.windowSize)
            }
            window.orderBack(nil)
            renderWindow(window)

            #expect(window.titleVisibility == .hidden, "[\(variant.label)] initial titleVisibility")
            #expect(window.titlebarAppearsTransparent == true, "[\(variant.label)] initial titlebarAppearsTransparent")
            #expect(window.titlebarSeparatorStyle == .none, "[\(variant.label)] initial titlebarSeparatorStyle")
            #expect(window.backgroundColor == SageNSColors.surfaceContainerLow, "[\(variant.label)] initial backgroundColor")
            #expect(window.title == L10n.Onboarding.windowTitle(language: .en), "[\(variant.label)] preserves window title")
            #expect(
                window.styleMask.contains(.fullSizeContentView) == variant.expectsFullSizeContentView,
                "[\(variant.label)] should not mutate fullSizeContentView style mask"
            )
            #expect(window.isMovableByWindowBackground == false, "[\(variant.label)] isMovableByWindowBackground")

            // Verify passive observer NSView exists and never intercepts hit-testing or accessibility.
            let contentView = try #require(window.contentView)
            let observerView = try #require(
                descendants(of: contentView, matching: NSView.self).first(where: {
                    String(describing: type(of: $0)) == "OnboardingWindowObserverNSView"
                }),
                "[\(variant.label)] expected passive OnboardingWindowObserverNSView in hosted OnboardingView"
            )
            #expect(observerView.hitTest(NSPoint(x: observerView.bounds.midX, y: observerView.bounds.midY)) == nil)
            #expect(observerView.isAccessibilityElement() == false)

            // Resilience without didBecomeKeyNotification: verify each KVO-observed property
            // independently triggers automatic restoration.
            window.titlebarAppearsTransparent = false
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            #expect(
                window.titlebarAppearsTransparent == true,
                "[\(variant.label)] expected independent automatic restoration of titlebarAppearsTransparent"
            )

            window.titleVisibility = .visible
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            #expect(
                window.titleVisibility == .hidden,
                "[\(variant.label)] expected independent automatic restoration of titleVisibility"
            )

            window.titlebarSeparatorStyle = .automatic
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            #expect(
                window.titlebarSeparatorStyle == .none,
                "[\(variant.label)] expected independent automatic restoration of titlebarSeparatorStyle"
            )

            // Combined reset without didBecomeKeyNotification.
            window.titlebarAppearsTransparent = false
            window.titleVisibility = .visible
            window.titlebarSeparatorStyle = .automatic

            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))

            #expect(
                window.titlebarAppearsTransparent == true,
                "[\(variant.label)] expected automatic restoration of titlebarAppearsTransparent without didBecomeKeyNotification"
            )
            #expect(
                window.titleVisibility == .hidden,
                "[\(variant.label)] expected automatic restoration of titleVisibility without didBecomeKeyNotification"
            )
            #expect(
                window.titlebarSeparatorStyle == .none,
                "[\(variant.label)] expected automatic restoration of titlebarSeparatorStyle without didBecomeKeyNotification"
            )
            #expect(window.backgroundColor == SageNSColors.surfaceContainerLow)
            #expect(window.title == L10n.Onboarding.windowTitle(language: .en))

            // Pixel-level titlebar vs header color continuity in BOTH Light and Dark mode
            // for BOTH [.titled, .closable] and [.titled, .closable, .fullSizeContentView].
            for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                window.appearance = NSAppearance(named: appearanceName)
                renderWindow(window, duration: 0.1)

                let themeFrame = try #require(
                    window.contentView?.superview,
                    "[\(variant.label)] expected themeFrame superview for \(appearanceName.rawValue)"
                )
                let themeHeight = themeFrame.bounds.height
                let titlebarPoint = NSPoint(x: 300, y: themeHeight - 14)
                let headerPoint = NSPoint(x: 300, y: themeHeight - 42)

                let titlebarPixel = try #require(
                    sampleSRGBPixel(in: themeFrame, at: titlebarPoint),
                    "[\(variant.label)] expected titlebar pixel sample in \(appearanceName.rawValue)"
                )
                let headerPixel = try #require(
                    sampleSRGBPixel(in: themeFrame, at: headerPoint),
                    "[\(variant.label)] expected header pixel sample in \(appearanceName.rawValue)"
                )

                let maxDiff = max(
                    abs(titlebarPixel.r - headerPixel.r),
                    abs(titlebarPixel.g - headerPixel.g),
                    abs(titlebarPixel.b - headerPixel.b)
                )
                #expect(
                    maxDiff <= 0.01,
                    "[\(variant.label)] expected seamless titlebar/header color in \(appearanceName.rawValue), got titlebar=(\(titlebarPixel.r), \(titlebarPixel.g), \(titlebarPixel.b)) vs header=(\(headerPixel.r), \(headerPixel.g), \(headerPixel.b)), maxDiff=\(maxDiff)"
                )
                if appearanceName == .aqua {
                    #expect(titlebarPixel.r > 0.85, "[\(variant.label)] expected bright Light Mode titlebar/header, got r=\(titlebarPixel.r)")
                } else {
                    #expect(titlebarPixel.r < 0.25, "[\(variant.label)] expected dark Dark Mode titlebar/header, got r=\(titlebarPixel.r)")
                }
            }

            // Verify didBecomeKeyNotification remains idempotent and safe.
            NotificationCenter.default.post(
                name: NSWindow.didBecomeKeyNotification,
                object: window
            )
            renderWindow(window)

            #expect(window.titleVisibility == .hidden)
            #expect(window.titlebarAppearsTransparent == true)
            #expect(window.titlebarSeparatorStyle == .none)
            #expect(window.backgroundColor == SageNSColors.surfaceContainerLow)

            // Verify clean detach when view is removed from window.
            window.contentViewController = nil
            window.contentView = nil
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))

            window.titleVisibility = .visible
            window.titlebarAppearsTransparent = false
            window.titlebarSeparatorStyle = .automatic
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))

            #expect(
                window.titleVisibility == .visible,
                "[\(variant.label)] expected detached observer not to re-hide titleVisibility"
            )
            #expect(
                window.titlebarAppearsTransparent == false,
                "[\(variant.label)] expected detached observer not to re-enable titlebarAppearsTransparent"
            )
            #expect(
                window.titlebarSeparatorStyle == .automatic,
                "[\(variant.label)] expected detached observer not to re-apply titlebarSeparatorStyle"
            )
        }
    }

    @Test("OnboardingView language switcher builds native NSMenu with localized titles, checkmarks, popup positioning, and live selection across all languages")
    func onboardingViewLanguageSwitcherMenuBuildsLocalizedOptionsAndUpdatesPreferenceLive() throws {
        let previousLanguage = AppLocalization.activeLanguage
        let previousShortcutsCode = KeyboardShortcuts.localizationLanguageCode
        defer {
            AppLocalization.setActiveLanguage(previousLanguage)
            KeyboardShortcuts.localizationLanguageCode = previousShortcutsCode
        }

        let (appState, _, cleanup) = try makeAppState(isAccessibilityTrusted: false)
        defer { cleanup() }

        let allOptions = AppLanguagePreference.allCases

        for lang in ResolvedLanguage.allCases {
            for initialPreference in allOptions {
                appState.settings.languagePreference = initialPreference
                let onboarding = OnboardingView(appState: appState)
                let (menu, target) = onboarding.makeLanguageMenu(language: lang)

                withExtendedLifetime(target) {
                    #expect(menu.items.count == allOptions.count)
                    #expect(menu.items.map(\.title) == allOptions.map { $0.displayName(in: lang) })

                    for (index, option) in allOptions.enumerated() {
                        let item = menu.items[index]
                        let expectedState: NSControl.StateValue = (option == initialPreference) ? .on : .off
                        #expect(
                            item.state == expectedState,
                            "Expected state \(expectedState.rawValue) for \(option.rawValue) when selected=\(initialPreference.rawValue) in \(lang.rawValue)"
                        )
                        #expect(item.isEnabled == true)
                        #expect(item.target === target)
                        #expect(item.action == #selector(OnboardingLanguageMenuTarget.selectLanguage(_:)))
                    }

                    // Select every other option via NSMenu's action dispatch and verify live settings update
                    for (index, option) in allOptions.enumerated() {
                        menu.performActionForItem(at: index)
                        #expect(
                            appState.settings.languagePreference == option,
                            "Selecting menu item \(option.rawValue) in \(lang.rawValue) must update settings.languagePreference live"
                        )
                    }
                }
            }
        }

        // Verify Follow System (widest label in English) stays unclipped and >= 24pt tall in hosted 576×520 Step 1 across all languages
        appState.settings.languagePreference = .system
        for lang in ResolvedLanguage.allCases {
            let window = makeHostedWindow(
                rootView: OnboardingView(appState: appState).environment(\.appLanguage, lang),
                size: OnboardingView.windowSize
            )
            defer { window.close() }

            let contentView = try #require(window.contentView)
            #expect(descendants(of: contentView, matching: NSPopUpButton.self).isEmpty)
            let anchorView = try #require(
                descendants(of: contentView, matching: OnboardingLanguageMenuAnchorNSView.self).first(where: {
                    $0.bounds.width > 0 && $0.bounds.height > 0
                })
            )
            let anchorFrame = anchorView.convert(anchorView.bounds, to: nil)
            #expect(anchorFrame.height >= 24)
            #expect(contentView.bounds.contains(anchorFrame))
        }

        // Verify passive anchor NSView never intercepts hit-testing and popup origin respects coordinate orientation
        let nonFlippedAnchor = OnboardingLanguageMenuAnchorNSView(frame: NSRect(x: 0, y: 0, width: 120, height: 28))
        #expect(nonFlippedAnchor.isFlipped == false)
        #expect(nonFlippedAnchor.hitTest(NSPoint(x: 60, y: 14)) == nil)
        #expect(OnboardingView.languageMenuPopupOrigin(in: nonFlippedAnchor) == NSPoint(x: 0, y: -4))

        let flippedAnchor = FlippedTestAnchorNSView(frame: NSRect(x: 0, y: 0, width: 120, height: 28))
        #expect(flippedAnchor.isFlipped == true)
        #expect(OnboardingView.languageMenuPopupOrigin(in: flippedAnchor) == NSPoint(x: 0, y: 32))
    }

    // MARK: - SettingsView

    @Test("SettingsView renders 600×580 Stitch header without Back to Library button, 4 grouped sections, descriptions, and storage path label across all languages")
    func settingsViewRendersStitchHeaderAndSectionsWithoutBackToLibraryButton() throws {
        let previousLanguage = AppLocalization.activeLanguage
        let previousShortcutsCode = KeyboardShortcuts.localizationLanguageCode
        defer {
            AppLocalization.setActiveLanguage(previousLanguage)
            KeyboardShortcuts.localizationLanguageCode = previousShortcutsCode
        }

        let (appState, _, cleanup) = try makeAppState(
            isAccessibilityTrusted: true,
            canRelaunchApplication: true
        )
        defer { cleanup() }

        let (untrustedAppState, _, cleanupUntrusted) = try makeAppState(
            isAccessibilityTrusted: false,
            canRelaunchApplication: false
        )
        defer { cleanupUntrusted() }

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let settingsView = SettingsView(appState: appState)
            let hostingController = NSHostingController(
                rootView: settingsView.environment(\.appLanguage, lang)
            )
            let fittingSize = hostingController.view.fittingSize
            #expect(
                abs(fittingSize.width - 600) <= 2,
                "Expected SettingsView width 600pt, got \(fittingSize.width)pt"
            )
            #expect(
                abs(fittingSize.height - 580) <= 2,
                "Expected SettingsView height 580pt, got \(fittingSize.height)pt"
            )

            let rendered = collectSwiftUITextStrings(for: settingsView, language: lang)
            // Custom Stitch header (no redundant subtitle or Back to Library button)
            #expect(rendered.contains(L10n.Settings.headerTitle(language: lang)))
            #expect(!rendered.contains("Quietslip · Settings"))
            #expect(!rendered.contains("Quietslip · 设置"))
            #expect(!rendered.contains("Quietslip · 設定"))
            #expect(!rendered.contains("Back to Library"))
            #expect(!rendered.contains("返回资料库"))
            #expect(!rendered.contains("返回資料庫"))
            #expect(!rendered.contains("quietslip"))

            // 4 grouped sections
            #expect(rendered.contains(L10n.Settings.shortcutsSection(language: lang)))
            #expect(rendered.contains(L10n.Settings.resetShortcutsButton(language: lang)))
            #expect(rendered.contains(L10n.Settings.globalShortcutsGroupTitle(language: lang)))
            #expect(rendered.contains(L10n.Settings.windowShortcutsGroupTitle(language: lang)))
            #expect(rendered.contains(L10n.Settings.panelShortcutsGroupTitle(language: lang)))
            for action in AppShortcutAction.allCases {
                #expect(rendered.contains(action.localizedTitle(language: lang)))
            }
            #expect(rendered.contains(L10n.Settings.generalAndAppearanceSection(language: lang)))
            #expect(rendered.contains(L10n.Settings.accessibilitySection(language: lang)))
            #expect(rendered.contains(L10n.Settings.localStorageSection(language: lang)))

            // Toggle descriptions, setup guide prompt, and storage path label
            #expect(rendered.contains(L10n.Settings.cleanPDFLineBreaksDescription(language: lang)))
            #expect(rendered.contains(L10n.Settings.showDockIconDescription(language: lang)))
            #expect(rendered.contains(L10n.Settings.setupGuidePrompt(language: lang)))
            #expect(rendered.contains(L10n.Settings.openSetupGuideButton(language: lang)))
            #expect(rendered.contains(L10n.Settings.storagePathLabel(language: lang)))
            #expect(rendered.contains(L10n.Settings.revealInFinder(language: lang)))
            #expect(rendered.contains(appState.databaseURL.path(percentEncoded: false)))
            #expect(rendered.contains(L10n.Settings.accessibilityGranted(language: lang)))

            let untrustedRendered = collectSwiftUITextStrings(
                for: SettingsView(appState: untrustedAppState),
                language: lang
            )
            #expect(untrustedRendered.contains(L10n.Settings.accessibilityNotGranted(language: lang)))
            #expect(untrustedRendered.contains(L10n.Settings.accessibilityNotGrantedDescription(language: lang)))
        }

        // Hosted check: all 8 shortcut recorders are hosted and no action button exists in the header above the ScrollView
        let window = makeHostedWindow(
            rootView: SettingsView(appState: appState)
                .environment(\.appLanguage, .en),
            size: NSSize(width: 600, height: 580)
        )
        defer { window.close() }

        #expect(hostedRecorderCount(in: window) == 8)

        let contentView = try #require(window.contentView)
        let scrollView = try #require(
            descendants(of: contentView, matching: NSScrollView.self).first,
            "Expected ScrollView below SettingsView header"
        )
        let scrollViewFrame = scrollView.convert(scrollView.bounds, to: nil)
        let headerActionProxies = hostedActionProxies(in: window).filter { view in
            let frame = view.convert(view.bounds, to: nil)
            return frame.minY >= scrollViewFrame.maxY - 1
        }
        #expect(
            headerActionProxies.isEmpty,
            "Expected no header action buttons in SettingsView, found \(headerActionProxies.map { $0.convert($0.bounds, to: nil) })"
        )
    }

    @Test("SettingsView hides redundant titled window titlebar text, auto-restores chrome across focus/appearance resets, and blends titlebar/header in Light & Dark mode")
    func settingsViewHidesHostWindowTitlebarAndBlendsHeaderChrome() throws {
        _ = NSApplication.shared
        let (appState, _, cleanup) = try makeAppState(isAccessibilityTrusted: true)
        defer { cleanup() }

        let styleMasks: [(label: String, mask: NSWindow.StyleMask, expectsFullSizeContentView: Bool)] = [
            ("titled", [.titled, .closable], false),
            ("fullSizeContentView", [.titled, .closable, .fullSizeContentView], true)
        ]

        for variant in styleMasks {
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: SettingsView.windowSize),
                styleMask: variant.mask,
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.title = "Quietslip Settings"
            defer { window.close() }

            #expect(window.titleVisibility == .visible)
            #expect(window.titlebarAppearsTransparent == false)

            let hostingController = NSHostingController(
                rootView: SettingsView(appState: appState)
                    .environment(\.appLanguage, .en)
            )
            hostingController.sceneBridgingOptions = .all
            window.contentViewController = hostingController
            window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
            if variant.expectsFullSizeContentView {
                // Match SwiftUI Settings scene sizing: contentLayoutRect is 600×580 beneath the titlebar safe area.
                let titlebarInset = max(0, window.frame.height - window.contentLayoutRect.height)
                window.setContentSize(
                    NSSize(
                        width: SettingsView.windowSize.width,
                        height: SettingsView.windowSize.height + titlebarInset
                    )
                )
            } else {
                window.setContentSize(SettingsView.windowSize)
            }
            window.orderBack(nil)
            renderWindow(window)

            #expect(window.titleVisibility == .hidden, "[\(variant.label)] initial titleVisibility")
            #expect(window.titlebarAppearsTransparent == true, "[\(variant.label)] initial titlebarAppearsTransparent")
            #expect(window.titlebarSeparatorStyle == .none, "[\(variant.label)] initial titlebarSeparatorStyle")
            #expect(window.backgroundColor == SageNSColors.surfaceContainerLow, "[\(variant.label)] initial backgroundColor")
            #expect(window.title == "Quietslip Settings", "[\(variant.label)] preserves window title")
            #expect(
                window.styleMask.contains(.fullSizeContentView) == variant.expectsFullSizeContentView,
                "[\(variant.label)] should not mutate fullSizeContentView style mask"
            )
            #expect(window.isMovableByWindowBackground == false, "[\(variant.label)] isMovableByWindowBackground")

            // Resilience without didBecomeKeyNotification: verify each KVO-observed property
            // independently triggers automatic restoration (ensuring ObjC enum change.newValue == nil
            // fallback is exercised for titleVisibility and titlebarSeparatorStyle).
            window.titlebarAppearsTransparent = false
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            #expect(
                window.titlebarAppearsTransparent == true,
                "[\(variant.label)] expected independent automatic restoration of titlebarAppearsTransparent"
            )

            window.titleVisibility = .visible
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            #expect(
                window.titleVisibility == .hidden,
                "[\(variant.label)] expected independent automatic restoration of titleVisibility"
            )

            window.titlebarSeparatorStyle = .automatic
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            #expect(
                window.titlebarSeparatorStyle == .none,
                "[\(variant.label)] expected independent automatic restoration of titlebarSeparatorStyle"
            )

            // Combined reset without didBecomeKeyNotification: simulate SwiftUI BarAppearanceBridge
            // resetting all titlebar chrome together on app resign-active or appearance switch.
            window.titlebarAppearsTransparent = false
            window.titleVisibility = .visible
            window.titlebarSeparatorStyle = .automatic

            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))

            #expect(
                window.titlebarAppearsTransparent == true,
                "[\(variant.label)] expected automatic restoration of titlebarAppearsTransparent without didBecomeKeyNotification"
            )
            #expect(
                window.titleVisibility == .hidden,
                "[\(variant.label)] expected automatic restoration of titleVisibility without didBecomeKeyNotification"
            )
            #expect(
                window.titlebarSeparatorStyle == .none,
                "[\(variant.label)] expected automatic restoration of titlebarSeparatorStyle without didBecomeKeyNotification"
            )
            #expect(window.backgroundColor == SageNSColors.surfaceContainerLow)
            #expect(window.title == "Quietslip Settings")

            if variant.expectsFullSizeContentView {
                // Verify rendered titlebar vs header color continuity in Light and Dark mode
                // directly after external chrome resets (without didBecomeKeyNotification).
                for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
                    window.appearance = NSAppearance(named: appearanceName)
                    renderWindow(window, duration: 0.1)

                    let themeFrame = try #require(
                        window.contentView?.superview,
                        "Expected themeFrame superview for \(appearanceName.rawValue)"
                    )
                    let themeHeight = themeFrame.bounds.height
                    let titlebarPoint = NSPoint(x: 300, y: themeHeight - 14)
                    let headerPoint = NSPoint(x: 300, y: themeHeight - 42)

                    let titlebarPixel = try #require(
                        sampleSRGBPixel(in: themeFrame, at: titlebarPoint),
                        "Expected titlebar pixel sample in \(appearanceName.rawValue)"
                    )
                    let headerPixel = try #require(
                        sampleSRGBPixel(in: themeFrame, at: headerPoint),
                        "Expected header pixel sample in \(appearanceName.rawValue)"
                    )

                    let maxDiff = max(
                        abs(titlebarPixel.r - headerPixel.r),
                        abs(titlebarPixel.g - headerPixel.g),
                        abs(titlebarPixel.b - headerPixel.b)
                    )
                    #expect(
                        maxDiff <= 0.01,
                        "Expected seamless titlebar/header color in \(appearanceName.rawValue), got titlebar=(\(titlebarPixel.r), \(titlebarPixel.g), \(titlebarPixel.b)) vs header=(\(headerPixel.r), \(headerPixel.g), \(headerPixel.b)), maxDiff=\(maxDiff)"
                    )
                    if appearanceName == .aqua {
                        #expect(titlebarPixel.r > 0.85, "Expected bright Light Mode titlebar/header, got r=\(titlebarPixel.r)")
                    } else {
                        #expect(titlebarPixel.r < 0.25, "Expected dark Dark Mode titlebar/header, got r=\(titlebarPixel.r)")
                    }
                }
            }

            // Also verify didBecomeKeyNotification remains idempotent and safe.
            NotificationCenter.default.post(
                name: NSWindow.didBecomeKeyNotification,
                object: window
            )
            renderWindow(window)

            #expect(window.titleVisibility == .hidden)
            #expect(window.titlebarAppearsTransparent == true)
            #expect(window.titlebarSeparatorStyle == .none)
            #expect(window.backgroundColor == SageNSColors.surfaceContainerLow)
        }
    }

    // MARK: - Helpers

    private func makeAppState(
        isAccessibilityTrusted: Bool,
        canRelaunchApplication: Bool = false
    ) throws -> (AppState, SQLiteHighlightRepository, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let suiteName = "quietslip.tests.secondaryviews.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(
            defaults: defaults,
            systemPreferredLanguagesProvider: { ["en-US"] },
            launchPreferredLanguages: ["en-US"]
        )
        let stubAX = SecondaryViewsStubAccessibilityClient(trusted: isAccessibilityTrusted)
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: SecondaryViewsStubFrontmostAppProvider(),
            textExtractor: SecondaryViewsStubTextExtractor(),
            sourceResolver: SecondaryViewsStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/secondary-views-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: SecondaryViewsStubHotkeyService(),
            canRelaunchApplication: canRelaunchApplication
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

    private func renderWindow(_ window: NSWindow, duration: TimeInterval = 0.06) {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.recalculateKeyViewLoop()
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
    }

    private func sampleSRGBPixel(
        in view: NSView,
        at point: NSPoint
    ) -> (r: CGFloat, g: CGFloat, b: CGFloat)? {
        guard view.bounds.width > 0, view.bounds.height > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            return nil
        }
        view.cacheDisplay(in: view.bounds, to: rep)

        let scaleX = CGFloat(rep.pixelsWide) / view.bounds.width
        let scaleY = CGFloat(rep.pixelsHigh) / view.bounds.height
        let px = min(max(Int((point.x * scaleX).rounded()), 0), rep.pixelsWide - 1)
        let topDownY = view.isFlipped ? point.y : (view.bounds.height - point.y)
        let py = min(max(Int((topDownY * scaleY).rounded()), 0), rep.pixelsHigh - 1)

        guard let color = rep.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) else {
            return nil
        }
        return (color.redComponent, color.greenComponent, color.blueComponent)
    }

    private func descendants<T: NSView>(of view: NSView, matching type: T.Type) -> [T] {
        var result: [T] = []
        if let typed = view as? T {
            result.append(typed)
        }
        for subview in view.subviews {
            result.append(contentsOf: descendants(of: subview, matching: type))
        }
        return result
    }

    private func hostedRecorderCount(in window: NSWindow) -> Int {
        guard let rootView = window.contentView else { return 0 }
        return descendants(of: rootView, matching: SageShortcutRecorderNSView.self).count
    }

    private func hostedSampleTextView(in window: NSWindow) -> NSTextView? {
        guard let rootView = window.contentView else { return nil }
        return descendants(of: rootView, matching: NSTextView.self)
            .first(where: { !$0.isEditable && $0.isSelectable })
    }

    private func hostedActionProxies(in window: NSWindow) -> [NSView] {
        guard let rootView = window.contentView else { return [] }
        return descendants(of: rootView, matching: NSView.self).filter { view in
            (String(describing: type(of: view)).contains("KeyViewProxy") || view is NSButton)
                && view.bounds.width > 0
                && view.bounds.height > 0
        }
    }

    private func hostedHeaderLanguageSwitcherProxy(in window: NSWindow) -> NSView? {
        guard let rootView = window.contentView else { return nil }
        let contentBounds = rootView.bounds
        return hostedActionProxies(in: window)
            .filter { view in
                let frame = view.convert(view.bounds, to: nil)
                return String(describing: type(of: view)).contains("KeyViewProxy")
                    && frame.minY > contentBounds.midY
                    && frame.midX > contentBounds.midX
            }
            .max { lhs, rhs in
                let lhsFrame = lhs.convert(lhs.bounds, to: nil)
                let rhsFrame = rhs.convert(rhs.bounds, to: nil)
                if abs(lhsFrame.maxY - rhsFrame.maxY) > 10 {
                    return lhsFrame.maxY < rhsFrame.maxY
                }
                return lhsFrame.maxX < rhsFrame.maxX
            }
    }

    private func hostedBottomRightActionProxy(in window: NSWindow) -> NSView? {
        hostedActionProxies(in: window).max { lhs, rhs in
            let lhsFrame = lhs.convert(lhs.bounds, to: nil)
            let rhsFrame = rhs.convert(rhs.bounds, to: nil)
            if abs(lhsFrame.minY - rhsFrame.minY) > 10 {
                return lhsFrame.minY > rhsFrame.minY
            }
            return lhsFrame.maxX < rhsFrame.maxX
        }
    }

    private func clickViewCenter(_ view: NSView, in window: NSWindow) {
        let centerInView = NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        let pointInWindow = view.convert(centerInView, to: nil)
        let timestamp = ProcessInfo.processInfo.systemUptime
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: pointInWindow,
            modifierFlags: [],
            timestamp: timestamp,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1.0
        ) {
            window.sendEvent(down)
        }
        if let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: pointInWindow,
            modifierFlags: [],
            timestamp: timestamp + 0.01,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 0.0
        ) {
            window.sendEvent(up)
        }
    }

    private func collectSwiftUITextStrings<V: View>(
        for view: @autoclosure () -> V,
        language: ResolvedLanguage
    ) -> Set<String> {
        AppLocalization.withLanguage(language) {
            var result = Set<String>()
            walkSwiftUIValue(view(), depth: 0, into: &result)
            return result
        }
    }

    private func walkSwiftUIValue(_ value: Any, depth: Int, into result: inout Set<String>) {
        guard depth < 120 else { return }

        if value is Text {
            extractStringsInsideText(value, depth: 0, into: &result)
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

        if let forEach = value as? any SecondaryViewsForEachInspectable {
            forEach.inspectSecondaryElements { elementView in
                walkSwiftUIValue(elementView, depth: depth + 1, into: &result)
            }
            return
        }

        if let view = value as? any View {
            if expandCompositeViewIfNeeded(view, depth: depth, into: &result) {
                return
            }
        }

        let mirror = Mirror(reflecting: value)
        for child in mirror.children {
            if child.label == "action" || child.label == "onDismiss" || child.label == "onSave" {
                continue
            }
            walkSwiftUIValue(child.value, depth: depth + 1, into: &result)
        }
    }

    private func expandCompositeViewIfNeeded<V: View>(
        _ view: V,
        depth: Int,
        into result: inout Set<String>
    ) -> Bool {
        guard V.Body.self != Never.self else { return false }
        let typeName = String(reflecting: V.self)
        guard typeName.hasPrefix("QuietslipUI.") else { return false }
        walkSwiftUIValue(view.body, depth: depth + 1, into: &result)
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

private protocol SecondaryViewsForEachInspectable {
    @MainActor func inspectSecondaryElements(into visitor: (Any) -> Void)
}

extension ForEach: SecondaryViewsForEachInspectable {
    @MainActor func inspectSecondaryElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}

private struct SecondaryViewsStubAccessibilityClient: AccessibilityClient, Sendable {
    let trusted: Bool
    func isTrusted() -> Bool { trusted }
    func requestTrustPrompt() -> Bool { trusted }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct SecondaryViewsStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct SecondaryViewsStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct SecondaryViewsStubSourceResolver: SourceResolving, Sendable {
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

private struct SecondaryViewsStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}

private final class FlippedTestAnchorNSView: NSView {
    override var isFlipped: Bool { true }
}
