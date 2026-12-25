import AppKit
import Carbon.HIToolbox
import Foundation
import KeyboardShortcuts
import SwiftUI
import Testing
@testable import CaptureCoordinator

@Suite("AppShortcuts & Conflict Detection", .serialized)
struct AppShortcutsTests {
    private static func makeIsolatedDefaults(prefix: String) throws -> (defaults: UserDefaults, suiteName: String) {
        let suiteName = "com.justhighlights.tests.shortcuts.\(prefix).\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        return (defaults, suiteName)
    }

    @MainActor
    private final class SpyGlobalShortcutBacking: GlobalShortcutBacking {
        enum Call: Equatable {
            case shortcut(AppShortcutAction)
            case setShortcut(ShortcutKeyCombo?, AppShortcutAction)
            case reset(AppShortcutAction)
            case isDefault(AppShortcutAction)
        }

        private var storage: [AppShortcutAction: ShortcutKeyCombo?]
        private(set) var calls: [Call] = []

        init(initial: [AppShortcutAction: ShortcutKeyCombo?]? = nil) {
            var map: [AppShortcutAction: ShortcutKeyCombo?] = [:]
            for action in AppShortcutAction.actions(in: .global) {
                if let initial, initial.keys.contains(action) {
                    map.updateValue(initial[action] ?? nil, forKey: action)
                } else {
                    map.updateValue(action.defaultCombo, forKey: action)
                }
            }
            self.storage = map
        }

        func clearCalls() {
            calls.removeAll()
        }

        func shortcut(for action: AppShortcutAction) -> ShortcutKeyCombo? {
            calls.append(.shortcut(action))
            return storage[action] ?? nil
        }

        func setShortcut(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction) {
            calls.append(.setShortcut(combo, action))
            storage.updateValue(combo, forKey: action)
        }

        func reset(_ action: AppShortcutAction) {
            calls.append(.reset(action))
            storage.updateValue(action.defaultCombo, forKey: action)
        }

        func isDefault(_ action: AppShortcutAction) -> Bool {
            calls.append(.isDefault(action))
            return (storage[action] ?? nil) == action.defaultCombo
        }
    }

    // MARK: - 1. Defaults & Scopes

    @MainActor
    @Test("All 8 actions expose exact scopes, defaults, grouping, and display strings")
    func defaultBindingsAndScopesMatchSpec() {
        #expect(AppShortcutAction.allCases.count == 8)
        #expect(AppShortcutAction.actions(in: .global) == [.captureSilent, .captureWithNote])
        #expect(AppShortcutAction.actions(in: .appWindow) == [.openMainWindow, .toggleSidebar, .toggleBoardMode, .focusSearch])
        #expect(AppShortcutAction.actions(in: .modalPanel) == [.quickSave, .quickSaveAndView])

        for action in AppShortcutAction.allCases {
            #expect(action.id == action.rawValue)
        }

        #expect(AppShortcutAction.captureSilent.scope == .global)
        #expect(AppShortcutAction.captureSilent.defaultCombo == ShortcutKeyCombo(key: .h, modifiers: [.option, .shift]))
        #expect(AppShortcutAction.captureSilent.defaultCombo.displayString == "⌥⇧H")

        #expect(AppShortcutAction.captureWithNote.scope == .global)
        #expect(AppShortcutAction.captureWithNote.defaultCombo == ShortcutKeyCombo(key: .n, modifiers: [.option, .shift]))
        #expect(AppShortcutAction.captureWithNote.defaultCombo.displayString == "⌥⇧N")

        #expect(AppShortcutAction.openMainWindow.scope == .appWindow)
        #expect(AppShortcutAction.openMainWindow.defaultCombo == ShortcutKeyCombo(key: .zero, modifiers: [.command]))
        #expect(AppShortcutAction.openMainWindow.defaultCombo.displayString == "⌘0")

        #expect(AppShortcutAction.toggleSidebar.scope == .appWindow)
        #expect(AppShortcutAction.toggleSidebar.defaultCombo == ShortcutKeyCombo(key: .one, modifiers: [.command]))
        #expect(AppShortcutAction.toggleSidebar.defaultCombo.displayString == "⌘1")

        #expect(AppShortcutAction.toggleBoardMode.scope == .appWindow)
        #expect(AppShortcutAction.toggleBoardMode.defaultCombo == ShortcutKeyCombo(key: .two, modifiers: [.command]))
        #expect(AppShortcutAction.toggleBoardMode.defaultCombo.displayString == "⌘2")

        #expect(AppShortcutAction.focusSearch.scope == .appWindow)
        #expect(AppShortcutAction.focusSearch.defaultCombo == ShortcutKeyCombo(key: .f, modifiers: [.command]))
        #expect(AppShortcutAction.focusSearch.defaultCombo.displayString == "⌘F")

        #expect(AppShortcutAction.quickSave.scope == .modalPanel)
        #expect(AppShortcutAction.quickSave.defaultCombo == ShortcutKeyCombo(key: .return, modifiers: [.command]))
        #expect(AppShortcutAction.quickSave.defaultCombo.displayString == "⌘↩")

        #expect(AppShortcutAction.quickSaveAndView.scope == .modalPanel)
        #expect(AppShortcutAction.quickSaveAndView.defaultCombo == ShortcutKeyCombo(key: .return, modifiers: [.shift, .command]))
        #expect(AppShortcutAction.quickSaveAndView.defaultCombo.displayString == "⇧⌘↩")
    }

