import AppKit
import AppLocalization
import CaptureCoordinator
import CaptureEngine
import Carbon.HIToolbox
import CoreModel
import Foundation
import KeyboardShortcuts
import Storage
import Testing
@testable import JustHighlightsUI

@Suite("SageShortcutRecorder & AppState ShortcutStore", .serialized)
@MainActor
struct SageShortcutRecorderTests {
    @Test("Recorder displays current combo, placeholder on clear, and updates language live")
    func recorderDisplaysCurrentComboPlaceholderAndUpdatesLanguageLive() {
        let store = AppShortcutStore.makeEphemeralDefault()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en
        )

        #expect(recorder.displayedText == "⌘1")
        #expect(recorder.isClearButtonVisible == true)
        #expect(recorder.intrinsicContentSize == NSSize(width: 140, height: 28))

        recorder.clearShortcut()

        #expect(store.combo(for: .toggleSidebar) == nil)
        #expect(recorder.isClearButtonVisible == false)
        #expect(recorder.displayedText == L10n.ShortcutRecorder.recordPlaceholder(language: .en))

        recorder.language = .zhHans
        #expect(recorder.displayedText == "点击录制")

        recorder.language = .zhHant
        #expect(recorder.displayedText == "點擊錄製")
    }

    @Test("Recorder captures valid key, clears on backspace, cancels on escape, ignores invalid bare key, and passes Tab through")
    func recorderCapturesValidKeyClearsOnBackspaceAndCancelsOnEscape() throws {
        let previousEnabled = KeyboardShortcuts.isEnabled
        KeyboardShortcuts.isEnabled = true
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        let store = AppShortcutStore.makeEphemeralDefault()
        let window = makeHostWindow()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en
        )
        window.contentView?.addSubview(recorder)
        defer {
            recorder.endRecording()
            recorder.removeFromSuperview()
            window.close()
        }

        recorder.beginRecording()
        #expect(recorder.isRecording == true)
        #expect(KeyboardShortcuts.isEnabled == false)
        #expect(recorder.isClearButtonVisible == false)
        #expect(recorder.displayedText == L10n.ShortcutRecorder.pressPlaceholder(language: .en))

        // Escape cancels recording and keeps existing binding
        let escapeEvent = try makeKeyEvent(keyCode: kVK_Escape, modifiers: [], window: window)
        let escapeResult = recorder.handleKeyEvent(escapeEvent)
        #expect(escapeResult == nil)
        #expect(recorder.isRecording == false)
        #expect(recorder.isClearButtonVisible == true)
        #expect(KeyboardShortcuts.isEnabled == true)
        #expect(store.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .one, modifiers: [.command]))

        // Backspace clears binding and ends recording
        recorder.beginRecording()
        let deleteEvent = try makeKeyEvent(keyCode: kVK_Delete, modifiers: [], window: window)
        let deleteResult = recorder.handleKeyEvent(deleteEvent)
        #expect(deleteResult == nil)
        #expect(store.combo(for: .toggleSidebar) == nil)
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)

        // Valid combo Cmd+Shift+K saves and updates display
        recorder.beginRecording()
        let cmdShiftKEvent = try makeKeyEvent(
            keyCode: kVK_ANSI_K,
            modifiers: [.command, .shift],
            characters: "K",
            window: window
        )
        let cmdShiftKResult = recorder.handleKeyEvent(cmdShiftKEvent)
        #expect(cmdShiftKResult == nil)
        #expect(store.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .k, modifiers: [.command, .shift]))
        #expect(recorder.displayedText == "⇧⌘K")
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)

        // Bare letter 'A' is invalid -> stays recording and keeps previous combo
        recorder.beginRecording()
        let bareAEvent = try makeKeyEvent(
            keyCode: kVK_ANSI_A,
            modifiers: [],
            characters: "a",
            window: window
        )
        let bareAResult = recorder.handleKeyEvent(bareAEvent)
        #expect(bareAResult == nil)
        #expect(store.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .k, modifiers: [.command, .shift]))
        #expect(recorder.isRecording == true)
        #expect(KeyboardShortcuts.isEnabled == false)

        // Bare Tab passes through and exits recording
        let tabEvent = try makeKeyEvent(keyCode: kVK_Tab, modifiers: [], window: window)
        let tabResult = recorder.handleKeyEvent(tabEvent)
        #expect(tabResult != nil)
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)
    }

    @Test("Recorder blocks internal app and reserved menu conflicts and prompts on system conflict")
    func recorderBlocksInternalAndReservedMenuConflictsAndPromptsOnSystemConflict() throws {
        let previousEnabled = KeyboardShortcuts.isEnabled
        KeyboardShortcuts.isEnabled = true
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        let cmdSpace = ShortcutKeyCombo(key: .space, modifiers: [.command])
        let cmdQ = ShortcutKeyCombo(key: .q, modifiers: [.command])
        let detector = ShortcutConflictDetector(
            systemShortcutsProvider: { [cmdSpace] },
            mainMenuEntriesProvider: {
                [MainMenuShortcutEntry(title: "Quit JustHighlights", combo: cmdQ, managedAction: nil)]
            }
        )
        let store = AppShortcutStore.makeEphemeralDefault(conflictDetector: detector)
        let window = makeHostWindow()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en
        )
        window.contentView?.addSubview(recorder)
        defer {
            recorder.endRecording()
            recorder.removeFromSuperview()
            window.close()
        }

        var presentedAlerts: [RecorderAlertKind] = []
        var nextDecision: RecorderAlertDecision = .cancel
        recorder.onAlertPresentation = { kind in
            presentedAlerts.append(kind)
            return nextDecision
        }

        recorder.beginRecording()

        // 1. Internal app conflict: Cmd+2 is used by .toggleBoardMode
        let cmd2Event = try makeKeyEvent(keyCode: kVK_ANSI_2, modifiers: [.command], characters: "2", window: window)
        _ = recorder.handleKeyEvent(cmd2Event)
        #expect(presentedAlerts.last == .appConflict(.toggleBoardMode))
        #expect(store.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .one, modifiers: [.command]))
        #expect(recorder.isRecording == true)

        // 2. Reserved menu conflict: Cmd+Q
        let cmdQEvent = try makeKeyEvent(keyCode: kVK_ANSI_Q, modifiers: [.command], characters: "q", window: window)
        _ = recorder.handleKeyEvent(cmdQEvent)
        #expect(presentedAlerts.last == .menuConflict("Quit JustHighlights"))
        #expect(store.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .one, modifiers: [.command]))
        #expect(recorder.isRecording == true)

        // 3. System conflict: Cmd+Space -> Cancel keeps old binding
        nextDecision = .cancel
        let cmdSpaceEvent = try makeKeyEvent(keyCode: kVK_Space, modifiers: [.command], characters: " ", window: window)
        _ = recorder.handleKeyEvent(cmdSpaceEvent)
        #expect(presentedAlerts.last == .systemConflict)
        #expect(store.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .one, modifiers: [.command]))
        #expect(recorder.isRecording == true)

        // 4. System conflict: Cmd+Space -> Use Anyway saves binding, exits recording, and records system conflict
        nextDecision = .useAnyway
        _ = recorder.handleKeyEvent(cmdSpaceEvent)
        #expect(presentedAlerts.last == .systemConflict)
        #expect(store.combo(for: .toggleSidebar) == cmdSpace)
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)
        #expect(store.conflicts[.toggleSidebar] == [.systemShortcut])
        #expect(presentedAlerts == [
            .appConflict(.toggleBoardMode),
            .menuConflict("Quit JustHighlights"),
            .systemConflict,
            .systemConflict
        ])
    }

    @Test("Recorder tears down monitor and resumes global hotkeys on window resign and view detach")
    func recorderTearsDownMonitorAndResumesGlobalHotkeysOnWindowResignAndDetach() {
        let previousEnabled = KeyboardShortcuts.isEnabled
        KeyboardShortcuts.isEnabled = true
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        let store = AppShortcutStore.makeEphemeralDefault()
        let window = makeHostWindow()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en
        )
        window.contentView?.addSubview(recorder)
        defer {
            recorder.endRecording()
            recorder.removeFromSuperview()
            window.close()
        }

        recorder.beginRecording()
        #expect(recorder.isRecording == true)
        #expect(KeyboardShortcuts.isEnabled == false)
        #expect(ShortcutRecordingPauseCoordinator.shared.activePauseCount == 1)

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)
        #expect(ShortcutRecordingPauseCoordinator.shared.activePauseCount == 0)

        recorder.beginRecording()
        #expect(recorder.isRecording == true)
        #expect(KeyboardShortcuts.isEnabled == false)
        #expect(ShortcutRecordingPauseCoordinator.shared.activePauseCount == 1)

        recorder.removeFromSuperview()
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)
        #expect(ShortcutRecordingPauseCoordinator.shared.activePauseCount == 0)
    }

    @Test("AppState exposes shortcutStore with isolated defaults for tests")
    func appStateExposesShortcutStoreWithIsolatedDefaultForTests() throws {
        let (firstAppState, cleanupFirst) = try makeAppState()
        let (secondAppState, cleanupSecond) = try makeAppState()
        defer {
            cleanupFirst()
            cleanupSecond()
        }

        for action in AppShortcutAction.allCases {
            #expect(firstAppState.shortcutStore.combo(for: action) == action.defaultCombo)
        }
        #expect(firstAppState.shortcutStore.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .one, modifiers: [.command]))

        let customCombo = ShortcutKeyCombo(key: .k, modifiers: [.command, .shift])
        firstAppState.shortcutStore.set(customCombo, for: .toggleSidebar)

        #expect(firstAppState.shortcutStore.combo(for: .toggleSidebar) == customCombo)
        #expect(secondAppState.shortcutStore.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .one, modifiers: [.command]))
        #expect(UserDefaults.standard.object(forKey: "justhighlights.shortcuts.toggleSidebar") == nil)
        #expect(Notification.Name.justHighlightsToggleBoardMode == Notification.Name("justhighlights.toggleBoardMode"))
    }

    @Test("Pause coordinator ref-counts nested pauses, preserves prior disabled state, and deinit releases held pause")
    func pauseCoordinatorRefCountsAndDeinitReleasesPause() throws {
        let previousEnabled = KeyboardShortcuts.isEnabled
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        // Preserve initially-disabled state across acquire/release cycle
        KeyboardShortcuts.isEnabled = false
        let coordinator = ShortcutRecordingPauseCoordinator()
        coordinator.acquirePause()
        #expect(coordinator.activePauseCount == 1)
        #expect(KeyboardShortcuts.isEnabled == false)
        coordinator.acquirePause()
        #expect(coordinator.activePauseCount == 2)
        coordinator.releasePause()
        #expect(coordinator.activePauseCount == 1)
        coordinator.releasePause()
        #expect(coordinator.activePauseCount == 0)
        #expect(KeyboardShortcuts.isEnabled == false)
        // Extra release is a no-op
        coordinator.releasePause()
        #expect(coordinator.activePauseCount == 0)

        // Deinit of a recording view releases its pause and restores enabled = true
        KeyboardShortcuts.isEnabled = true
        let store = AppShortcutStore.makeEphemeralDefault()
        weak var weakRecorder: SageShortcutRecorderNSView?
        autoreleasepool {
            let recorder = SageShortcutRecorderNSView(
                action: .toggleSidebar,
                store: store,
                language: .en,
                pauseCoordinator: coordinator
            )
            weakRecorder = recorder
            recorder.beginRecording()
            #expect(coordinator.activePauseCount == 1)
            #expect(KeyboardShortcuts.isEnabled == false)
        }
        #expect(weakRecorder == nil)
        #expect(coordinator.activePauseCount == 0)
        #expect(KeyboardShortcuts.isEnabled == true)
    }

    @Test("Outside mouse click ends recording and passes through; ForwardDelete clears shortcut")
    func outsideClickAndForwardDeleteBehavior() throws {
        let previousEnabled = KeyboardShortcuts.isEnabled
        KeyboardShortcuts.isEnabled = true
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        let store = AppShortcutStore.makeEphemeralDefault()
        let window = makeHostWindow()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en
        )
        recorder.frame = NSRect(x: 20, y: 20, width: 140, height: 28)
        window.contentView?.addSubview(recorder)
        defer {
            recorder.endRecording()
            recorder.removeFromSuperview()
            window.close()
        }

        recorder.beginRecording()
        #expect(recorder.isRecording == true)

        let outsideClick = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseUp,
                location: NSPoint(x: 280, y: 100),
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 1,
                clickCount: 1,
                pressure: 1
            )
        )
        let mouseResult = recorder.handleKeyEvent(outsideClick)
        #expect(mouseResult != nil)
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)

        recorder.beginRecording()
        let forwardDelete = try makeKeyEvent(keyCode: kVK_ForwardDelete, modifiers: [], window: window)
        let deleteResult = recorder.handleKeyEvent(forwardDelete)
        #expect(deleteResult == nil)
        #expect(store.combo(for: .toggleSidebar) == nil)
        #expect(recorder.isRecording == false)
        #expect(KeyboardShortcuts.isEnabled == true)
    }

    @Test("AppShortcutAction localizedTitle and localizedDescription return non-empty trilingual strings")
    func actionLocalizedTitlesAndDescriptions() {
        for language in [ResolvedLanguage.en, .zhHans, .zhHant] {
            for action in AppShortcutAction.allCases {
                #expect(!action.localizedTitle(language: language).isEmpty)
                #expect(!action.localizedDescription(language: language).isEmpty)
            }
        }
        #expect(AppShortcutAction.toggleSidebar.localizedTitle(language: .en) == "Toggle Sidebar")
        #expect(AppShortcutAction.toggleBoardMode.localizedTitle(language: .zhHans) == "切换聚焦看板")
    }

    @Test("Modal alert resign-key re-entrancy preserves pause while cancelling and cleanly releases on useAnyway")
    func modalAlertResignKeyReentrancyPreservesPauseAndResumesCleanly() throws {
        let previousEnabled = KeyboardShortcuts.isEnabled
        KeyboardShortcuts.isEnabled = true
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        let cmdSpace = ShortcutKeyCombo(key: .space, modifiers: [.command])
        let detector = ShortcutConflictDetector(
            systemShortcutsProvider: { [cmdSpace] },
            mainMenuEntriesProvider: { [] }
        )
        let store = AppShortcutStore.makeEphemeralDefault(conflictDetector: detector)
        let coordinator = ShortcutRecordingPauseCoordinator()
        let window = makeHostWindow()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en,
            pauseCoordinator: coordinator
        )
        window.contentView?.addSubview(recorder)
        defer {
            recorder.endRecording()
            recorder.removeFromSuperview()
            window.close()
        }

        var nextDecision: RecorderAlertDecision = .cancel
        recorder.onAlertPresentation = { _ in
            // Simulate modal alert causing host window to resign key mid-presentation
            NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
            return nextDecision
        }

        recorder.beginRecording()
        #expect(coordinator.activePauseCount == 1)
        #expect(KeyboardShortcuts.isEnabled == false)

        // Cancel: resign-key during alert must NOT end recording or drop pause count
        let cmdSpaceEvent = try makeKeyEvent(keyCode: kVK_Space, modifiers: [.command], characters: " ", window: window)
        _ = recorder.handleKeyEvent(cmdSpaceEvent)
        #expect(recorder.isRecording == true)
        #expect(coordinator.activePauseCount == 1)
        #expect(KeyboardShortcuts.isEnabled == false)
        #expect(store.combo(for: .toggleSidebar) == ShortcutKeyCombo(key: .one, modifiers: [.command]))

        // Use Anyway: resign-key during alert followed by useAnyway saves and releases pause 1 -> 0
        nextDecision = .useAnyway
        _ = recorder.handleKeyEvent(cmdSpaceEvent)
        #expect(recorder.isRecording == false)
        #expect(coordinator.activePauseCount == 0)
        #expect(KeyboardShortcuts.isEnabled == true)
        #expect(store.combo(for: .toggleSidebar) == cmdSpace)
    }

    @Test("Clear button click while idle does not start recording, and cross-window mouseUp ends recording even at overlapping coordinates")
    func clearButtonClickWhileIdleAndCrossWindowMouseUpHandling() throws {
        let previousEnabled = KeyboardShortcuts.isEnabled
        KeyboardShortcuts.isEnabled = true
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        let store = AppShortcutStore.makeEphemeralDefault()
        let coordinator = ShortcutRecordingPauseCoordinator()
        let windowA = makeHostWindow()
        let windowB = makeHostWindow()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en,
            pauseCoordinator: coordinator
        )
        recorder.frame = NSRect(x: 0, y: 0, width: 140, height: 28)
        windowA.contentView?.addSubview(recorder)
        windowA.contentView?.layoutSubtreeIfNeeded()
        defer {
            recorder.endRecording()
            recorder.removeFromSuperview()
            windowA.close()
            windowB.close()
        }

        // Clicking clearButton's frame while idle must not start recording
        let clearCenterInRecorder = NSPoint(
            x: recorder.clearButton.frame.midX,
            y: recorder.clearButton.frame.midY
        )
        let clearCenterInWindow = recorder.convert(clearCenterInRecorder, to: nil)
        let clearMouseDown = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: clearCenterInWindow,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: windowA.windowNumber,
                context: nil,
                eventNumber: 1,
                clickCount: 1,
                pressure: 1
            )
        )
        recorder.mouseDown(with: clearMouseDown)
        #expect(recorder.isRecording == false)
        #expect(coordinator.activePauseCount == 0)
        #expect(KeyboardShortcuts.isEnabled == true)

        recorder.clearButton.performClick(nil)
        #expect(store.combo(for: .toggleSidebar) == nil)
        #expect(recorder.isRecording == false)

        // Cross-window mouseUp ends recording even when locationInWindow falls numerically inside recorder.bounds
        store.set(ShortcutKeyCombo(key: .one, modifiers: [.command]), for: .toggleSidebar)
        recorder.beginRecording()
        #expect(recorder.isRecording == true)
        #expect(coordinator.activePauseCount == 1)

        let otherWindowClick = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseUp,
                location: NSPoint(x: 50, y: 14),
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: windowB.windowNumber,
                context: nil,
                eventNumber: 2,
                clickCount: 1,
                pressure: 1
            )
        )
        let result = recorder.handleKeyEvent(otherWindowClick)
        #expect(result != nil)
        #expect(recorder.isRecording == false)
        #expect(coordinator.activePauseCount == 0)
        #expect(KeyboardShortcuts.isEnabled == true)
    }

    @Test("Window didBecomeKey transiently suppresses initial focus when idle and restores after main run loop drains")
    func windowDidBecomeKeyTransientlySuppressesInitialFocusWhenIdle() async throws {
        let previousEnabled = KeyboardShortcuts.isEnabled
        KeyboardShortcuts.isEnabled = true
        defer {
            KeyboardShortcuts.isEnabled = previousEnabled
        }

        let store = AppShortcutStore.makeEphemeralDefault()
        let window = makeHostWindow()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en
        )
        window.contentView?.addSubview(recorder)
        defer {
            recorder.endRecording()
            recorder.removeFromSuperview()
            window.close()
        }

        // Initial attach suppresses focus transiently, then restores on next main queue turn
        #expect(recorder.canBecomeKeyView == false)
        try await Task.sleep(for: .milliseconds(20))
        #expect(recorder.canBecomeKeyView == true)

        // Reopening (didBecomeKey) while idle suppresses focus transiently again
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        #expect(recorder.canBecomeKeyView == false)
        try await Task.sleep(for: .milliseconds(20))
        #expect(recorder.canBecomeKeyView == true)

        // While actively recording, didBecomeKey does not suppress canBecomeKeyView
        recorder.beginRecording()
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        #expect(recorder.canBecomeKeyView == true)
    }

    @Test("Native conflict alerts use Record Again and Use Anyway localized buttons")
    func nativeAlertBuildersUseExpectedLocalizedButtons() {
        let store = AppShortcutStore.makeEphemeralDefault()
        let recorder = SageShortcutRecorderNSView(
            action: .toggleSidebar,
            store: store,
            language: .en
        )

        let systemAlert = recorder.makeNativeAlert(for: .systemConflict)
        #expect(systemAlert.buttons.map(\.title) == [
            L10n.ShortcutRecorder.alertRecordAgainButton(language: .en),
            L10n.ShortcutRecorder.alertUseAnywayButton(language: .en)
        ])

        let appAlert = recorder.makeNativeAlert(for: .appConflict(.toggleBoardMode))
        #expect(appAlert.buttons.map(\.title) == [
            L10n.ShortcutRecorder.alertRecordAgainButton(language: .en)
        ])

        let menuAlert = recorder.makeNativeAlert(for: .menuConflict("Quit JustHighlights"))
        #expect(menuAlert.buttons.map(\.title) == [
            L10n.ShortcutRecorder.alertRecordAgainButton(language: .en)
        ])
    }

    // MARK: - Helpers

    private func makeHostWindow() -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 120),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 120))
        return window
    }

    private func makeKeyEvent(
        keyCode: Int,
        modifiers: NSEvent.ModifierFlags,
        characters: String = "",
        window: NSWindow?
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window?.windowNumber ?? 0,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: UInt16(keyCode)
            )
        )
    }

    private func makeAppState() throws -> (AppState, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let suiteName = "justhighlights.tests.shortcut-recorder.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        let stubAX = RecorderTestAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: RecorderTestFrontmostAppProvider(),
            textExtractor: RecorderTestTextExtractor(),
            sourceResolver: RecorderTestSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/shortcut-recorder-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: RecorderTestHotkeyService()
        )
        return (appState, { defaults.removePersistentDomain(forName: suiteName) })
    }
}

private struct RecorderTestAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct RecorderTestFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct RecorderTestTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct RecorderTestSourceResolver: SourceResolving, Sendable {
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

private struct RecorderTestHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
