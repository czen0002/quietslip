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

@Suite("Dynamic Window & MenuBar Shortcuts", .serialized)
@MainActor
struct DynamicWindowShortcutsTests {
    @Test("Toggle board mode notification toggles list/board mode and respects window command guard")
    func toggleBoardModeNotificationRespectsWindowCommandGuard() throws {
        let store = AppShortcutStore.makeEphemeralDefault()
        let (appState, cleanup) = try makeAppState(shortcutStore: store)
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        #expect(session.vm.viewMode == .list)

        let mainWindow = makeHostedKeyableWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: NSSize(width: 1120, height: 700)
        )
        let otherWindow = KeyableTestWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: 420, height: 320),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        otherWindow.isReleasedWhenClosed = false
        let modalSheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 240),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let sheetWindow = SheetStubTestWindow(stubbedAttachedSheet: modalSheet)

        defer {
            mainWindow.close()
            otherWindow.close()
        }

        mainWindow.makeKey()
        renderWindow(mainWindow)

        // Posting .justHighlightsToggleBoardMode toggles .list -> .board -> .list
        NotificationCenter.default.post(name: .justHighlightsToggleBoardMode, object: nil)
        renderWindow(mainWindow)
        #expect(session.vm.viewMode == .board)

        NotificationCenter.default.post(name: .justHighlightsToggleBoardMode, object: nil)
        renderWindow(mainWindow)
        #expect(session.vm.viewMode == .list)

        // Guard returns false when another window is key or when a modal sheet is attached
        #expect(
            MainWindowContentView.shouldHandleWindowCommand(
                hostWindow: mainWindow,
                keyWindow: otherWindow
            ) == false
        )
        #expect(
            MainWindowContentView.shouldHandleWindowCommand(
                hostWindow: sheetWindow,
                keyWindow: sheetWindow
            ) == false
        )

        // When another window is key, posting .justHighlightsToggleBoardMode does NOT toggle viewMode
        otherWindow.orderBack(nil)
        otherWindow.makeKey()
        renderWindow(mainWindow)
        if NSApp?.keyWindow === otherWindow {
            NotificationCenter.default.post(name: .justHighlightsToggleBoardMode, object: nil)
            renderWindow(mainWindow)
            #expect(session.vm.viewMode == .list)
        }
    }

    @Test("Managed window command titles sync across all languages and exclude self in live menu scan")
    func managedWindowCommandTitlesExcludeSelfInLiveMenuScanAcrossAllLanguages() throws {
        defer { ShortcutConflictDetector.registerManagedMenuTitles([:]) }

        let (appState, cleanup) = try makeAppState(shortcutStore: AppShortcutStore.makeEphemeralDefault())
        defer { cleanup() }

        let cmd0 = ShortcutKeyCombo(key: .zero, modifiers: [.command])
        let cmd1 = ShortcutKeyCombo(key: .one, modifiers: [.command])
        let cmd2 = ShortcutKeyCombo(key: .two, modifiers: [.command])
        let cmdF = ShortcutKeyCombo(key: .f, modifiers: [.command])
        let cmdQ = ShortcutKeyCombo(key: .q, modifiers: [.command])
        let cmdW = ShortcutKeyCombo(key: .w, modifiers: [.command])

        let defaultBindings: [AppShortcutAction: ShortcutKeyCombo?] = Dictionary(
            uniqueKeysWithValues: AppShortcutAction.allCases.map { ($0, $0.defaultCombo) }
        )

        for (lang, preference) in [
            (ResolvedLanguage.en, AppLanguagePreference.en),
            (.zhHans, .zhHans),
            (.zhHant, .zhHant)
        ] {
            appState.settings.languagePreference = preference

            let expectedTitles: [AppShortcutAction: String] = [
                .openMainWindow: L10n.App.openMainWindow(language: lang),
                .toggleSidebar: L10n.App.toggleSidebar(language: lang),
                .toggleBoardMode: L10n.App.toggleBoardMode(language: lang),
                .focusSearch: L10n.App.searchHighlights(language: lang)
            ]
            #expect(AppState.managedWindowCommandTitles(for: lang) == expectedTitles)

            let mainMenu = makeSimulatedMainMenu(
                openMainWindowTitle: expectedTitles[.openMainWindow]!,
                toggleSidebarTitle: expectedTitles[.toggleSidebar]!,
                toggleBoardModeTitle: expectedTitles[.toggleBoardMode]!,
                focusSearchTitle: expectedTitles[.focusSearch]!
            )

            let scanned = ShortcutConflictDetector.mainMenuEntries(in: mainMenu)
            #expect(scanned.first(where: { $0.combo == cmd0 })?.managedAction == .openMainWindow)
            #expect(scanned.first(where: { $0.combo == cmd1 })?.managedAction == .toggleSidebar)
            #expect(scanned.first(where: { $0.combo == cmd2 })?.managedAction == .toggleBoardMode)
            #expect(scanned.first(where: { $0.combo == cmdF })?.managedAction == .focusSearch)
            #expect(scanned.first(where: { $0.combo == cmdQ })?.managedAction == nil)
            #expect(scanned.first(where: { $0.combo == cmdW })?.managedAction == nil)

            let detector = ShortcutConflictDetector(
                systemShortcutsProvider: { [] },
                mainMenuEntriesProvider: { scanned }
            )

            // Re-recording any of the 4 managed commands with its own current combo validates as .valid
            #expect(detector.validate(cmd0, for: .openMainWindow, currentBindings: defaultBindings) == .valid)
            #expect(detector.validate(cmd1, for: .toggleSidebar, currentBindings: defaultBindings) == .valid)
            #expect(detector.validate(cmd2, for: .toggleBoardMode, currentBindings: defaultBindings) == .valid)
            #expect(detector.validate(cmdF, for: .focusSearch, currentBindings: defaultBindings) == .valid)

            // Reserved menu items remain blocked
            #expect(
                detector.validate(cmdQ, for: .toggleSidebar, currentBindings: defaultBindings)
                    == .blocked(.reservedMenuItem(title: "Quit JustHighlights"))
            )
            #expect(
                detector.validate(cmdW, for: .toggleBoardMode, currentBindings: defaultBindings)
                    == .blocked(.reservedMenuItem(title: "Close"))
            )

            // Scanning default bindings against the live menu reports zero false conflicts
            #expect(detector.scanConflicts(for: defaultBindings).isEmpty)
        }
    }

    @Test("Switching language keeps all 4 window shortcuts recognized as managed even when NSMenu still holds previous-language titles")
    func switchingLanguageRetainsManagedMenuRecognitionForStaleMenuTitles() throws {
        defer { ShortcutConflictDetector.registerManagedMenuTitles([:]) }

        let englishTitles = AppState.managedWindowCommandTitles(for: .en)
        let staleEnglishMenu = makeSimulatedMainMenu(
            openMainWindowTitle: try #require(englishTitles[.openMainWindow]),
            toggleSidebarTitle: try #require(englishTitles[.toggleSidebar]),
            toggleBoardModeTitle: try #require(englishTitles[.toggleBoardMode]),
            focusSearchTitle: try #require(englishTitles[.focusSearch])
        )

        let zhHansTitles = AppState.managedWindowCommandTitles(for: .zhHans)
        let staleZhHansMenu = makeSimulatedMainMenu(
            openMainWindowTitle: try #require(zhHansTitles[.openMainWindow]),
            toggleSidebarTitle: try #require(zhHansTitles[.toggleSidebar]),
            toggleBoardModeTitle: try #require(zhHansTitles[.toggleBoardMode]),
            focusSearchTitle: try #require(zhHansTitles[.focusSearch])
        )

        let staleMenuDetector = ShortcutConflictDetector(
            systemShortcutsProvider: { [] },
            mainMenuEntriesProvider: { ShortcutConflictDetector.mainMenuEntries(in: staleEnglishMenu) }
        )
        let store = AppShortcutStore.makeEphemeralDefault(conflictDetector: staleMenuDetector)
        let (appState, cleanup) = try makeAppState(shortcutStore: store)
        defer { cleanup() }

        let cmd0 = ShortcutKeyCombo(key: .zero, modifiers: [.command])
        let cmd1 = ShortcutKeyCombo(key: .one, modifiers: [.command])
        let cmd2 = ShortcutKeyCombo(key: .two, modifiers: [.command])
        let cmdF = ShortcutKeyCombo(key: .f, modifiers: [.command])
        let cmdQ = ShortcutKeyCombo(key: .q, modifiers: [.command])
        let cmdW = ShortcutKeyCombo(key: .w, modifiers: [.command])

        let allManaged = AppState.allManagedWindowCommandTitles()
        for lang in ResolvedLanguage.allCases {
            for (action, title) in AppState.managedWindowCommandTitles(for: lang) {
                #expect(allManaged[action]?.contains(title) == true)
            }
        }

        // Start in English -> switch to Simplified Chinese while NSMenu still holds English titles
        appState.settings.languagePreference = .en
        #expect(store.conflicts.isEmpty)

        for nextPreference in [AppLanguagePreference.zhHans, .zhHant] {
            appState.settings.languagePreference = nextPreference

            // Synchronous conflict refresh during language switch must report zero false conflicts
            #expect(store.conflicts.isEmpty)

            // Both stale English menu and stale zh-Hans menu items stay tagged as managed
            for staleMenu in [staleEnglishMenu, staleZhHansMenu] {
                let scanned = ShortcutConflictDetector.mainMenuEntries(in: staleMenu)
                #expect(scanned.first(where: { $0.combo == cmd0 })?.managedAction == .openMainWindow)
                #expect(scanned.first(where: { $0.combo == cmd1 })?.managedAction == .toggleSidebar)
                #expect(scanned.first(where: { $0.combo == cmd2 })?.managedAction == .toggleBoardMode)
                #expect(scanned.first(where: { $0.combo == cmdF })?.managedAction == .focusSearch)
                #expect(scanned.first(where: { $0.combo == cmdQ })?.managedAction == nil)
                #expect(scanned.first(where: { $0.combo == cmdW })?.managedAction == nil)
            }

            // Re-recording any of the 4 managed commands with its own shortcut validates as .valid
            #expect(store.validate(cmd0, for: .openMainWindow) == .valid)
            #expect(store.validate(cmd1, for: .toggleSidebar) == .valid)
            #expect(store.validate(cmd2, for: .toggleBoardMode) == .valid)
            #expect(store.validate(cmdF, for: .focusSearch) == .valid)

            // Reserved menu items remain blocked
            #expect(
                store.validate(cmdQ, for: .toggleSidebar)
                    == .blocked(.reservedMenuItem(title: "Quit JustHighlights"))
            )
            #expect(
                store.validate(cmdW, for: .toggleBoardMode)
                    == .blocked(.reservedMenuItem(title: "Close"))
            )
        }
    }

    @Test("MainWindow, Sidebar, HighlightList, BoardGrid, and MenuBar reflect default, custom, and cleared shortcuts across all languages")
    func mainWindowSidebarListBoardAndMenuBarReflectCustomAndClearedShortcutsAcrossLanguages() throws {
        let customOpenMain = ShortcutKeyCombo(key: .nine, modifiers: [.command])
        let customToggleSidebar = ShortcutKeyCombo(key: .one, modifiers: [.option, .command])
        let customToggleBoard = ShortcutKeyCombo(key: .two, modifiers: [.option, .command])
        let customFocusSearch = ShortcutKeyCombo(key: .f, modifiers: [.shift, .command])
        let customCaptureSilent = ShortcutKeyCombo(key: .h, modifiers: [.control, .shift])
        let customCaptureWithNote = ShortcutKeyCombo(key: .n, modifiers: [.control, .shift])

        let defaultSymbols = ["⌘0", "⌘1", "⌘2", "⌘F", "⌥⇧H", "⌥⇧N"]
        let customSymbols = ["⌘9", "⌥⌘1", "⌥⌘2", "⇧⌘F", "⌃⇧H", "⌃⇧N"]

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let store = AppShortcutStore.makeEphemeralDefault()
            let (appState, cleanup) = try makeAppState(shortcutStore: store)
            defer { cleanup() }

            let session = MainWindowSession(appState: appState)
            session.vm.reload()

            // MARK: Phase 1 - Defaults

            let defaultMenuBar = collectSwiftUITextStrings(for: MenuBarView(appState: appState), language: lang)
            #expect(!defaultMenuBar.contains("⌘0"))
            #expect(!defaultMenuBar.contains("⌘9"))
            #expect(!defaultMenuBar.contains("⌘,"))
            #expect(!defaultMenuBar.contains("⌘Q"))
            #expect(
                defaultMenuBar.contains(
                    L10n.MenuBar.recentHighlightsEmpty(shortcut: "⌥⇧H", language: lang)
                )
            )

            let defaultMainWindow = collectSwiftUITextStrings(
                for: MainWindowContentView(
                    appState: appState,
                    vm: session.vm,
                    revisionBridge: session.revisionBridge
                ),
                language: lang
            )
            #expect(defaultMainWindow.contains("⌘2"))
            #expect(defaultMainWindow.contains("⌘F"))
            #expect(defaultMainWindow.contains(L10n.MainWindow.toggleViewModeHelp(shortcut: "⌘2", language: lang)))

            session.vm.isSidebarCollapsed = true
            let defaultCollapsedMainWindow = collectSwiftUITextStrings(
                for: MainWindowContentView(
                    appState: appState,
                    vm: session.vm,
                    revisionBridge: session.revisionBridge
                ),
                language: lang
            )
            #expect(defaultCollapsedMainWindow.contains(L10n.Sidebar.toggleShowHelp(shortcut: "⌘1", language: lang)))
            session.vm.isSidebarCollapsed = false

            let defaultSidebar = collectSwiftUITextStrings(
                for: SidebarView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(defaultSidebar.contains(L10n.Sidebar.toggleHideHelp(shortcut: "⌘1", language: lang)))
            #expect(defaultSidebar.contains(L10n.MenuBar.settings(language: lang)))
            #expect(!defaultSidebar.contains("⌘,"))
            #expect(!defaultSidebar.contains(where: { $0.contains("⌘,") }))
            #expect(!defaultSidebar.contains(where: { $0.contains("⌥⇧H") || $0.contains("⌃⇧H") }))

            let defaultList = collectSwiftUITextStrings(
                for: HighlightListView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(!defaultList.contains(where: { $0.contains("⌘1") || $0.contains("⌥⌘1") }))
            #expect(
                defaultList.contains(
                    L10n.HighlightList.emptyDescription(
                        quickSaveShortcut: "⌥⇧H",
                        captureWithNoteShortcut: "⌥⇧N",
                        language: lang
                    )
                )
            )
            #expect(defaultList.contains("⌥⇧H \(L10n.Settings.quickSaveLabel(language: lang))"))
            #expect(defaultList.contains("⌥⇧N \(L10n.Settings.captureWithNoteLabel(language: lang))"))

            let defaultBoard = collectSwiftUITextStrings(
                for: BoardGridView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(
                defaultBoard.contains(
                    L10n.HighlightList.emptyDescription(
                        quickSaveShortcut: "⌥⇧H",
                        captureWithNoteShortcut: "⌥⇧N",
                        language: lang
                    )
                )
            )
            #expect(defaultBoard.contains(L10n.Board.returnToListButton(shortcut: "⌘2", language: lang)))

            // MARK: Phase 2 - Custom bindings

            store.set(customOpenMain, for: .openMainWindow)
            store.set(customToggleSidebar, for: .toggleSidebar)
            store.set(customToggleBoard, for: .toggleBoardMode)
            store.set(customFocusSearch, for: .focusSearch)
            store.set(customCaptureSilent, for: .captureSilent)
            store.set(customCaptureWithNote, for: .captureWithNote)

            let customMenuBar = collectSwiftUITextStrings(for: MenuBarView(appState: appState), language: lang)
            #expect(!customMenuBar.contains("⌘0"))
            #expect(!customMenuBar.contains("⌘9"))
            #expect(!customMenuBar.contains("⌘,"))
            #expect(!customMenuBar.contains("⌘Q"))
            #expect(
                customMenuBar.contains(
                    L10n.MenuBar.recentHighlightsEmpty(shortcut: "⌃⇧H", language: lang)
                )
            )
            assertNoStandaloneShortcut(customMenuBar, forbidden: defaultSymbols)

            let customMainWindow = collectSwiftUITextStrings(
                for: MainWindowContentView(
                    appState: appState,
                    vm: session.vm,
                    revisionBridge: session.revisionBridge
                ),
                language: lang
            )
            #expect(customMainWindow.contains("⌥⌘2"))
            #expect(customMainWindow.contains("⇧⌘F"))
            #expect(customMainWindow.contains(L10n.MainWindow.toggleViewModeHelp(shortcut: "⌥⌘2", language: lang)))
            assertNoStandaloneShortcut(customMainWindow, forbidden: defaultSymbols)

            session.vm.isSidebarCollapsed = true
            let customCollapsedMainWindow = collectSwiftUITextStrings(
                for: MainWindowContentView(
                    appState: appState,
                    vm: session.vm,
                    revisionBridge: session.revisionBridge
                ),
                language: lang
            )
            #expect(customCollapsedMainWindow.contains(L10n.Sidebar.toggleShowHelp(shortcut: "⌥⌘1", language: lang)))
            assertNoStandaloneShortcut(customCollapsedMainWindow, forbidden: defaultSymbols)
            session.vm.isSidebarCollapsed = false

            let customSidebar = collectSwiftUITextStrings(
                for: SidebarView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(customSidebar.contains(L10n.Sidebar.toggleHideHelp(shortcut: "⌥⌘1", language: lang)))
            #expect(customSidebar.contains(L10n.MenuBar.settings(language: lang)))
            #expect(!customSidebar.contains("⌘,"))
            #expect(!customSidebar.contains(where: { $0.contains("⌘,") }))
            #expect(!customSidebar.contains(where: { $0.contains("⌥⇧H") || $0.contains("⌃⇧H") }))
            assertNoStandaloneShortcut(customSidebar, forbidden: defaultSymbols)

            let customList = collectSwiftUITextStrings(
                for: HighlightListView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(!customList.contains(where: { $0.contains("⌘1") || $0.contains("⌥⌘1") }))
            #expect(
                customList.contains(
                    L10n.HighlightList.emptyDescription(
                        quickSaveShortcut: "⌃⇧H",
                        captureWithNoteShortcut: "⌃⇧N",
                        language: lang
                    )
                )
            )
            #expect(customList.contains("⌃⇧H \(L10n.Settings.quickSaveLabel(language: lang))"))
            #expect(customList.contains("⌃⇧N \(L10n.Settings.captureWithNoteLabel(language: lang))"))
            assertNoStandaloneShortcut(customList, forbidden: defaultSymbols)

            let customBoard = collectSwiftUITextStrings(
                for: BoardGridView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(
                customBoard.contains(
                    L10n.HighlightList.emptyDescription(
                        quickSaveShortcut: "⌃⇧H",
                        captureWithNoteShortcut: "⌃⇧N",
                        language: lang
                    )
                )
            )
            #expect(customBoard.contains(L10n.Board.returnToListButton(shortcut: "⌥⌘2", language: lang)))
            assertNoStandaloneShortcut(customBoard, forbidden: defaultSymbols)

            // MARK: Phase 3 - Partial clear (only .captureSilent bound, .captureWithNote cleared)

            store.set(nil, for: .captureWithNote)
            let partialList = collectSwiftUITextStrings(
                for: HighlightListView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(
                partialList.contains(
                    L10n.HighlightList.emptyDescription(
                        quickSaveShortcut: "⌃⇧H",
                        captureWithNoteShortcut: nil,
                        language: lang
                    )
                )
            )
            #expect(partialList.contains("⌃⇧H \(L10n.Settings.quickSaveLabel(language: lang))"))
            #expect(!partialList.contains(where: { $0.contains(L10n.Settings.captureWithNoteLabel(language: lang)) }))
            assertNoStringContains(partialList, forbidden: ["()", "（）", "⌃⇧N", "⌥⇧N"])

            // MARK: Phase 4 - All 6 shortcuts cleared (nil)

            store.set(nil, for: .openMainWindow)
            store.set(nil, for: .toggleSidebar)
            store.set(nil, for: .toggleBoardMode)
            store.set(nil, for: .focusSearch)
            store.set(nil, for: .captureSilent)
            store.set(nil, for: .captureWithNote)

            let forbiddenWhenCleared = defaultSymbols + customSymbols + ["()", "（）"]

            let clearedMenuBar = collectSwiftUITextStrings(for: MenuBarView(appState: appState), language: lang)
            #expect(
                clearedMenuBar.contains(
                    L10n.MenuBar.recentHighlightsEmpty(shortcut: nil, language: lang)
                )
            )
            #expect(!clearedMenuBar.contains("⌘0"))
            #expect(!clearedMenuBar.contains("⌘9"))
            #expect(!clearedMenuBar.contains("⌘,"))
            #expect(!clearedMenuBar.contains("⌘Q"))
            assertNoStringContains(clearedMenuBar, forbidden: forbiddenWhenCleared)

            let clearedMainWindow = collectSwiftUITextStrings(
                for: MainWindowContentView(
                    appState: appState,
                    vm: session.vm,
                    revisionBridge: session.revisionBridge
                ),
                language: lang
            )
            #expect(clearedMainWindow.contains(L10n.MainWindow.toggleViewModeHelp(shortcut: nil, language: lang)))
            assertNoStringContains(clearedMainWindow, forbidden: forbiddenWhenCleared)

            session.vm.isSidebarCollapsed = true
            let clearedCollapsedMainWindow = collectSwiftUITextStrings(
                for: MainWindowContentView(
                    appState: appState,
                    vm: session.vm,
                    revisionBridge: session.revisionBridge
                ),
                language: lang
            )
            #expect(clearedCollapsedMainWindow.contains(L10n.Sidebar.toggleShowHelp(shortcut: nil, language: lang)))
            assertNoStringContains(clearedCollapsedMainWindow, forbidden: forbiddenWhenCleared)
            session.vm.isSidebarCollapsed = false

            let clearedSidebar = collectSwiftUITextStrings(
                for: SidebarView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(clearedSidebar.contains(L10n.Sidebar.toggleHideHelp(shortcut: nil, language: lang)))
            #expect(clearedSidebar.contains(L10n.MenuBar.settings(language: lang)))
            #expect(!clearedSidebar.contains("⌘,"))
            #expect(!clearedSidebar.contains(where: { $0.contains("⌘,") }))
            #expect(!clearedSidebar.contains(where: { $0.contains("⌥⇧H") || $0.contains("⌃⇧H") }))
            assertNoStringContains(clearedSidebar, forbidden: forbiddenWhenCleared)

            let clearedList = collectSwiftUITextStrings(
                for: HighlightListView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(!clearedList.contains(where: { $0.contains("⌘1") || $0.contains("⌥⌘1") }))
            #expect(
                clearedList.contains(
                    L10n.HighlightList.emptyDescription(
                        quickSaveShortcut: nil,
                        captureWithNoteShortcut: nil,
                        language: lang
                    )
                )
            )
            #expect(!clearedList.contains(where: { $0.contains(L10n.Settings.quickSaveLabel(language: lang)) }))
            #expect(!clearedList.contains(where: { $0.contains(L10n.Settings.captureWithNoteLabel(language: lang)) }))
            assertNoStringContains(clearedList, forbidden: forbiddenWhenCleared)

            let clearedBoard = collectSwiftUITextStrings(
                for: BoardGridView(vm: session.vm, shortcutStore: store),
                language: lang
            )
            #expect(
                clearedBoard.contains(
                    L10n.HighlightList.emptyDescription(
                        quickSaveShortcut: nil,
                        captureWithNoteShortcut: nil,
                        language: lang
                    )
                )
            )
            #expect(clearedBoard.contains(L10n.Board.returnToListButton(shortcut: nil, language: lang)))
            assertNoStringContains(clearedBoard, forbidden: forbiddenWhenCleared)
        }
    }

    // MARK: - Helpers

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

    private func makeSimulatedMainMenu(
        openMainWindowTitle: String,
        toggleSidebarTitle: String,
        toggleBoardModeTitle: String,
        focusSearchTitle: String
    ) -> NSMenu {
        let mainMenu = NSMenu(title: "MainMenu")

        let appMenuItem = NSMenuItem()
        let appSubmenu = NSMenu(title: "JustHighlights")
        let quitItem = NSMenuItem(title: "Quit JustHighlights", action: nil, keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = [.command]
        appSubmenu.addItem(quitItem)
        appMenuItem.submenu = appSubmenu
        mainMenu.addItem(appMenuItem)

        let fileMenuItem = NSMenuItem()
        let fileSubmenu = NSMenu(title: "File")
        let closeItem = NSMenuItem(title: "Close", action: nil, keyEquivalent: "w")
        closeItem.keyEquivalentModifierMask = [.command]
        fileSubmenu.addItem(closeItem)
        fileMenuItem.submenu = fileSubmenu
        mainMenu.addItem(fileMenuItem)

        let editMenuItem = NSMenuItem()
        let editSubmenu = NSMenu(title: "Edit")
        let searchItem = NSMenuItem(title: focusSearchTitle, action: nil, keyEquivalent: "f")
        searchItem.keyEquivalentModifierMask = [.command]
        editSubmenu.addItem(searchItem)
        editMenuItem.submenu = editSubmenu
        mainMenu.addItem(editMenuItem)

        let viewMenuItem = NSMenuItem()
        let viewSubmenu = NSMenu(title: "View")
        let sidebarItem = NSMenuItem(title: toggleSidebarTitle, action: nil, keyEquivalent: "1")
        sidebarItem.keyEquivalentModifierMask = [.command]
        let boardItem = NSMenuItem(title: toggleBoardModeTitle, action: nil, keyEquivalent: "2")
        boardItem.keyEquivalentModifierMask = [.command]
        viewSubmenu.addItem(sidebarItem)
        viewSubmenu.addItem(boardItem)
        viewMenuItem.submenu = viewSubmenu
        mainMenu.addItem(viewMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowSubmenu = NSMenu(title: "Window")
        let openWindowItem = NSMenuItem(title: openMainWindowTitle, action: nil, keyEquivalent: "0")
        openWindowItem.keyEquivalentModifierMask = [.command]
        windowSubmenu.addItem(openWindowItem)
        windowMenuItem.submenu = windowSubmenu
        mainMenu.addItem(windowMenuItem)

        return mainMenu
    }

    private func makeAppState(
        shortcutStore: AppShortcutStore
    ) throws -> (AppState, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let suiteName = "justhighlights.tests.dynamic-window-shortcuts.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(
            defaults: defaults,
            systemPreferredLanguagesProvider: { ["en-US"] },
            launchPreferredLanguages: ["en-US"]
        )
        let stubAX = DynamicShortcutsStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: DynamicShortcutsStubFrontmostAppProvider(),
            textExtractor: DynamicShortcutsStubTextExtractor(),
            sourceResolver: DynamicShortcutsStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/dynamic-window-shortcuts-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: DynamicShortcutsStubHotkeyService(),
            shortcutStore: shortcutStore
        )
        return (appState, { defaults.removePersistentDomain(forName: suiteName) })
    }

    private func makeHostedKeyableWindow<Content: View>(
        rootView: Content,
        size: NSSize
    ) -> NSWindow {
        _ = NSApplication.shared
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sceneBridgingOptions = .all
        let window = KeyableTestWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .resizable],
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
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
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

        if let forEach = value as? any DynamicShortcutsForEachInspectable {
            forEach.inspectDynamicShortcutElements { elementView in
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
            if child.label == "action"
                || child.label == "onDismiss"
                || child.label == "onSave"
                || child.label == "onRemove"
                || child.label == "onSelect"
                || child.label == "onTap"
                || child.label == "onCancel"
                || child.label == "onConfirm" {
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

@MainActor
private final class KeyableTestWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
private final class SheetStubTestWindow: NSWindow {
    private let stubbedAttachedSheet: NSWindow?

    init(stubbedAttachedSheet: NSWindow?) {
        self.stubbedAttachedSheet = stubbedAttachedSheet
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 600),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
    }

    override var attachedSheet: NSWindow? {
        stubbedAttachedSheet
    }
}

private protocol DynamicShortcutsForEachInspectable {
    @MainActor func inspectDynamicShortcutElements(into visitor: (Any) -> Void)
}

extension ForEach: DynamicShortcutsForEachInspectable {
    @MainActor func inspectDynamicShortcutElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}

private struct DynamicShortcutsStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct DynamicShortcutsStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct DynamicShortcutsStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct DynamicShortcutsStubSourceResolver: SourceResolving, Sendable {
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

private struct DynamicShortcutsStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
