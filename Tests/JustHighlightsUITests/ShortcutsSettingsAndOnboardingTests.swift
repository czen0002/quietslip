import AppKit
import AppLocalization
import CaptureCoordinator
import CaptureEngine
import CoreModel
import Foundation
import Storage
import SwiftUI
import Testing
@testable import JustHighlightsUI

@Suite("Settings & Onboarding Customizable Shortcuts", .serialized)
@MainActor
struct ShortcutsSettingsAndOnboardingTests {
    @Test("SettingsView renders all 8 shortcuts in 3 scoped groups within 600×580 window across all languages")
    func settingsViewRendersAllEightShortcutsInThreeGroupsWithin600x580WindowAcrossAllLanguages() throws {
        let (appState, cleanup) = try makeAppState()
        defer { cleanup() }

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let settingsView = SettingsView(appState: appState)
            let hostingController = NSHostingController(
                rootView: settingsView.environment(\.appLanguage, lang)
            )
            let fittingSize = hostingController.view.fittingSize
            #expect(
                abs(fittingSize.width - 600) <= 2,
                "Expected SettingsView width 600pt in \(lang.rawValue), got \(fittingSize.width)pt"
            )
            #expect(
                abs(fittingSize.height - 580) <= 2,
                "Expected SettingsView height 580pt in \(lang.rawValue), got \(fittingSize.height)pt"
            )

            let rendered = collectSwiftUITextStrings(for: settingsView, language: lang)
            #expect(rendered.contains(L10n.Settings.shortcutsSection(language: lang)))
            #expect(rendered.contains(L10n.Settings.resetShortcutsButton(language: lang)))

            // 3 scoped group headers & subtitles
            #expect(rendered.contains(L10n.Settings.globalShortcutsGroupTitle(language: lang)))
            #expect(rendered.contains(L10n.Settings.globalShortcutsGroupSubtitle(language: lang)))
            #expect(rendered.contains(L10n.Settings.windowShortcutsGroupTitle(language: lang)))
            #expect(rendered.contains(L10n.Settings.windowShortcutsGroupSubtitle(language: lang)))
            #expect(rendered.contains(L10n.Settings.panelShortcutsGroupTitle(language: lang)))
            #expect(rendered.contains(L10n.Settings.panelShortcutsGroupSubtitle(language: lang)))

            // All 8 actions' localized titles and descriptions
            for action in AppShortcutAction.allCases {
                #expect(
                    rendered.contains(action.localizedTitle(language: lang)),
                    "Missing localized title for \(action.rawValue) in \(lang.rawValue)"
                )
                #expect(
                    rendered.contains(action.localizedDescription(language: lang)),
                    "Missing localized description for \(action.rawValue) in \(lang.rawValue)"
                )
            }

            // Hosted NSWindow check: 600×580 bounds and exactly 8 SageShortcutRecorderNSView controls
            let window = makeHostedWindow(
                rootView: settingsView.environment(\.appLanguage, lang),
                size: SettingsView.windowSize
            )
            defer { window.close() }

            let contentSize = try #require(window.contentView?.bounds.size)
            #expect(abs(contentSize.width - 600) <= 2)
            #expect(abs(contentSize.height - 580) <= 2)

            let recorders = hostedRecorders(in: window)
            #expect(
                recorders.count == 8,
                "Expected 8 SageShortcutRecorderNSView instances in SettingsView (\(lang.rawValue)), found \(recorders.count)"
            )
            #expect(legacyRecorderCount(in: window) == 0)

            let displayedShortcuts = Set(recorders.map(\.displayedText))
            for action in AppShortcutAction.allCases {
                let expected = try #require(appState.shortcutStore.displayString(for: action))
                #expect(displayedShortcuts.contains(expected))
            }

            let recorderLabels = Set(recorders.compactMap { $0.accessibilityLabel() })
            for action in AppShortcutAction.allCases {
                #expect(recorderLabels.contains(action.localizedTitle(language: lang)))
            }
        }
    }

    @Test("SettingsView displays inline amber conflict warnings, resets all defaults, and refreshes conflicts on didBecomeKey")
    func settingsViewDisplaysInlineAmberConflictWarningAndResetsAllDefaults() throws {
        let cmdSpace = ShortcutKeyCombo(key: .space, modifiers: [.command])
        let cmdQ = ShortcutKeyCombo(key: .q, modifiers: [.command])
        let cmdOne = ShortcutKeyCombo(key: .one, modifiers: [.command])

        let mockSystemShortcuts = MutableSystemShortcutsBox(shortcuts: [cmdSpace])
        let detector = ShortcutConflictDetector(
            systemShortcutsProvider: { mockSystemShortcuts.shortcuts },
            mainMenuEntriesProvider: {
                [MainMenuShortcutEntry(title: "Quit JustHighlights", combo: cmdQ, managedAction: nil)]
            }
        )
        let store = AppShortcutStore.makeEphemeralDefault(conflictDetector: detector)
        let (appState, cleanup) = try makeAppState(shortcutStore: store)
        defer { cleanup() }

        // Initial state: defaults, no conflicts
        #expect(store.hasCustomOrDisabledBindings == false)
        #expect(store.conflicts.isEmpty == true)
        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let initialRendered = collectSwiftUITextStrings(
                for: SettingsView(appState: appState),
                language: lang
            )
            #expect(!initialRendered.contains(L10n.ShortcutRecorder.conflictSystemInline(language: lang)))
        }

        // Assign Cmd+Space to .toggleSidebar -> system conflict warning appears across all 3 locales
        store.set(cmdSpace, for: .toggleSidebar)
        #expect(store.hasCustomOrDisabledBindings == true)
        #expect(store.conflicts[.toggleSidebar] == [.systemShortcut])

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let rendered = collectSwiftUITextStrings(
                for: SettingsView(appState: appState),
                language: lang
            )
            #expect(
                rendered.contains(L10n.ShortcutRecorder.conflictSystemInline(language: lang)),
                "Expected inline system conflict warning in \(lang.rawValue)"
            )
        }

        // Also verify app-shortcut conflict and reserved-menu-item conflict inline messages
        store.set(cmdSpace, for: .toggleBoardMode)
        store.set(cmdQ, for: .focusSearch)
        #expect(store.conflicts[.toggleSidebar]?.contains(.appShortcut(.toggleBoardMode)) == true)
        #expect(store.conflicts[.focusSearch]?.contains(.reservedMenuItem(title: "Quit JustHighlights")) == true)

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let rendered = collectSwiftUITextStrings(
                for: SettingsView(appState: appState),
                language: lang
            )
            #expect(
                rendered.contains(
                    L10n.ShortcutRecorder.conflictAppInline(
                        AppShortcutAction.toggleBoardMode.localizedTitle(language: lang),
                        language: lang
                    )
                )
            )
            #expect(
                rendered.contains(
                    L10n.ShortcutRecorder.conflictMenuInline("Quit JustHighlights", language: lang)
                )
            )
        }

        // Host SettingsView while custom & conflicting bindings exist, then click the Reset to Defaults button in UI
        let settingsWindow = makeHostedWindow(
            rootView: SettingsView(appState: appState).environment(\.appLanguage, .en),
            size: SettingsView.windowSize
        )
        let unrelatedWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        unrelatedWindow.isReleasedWhenClosed = false
        defer {
            settingsWindow.close()
            unrelatedWindow.close()
        }

        let resetButtonProxy = try #require(
            hostedTopRightScrollActionProxy(in: settingsWindow),
            "Expected Reset to Defaults button proxy inside SettingsView ScrollView"
        )
        clickViewCenter(resetButtonProxy, in: settingsWindow)
        renderWindow(settingsWindow, duration: 0.1)

        // Reset to Defaults restores all 8 bindings and clears conflict warnings
        for action in AppShortcutAction.allCases {
            #expect(store.combo(for: action) == action.defaultCombo)
        }
        #expect(store.combo(for: .toggleSidebar) == cmdOne)
        #expect(store.hasCustomOrDisabledBindings == false)
        #expect(store.conflicts.isEmpty == true)

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let resetRendered = collectSwiftUITextStrings(
                for: SettingsView(appState: appState),
                language: lang
            )
            #expect(!resetRendered.contains(L10n.ShortcutRecorder.conflictSystemInline(language: lang)))
            #expect(!resetRendered.contains(L10n.ShortcutRecorder.conflictMenuInline("Quit JustHighlights", language: lang)))
        }

        // Live conflict refresh on NSWindow.didBecomeKeyNotification for the Settings window
        #expect(store.conflicts[.toggleSidebar] == nil)

        // System shortcuts change externally so Cmd+1 (default .toggleSidebar) now conflicts
        mockSystemShortcuts.shortcuts = [cmdOne]

        // Unrelated window becoming key should not trigger SettingsView's refresh
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: unrelatedWindow)
        renderWindow(settingsWindow)
        #expect(store.conflicts[.toggleSidebar] == nil)

        // Settings window becoming key refreshes conflicts live
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: settingsWindow)
        renderWindow(settingsWindow)
        #expect(store.conflicts[.toggleSidebar] == [.systemShortcut])

        let afterBecomeKeyRendered = collectSwiftUITextStrings(
            for: SettingsView(appState: appState),
            language: .en
        )
        #expect(afterBecomeKeyRendered.contains(L10n.ShortcutRecorder.conflictSystemInline(language: .en)))

        // Removing the system conflict and re-activating Settings window clears it live
        mockSystemShortcuts.shortcuts = []
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: settingsWindow)
        renderWindow(settingsWindow)
        #expect(store.conflicts[.toggleSidebar] == nil)

        // Re-appearing SettingsView also refreshes conflicts via .onAppear
        mockSystemShortcuts.shortcuts = [cmdOne]
        #expect(store.conflicts[.toggleSidebar] == nil)
        let reopenedWindow = makeHostedWindow(
            rootView: SettingsView(appState: appState).environment(\.appLanguage, .en),
            size: SettingsView.windowSize
        )
        defer { reopenedWindow.close() }
        #expect(store.conflicts[.toggleSidebar] == [.systemShortcut])
    }

    @Test("Onboarding Step 2 uses SageShortcutRecorder and reflects custom and cleared shortcuts in sample passage across all languages")
    func onboardingStep2UsesSageShortcutRecorderAndReflectsCustomAndClearedShortcutsInSamplePassage() throws {
        let ctrlShiftH = ShortcutKeyCombo(key: .h, modifiers: [.control, .shift])
        let ctrlShiftN = ShortcutKeyCombo(key: .n, modifiers: [.control, .shift])

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let store = AppShortcutStore.makeEphemeralDefault()
            let (appState, cleanup) = try makeAppState(shortcutStore: store)
            defer { cleanup() }

            switch lang {
            case .en:
                appState.settings.languagePreference = .en
            case .zhHans:
                appState.settings.languagePreference = .zhHans
            case .zhHant:
                appState.settings.languagePreference = .zhHant
            }

            let window = makeHostedWindow(
                rootView: OnboardingView(appState: appState).environment(\.appLanguage, lang),
                size: OnboardingView.windowSize
            )
            defer { window.close() }

            // Advance from Step 1 to Step 2
            let nextButtonProxy = try #require(
                hostedBottomRightActionProxy(in: window),
                "Expected Next button in hosted OnboardingView footer (\(lang.rawValue))"
            )
            clickViewCenter(nextButtonProxy, in: window)
            renderWindow(window, duration: 0.1)

            let recorders = hostedRecorders(in: window)
            #expect(
                recorders.count == 2,
                "Expected 2 SageShortcutRecorderNSView controls in Onboarding Step 2 (\(lang.rawValue)), found \(recorders.count)"
            )
            #expect(legacyRecorderCount(in: window) == 0)

            let sampleTextView = try #require(
                hostedSampleTextView(in: window),
                "Expected SelectableSampleTextView NSTextView in Onboarding Step 2 (\(lang.rawValue))"
            )
            #expect(
                sampleTextView.string == L10n.Onboarding.samplePassage(
                    quickSaveShortcut: "⌥⇧H",
                    captureWithNoteShortcut: "⌥⇧N",
                    language: lang
                )
            )

            // Custom shortcuts reflected live in recorders and sample passage
            store.set(ctrlShiftH, for: .captureSilent)
            store.set(ctrlShiftN, for: .captureWithNote)
            renderWindow(window)

            let updatedRecorders = hostedRecorders(in: window)
            #expect(Set(updatedRecorders.map(\.displayedText)) == Set(["⌃⇧H", "⌃⇧N"]))
            #expect(sampleTextView.string.contains("⌃⇧H"))
            #expect(sampleTextView.string.contains("⌃⇧N"))
            #expect(
                sampleTextView.string == L10n.Onboarding.samplePassage(
                    quickSaveShortcut: "⌃⇧H",
                    captureWithNoteShortcut: "⌃⇧N",
                    language: lang
                )
            )

            // Clear .captureWithNote -> quick-save-only sample passage with no empty parens
            store.set(nil, for: .captureWithNote)
            renderWindow(window)
            #expect(sampleTextView.string.contains("⌃⇧H"))
            #expect(!sampleTextView.string.contains("()"))
            #expect(!sampleTextView.string.contains("（）"))
            #expect(
                sampleTextView.string == L10n.Onboarding.samplePassage(
                    quickSaveShortcut: "⌃⇧H",
                    captureWithNoteShortcut: nil,
                    language: lang
                )
            )

            // Clear both -> no-shortcuts sample passage with no empty parens
            store.set(nil, for: .captureSilent)
            renderWindow(window)
            #expect(!sampleTextView.string.contains("⌃⇧H"))
            #expect(!sampleTextView.string.contains("⌃⇧N"))
            #expect(!sampleTextView.string.contains("()"))
            #expect(!sampleTextView.string.contains("（）"))
            #expect(
                sampleTextView.string == L10n.Onboarding.samplePassage(
                    quickSaveShortcut: nil,
                    captureWithNoteShortcut: nil,
                    language: lang
                )
            )

            // Restore only .captureWithNote -> capture-with-note-only passage with no empty parens
            store.set(ctrlShiftN, for: .captureWithNote)
            renderWindow(window)
            #expect(sampleTextView.string.contains("⌃⇧N"))
            #expect(!sampleTextView.string.contains("()"))
            #expect(!sampleTextView.string.contains("（）"))
            #expect(
                sampleTextView.string == L10n.Onboarding.samplePassage(
                    quickSaveShortcut: nil,
                    captureWithNoteShortcut: "⌃⇧N",
                    language: lang
                )
            )
        }
    }

    // MARK: - Helpers

    private func makeAppState(
        shortcutStore: AppShortcutStore? = nil
    ) throws -> (AppState, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let suiteName = "justhighlights.tests.shortcuts-views.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(
            defaults: defaults,
            systemPreferredLanguagesProvider: { ["en-US"] },
            launchPreferredLanguages: ["en-US"]
        )
        let stubAX = ShortcutsViewsStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: ShortcutsViewsStubFrontmostAppProvider(),
            textExtractor: ShortcutsViewsStubTextExtractor(),
            sourceResolver: ShortcutsViewsStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/shortcuts-views-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: ShortcutsViewsStubHotkeyService(),
            shortcutStore: shortcutStore
        )
        return (appState, { defaults.removePersistentDomain(forName: suiteName) })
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

    private func hostedRecorders(in window: NSWindow) -> [SageShortcutRecorderNSView] {
        guard let rootView = window.contentView else { return [] }
        return descendants(of: rootView, matching: SageShortcutRecorderNSView.self)
    }

    private func legacyRecorderCount(in window: NSWindow) -> Int {
        guard let rootView = window.contentView else { return 0 }
        return descendants(of: rootView, matching: NSView.self).filter { view in
            String(describing: type(of: view)).contains("RecorderCocoa")
        }.count
    }

    private func hostedSampleTextView(in window: NSWindow) -> NSTextView? {
        guard let rootView = window.contentView else { return nil }
        return descendants(of: rootView, matching: NSTextView.self)
            .first(where: { !$0.isEditable && $0.isSelectable })
    }

    private func hostedTopRightScrollActionProxy(in window: NSWindow) -> NSView? {
        guard let rootView = window.contentView,
              let scrollView = descendants(of: rootView, matching: NSScrollView.self).first else {
            return nil
        }
        return descendants(of: scrollView, matching: NSView.self)
            .filter { view in
                String(describing: type(of: view)).contains("KeyViewProxy")
                    && view.bounds.width > 0
                    && view.bounds.height > 0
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
        guard let rootView = window.contentView else { return nil }
        return descendants(of: rootView, matching: NSView.self)
            .filter { view in
                (String(describing: type(of: view)).contains("KeyViewProxy") || view is NSButton)
                    && view.bounds.width > 0
                    && view.bounds.height > 0
            }
            .max { lhs, rhs in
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

        if let forEach = value as? any ShortcutsViewsForEachInspectable {
            forEach.inspectShortcutElements { elementView in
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
        guard typeName.hasPrefix("JustHighlightsUI.") else { return false }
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

private final class MutableSystemShortcutsBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [ShortcutKeyCombo]

    init(shortcuts: [ShortcutKeyCombo]) {
        self.storage = shortcuts
    }

    var shortcuts: [ShortcutKeyCombo] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return storage
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            storage = newValue
        }
    }
}

private protocol ShortcutsViewsForEachInspectable {
    @MainActor func inspectShortcutElements(into visitor: (Any) -> Void)
}

extension ForEach: ShortcutsViewsForEachInspectable {
    @MainActor func inspectShortcutElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}

private struct ShortcutsViewsStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct ShortcutsViewsStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct ShortcutsViewsStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct ShortcutsViewsStubSourceResolver: SourceResolving, Sendable {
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

private struct ShortcutsViewsStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