    // MARK: - 2. ShortcutKeyCombo Normalization, Codable, Return Equivalence, Validation & SwiftUI

    @MainActor
    @Test("ShortcutKeyCombo normalizes modifiers, round-trips Codable, handles Return/KeypadEnter, validates combos, and maps SwiftUI")
    func shortcutKeyComboNormalizationCodableReturnEquivalenceAndSwiftUI() throws {
        // Modifier normalization strips .capsLock, .numericPad, .function
        let noisyFlags: NSEvent.ModifierFlags = [.command, .shift, .capsLock, .numericPad, .function]
        let cleanCombo = ShortcutKeyCombo(key: .f, modifiers: [.command, .shift])
        let noisyCombo = ShortcutKeyCombo(key: .f, modifiers: noisyFlags)
        #expect(noisyCombo == cleanCombo)
        #expect(noisyCombo.modifiers == [.command, .shift])

        // Raw Carbon modifiers with function bit (1 << 17) also normalize cleanly
        let rawFunctionBit = 1 << 17
        let carbonNoisy = ShortcutKeyCombo(carbonKeyCode: kVK_ANSI_F, carbonModifiers: cmdKey | shiftKey | rawFunctionBit)
        #expect(carbonNoisy == cleanCombo)
        #expect(carbonNoisy.carbonModifiers == (cmdKey | shiftKey))

        // Codable round-trip
        let encoded = try JSONEncoder().encode(cleanCombo)
        let decoded = try JSONDecoder().decode(ShortcutKeyCombo.self, from: encoded)
        #expect(decoded == cleanCombo)

        // Decoding JSON containing extra Carbon modifier bits still normalizes
        let rawJSON = Data("{\"carbonKeyCode\":\(kVK_ANSI_F),\"carbonModifiers\":\(cmdKey | rawFunctionBit)}".utf8)
        let normalizedDecoded = try JSONDecoder().decode(ShortcutKeyCombo.self, from: rawJSON)
        #expect(normalizedDecoded == ShortcutKeyCombo(key: .f, modifiers: [.command]))

        // Return (36) matches both Return (36) and KeypadEnter (76), ignoring capsLock/numericPad/function
        let cmdReturn = ShortcutKeyCombo(key: .return, modifiers: [.command])
        #expect(cmdReturn.matches(keyCode: UInt16(kVK_Return), modifierFlags: [.command]))
        #expect(cmdReturn.matches(keyCode: UInt16(kVK_ANSI_KeypadEnter), modifierFlags: [.command, .numericPad, .capsLock, .function]))
        #expect(!cmdReturn.matches(keyCode: UInt16(kVK_Return), modifierFlags: [.command, .shift]))
        #expect(!cmdReturn.matches(keyCode: UInt16(kVK_ANSI_A), modifierFlags: [.command]))

        // init?(event:) normalizes KeypadEnter (76) -> Return (36) and ignores non-key events
        let keypadEnterEvent = try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [.command, .numericPad, .capsLock],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "\r",
                charactersIgnoringModifiers: "\r",
                isARepeat: false,
                keyCode: UInt16(kVK_ANSI_KeypadEnter)
            )
        )
        let fromKeypadEvent = try #require(ShortcutKeyCombo(event: keypadEnterEvent))
        #expect(fromKeypadEvent == cmdReturn)
        #expect(fromKeypadEvent.carbonKeyCode == kVK_Return)

        let flagsChangedEvent = try #require(
            NSEvent.keyEvent(
                with: .flagsChanged,
                location: .zero,
                modifierFlags: [.command],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: UInt16(kVK_Command)
            )
        )
        #expect(ShortcutKeyCombo(event: flagsChangedEvent) == nil)

        // isValidCustomShortcut boundary cases
        #expect(!ShortcutKeyCombo(key: .a, modifiers: []).isValidCustomShortcut)
        #expect(!ShortcutKeyCombo(key: .a, modifiers: [.shift]).isValidCustomShortcut)
        #expect(!ShortcutKeyCombo(key: .escape, modifiers: []).isValidCustomShortcut)
        #expect(!ShortcutKeyCombo(key: .tab, modifiers: []).isValidCustomShortcut)
        #expect(!ShortcutKeyCombo(key: .delete, modifiers: []).isValidCustomShortcut)
        #expect(!ShortcutKeyCombo(key: .deleteForward, modifiers: []).isValidCustomShortcut)
        #expect(!ShortcutKeyCombo(key: .return, modifiers: []).isValidCustomShortcut)
        #expect(!ShortcutKeyCombo(key: .command, modifiers: [.command]).isValidCustomShortcut)

        #expect(ShortcutKeyCombo(key: .one, modifiers: [.command]).isValidCustomShortcut)
        #expect(ShortcutKeyCombo(key: .h, modifiers: [.option, .shift]).isValidCustomShortcut)
        #expect(ShortcutKeyCombo(key: .k, modifiers: [.control]).isValidCustomShortcut)
        #expect(ShortcutKeyCombo(key: .f5, modifiers: []).isValidCustomShortcut)
        #expect(ShortcutKeyCombo(key: .f12, modifiers: []).isValidCustomShortcut)
        #expect(ShortcutKeyCombo(key: .f20, modifiers: [.shift]).isValidCustomShortcut)

        // SwiftUI keyboardShortcut mapping & supportsSwiftUIBinding
        let cmd1 = ShortcutKeyCombo(key: .one, modifiers: [.command])
        let cmd1SwiftUI = try #require(cmd1.swiftUIKeyboardShortcut)
        #expect(cmd1.supportsSwiftUIBinding)
        #expect(cmd1SwiftUI.key == KeyEquivalent("1"))
        #expect(cmd1SwiftUI.modifiers == .command)

        let cmdF = ShortcutKeyCombo(key: .f, modifiers: [.command])
        let cmdFSwiftUI = try #require(cmdF.swiftUIKeyboardShortcut)
        #expect(cmdFSwiftUI.key == KeyEquivalent("f"))
        #expect(cmdFSwiftUI.modifiers == .command)

        let shiftCmdReturn = ShortcutKeyCombo(key: .return, modifiers: [.shift, .command])
        let shiftCmdReturnSwiftUI = try #require(shiftCmdReturn.swiftUIKeyboardShortcut)
        #expect(shiftCmdReturnSwiftUI.key == .return)
        #expect(shiftCmdReturnSwiftUI.modifiers == [.shift, .command])

        let cmdUpArrow = ShortcutKeyCombo(key: .upArrow, modifiers: [.command])
        let cmdUpSwiftUI = try #require(cmdUpArrow.swiftUIKeyboardShortcut)
        #expect(cmdUpSwiftUI.key == .upArrow)
        #expect(cmdUpSwiftUI.modifiers == .command)

        let bareF5 = ShortcutKeyCombo(key: .f5, modifiers: [])
        let f5SwiftUI = try #require(bareF5.swiftUIKeyboardShortcut)
        #expect(f5SwiftUI.modifiers == [])
        #expect(bareF5.supportsSwiftUIBinding)

        // Non-mappable keypad keys return nil for SwiftUI binding
        let keypad0 = ShortcutKeyCombo(key: .keypad0, modifiers: [.command])
        #expect(keypad0.swiftUIKeyboardShortcut == nil)
        #expect(!keypad0.supportsSwiftUIBinding)

        let keypadPlus = ShortcutKeyCombo(key: .keypadPlus, modifiers: [.command])
        #expect(keypadPlus.swiftUIKeyboardShortcut == nil)
        #expect(!keypadPlus.supportsSwiftUIBinding)

        // SwiftUI KeyboardShortcut uses .custom localization
        #expect(cmd1SwiftUI == SwiftUI.KeyboardShortcut("1", modifiers: .command, localization: .custom))

        // Out-of-range carbonKeyCodes never trap and are rejected cleanly
        let negativeKey = ShortcutKeyCombo(carbonKeyCode: -1, carbonModifiers: cmdKey)
        #expect(!negativeKey.isValidCustomShortcut)
        #expect(negativeKey.displayString == "")
        #expect(negativeKey.swiftUIKeyboardShortcut == nil)
        #expect(!negativeKey.supportsSwiftUIBinding)

        let hugeKey = ShortcutKeyCombo(carbonKeyCode: 99_999, carbonModifiers: cmdKey)
        #expect(!hugeKey.isValidCustomShortcut)
        #expect(hugeKey.displayString == "")
        #expect(hugeKey.swiftUIKeyboardShortcut == nil)
        #expect(!hugeKey.supportsSwiftUIBinding)

        let negativeJSON = Data("{\"carbonKeyCode\":-1,\"carbonModifiers\":\(cmdKey)}".utf8)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(ShortcutKeyCombo.self, from: negativeJSON)
        }
        let hugeJSON = Data("{\"carbonKeyCode\":99999,\"carbonModifiers\":\(cmdKey)}".utf8)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(ShortcutKeyCombo.self, from: hugeJSON)
        }
    }

    // MARK: - 3. Store Scope Isolation & Three-State Persistence

    @MainActor
    @Test("AppShortcutStore isolates non-global shortcuts from GlobalShortcutBacking and persists three states")
    func storeIsolatesNonGlobalShortcutsFromGlobalBackingAndPersistsThreeStates() throws {
        let (defaults, suiteName) = try Self.makeIsolatedDefaults(prefix: "store.isolation")
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let spy = SpyGlobalShortcutBacking()
        let emptyDetector = ShortcutConflictDetector(
            systemShortcutsProvider: { [] },
            mainMenuEntriesProvider: { [] }
        )

        let store = AppShortcutStore(
            defaults: defaults,
            globalBacking: spy,
            conflictDetector: emptyDetector
        )

        // Initial load should only query global actions on backing
        #expect(spy.calls == [.shortcut(.captureSilent), .shortcut(.captureWithNote)])
        #expect(!store.hasCustomOrDisabledBindings)
        spy.clearCalls()

        // Mutating, disabling, and resetting ALL 6 non-global actions must make 0 calls to GlobalShortcutBacking
        let nonGlobalActions = AppShortcutAction.actions(in: .appWindow) + AppShortcutAction.actions(in: .modalPanel)
        #expect(nonGlobalActions.count == 6)

        for action in nonGlobalActions {
            let custom = ShortcutKeyCombo(key: .k, modifiers: [.command, .option])
            store.set(custom, for: action)
            #expect(store.combo(for: action) == custom)
            #expect(store.hasCustomOrDisabledBindings)

            store.set(nil, for: action)
            #expect(store.combo(for: action) == nil)
            #expect(store.displayString(for: action) == nil)
            #expect(store.swiftUIShortcut(for: action) == nil)
            #expect(store.hasCustomOrDisabledBindings)

            store.reset(action)
            #expect(store.combo(for: action) == action.defaultCombo)
        }
        #expect(spy.calls.isEmpty)
        #expect(!store.hasCustomOrDisabledBindings)

        // Editing, disabling, and resetting global actions forwards to GlobalShortcutBacking
        let customGlobal = ShortcutKeyCombo(key: .j, modifiers: [.option, .shift])
        store.set(customGlobal, for: .captureSilent)
        #expect(store.combo(for: .captureSilent) == customGlobal)
        #expect(store.hasCustomOrDisabledBindings)

        store.set(nil, for: .captureWithNote)
        #expect(store.combo(for: .captureWithNote) == nil)

        store.reset(.captureSilent)
        store.reset(.captureWithNote)
        #expect(store.combo(for: .captureSilent) == AppShortcutAction.captureSilent.defaultCombo)
        #expect(store.combo(for: .captureWithNote) == AppShortcutAction.captureWithNote.defaultCombo)
        #expect(!store.hasCustomOrDisabledBindings)

        #expect(spy.calls.contains(.setShortcut(customGlobal, .captureSilent)))
        #expect(spy.calls.contains(.setShortcut(nil, .captureWithNote)))
        #expect(spy.calls.contains(.reset(.captureSilent)))
        #expect(spy.calls.contains(.reset(.captureWithNote)))

        // Three-state persistence: disabled sentinel survives reload (does NOT revert to ⌘1)
        store.set(nil, for: .toggleSidebar)
        #expect(defaults.string(forKey: "justhighlights.shortcuts.toggleSidebar") == "disabled")

        let customBoard = ShortcutKeyCombo(key: .b, modifiers: [.command, .shift])
        store.set(customBoard, for: .toggleBoardMode)

        // Corrupt data under focusSearch falls back gracefully to ⌘F
        defaults.set(Data("not-valid-json".utf8), forKey: "justhighlights.shortcuts.focusSearch")
        // Corrupt string under openMainWindow also falls back gracefully to ⌘0
        defaults.set("corrupt-string", forKey: "justhighlights.shortcuts.openMainWindow")
        // UTF-8 JSON string encoding under quickSave decodes cleanly
        let customQuickSave = ShortcutKeyCombo(key: .s, modifiers: [.command, .option])
        let customQuickSaveJSONString = try #require(String(data: try JSONEncoder().encode(customQuickSave), encoding: .utf8))
        defaults.set(customQuickSaveJSONString, forKey: "justhighlights.shortcuts.quickSave")

        let reloaded = AppShortcutStore(
            defaults: defaults,
            globalBacking: spy,
            conflictDetector: emptyDetector
        )
        #expect(reloaded.combo(for: .toggleSidebar) == nil)
        #expect(reloaded.combo(for: .toggleBoardMode) == customBoard)
        #expect(reloaded.combo(for: .focusSearch) == AppShortcutAction.focusSearch.defaultCombo)
        #expect(reloaded.combo(for: .openMainWindow) == AppShortcutAction.openMainWindow.defaultCombo)
        #expect(reloaded.combo(for: .quickSave) == customQuickSave)
        #expect(reloaded.hasCustomOrDisabledBindings)

        // Persisted out-of-range keyCodes and invalid non-global combos fall back safely to defaultCombo
        let (corruptDefaults, corruptSuiteName) = try Self.makeIsolatedDefaults(prefix: "store.corrupt")
        defer { corruptDefaults.removePersistentDomain(forName: corruptSuiteName) }

        corruptDefaults.set(
            Data("{\"carbonKeyCode\":-1,\"carbonModifiers\":\(cmdKey)}".utf8),
            forKey: "justhighlights.shortcuts.openMainWindow"
        )
        corruptDefaults.set(
            "{\"carbonKeyCode\":99999,\"carbonModifiers\":\(cmdKey)}",
            forKey: "justhighlights.shortcuts.toggleSidebar"
        )
        corruptDefaults.set(
            try JSONEncoder().encode(ShortcutKeyCombo(key: .a, modifiers: [])),
            forKey: "justhighlights.shortcuts.toggleBoardMode"
        )
        corruptDefaults.set(
            try JSONEncoder().encode(ShortcutKeyCombo(key: .keypad0, modifiers: [.command])),
            forKey: "justhighlights.shortcuts.focusSearch"
        )

        let hardenedStore = AppShortcutStore(
            defaults: corruptDefaults,
            globalBacking: InMemoryGlobalShortcutBacking(),
            conflictDetector: emptyDetector
        )
        #expect(hardenedStore.combo(for: .openMainWindow) == AppShortcutAction.openMainWindow.defaultCombo)
        #expect(hardenedStore.combo(for: .toggleSidebar) == AppShortcutAction.toggleSidebar.defaultCombo)
        #expect(hardenedStore.combo(for: .toggleBoardMode) == AppShortcutAction.toggleBoardMode.defaultCombo)
        #expect(hardenedStore.combo(for: .focusSearch) == AppShortcutAction.focusSearch.defaultCombo)
        #expect(!hardenedStore.hasCustomOrDisabledBindings)

        // resetAll restores all 8 actions to default and clears hasCustomOrDisabledBindings
        reloaded.set(customGlobal, for: .captureSilent)
        reloaded.resetAll()
        for action in AppShortcutAction.allCases {
            #expect(reloaded.combo(for: action) == action.defaultCombo)
        }
        #expect(!reloaded.hasCustomOrDisabledBindings)

        // Ephemeral default store starts clean and isolated
        let ephemeral = AppShortcutStore.makeEphemeralDefault()
        for action in AppShortcutAction.allCases {
            #expect(ephemeral.combo(for: action) == action.defaultCombo)
        }
        #expect(!ephemeral.hasCustomOrDisabledBindings)
    }

    // MARK: - 4. Conflict Detection Rules

    @MainActor
    @Test("ShortcutConflictDetector enforces internal, reserved menu, system, F12, and scope-specific validation rules")
    func conflictDetectorEnforcesInternalReservedMenuAndSystemRules() throws {
        let cmdSpace = ShortcutKeyCombo(key: .space, modifiers: [.command])
        let bareF12 = ShortcutKeyCombo(key: .f12, modifiers: [])
        let cmdQ = ShortcutKeyCombo(key: .q, modifiers: [.command])
        let cmdComma = ShortcutKeyCombo(key: .comma, modifiers: [.command])
        let cmd1 = ShortcutKeyCombo(key: .one, modifiers: [.command])
        let cmd2 = ShortcutKeyCombo(key: .two, modifiers: [.command])

        let detector = ShortcutConflictDetector(
            systemShortcutsProvider: { [cmdSpace, bareF12] },
            mainMenuEntriesProvider: {
                [
                    MainMenuShortcutEntry(title: "Quit JustHighlights", combo: cmdQ, managedAction: nil),
                    MainMenuShortcutEntry(title: "Settings…", combo: cmdComma, managedAction: nil),
                    MainMenuShortcutEntry(title: "Toggle Sidebar", combo: cmd1, managedAction: .toggleSidebar),
                    MainMenuShortcutEntry(title: "Toggle Board Mode", combo: cmd2, managedAction: .toggleBoardMode)
                ]
            }
        )

        let (defaults, suiteName) = try Self.makeIsolatedDefaults(prefix: "conflicts")
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppShortcutStore(
            defaults: defaults,
            globalBacking: InMemoryGlobalShortcutBacking(),
            conflictDetector: detector
        )

        // ⌘2 while editing .toggleSidebar -> blocked by .appShortcut(.toggleBoardMode)
        #expect(store.validate(cmd2, for: .toggleSidebar) == .blocked(.appShortcut(.toggleBoardMode)))

        // Re-recording ⌘1 while editing .toggleSidebar -> .valid (self-managed menu excluded)
        #expect(store.validate(cmd1, for: .toggleSidebar) == .valid)

        // ⌘Q and ⌘, -> blocked by .reservedMenuItem
        #expect(store.validate(cmdQ, for: .toggleSidebar) == .blocked(.reservedMenuItem(title: "Quit JustHighlights")))
        #expect(store.validate(cmdComma, for: .captureSilent) == .blocked(.reservedMenuItem(title: "Settings…")))

        // ⌘Space -> .systemWarning
        #expect(store.validate(cmdSpace, for: .toggleSidebar) == .systemWarning)

        // Bare F12 -> .valid (explicitly excluded from system conflict warnings)
        #expect(store.validate(bareF12, for: .toggleSidebar) == .valid)
        #expect(store.validate(bareF12, for: .captureSilent) == .valid)

        // Invalid bare letter -> .invalidCombination
        let bareA = ShortcutKeyCombo(key: .a, modifiers: [])
        #expect(store.validate(bareA, for: .toggleSidebar) == .invalidCombination)
        #expect(store.validate(bareA, for: .captureSilent) == .invalidCombination)

        // Non-SwiftUI keypad key -> .invalidCombination for .appWindow / .modalPanel, .valid for .global
        let cmdKeypad0 = ShortcutKeyCombo(key: .keypad0, modifiers: [.command])
        #expect(store.validate(cmdKeypad0, for: .toggleSidebar) == .invalidCombination)
        #expect(store.validate(cmdKeypad0, for: .quickSave) == .invalidCombination)
        #expect(store.validate(cmdKeypad0, for: .captureSilent) == .valid)

        // scanConflicts & store.conflicts lifecycle
        #expect(store.conflicts.isEmpty)

        // Force-setting ⌘Space (user confirmed system warning) surfaces .systemShortcut conflict
        store.set(cmdSpace, for: .focusSearch)
        #expect(store.conflicts[.focusSearch] == [.systemShortcut])

        // Resolving by resetting clears store.conflicts
        store.reset(.focusSearch)
        #expect(store.conflicts[.focusSearch] == nil)
        #expect(store.conflicts.isEmpty)

        // Direct scanConflicts detects internal collisions too, and ignores disabled (nil) bindings
        var collidingBindings = store.bindings
        collidingBindings.updateValue(cmd1, forKey: .toggleBoardMode)
        collidingBindings.updateValue(nil, forKey: .focusSearch)
        collidingBindings.updateValue(nil, forKey: .openMainWindow)
        let scanned = detector.scanConflicts(for: collidingBindings)
        #expect(scanned[.toggleSidebar]?.contains(.appShortcut(.toggleBoardMode)) == true)
        #expect(scanned[.toggleBoardMode]?.contains(.appShortcut(.toggleSidebar)) == true)
        #expect(scanned[.focusSearch] == nil)
        #expect(scanned[.openMainWindow] == nil)

        // registerManagedMenuTitles + mainMenuEntries(in:) + hidden submenu skipping + static fallback merging
        defer { ShortcutConflictDetector.registerManagedMenuTitles([:]) }
        ShortcutConflictDetector.registerManagedMenuTitles([
            .toggleSidebar: "Toggle Sidebar"
        ])

        let rootMenu = NSMenu(title: "Main")
        let appSubmenuItem = NSMenuItem(title: "App", action: nil, keyEquivalent: "")
        let appSubmenu = NSMenu(title: "App")
        let quitItem = NSMenuItem(title: "退出 JustHighlights", action: nil, keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = [.command]
        let sidebarItem = NSMenuItem(title: "Toggle Sidebar", action: nil, keyEquivalent: "1")
        sidebarItem.keyEquivalentModifierMask = [.command]
        let redoItem = NSMenuItem(title: "Redo", action: nil, keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command]
        appSubmenu.addItem(quitItem)
        appSubmenu.addItem(sidebarItem)
        appSubmenu.addItem(redoItem)
        appSubmenuItem.submenu = appSubmenu
        rootMenu.addItem(appSubmenuItem)

        // Hidden parent submenu must be skipped completely (including its non-hidden children)
        let hiddenParentItem = NSMenuItem(title: "Hidden Debug", action: nil, keyEquivalent: "")
        hiddenParentItem.isHidden = true
        let hiddenSubmenu = NSMenu(title: "Hidden Debug")
        let hiddenChildItem = NSMenuItem(title: "Secret Action", action: nil, keyEquivalent: "k")
        hiddenChildItem.keyEquivalentModifierMask = [.command]
        hiddenSubmenu.addItem(hiddenChildItem)
        hiddenParentItem.submenu = hiddenSubmenu
        rootMenu.addItem(hiddenParentItem)

        let entries = ShortcutConflictDetector.mainMenuEntries(in: rootMenu)
        #expect(entries.contains(MainMenuShortcutEntry(title: "退出 JustHighlights", combo: cmdQ, managedAction: nil)))
        #expect(entries.contains(MainMenuShortcutEntry(title: "Toggle Sidebar", combo: cmd1, managedAction: .toggleSidebar)))
        #expect(entries.contains(MainMenuShortcutEntry(
            title: "Redo",
            combo: ShortcutKeyCombo(key: .z, modifiers: [.command, .shift]),
            managedAction: nil
        )))
        #expect(!entries.contains { $0.title == "Secret Action" })

        // Static fallback reserved menu entries when menu is nil
        if NSApp?.mainMenu == nil {
            #expect(ShortcutConflictDetector.liveMainMenuEntries() == ShortcutConflictDetector.fallbackReservedMenuEntries)
        }
        let nilMenuEntries = ShortcutConflictDetector.mergedMainMenuEntries(from: nil)
        let nilMenuDetector = ShortcutConflictDetector(
            systemShortcutsProvider: { [] },
            mainMenuEntriesProvider: { nilMenuEntries }
        )
        let standardReservedCombos: [ShortcutKeyCombo] = [
            ShortcutKeyCombo(key: .q, modifiers: [.command]),
            ShortcutKeyCombo(key: .comma, modifiers: [.command]),
            ShortcutKeyCombo(key: .w, modifiers: [.command]),
            ShortcutKeyCombo(key: .h, modifiers: [.command]),
            ShortcutKeyCombo(key: .h, modifiers: [.option, .command]),
            ShortcutKeyCombo(key: .m, modifiers: [.command]),
            ShortcutKeyCombo(key: .z, modifiers: [.command]),
            ShortcutKeyCombo(key: .z, modifiers: [.shift, .command]),
            ShortcutKeyCombo(key: .x, modifiers: [.command]),
            ShortcutKeyCombo(key: .c, modifiers: [.command]),
            ShortcutKeyCombo(key: .v, modifiers: [.command]),
            ShortcutKeyCombo(key: .a, modifiers: [.command])
        ]
        for reserved in standardReservedCombos {
            let validation = nilMenuDetector.validate(reserved, for: .toggleSidebar, currentBindings: store.bindings)
            if case .blocked(.reservedMenuItem) = validation {
                // expected
            } else {
                Issue.record("Expected \(reserved.displayString) to be blocked by static fallback reserved menu, got \(validation)")
            }
        }

        // Merging live menu with static fallback keeps live localized title for ⌘Q and supplements missing entries like ⌥⌘H
        let mergedEntries = ShortcutConflictDetector.mergedMainMenuEntries(from: rootMenu)
        let mergedQuitEntries = mergedEntries.filter { $0.combo == cmdQ }
        #expect(mergedQuitEntries.count == 1)
        #expect(mergedQuitEntries.first?.title == "退出 JustHighlights")
        let optCmdH = ShortcutKeyCombo(key: .h, modifiers: [.option, .command])
        #expect(mergedEntries.contains { $0.combo == optCmdH && $0.managedAction == nil })
    }
}
