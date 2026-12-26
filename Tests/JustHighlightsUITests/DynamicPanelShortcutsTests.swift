import AppKit
import AppLocalization
import CaptureCoordinator
import CaptureEngine
import Carbon.HIToolbox
import CoreModel
import Foundation
import Storage
import SwiftUI
import Testing
@testable import JustHighlightsUI

@Suite("Dynamic Panel & Sheet Shortcuts", .serialized)
@MainActor
struct DynamicPanelShortcutsTests {
    @Test("QuickNote resolveKeyAction and live performKeyEquivalent match custom combos, disable when nil, and preserve IME guard")
    func quickNoteResolveKeyActionMatchesCustomCombosDisablesWhenNilAndPreservesIMEGuard() throws {
        let customSave = ShortcutKeyCombo(key: .s, modifiers: [.command])
        let customSaveAndOpen = ShortcutKeyCombo(key: .return, modifiers: [.option, .command])

        // 1. Pure resolveKeyAction unit assertions with custom bindings
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_ANSI_S),
                modifierFlags: [.command],
                hasMarkedText: false,
                saveCombo: customSave,
                saveAndOpenCombo: customSaveAndOpen
            ) == .saveOnly
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Return),
                modifierFlags: [.command],
                hasMarkedText: false,
                saveCombo: customSave,
                saveAndOpenCombo: customSaveAndOpen
            ) == nil
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Return),
                modifierFlags: [.option, .command],
                hasMarkedText: false,
                saveCombo: customSave,
                saveAndOpenCombo: customSaveAndOpen
            ) == .saveAndOpen
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_ANSI_KeypadEnter),
                modifierFlags: [.option, .command],
                hasMarkedText: false,
                saveCombo: customSave,
                saveAndOpenCombo: customSaveAndOpen
            ) == .saveAndOpen
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Return),
                modifierFlags: [.option, .command, .capsLock],
                hasMarkedText: false,
                saveCombo: customSave,
                saveAndOpenCombo: customSaveAndOpen
            ) == .saveAndOpen
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_ANSI_KeypadEnter),
                modifierFlags: [.option, .command, .capsLock],
                hasMarkedText: false,
                saveCombo: customSave,
                saveAndOpenCombo: customSaveAndOpen
            ) == .saveAndOpen
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Return),
                modifierFlags: [.shift, .command],
                hasMarkedText: false,
                saveCombo: customSave,
                saveAndOpenCombo: customSaveAndOpen
            ) == nil
        )

        // 2. When both saveCombo and saveAndOpenCombo are nil, save shortcuts are disabled while Esc + IME guard remain intact
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Return),
                modifierFlags: [.command],
                hasMarkedText: false,
                saveCombo: nil,
                saveAndOpenCombo: nil
            ) == nil
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Return),
                modifierFlags: [.shift, .command],
                hasMarkedText: false,
                saveCombo: nil,
                saveAndOpenCombo: nil
            ) == nil
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_ANSI_S),
                modifierFlags: [.command],
                hasMarkedText: false,
                saveCombo: nil,
                saveAndOpenCombo: nil
            ) == nil
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Escape),
                modifierFlags: [],
                hasMarkedText: false,
                saveCombo: nil,
                saveAndOpenCombo: nil
            ) == .cancel
        )
        #expect(
            QuickNotePanelController.resolveKeyAction(
                keyCode: UInt16(kVK_Escape),
                modifierFlags: [],
                hasMarkedText: true,
                saveCombo: nil,
                saveAndOpenCombo: nil
            ) == nil
        )

        // 3. Live QuickNotePanel.performKeyEquivalent(with:) on QuickNotePanelController(shortcutStore:)
        _ = NSApplication.shared
        let store = AppShortcutStore.makeEphemeralDefault()
        store.set(customSave, for: .quickSave)
        store.set(customSaveAndOpen, for: .quickSaveAndView)

        let controller = QuickNotePanelController(shortcutStore: store)
        defer { controller.dismiss() }
        let (detail, tags) = makeSampleDetailAndTags()

        var capturedModes: [QuickNoteSaveMode] = []

        // 3a. Custom quickSave (⌘S) triggers .saveOnly, legacy ⌘↩ does not
        controller.present(for: detail, availableTags: tags) { _, _, _, mode in
            capturedModes.append(mode)
        }
        let panelA = try #require(controller.currentPanel)
        #expect(panelA.styleMask == .borderless)

        let legacySaveEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_Return),
            modifiers: [.command],
            characters: "\r",
            windowNumber: panelA.windowNumber
        )
        #expect(panelA.performKeyEquivalent(with: legacySaveEvent) == false)
        #expect(capturedModes.isEmpty)
        #expect(controller.isPresented == true)

        let customSaveEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_S),
            modifiers: [.command],
            characters: "s",
            windowNumber: panelA.windowNumber
        )
        #expect(panelA.performKeyEquivalent(with: customSaveEvent) == true)
        #expect(capturedModes == [.saveOnly])
        #expect(controller.isPresented == false)

        // 3b. Custom quickSaveAndView (⌥⌘Return / ⌥⌘KeypadEnter) triggers .saveAndOpen, legacy ⇧⌘↩ does not
        controller.present(for: detail, availableTags: tags) { _, _, _, mode in
            capturedModes.append(mode)
        }
        let panelB = try #require(controller.currentPanel)

        let legacySaveAndOpenEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_Return),
            modifiers: [.shift, .command],
            characters: "\r",
            windowNumber: panelB.windowNumber
        )
        #expect(panelB.performKeyEquivalent(with: legacySaveAndOpenEvent) == false)
        #expect(capturedModes == [.saveOnly])
        #expect(controller.isPresented == true)

        let customSaveAndOpenEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_KeypadEnter),
            modifiers: [.option, .command],
            characters: "\u{3}",
            windowNumber: panelB.windowNumber
        )
        #expect(panelB.performKeyEquivalent(with: customSaveAndOpenEvent) == true)
        #expect(capturedModes == [.saveOnly, .saveAndOpen])
        #expect(controller.isPresented == false)

        // 3c. Cleared (nil) bindings do not trigger save on either custom or legacy combos, while Esc still cancels
        store.set(nil, for: .quickSave)
        store.set(nil, for: .quickSaveAndView)

        controller.present(for: detail, availableTags: tags) { _, _, _, mode in
            capturedModes.append(mode)
        }
        let panelC = try #require(controller.currentPanel)

        for (keyCode, modifiers, chars) in [
            (UInt16(kVK_ANSI_S), NSEvent.ModifierFlags.command, "s"),
            (UInt16(kVK_Return), NSEvent.ModifierFlags.command, "\r"),
            (UInt16(kVK_Return), NSEvent.ModifierFlags([.option, .command]), "\r"),
            (UInt16(kVK_Return), NSEvent.ModifierFlags([.shift, .command]), "\r")
        ] {
            let event = try makeKeyDownEvent(
                keyCode: keyCode,
                modifiers: modifiers,
                characters: chars,
                windowNumber: panelC.windowNumber
            )
            #expect(panelC.performKeyEquivalent(with: event) == false)
            #expect(controller.isPresented == true)
        }
        #expect(capturedModes == [.saveOnly, .saveAndOpen])

        let escEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_Escape),
            modifiers: [],
            characters: "\u{1B}",
            windowNumber: panelC.windowNumber
        )
        #expect(panelC.performKeyEquivalent(with: escEvent) == true)
        #expect(controller.isPresented == false)
        #expect(capturedModes == [.saveOnly, .saveAndOpen])
    }

    @Test("QuickNotePanel sendEvent intercepts non-Command custom shortcuts while Note editor has focus without blocking typing or IME Escape")
    func quickNotePanelSendEventHandlesNonCommandCustomShortcutsWhileNoteEditorHasFocus() throws {
        _ = NSApplication.shared
        let store = AppShortcutStore.makeEphemeralDefault()
        store.set(ShortcutKeyCombo(key: .return, modifiers: [.option]), for: .quickSave)
        store.set(ShortcutKeyCombo(key: .s, modifiers: [.control]), for: .quickSaveAndView)

        let controller = QuickNotePanelController(shortcutStore: store)
        defer { controller.dismiss() }
        let (detail, tags) = makeSampleDetailAndTags()

        var savedEvents: [(note: String, mode: QuickNoteSaveMode)] = []

        // 1. Focus Note NSTextView: regular typing passes through, IME Esc passes through, ⌥↩ saves without inserting newline
        controller.present(for: detail, availableTags: tags) { _, note, _, mode in
            savedEvents.append((note: note, mode: mode))
        }
        let panelA = try #require(controller.currentPanel)
        renderWindow(panelA)
        let contentA = try #require(panelA.contentView)
        let noteTextViewA = try #require(
            descendants(of: contentA, matching: NSTextView.self).first(where: { $0.isEditable }),
            "Expected editable Note NSTextView in QuickNotePanel"
        )
        #expect(panelA.makeFirstResponder(noteTextViewA) == true)
        #expect(panelA.firstResponder === noteTextViewA)
        noteTextViewA.setSelectedRange(NSRange(location: noteTextViewA.string.utf16.count, length: 0))

        // Regular bare typing ("a") passes through to the editor and does not trigger save
        let typeAEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_A),
            modifiers: [],
            characters: "a",
            windowNumber: panelA.windowNumber
        )
        panelA.sendEvent(typeAEvent)
        renderWindow(panelA)
        #expect(controller.isPresented == true)
        #expect(savedEvents.isEmpty)
        #expect(noteTextViewA.string.hasSuffix("a"))
        let noteAfterTyping = noteTextViewA.string

        // IME Escape with marked text must NOT dismiss the panel via performKeyEquivalent or sendEvent
        noteTextViewA.setMarkedText(
            "ni",
            selectedRange: NSRange(location: 2, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(noteTextViewA.hasMarkedText() == true)
        let imeEscEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_Escape),
            modifiers: [],
            characters: "\u{1B}",
            windowNumber: panelA.windowNumber
        )
        #expect(panelA.performKeyEquivalent(with: imeEscEvent) == false)
        panelA.sendEvent(imeEscEvent)
        #expect(controller.isPresented == true)
        #expect(savedEvents.isEmpty)
        // Restore clean note text (remove marked text) before triggering save
        noteTextViewA.unmarkText()
        noteTextViewA.string = noteAfterTyping
        noteTextViewA.didChangeText()
        renderWindow(panelA)

        // Dispatch non-Command ⌥↩ directly via panel.sendEvent (as AppKit routes non-Command keyDown)
        let optionReturnEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_Return),
            modifiers: [.option],
            characters: "\r",
            windowNumber: panelA.windowNumber
        )
        panelA.sendEvent(optionReturnEvent)
        #expect(controller.isPresented == false)
        #expect(savedEvents.count == 1)
        #expect(savedEvents.last?.mode == .saveOnly)
        #expect(savedEvents.last?.note == noteAfterTyping)
        #expect(savedEvents.last?.note.contains("\n") == false)

        // 2. Non-Command ⌃S triggers .saveAndOpen via panel.sendEvent while Note editor is focused
        controller.present(for: detail, availableTags: tags) { _, note, _, mode in
            savedEvents.append((note: note, mode: mode))
        }
        let panelB = try #require(controller.currentPanel)
        renderWindow(panelB)
        let contentB = try #require(panelB.contentView)
        let noteTextViewB = try #require(
            descendants(of: contentB, matching: NSTextView.self).first(where: { $0.isEditable })
        )
        #expect(panelB.makeFirstResponder(noteTextViewB) == true)

        let controlSEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_S),
            modifiers: [.control],
            characters: "\u{13}",
            windowNumber: panelB.windowNumber
        )
        panelB.sendEvent(controlSEvent)
        #expect(controller.isPresented == false)
        #expect(savedEvents.count == 2)
        #expect(savedEvents.last?.mode == .saveAndOpen)
        #expect(savedEvents.last?.note == detail.highlight.note)

        // 3. Bare function key F5 triggers .saveOnly via panel.sendEvent while Note editor is focused
        store.set(ShortcutKeyCombo(key: .f5, modifiers: []), for: .quickSave)
        controller.present(for: detail, availableTags: tags) { _, note, _, mode in
            savedEvents.append((note: note, mode: mode))
        }
        let panelC = try #require(controller.currentPanel)
        renderWindow(panelC)
        let contentC = try #require(panelC.contentView)
        let noteTextViewC = try #require(
            descendants(of: contentC, matching: NSTextView.self).first(where: { $0.isEditable })
        )
        #expect(panelC.makeFirstResponder(noteTextViewC) == true)

        let f5Char = String(UnicodeScalar(NSF5FunctionKey)!)
        let f5Event = try makeKeyDownEvent(
            keyCode: UInt16(kVK_F5),
            modifiers: [.function],
            characters: f5Char,
            windowNumber: panelC.windowNumber
        )
        panelC.sendEvent(f5Event)
        #expect(controller.isPresented == false)
        #expect(savedEvents.count == 3)
        #expect(savedEvents.last?.mode == .saveOnly)
        #expect(savedEvents.last?.note == detail.highlight.note)
    }

    @Test("Toast, QuickNote, and QuickEdit views reflect custom and cleared shortcuts across all languages while preserving chrome invariants")
    func quickNoteToastAndQuickEditViewsReflectCustomAndClearedShortcutsAcrossLanguages() async throws {
        _ = NSApplication.shared
        let (detail, availableTags) = makeSampleDetailAndTags()

        let customCaptureSilent = ShortcutKeyCombo(key: .h, modifiers: [.control, .shift])
        let customCaptureWithNote = ShortcutKeyCombo(key: .n, modifiers: [.control, .shift])
        let customQuickSave = ShortcutKeyCombo(key: .s, modifiers: [.command])
        let customQuickSaveAndView = ShortcutKeyCombo(key: .return, modifiers: [.option, .command])

        let defaultSymbols = ["⌥⇧H", "⌥⇧N", "⌘↩", "⇧⌘↩"]
        let customSymbols = ["⌃⇧H", "⌃⇧N", "⌘S", "⌥⌘↩"]

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            await Task.yield()
            let store = AppShortcutStore.makeEphemeralDefault()
            store.set(customCaptureSilent, for: .captureSilent)
            store.set(customCaptureWithNote, for: .captureWithNote)
            store.set(customQuickSave, for: .quickSave)
            store.set(customQuickSaveAndView, for: .quickSaveAndView)

            // MARK: Phase 1 - Custom shortcuts

            // ToastPanelController + ToastSavedView
            let toastController = ToastPanelController(shortcutStore: store)
            defer { toastController.dismiss() }
            toastController.showSaved(detail, onOpen: {}, onAnnotate: {}, onUndo: {})
            #expect(toastController.lastSavedShortcutText == "⌃⇧H")

            let customToastView = ToastSavedView(
                quote: detail.highlight.quote,
                sourceTitle: detail.source.title,
                sourceDisplayCategory: detail.source.displayCategory,
                shortcutText: store.displayString(for: .captureSilent),
                onOpen: {},
                onAnnotate: {},
                onUndo: {},
                onHoverChanged: { _ in }
            )
            let customToastStrings = collectSwiftUITextStrings(for: customToastView, language: lang)
            #expect(customToastStrings.contains("⌃⇧H"))
            #expect(containsShortcutBadge(in: customToastView, language: lang) == true)
            assertNoStandaloneShortcut(customToastStrings, forbidden: defaultSymbols)

            // QuickNoteContentView
            let customDraft = QuickNoteDraft(detail: detail, availableTags: availableTags)
            let customQuickNoteView = QuickNoteContentView(
                draft: customDraft,
                shortcutStore: store,
                onSave: {},
                onSaveAndOpen: {},
                onCancel: {}
            )
            let customQuickNoteStrings = collectSwiftUITextStrings(for: customQuickNoteView, language: lang)
            #expect(customQuickNoteStrings.contains("⌃⇧N"))
            #expect(customQuickNoteStrings.contains("⌘S"))
            #expect(customQuickNoteStrings.contains("⌥⌘↩"))
            #expect(customQuickNoteStrings.contains("Esc"))
            #expect(
                customQuickNoteStrings.contains(
                    L10n.QuickNote.saveAndViewHelp(shortcut: "⌥⌘↩", language: lang)
                )
            )
            assertNoStandaloneShortcut(customQuickNoteStrings, forbidden: defaultSymbols)

            let customHeaderElements = inspectHeaderElements(
                for: customQuickNoteView.headerSection,
                expectedTitle: L10n.QuickNote.windowTitle(language: lang),
                language: lang
            )
            #expect(!customHeaderElements.contains(.button))
            #expect(customHeaderElements == [.titleText, .spacer, .shortcutBadge])

            // QuickEditHighlightSheet
            let customQuickEdit = QuickEditHighlightSheet(
                detail: detail,
                availableTags: availableTags,
                shortcutStore: store
            ) { _, _, _ in }
            let customQuickEditStrings = collectSwiftUITextStrings(for: customQuickEdit, language: lang)
            #expect(
                customQuickEditStrings.contains(
                    L10n.QuickEdit.footerHint(saveShortcut: "⌘S", language: lang)
                )
            )
            assertNoStandaloneShortcut(customQuickEditStrings, forbidden: defaultSymbols)

            // MARK: Phase 2 - Cleared (nil) shortcuts

            store.set(nil, for: .captureSilent)
            store.set(nil, for: .captureWithNote)
            store.set(nil, for: .quickSave)
            store.set(nil, for: .quickSaveAndView)

            let forbiddenWhenCleared = defaultSymbols + customSymbols + ["()", "（）"]

            // ToastPanelController + ToastSavedView
            toastController.showSaved(detail, onOpen: {}, onAnnotate: {}, onUndo: {})
            #expect(toastController.lastSavedShortcutText == nil)

            let clearedToastView = ToastSavedView(
                quote: detail.highlight.quote,
                sourceTitle: detail.source.title,
                sourceDisplayCategory: detail.source.displayCategory,
                shortcutText: store.displayString(for: .captureSilent),
                onOpen: {},
                onAnnotate: {},
                onUndo: {},
                onHoverChanged: { _ in }
            )
            let clearedToastStrings = collectSwiftUITextStrings(for: clearedToastView, language: lang)
            #expect(containsShortcutBadge(in: clearedToastView, language: lang) == false)
            assertNoStringContains(clearedToastStrings, forbidden: forbiddenWhenCleared)

            // QuickNoteContentView
            let clearedDraft = QuickNoteDraft(detail: detail, availableTags: availableTags)
            let clearedQuickNoteView = QuickNoteContentView(
                draft: clearedDraft,
                shortcutStore: store,
                onSave: {},
                onSaveAndOpen: {},
                onCancel: {}
            )
            let clearedQuickNoteStrings = collectSwiftUITextStrings(for: clearedQuickNoteView, language: lang)
            #expect(containsShortcutBadge(in: clearedQuickNoteView, language: lang) == false)
            #expect(clearedQuickNoteStrings.contains("Esc"))
            #expect(clearedQuickNoteStrings.contains(L10n.App.cancel(language: lang)))
            #expect(clearedQuickNoteStrings.contains(L10n.QuickNote.saveAndViewButton(language: lang)))
            #expect(clearedQuickNoteStrings.contains(L10n.App.save(language: lang)))
            #expect(
                clearedQuickNoteStrings.contains(
                    L10n.QuickNote.saveAndViewHelp(shortcut: nil, language: lang)
                )
            )
            assertNoStringContains(clearedQuickNoteStrings, forbidden: forbiddenWhenCleared)

            let clearedHeaderElements = inspectHeaderElements(
                for: clearedQuickNoteView.headerSection,
                expectedTitle: L10n.QuickNote.windowTitle(language: lang),
                language: lang
            )
            #expect(!clearedHeaderElements.contains(.button))
            #expect(clearedHeaderElements == [.titleText, .spacer])

            // Live QuickNotePanel keeps .borderless + zero safeAreaInsets when shortcuts are cleared
            let quickNoteController = QuickNotePanelController(shortcutStore: store)
            defer { quickNoteController.dismiss() }
            quickNoteController.present(for: detail, availableTags: availableTags) { _, _, _, _ in }
            let livePanel = try #require(quickNoteController.currentPanel)
            let liveContent = try #require(livePanel.contentView)
            renderWindow(livePanel)
            #expect(livePanel.styleMask == .borderless)
            #expect(liveContent.safeAreaInsets.top == 0)
            #expect(liveContent.safeAreaInsets.bottom == 0)
            #expect(liveContent.safeAreaInsets.left == 0)
            #expect(liveContent.safeAreaInsets.right == 0)

            // QuickEditHighlightSheet
            let clearedQuickEdit = QuickEditHighlightSheet(
                detail: detail,
                availableTags: availableTags,
                shortcutStore: store
            ) { _, _, _ in }
            let clearedQuickEditStrings = collectSwiftUITextStrings(for: clearedQuickEdit, language: lang)
            let expectedClearedFooter = lang == .en ? "Esc Cancel" : "Esc 取消"
            #expect(L10n.QuickEdit.footerHint(saveShortcut: nil, language: lang) == expectedClearedFooter)
            #expect(clearedQuickEditStrings.contains(expectedClearedFooter))
            assertNoStringContains(clearedQuickEditStrings, forbidden: forbiddenWhenCleared + ["·"])

            // Hosted QuickEditHighlightSheet keeps zero header buttons and strictly 2 footer buttons
            let editWindow = makeHostedWindow(
                rootView: clearedQuickEdit.environment(\.appLanguage, lang),
                size: NSSize(width: 560, height: 640)
            )
            defer { editWindow.close() }

            let editContent = try #require(editWindow.contentView)
            let actionProxies = hostedActionProxies(in: editWindow)
            let headerProxies = actionProxies.filter { view in
                view.convert(view.bounds, to: nil).maxY > editContent.bounds.maxY - 72
            }
            #expect(headerProxies.isEmpty)

            let footerProxies = actionProxies
                .filter { $0.convert($0.bounds, to: nil).minY < 64 }
                .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            #expect(footerProxies.count == 2)
            if footerProxies.count == 2 {
                let cancelFrame = footerProxies[0].convert(footerProxies[0].bounds, to: nil)
                let saveFrame = footerProxies[1].convert(footerProxies[1].bounds, to: nil)
                #expect(cancelFrame.maxX < saveFrame.minX)
            }
        }
    }

    @Test("AppState wires its shared AppShortcutStore to ToastPanelController and QuickNotePanelController live")
    func appStateWiresSharedShortcutStoreToToastAndQuickNoteControllers() throws {
        _ = NSApplication.shared
        let (detail, tags) = makeSampleDetailAndTags()

        // Test both default-constructed shortcutStore (nil passed) and explicit shortcutStore
        for explicitStore in [false, true] {
            let injectedStore: AppShortcutStore? = explicitStore ? AppShortcutStore.makeEphemeralDefault() : nil
            let (appState, cleanup) = try makeAppState(shortcutStore: injectedStore)
            defer {
                appState.toastController.dismiss()
                appState.quickNoteController.dismiss()
                cleanup()
            }

            // Mutating appState.shortcutStore must immediately affect both controllers without re-instantiating them
            appState.shortcutStore.set(
                ShortcutKeyCombo(key: .h, modifiers: [.control, .shift]),
                for: .captureSilent
            )
            appState.shortcutStore.set(
                ShortcutKeyCombo(key: .n, modifiers: [.control, .shift]),
                for: .captureWithNote
            )
            appState.shortcutStore.set(
                ShortcutKeyCombo(key: .s, modifiers: [.command]),
                for: .quickSave
            )
            appState.shortcutStore.set(
                ShortcutKeyCombo(key: .return, modifiers: [.option, .command]),
                for: .quickSaveAndView
            )

            // Toast controller picks up live mutation
            appState.toastController.showSaved(detail, onOpen: {}, onAnnotate: {}, onUndo: {})
            #expect(appState.toastController.lastSavedShortcutText == "⌃⇧H")

            // QuickNote controller picks up live mutation in performKeyEquivalent
            var savedModes: [QuickNoteSaveMode] = []
            appState.quickNoteController.present(for: detail, availableTags: tags) { _, _, _, mode in
                savedModes.append(mode)
            }
            let panel1 = try #require(appState.quickNoteController.currentPanel)

            let legacySave = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.command],
                characters: "\r",
                windowNumber: panel1.windowNumber
            )
            #expect(panel1.performKeyEquivalent(with: legacySave) == false)

            let customSave = try makeKeyDownEvent(
                keyCode: UInt16(kVK_ANSI_S),
                modifiers: [.command],
                characters: "s",
                windowNumber: panel1.windowNumber
            )
            #expect(panel1.performKeyEquivalent(with: customSave) == true)
            #expect(savedModes == [.saveOnly])

            // Mutate again to nil while reusing the exact same controllers
            appState.shortcutStore.set(nil, for: .captureSilent)
            appState.shortcutStore.set(nil, for: .quickSave)
            appState.shortcutStore.set(nil, for: .quickSaveAndView)

            appState.toastController.showSaved(detail, onOpen: {}, onAnnotate: {}, onUndo: {})
            #expect(appState.toastController.lastSavedShortcutText == nil)

            appState.quickNoteController.present(for: detail, availableTags: tags) { _, _, _, mode in
                savedModes.append(mode)
            }
            let panel2 = try #require(appState.quickNoteController.currentPanel)
            let clearedSave = try makeKeyDownEvent(
                keyCode: UInt16(kVK_ANSI_S),
                modifiers: [.command],
                characters: "s",
                windowNumber: panel2.windowNumber
            )
            let clearedSaveAndView = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.option, .command],
                characters: "\r",
                windowNumber: panel2.windowNumber
            )
            #expect(panel2.performKeyEquivalent(with: clearedSave) == false)
            #expect(panel2.performKeyEquivalent(with: clearedSaveAndView) == false)
            #expect(appState.quickNoteController.isPresented == true)
            #expect(savedModes == [.saveOnly])
        }
    }

    @Test("QuickEditHighlightSheet intercepts default Return, Keypad Enter, and non-Command custom quickSave shortcuts while TextEditor is focused")
    func quickEditHighlightSheetInterceptsDefaultKeypadEnterAndCustomShortcutsWhileTextEditorFocused() async throws {
        _ = NSApplication.shared
        let (detail, tags) = makeSampleDetailAndTags()

        func presentHostedSheet(
            store: AppShortcutStore,
            onSave: @escaping (_ quote: String, _ note: String, _ tagNames: [String]) -> Void
        ) throws -> (
            window: NSWindow,
            quoteTextView: NSTextView,
            noteTextView: NSTextView,
            monitorView: QuickEditSaveShortcutMonitorNSView
        ) {
            let sheet = QuickEditHighlightSheet(
                detail: detail,
                availableTags: tags,
                shortcutStore: store,
                onSave: onSave
            )
            let window = makeHostedWindow(
                rootView: sheet.environment(\.appLanguage, .en),
                size: NSSize(width: 560, height: 640)
            )
            let contentView = try #require(window.contentView)
            let monitors = descendants(of: contentView, matching: QuickEditSaveShortcutMonitorNSView.self)
            #expect(monitors.count == 1)
            let monitorView = try #require(monitors.first)
            #expect(monitorView.isMonitorInstalled == true)
            let textViews = descendants(of: contentView, matching: NSTextView.self)
            let quoteTextView = try #require(
                textViews.first(where: { $0.isEditable && $0.string == detail.highlight.quote }),
                "Expected editable Quote NSTextView in hosted QuickEditHighlightSheet"
            )
            let noteTextView = try #require(
                textViews.first(where: { $0.isEditable && $0.string == detail.highlight.note }),
                "Expected editable Note NSTextView in hosted QuickEditHighlightSheet"
            )
            #expect(window.makeFirstResponder(noteTextView) == true)
            #expect(window.firstResponder === noteTextView)
            noteTextView.setSelectedRange(NSRange(location: noteTextView.string.utf16.count, length: 0))
            return (window, quoteTextView, noteTextView, monitorView)
        }

        // 1a. Default ⌘↩ (keyCode 36) triggers onSave once and consumes event; bare typing & unrelated keys pass through
        do {
            let store = AppShortcutStore.makeEphemeralDefault()
            var savedNotes: [String] = []
            let (window, _, noteTextView, monitorView) = try presentHostedSheet(store: store) { _, note, _ in
                savedNotes.append(note)
            }
            defer { window.close() }

            // Bare typing ("a") passes through to focused NSTextView
            let bareAEvent = try makeKeyDownEvent(
                keyCode: UInt16(kVK_ANSI_A),
                modifiers: [],
                characters: "a",
                windowNumber: window.windowNumber
            )
            #expect(dispatchThroughMonitorAndWindow(bareAEvent, monitor: monitorView, window: window) == false)
            renderWindow(window)
            #expect(savedNotes.isEmpty)
            #expect(noteTextView.string == detail.highlight.note + "a")

            // Unrelated shortcut (⌘K) passes through untouched
            let unrelatedEvent = try makeKeyDownEvent(
                keyCode: UInt16(kVK_ANSI_K),
                modifiers: [.command],
                characters: "k",
                windowNumber: window.windowNumber
            )
            #expect(dispatchThroughMonitorAndWindow(unrelatedEvent, monitor: monitorView, window: window) == false)
            #expect(savedNotes.isEmpty)

            // Events targeting a different NSWindow are ignored and passed through
            let otherWindow = NSWindow(
                contentRect: NSRect(x: -20_000, y: -20_000, width: 200, height: 200),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            otherWindow.isReleasedWhenClosed = false
            otherWindow.orderBack(nil)
            defer { otherWindow.close() }

            let otherWindowSaveEvent = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.command],
                characters: "\r",
                windowNumber: otherWindow.windowNumber
            )
            #expect(monitorView.handleKeyEvent(otherWindowSaveEvent) === otherWindowSaveEvent)
            #expect(savedNotes.isEmpty)

            // Default ⌘↩ triggers onSave once and is consumed without inserting a newline
            let expectedNote = noteTextView.string
            let cmdReturnEvent = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.command],
                characters: "\r",
                windowNumber: window.windowNumber
            )
            #expect(dispatchThroughMonitorAndWindow(cmdReturnEvent, monitor: monitorView, window: window) == true)
            #expect(savedNotes == [expectedNote])
            #expect(noteTextView.string == expectedNote)
        }

        // 1b. Default ⌘ + Keypad Enter (keyCode 76) triggers onSave once and consumes event
        await Task.yield()
        do {
            let store = AppShortcutStore.makeEphemeralDefault()
            var savedNotes: [String] = []
            let (window, _, noteTextView, monitorView) = try presentHostedSheet(store: store) { _, note, _ in
                savedNotes.append(note)
            }
            defer { window.close() }

            let cmdKeypadEnterEvent = try makeKeyDownEvent(
                keyCode: UInt16(kVK_ANSI_KeypadEnter),
                modifiers: [.command],
                characters: "\u{3}",
                windowNumber: window.windowNumber
            )
            #expect(dispatchThroughMonitorAndWindow(cmdKeypadEnterEvent, monitor: monitorView, window: window) == true)
            #expect(savedNotes == [detail.highlight.note])
            #expect(noteTextView.string == detail.highlight.note)
        }

        // 2. Non-Command custom shortcuts (⌥↩, ⌃S, F5) trigger onSave once without inserting text into focused NSTextView
        let nonCommandCases: [(ShortcutKeyCombo, UInt16, NSEvent.ModifierFlags, String)] = [
            (
                ShortcutKeyCombo(key: .return, modifiers: [.option]),
                UInt16(kVK_Return),
                [.option],
                "\r"
            ),
            (
                ShortcutKeyCombo(key: .s, modifiers: [.control]),
                UInt16(kVK_ANSI_S),
                [.control],
                "\u{13}"
            ),
            (
                ShortcutKeyCombo(key: .f5, modifiers: []),
                UInt16(kVK_F5),
                [.function],
                String(UnicodeScalar(NSF5FunctionKey)!)
            )
        ]

        for (combo, keyCode, modifiers, characters) in nonCommandCases {
            await Task.yield()
            let store = AppShortcutStore.makeEphemeralDefault()
            store.set(combo, for: .quickSave)
            var savedNotes: [String] = []
            let (window, _, noteTextView, monitorView) = try presentHostedSheet(store: store) { _, note, _ in
                savedNotes.append(note)
            }
            defer { window.close() }

            let event = try makeKeyDownEvent(
                keyCode: keyCode,
                modifiers: modifiers,
                characters: characters,
                windowNumber: window.windowNumber
            )
            #expect(dispatchThroughMonitorAndWindow(event, monitor: monitorView, window: window) == true)
            #expect(savedNotes == [detail.highlight.note])
            #expect(noteTextView.string == detail.highlight.note)
        }

        // 3. When .quickSave is cleared to nil, neither ⌘↩ nor previous custom shortcut triggers onSave
        await Task.yield()
        do {
            let store = AppShortcutStore.makeEphemeralDefault()
            store.set(ShortcutKeyCombo(key: .s, modifiers: [.control]), for: .quickSave)
            store.set(nil, for: .quickSave)
            var saveCallCount = 0
            let (window, _, _, monitorView) = try presentHostedSheet(store: store) { _, _, _ in
                saveCallCount += 1
            }
            defer { window.close() }

            let cmdReturn = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.command],
                characters: "\r",
                windowNumber: window.windowNumber
            )
            let ctrlS = try makeKeyDownEvent(
                keyCode: UInt16(kVK_ANSI_S),
                modifiers: [.control],
                characters: "\u{13}",
                windowNumber: window.windowNumber
            )
            #expect(dispatchThroughMonitorAndWindow(cmdReturn, monitor: monitorView, window: window) == false)
            #expect(window.performKeyEquivalent(with: cmdReturn) == false)
            #expect(dispatchThroughMonitorAndWindow(ctrlS, monitor: monitorView, window: window) == false)
            #expect(saveCallCount == 0)
        }

        // 4. When quoteDraft is empty (!canSave), pressing .quickSave does NOT invoke onSave and consumes the event cleanly
        await Task.yield()
        do {
            let store = AppShortcutStore.makeEphemeralDefault()
            store.set(ShortcutKeyCombo(key: .return, modifiers: [.option]), for: .quickSave)
            var saveCallCount = 0
            let (window, quoteTextView, noteTextView, monitorView) = try presentHostedSheet(store: store) { _, _, _ in
                saveCallCount += 1
            }
            defer { window.close() }

            quoteTextView.string = "   \n  "
            quoteTextView.didChangeText()
            renderWindow(window)

            #expect(window.makeFirstResponder(noteTextView) == true)
            let noteBefore = noteTextView.string

            let optionReturn = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.option],
                characters: "\r",
                windowNumber: window.windowNumber
            )
            #expect(dispatchThroughMonitorAndWindow(optionReturn, monitor: monitorView, window: window) == true)
            #expect(saveCallCount == 0)
            #expect(noteTextView.string == noteBefore)
        }
    }

    @Test("QuickEditSaveShortcutMonitorNSView handles direct events, ignores other windows, preserves non-interactive hitTest, and removes monitor on detach")
    func quickEditSaveShortcutMonitorDirectHandlingAndDetachCleanup() throws {
        _ = NSApplication.shared
        let (detail, tags) = makeSampleDetailAndTags()
        let store = AppShortcutStore.makeEphemeralDefault()
        store.set(ShortcutKeyCombo(key: .s, modifiers: [.option]), for: .quickSave)

        var saveCallCount = 0
        let sheet = QuickEditHighlightSheet(
            detail: detail,
            availableTags: tags,
            shortcutStore: store
        ) { _, _, _ in
            saveCallCount += 1
        }
        let window = makeHostedWindow(
            rootView: sheet.environment(\.appLanguage, .en),
            size: NSSize(width: 560, height: 640)
        )
        defer { window.close() }

        let contentView = try #require(window.contentView)
        let monitors = descendants(of: contentView, matching: QuickEditSaveShortcutMonitorNSView.self)
        #expect(monitors.count == 1)
        let monitorView = try #require(monitors.first)

        // Monitor view is non-interactive and installed while attached to window
        #expect(monitorView.isMonitorInstalled == true)
        #expect(monitorView.acceptsFirstResponder == false)
        #expect(monitorView.canBecomeKeyView == false)
        #expect(monitorView.hitTest(.zero) == nil)

        // Unrelated key passes through handleKeyEvent untouched
        let bareA = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_A),
            modifiers: [],
            characters: "a",
            windowNumber: window.windowNumber
        )
        #expect(monitorView.handleKeyEvent(bareA) === bareA)
        #expect(saveCallCount == 0)

        // Event targeting a different window passes through handleKeyEvent untouched
        let otherWindow = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: 200, height: 200),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        otherWindow.isReleasedWhenClosed = false
        otherWindow.orderBack(nil)
        defer { otherWindow.close() }

        let otherWindowEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_S),
            modifiers: [.option],
            characters: "s",
            windowNumber: otherWindow.windowNumber
        )
        #expect(monitorView.handleKeyEvent(otherWindowEvent) === otherWindowEvent)
        #expect(saveCallCount == 0)

        // Matching custom shortcut (⌥S) on host window is consumed (nil) and invokes onSave once
        let optionSEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_S),
            modifiers: [.option],
            characters: "s",
            windowNumber: window.windowNumber
        )
        #expect(monitorView.handleKeyEvent(optionSEvent) == nil)
        #expect(saveCallCount == 1)

        // Detaching the monitor view removes the local monitor cleanly
        monitorView.removeFromSuperview()
        #expect(monitorView.window == nil)
        #expect(monitorView.isMonitorInstalled == false)

        // After detach, handleKeyEvent passes through untouched without invoking onSave
        let postDetachEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_ANSI_S),
            modifiers: [.option],
            characters: "s",
            windowNumber: window.windowNumber
        )
        #expect(monitorView.handleKeyEvent(postDetachEvent) === postDetachEvent)
        #expect(saveCallCount == 1)
    }

    // MARK: - Fixtures & Event Helpers

    /// Routes a keyDown event through the sheet's live `QuickEditSaveShortcutMonitorNSView` handler
    /// (mirroring `NSEvent.addLocalMonitorForEvents` dispatch, which AppKit skips for synthetic `postEvent` items).
    /// Returns `true` if the monitor consumed the event (`nil`); otherwise delivers it to `window` and returns `false`.
    private func dispatchThroughMonitorAndWindow(
        _ event: NSEvent,
        monitor: QuickEditSaveShortcutMonitorNSView,
        window: NSWindow
    ) -> Bool {
        guard let delivered = monitor.handleKeyEvent(event) else {
            return true
        }
        window.sendEvent(delivered)
        return false
    }

    private func makeKeyDownEvent(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags,
        characters: String,
        windowNumber: Int
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: windowNumber,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: keyCode
            )
        )
    }

    private func makeSampleDetailAndTags() -> (HighlightDetail, [CoreModel.Tag]) {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let source = Source(
            id: UUID(),
            kind: .web,
            canonicalKey: "web:https://quietmargins.org/essays/dynamic-shortcuts",
            title: "Tools for Thought & Quiet Margins",
            url: "https://quietmargins.org/essays/dynamic-shortcuts",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            createdAt: now,
            updatedAt: now
        )
        let highlight = Highlight(
            id: UUID(),
            sourceID: source.id,
            quote: "Good tools disappear into the rhythm of thought.",
            note: "Silent by default.",
            createdAt: now,
            updatedAt: now
        )
        let workflowTag = CoreModel.Tag(id: UUID(), name: "workflow", normalizedName: "workflow")
        let typographyTag = CoreModel.Tag(id: UUID(), name: "typography", normalizedName: "typography")
        let detail = HighlightDetail(highlight: highlight, source: source, tags: [workflowTag])
        return (detail, [workflowTag, typographyTag])
    }

    private func makeAppState(
        shortcutStore: AppShortcutStore?
    ) throws -> (AppState, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let suiteName = "justhighlights.tests.dynamic-panel-shortcuts.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(
            defaults: defaults,
            systemPreferredLanguagesProvider: { ["en-US"] },
            launchPreferredLanguages: ["en-US"]
        )
        let stubAX = DynamicPanelStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: DynamicPanelStubFrontmostAppProvider(),
            textExtractor: DynamicPanelStubTextExtractor(),
            sourceResolver: DynamicPanelStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/dynamic-panel-shortcuts-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: DynamicPanelStubHotkeyService(),
            shortcutStore: shortcutStore
        )
        return (appState, { defaults.removePersistentDomain(forName: suiteName) })
    }

    // MARK: - Window & View Inspection Helpers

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
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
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

    private func hostedActionProxies(in window: NSWindow) -> [NSView] {
        guard let rootView = window.contentView else { return [] }
        return descendants(of: rootView, matching: NSView.self).filter { view in
            (String(describing: type(of: view)).contains("KeyViewProxy") || view is NSButton)
                && view.bounds.width > 0
                && view.bounds.height > 0
        }
    }

    private func assertNoStandaloneShortcut(
        _ strings: Set<String>,
        forbidden: [String]
    ) {
        let modifierSymbols: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]
        for needle in forbidden {
            let matches = strings.filter { text in
                var searchStart = text.startIndex
                while let range = text.range(of: needle, range: searchStart..<text.endIndex) {
                    let precededByModifier: Bool
                    if range.lowerBound > text.startIndex {
                        let prevChar = text[text.index(before: range.lowerBound)]
                        precededByModifier = modifierSymbols.contains(prevChar)
                    } else {
                        precededByModifier = false
                    }
                    if !precededByModifier {
                        return true
                    }
                    searchStart = range.upperBound
                }
                return false
            }
            #expect(
                matches.isEmpty,
                "Unexpected standalone shortcut '\(needle)' in rendered strings: \(matches)"
            )
        }
    }

    private func assertNoStringContains(
        _ strings: Set<String>,
        forbidden: [String]
    ) {
        for needle in forbidden {
            let matches = strings.filter { $0.contains(needle) }
            #expect(
                matches.isEmpty,
                "Unexpected occurrence of '\(needle)' in rendered strings: \(matches)"
            )
        }
    }

    private enum HeaderElementKind: Equatable {
        case titleText
        case spacer
        case shortcutBadge
        case button
    }

    private func inspectHeaderElements<V: View>(
        for view: @autoclosure () -> V,
        expectedTitle: String,
        language: ResolvedLanguage
    ) -> [HeaderElementKind] {
        AppLocalization.withLanguage(language) {
            var result: [HeaderElementKind] = []
            walkHeaderStructure(view(), expectedTitle: expectedTitle, depth: 0, into: &result)
            return result
        }
    }

    private func walkHeaderStructure(
        _ value: Any,
        expectedTitle: String,
        depth: Int,
        into result: inout [HeaderElementKind]
    ) {
        guard depth < 60 else { return }

        if value is Text {
            var texts = Set<String>()
            extractStringsInsideText(value, depth: 0, into: &texts)
            if texts.contains(expectedTitle) {
                result.append(.titleText)
            }
            return
        }

        if value is Spacer {
            result.append(.spacer)
            return
        }

        if value is SageShortcutBadge {
            result.append(.shortcutBadge)
            return
        }

        if String(reflecting: type(of: value)).hasPrefix("SwiftUI.Button<") {
            result.append(.button)
            return
        }

        if value is Image || value is Color {
            return
        }

        for child in Mirror(reflecting: value).children {
            if child.label == "action" || child.label == "onCancel" {
                continue
            }
            walkHeaderStructure(
                child.value,
                expectedTitle: expectedTitle,
                depth: depth + 1,
                into: &result
            )
        }
    }

    private func containsShortcutBadge<V: View>(
        in view: @autoclosure () -> V,
        language: ResolvedLanguage
    ) -> Bool {
        AppLocalization.withLanguage(language) {
            var found = false
            walkForShortcutBadge(view(), depth: 0, found: &found)
            return found
        }
    }

    private func walkForShortcutBadge(_ value: Any, depth: Int, found: inout Bool) {
        guard depth < 120, !found else { return }

        if value is SageShortcutBadge {
            found = true
            return
        }

        if value is AppState
            || value is AppSettings
            || value is AppShortcutStore
            || value is QuickEditSaveShortcutMonitor
            || value is QuickEditSaveShortcutMonitorNSView
            || value is QuickNoteDraft
            || value is LibraryViewModel
            || value is Image
            || value is Color {
            return
        }

        if let forEach = value as? any DynamicPanelForEachInspectable {
            forEach.inspectDynamicPanelElements { elementView in
                walkForShortcutBadge(elementView, depth: depth + 1, found: &found)
            }
            return
        }

        if let view = value as? any View {
            if expandCompositeViewForBadge(view, depth: depth, found: &found) {
                return
            }
        }

        for child in Mirror(reflecting: value).children {
            if child.label == "action"
                || child.label == "onOpen"
                || child.label == "onAnnotate"
                || child.label == "onUndo"
                || child.label == "onHoverChanged"
                || child.label == "onSave"
                || child.label == "onSaveIfEnabled"
                || child.label == "onSaveAndOpen"
                || child.label == "onCancel"
                || child.label == "onRemove"
                || child.label == "onPreferredHeightChange" {
                continue
            }
            walkForShortcutBadge(child.value, depth: depth + 1, found: &found)
        }
    }

    private func expandCompositeViewForBadge<V: View>(
        _ view: V,
        depth: Int,
        found: inout Bool
    ) -> Bool {
        guard V.Body.self != Never.self else { return false }
        let typeName = String(reflecting: V.self)
        guard typeName.hasPrefix("JustHighlightsUI.") else { return false }
        walkForShortcutBadge(view.body, depth: depth + 1, found: &found)
        return true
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
            || value is QuickEditSaveShortcutMonitor
            || value is QuickEditSaveShortcutMonitorNSView
            || value is QuickNoteDraft
            || value is LibraryViewModel
            || value is Image
            || value is Color {
            return
        }

        if let forEach = value as? any DynamicPanelForEachInspectable {
            forEach.inspectDynamicPanelElements { elementView in
                walkSwiftUIValue(elementView, depth: depth + 1, into: &result)
            }
            return
        }

        if let view = value as? any View {
            if expandCompositeViewIfNeeded(view, depth: depth, into: &result) {
                return
            }
        }

        for child in Mirror(reflecting: value).children {
            if child.label == "action"
                || child.label == "onOpen"
                || child.label == "onAnnotate"
                || child.label == "onUndo"
                || child.label == "onHoverChanged"
                || child.label == "onSave"
                || child.label == "onSaveIfEnabled"
                || child.label == "onSaveAndOpen"
                || child.label == "onCancel"
                || child.label == "onRemove"
                || child.label == "onPreferredHeightChange" {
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

private protocol DynamicPanelForEachInspectable {
    @MainActor func inspectDynamicPanelElements(into visitor: (Any) -> Void)
}

extension ForEach: DynamicPanelForEachInspectable {
    @MainActor func inspectDynamicPanelElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}

private struct DynamicPanelStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct DynamicPanelStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct DynamicPanelStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct DynamicPanelStubSourceResolver: SourceResolving, Sendable {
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

private struct DynamicPanelStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
