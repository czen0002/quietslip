import AppKit
import CaptureEngine
import Carbon.HIToolbox
import Combine
import Foundation
import KeyboardShortcuts
import SwiftUI

public enum AppShortcutScope: String, Codable, Sendable, CaseIterable {
    case global
    case appWindow
    case modalPanel
}

public enum AppShortcutAction: String, CaseIterable, Identifiable, Hashable, Sendable {
    case captureSilent
    case captureWithNote
    case openMainWindow
    case toggleSidebar
    case toggleBoardMode
    case focusSearch
    case quickSave
    case quickSaveAndView

    public var id: String { rawValue }

    public var scope: AppShortcutScope {
        switch self {
        case .captureSilent, .captureWithNote:
            return .global
        case .openMainWindow, .toggleSidebar, .toggleBoardMode, .focusSearch:
            return .appWindow
        case .quickSave, .quickSaveAndView:
            return .modalPanel
        }
    }

    public var defaultCombo: ShortcutKeyCombo {
        switch self {
        case .captureSilent:
            return ShortcutKeyCombo(key: .h, modifiers: [.option, .shift])
        case .captureWithNote:
            return ShortcutKeyCombo(key: .n, modifiers: [.option, .shift])
        case .openMainWindow:
            return ShortcutKeyCombo(key: .zero, modifiers: [.command])
        case .toggleSidebar:
            return ShortcutKeyCombo(key: .one, modifiers: [.command])
        case .toggleBoardMode:
            return ShortcutKeyCombo(key: .two, modifiers: [.command])
        case .focusSearch:
            return ShortcutKeyCombo(key: .f, modifiers: [.command])
        case .quickSave:
            return ShortcutKeyCombo(key: .return, modifiers: [.command])
        case .quickSaveAndView:
            return ShortcutKeyCombo(key: .return, modifiers: [.shift, .command])
        }
    }

    public static func actions(in scope: AppShortcutScope) -> [AppShortcutAction] {
        allCases.filter { $0.scope == scope }
    }
}

public struct ShortcutKeyCombo: Hashable, Codable, Sendable {
    public let carbonKeyCode: Int
    public let carbonModifiers: Int

    private static let allowedModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
    private static let validCarbonKeyCodeRange = 0...127

    private static let modifierOnlyKeyCodes: Set<Int> = [
        kVK_CapsLock,
        kVK_Shift,
        kVK_RightShift,
        kVK_Control,
        kVK_RightControl,
        kVK_Option,
        kVK_RightOption,
        kVK_Command,
        kVK_RightCommand,
        kVK_Function
    ]

    private static let functionKeyCodes: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5,
        kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15,
        kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ]

    private static let nonSwiftUIKeypadKeyCodes: Set<Int> = [
        kVK_ANSI_Keypad0,
        kVK_ANSI_Keypad1,
        kVK_ANSI_Keypad2,
        kVK_ANSI_Keypad3,
        kVK_ANSI_Keypad4,
        kVK_ANSI_Keypad5,
        kVK_ANSI_Keypad6,
        kVK_ANSI_Keypad7,
        kVK_ANSI_Keypad8,
        kVK_ANSI_Keypad9,
        kVK_ANSI_KeypadClear,
        kVK_ANSI_KeypadDecimal,
        kVK_ANSI_KeypadDivide,
        kVK_ANSI_KeypadEnter,
        kVK_ANSI_KeypadEquals,
        kVK_ANSI_KeypadMinus,
        kVK_ANSI_KeypadMultiply,
        kVK_ANSI_KeypadPlus
    ]

    private enum CodingKeys: String, CodingKey {
        case carbonKeyCode
        case carbonModifiers
    }

    public init(carbonKeyCode: Int, carbonModifiers: Int) {
        self.carbonKeyCode = carbonKeyCode
        self.carbonModifiers = Self.normalizeCarbonModifiers(carbonModifiers)
    }

    public init(key: KeyboardShortcuts.Key, modifiers: NSEvent.ModifierFlags) {
        self.init(
            carbonKeyCode: key.rawValue,
            carbonModifiers: Self.carbonModifiers(from: modifiers)
        )
    }

    public init(shortcut: KeyboardShortcuts.Shortcut) {
        self.init(
            carbonKeyCode: shortcut.carbonKeyCode,
            carbonModifiers: shortcut.carbonModifiers
        )
    }

    public init?(event: NSEvent) {
        guard event.type == .keyDown || event.type == .keyUp else {
            return nil
        }

        let rawKeyCode = Int(event.keyCode)
        guard !Self.modifierOnlyKeyCodes.contains(rawKeyCode) else {
            return nil
        }

        let normalizedKeyCode = rawKeyCode == kVK_ANSI_KeypadEnter ? kVK_Return : rawKeyCode
        self.init(
            carbonKeyCode: normalizedKeyCode,
            carbonModifiers: Self.carbonModifiers(from: event.modifierFlags)
        )
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let keyCode = try container.decode(Int.self, forKey: .carbonKeyCode)
        guard Self.validCarbonKeyCodeRange.contains(keyCode) else {
            throw DecodingError.dataCorruptedError(
                forKey: .carbonKeyCode,
                in: container,
                debugDescription: "carbonKeyCode \(keyCode) is outside valid macOS virtual key code range \(Self.validCarbonKeyCodeRange)"
            )
        }
        let modifiers = try container.decode(Int.self, forKey: .carbonModifiers)
        self.init(carbonKeyCode: keyCode, carbonModifiers: modifiers)
    }

    public var modifiers: NSEvent.ModifierFlags {
        Self.modifierFlags(from: carbonModifiers)
    }

    public var keyboardShortcutValue: KeyboardShortcuts.Shortcut {
        KeyboardShortcuts.Shortcut(carbonKeyCode: carbonKeyCode, carbonModifiers: carbonModifiers)
    }

    public var isValidCustomShortcut: Bool {
        guard Self.validCarbonKeyCodeRange.contains(carbonKeyCode),
              !Self.modifierOnlyKeyCodes.contains(carbonKeyCode) else {
            return false
        }

        if Self.functionKeyCodes.contains(carbonKeyCode) {
            return true
        }

        let requiredAny: NSEvent.ModifierFlags = [.command, .option, .control]
        return !modifiers.isDisjoint(with: requiredAny)
    }

    @MainActor
    public var displayString: String {
        guard Self.validCarbonKeyCodeRange.contains(carbonKeyCode) else {
            return ""
        }
        return keyboardShortcutValue.description
    }

    @MainActor
    public var swiftUIKeyboardShortcut: SwiftUI.KeyboardShortcut? {
        guard Self.validCarbonKeyCodeRange.contains(carbonKeyCode),
              !Self.modifierOnlyKeyCodes.contains(carbonKeyCode),
              !Self.nonSwiftUIKeypadKeyCodes.contains(carbonKeyCode) else {
            return nil
        }

        guard let keyEquivalent = Self.swiftUIKeyEquivalent(for: carbonKeyCode, shortcut: keyboardShortcutValue) else {
            return nil
        }

        return SwiftUI.KeyboardShortcut(
            keyEquivalent,
            modifiers: swiftUIEventModifiers,
            localization: .custom
        )
    }

    @MainActor
    public var supportsSwiftUIBinding: Bool {
        swiftUIKeyboardShortcut != nil
    }

    public func matches(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags) -> Bool {
        guard Self.carbonModifiers(from: modifierFlags) == carbonModifiers else {
            return false
        }

        let incomingCode = Int(keyCode)
        if carbonKeyCode == kVK_Return {
            return incomingCode == kVK_Return || incomingCode == kVK_ANSI_KeypadEnter
        }
        return incomingCode == carbonKeyCode
    }

    private var swiftUIEventModifiers: SwiftUI.EventModifiers {
        var result: SwiftUI.EventModifiers = []
        let flags = modifiers
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.shift) { result.insert(.shift) }
        return result
    }

    private static func normalizeCarbonModifiers(_ carbonModifiers: Int) -> Int {
        var normalized = 0
        if carbonModifiers & controlKey == controlKey { normalized |= controlKey }
        if carbonModifiers & optionKey == optionKey { normalized |= optionKey }
        if carbonModifiers & shiftKey == shiftKey { normalized |= shiftKey }
        if carbonModifiers & cmdKey == cmdKey { normalized |= cmdKey }
        return normalized
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> Int {
        let filtered = flags.intersection(allowedModifiers)
        var result = 0
        if filtered.contains(.control) { result |= controlKey }
        if filtered.contains(.option) { result |= optionKey }
        if filtered.contains(.shift) { result |= shiftKey }
        if filtered.contains(.command) { result |= cmdKey }
        return result
    }

    private static func modifierFlags(from carbonModifiers: Int) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbonModifiers & controlKey == controlKey { flags.insert(.control) }
        if carbonModifiers & optionKey == optionKey { flags.insert(.option) }
        if carbonModifiers & shiftKey == shiftKey { flags.insert(.shift) }
        if carbonModifiers & cmdKey == cmdKey { flags.insert(.command) }
        return flags
    }

    private static func keyEquivalent(unicodeScalarValue: Int) -> SwiftUI.KeyEquivalent? {
        guard let scalar = UnicodeScalar(unicodeScalarValue) else {
            return nil
        }
        return SwiftUI.KeyEquivalent(Character(scalar))
    }

    @MainActor
    private static func swiftUIKeyEquivalent(
        for carbonKeyCode: Int,
        shortcut: KeyboardShortcuts.Shortcut
    ) -> SwiftUI.KeyEquivalent? {
        switch carbonKeyCode {
        case kVK_Return:
            return .return
        case kVK_Escape:
            return .escape
        case kVK_Delete:
            return .delete
        case kVK_ForwardDelete:
            return .deleteForward
        case kVK_Tab:
            return .tab
        case kVK_Space:
            return .space
        case kVK_Home:
            return .home
        case kVK_End:
            return .end
        case kVK_PageUp:
            return .pageUp
        case kVK_PageDown:
            return .pageDown
        case kVK_UpArrow:
            return .upArrow
        case kVK_DownArrow:
            return .downArrow
        case kVK_LeftArrow:
            return .leftArrow
        case kVK_RightArrow:
            return .rightArrow
        case kVK_Help:
            return keyEquivalent(unicodeScalarValue: NSHelpFunctionKey)
        case kVK_F1:
            return keyEquivalent(unicodeScalarValue: NSF1FunctionKey)
        case kVK_F2:
            return keyEquivalent(unicodeScalarValue: NSF2FunctionKey)
        case kVK_F3:
            return keyEquivalent(unicodeScalarValue: NSF3FunctionKey)
        case kVK_F4:
            return keyEquivalent(unicodeScalarValue: NSF4FunctionKey)
        case kVK_F5:
            return keyEquivalent(unicodeScalarValue: NSF5FunctionKey)
        case kVK_F6:
            return keyEquivalent(unicodeScalarValue: NSF6FunctionKey)
        case kVK_F7:
            return keyEquivalent(unicodeScalarValue: NSF7FunctionKey)
        case kVK_F8:
            return keyEquivalent(unicodeScalarValue: NSF8FunctionKey)
        case kVK_F9:
            return keyEquivalent(unicodeScalarValue: NSF9FunctionKey)
        case kVK_F10:
            return keyEquivalent(unicodeScalarValue: NSF10FunctionKey)
        case kVK_F11:
            return keyEquivalent(unicodeScalarValue: NSF11FunctionKey)
        case kVK_F12:
            return keyEquivalent(unicodeScalarValue: NSF12FunctionKey)
        case kVK_F13:
            return keyEquivalent(unicodeScalarValue: NSF13FunctionKey)
        case kVK_F14:
            return keyEquivalent(unicodeScalarValue: NSF14FunctionKey)
        case kVK_F15:
            return keyEquivalent(unicodeScalarValue: NSF15FunctionKey)
        case kVK_F16:
            return keyEquivalent(unicodeScalarValue: NSF16FunctionKey)
        case kVK_F17:
            return keyEquivalent(unicodeScalarValue: NSF17FunctionKey)
        case kVK_F18:
            return keyEquivalent(unicodeScalarValue: NSF18FunctionKey)
        case kVK_F19:
            return keyEquivalent(unicodeScalarValue: NSF19FunctionKey)
        case kVK_F20:
            return keyEquivalent(unicodeScalarValue: NSF20FunctionKey)
        default:
            guard let equivalent = shortcut.nsMenuItemKeyEquivalent,
                  equivalent.count == 1,
                  let character = equivalent.first else {
                return nil
            }
            return SwiftUI.KeyEquivalent(character)
        }
    }
}

@MainActor
public protocol GlobalShortcutBacking: AnyObject {
    func shortcut(for action: AppShortcutAction) -> ShortcutKeyCombo?
    func setShortcut(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction)
    func reset(_ action: AppShortcutAction)
    func isDefault(_ action: AppShortcutAction) -> Bool
}

@MainActor
public final class LiveGlobalShortcutBacking: GlobalShortcutBacking {
    nonisolated public init() {}

    private func keyboardShortcutName(for action: AppShortcutAction) -> KeyboardShortcuts.Name? {
        switch action {
        case .captureSilent:
            return .captureSilent
        case .captureWithNote:
            return .captureWithNote
        case .openMainWindow, .toggleSidebar, .toggleBoardMode, .focusSearch, .quickSave, .quickSaveAndView:
            assertionFailure("LiveGlobalShortcutBacking must only be used for .global actions, got \(action)")
            return nil
        }
    }

    public func shortcut(for action: AppShortcutAction) -> ShortcutKeyCombo? {
        guard action.scope == .global, let name = keyboardShortcutName(for: action) else {
            return nil
        }
        return KeyboardShortcuts.getShortcut(for: name).map(ShortcutKeyCombo.init(shortcut:))
    }

    public func setShortcut(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction) {
        guard action.scope == .global, let name = keyboardShortcutName(for: action) else {
            return
        }
        KeyboardShortcuts.setShortcut(combo?.keyboardShortcutValue, for: name)
    }

    public func reset(_ action: AppShortcutAction) {
        guard action.scope == .global, let name = keyboardShortcutName(for: action) else {
            return
        }
        KeyboardShortcuts.reset(name)
    }

    public func isDefault(_ action: AppShortcutAction) -> Bool {
        guard action.scope == .global else {
            assertionFailure("LiveGlobalShortcutBacking must only be used for .global actions, got \(action)")
            return true
        }
        return shortcut(for: action) == action.defaultCombo
    }
}

@MainActor
public final class InMemoryGlobalShortcutBacking: GlobalShortcutBacking {
    private var storage: [AppShortcutAction: ShortcutKeyCombo?]

    public init(initialBindings: [AppShortcutAction: ShortcutKeyCombo?]? = nil) {
        var map: [AppShortcutAction: ShortcutKeyCombo?] = [:]
        for action in AppShortcutAction.actions(in: .global) {
            if let initialBindings, initialBindings.keys.contains(action) {
                map.updateValue(initialBindings[action] ?? nil, forKey: action)
            } else {
                map.updateValue(action.defaultCombo, forKey: action)
            }
        }
        self.storage = map
    }

    public func shortcut(for action: AppShortcutAction) -> ShortcutKeyCombo? {
        guard action.scope == .global else {
            assertionFailure("InMemoryGlobalShortcutBacking must only be used for .global actions, got \(action)")
            return nil
        }
        return storage[action] ?? nil
    }

    public func setShortcut(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction) {
        guard action.scope == .global else {
            assertionFailure("InMemoryGlobalShortcutBacking must only be used for .global actions, got \(action)")
            return
        }
        storage.updateValue(combo, forKey: action)
    }

    public func reset(_ action: AppShortcutAction) {
        guard action.scope == .global else {
            assertionFailure("InMemoryGlobalShortcutBacking must only be used for .global actions, got \(action)")
            return
        }
        storage.updateValue(action.defaultCombo, forKey: action)
    }

    public func isDefault(_ action: AppShortcutAction) -> Bool {
        guard action.scope == .global else {
            assertionFailure("InMemoryGlobalShortcutBacking must only be used for .global actions, got \(action)")
            return true
        }
        return shortcut(for: action) == action.defaultCombo
    }
}

public enum ShortcutConflict: Equatable, Sendable {
    case appShortcut(AppShortcutAction)
    case reservedMenuItem(title: String)
    case systemShortcut
}

public enum ShortcutValidationResult: Equatable, Sendable {
    case valid
    case invalidCombination
    case blocked(ShortcutConflict)
    case systemWarning
}

public struct MainMenuShortcutEntry: Equatable, Sendable {
    public let title: String
    public let combo: ShortcutKeyCombo
    public let managedAction: AppShortcutAction?

    public init(title: String, combo: ShortcutKeyCombo, managedAction: AppShortcutAction?) {
        self.title = title
        self.combo = combo
        self.managedAction = managedAction
    }
}

public struct ShortcutConflictDetector: Sendable {
    public typealias SystemShortcutsProvider = @Sendable () -> [ShortcutKeyCombo]
    public typealias MainMenuEntriesProvider = @MainActor @Sendable () -> [MainMenuShortcutEntry]

    private let systemShortcutsProvider: SystemShortcutsProvider
    private let mainMenuEntriesProvider: MainMenuEntriesProvider

    @MainActor
    private static var managedActionByMenuTitle: [String: AppShortcutAction] = [:]

    private static let printableKeys: [KeyboardShortcuts.Key] = [
        .a, .b, .c, .d, .e, .f, .g, .h, .i, .j, .k, .l, .m,
        .n, .o, .p, .q, .r, .s, .t, .u, .v, .w, .x, .y, .z,
        .zero, .one, .two, .three, .four, .five, .six, .seven, .eight, .nine,
        .comma, .period, .slash, .semicolon, .quote,
        .leftBracket, .rightBracket, .backslash, .minus, .equal, .backtick
    ]

    private static let ansiFallbackKeyCodeByCharacter: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D,
        "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H,
        "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L,
        "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P,
        "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T,
        "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
        "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3,
        "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7,
        "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash,
        ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote,
        "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
        "\\": kVK_ANSI_Backslash, "-": kVK_ANSI_Minus,
        "=": kVK_ANSI_Equal, "`": kVK_ANSI_Grave
    ]

    public init(
        systemShortcutsProvider: @escaping SystemShortcutsProvider = { Self.liveSystemShortcuts() },
        mainMenuEntriesProvider: @escaping MainMenuEntriesProvider = { Self.liveMainMenuEntries() }
    ) {
        self.systemShortcutsProvider = systemShortcutsProvider
        self.mainMenuEntriesProvider = mainMenuEntriesProvider
    }

    @MainActor
    public func validate(
        _ candidate: ShortcutKeyCombo,
        for action: AppShortcutAction,
        currentBindings: [AppShortcutAction: ShortcutKeyCombo?]
    ) -> ShortcutValidationResult {
        guard candidate.isValidCustomShortcut else {
            return .invalidCombination
        }

        if action.scope != .global, !candidate.supportsSwiftUIBinding {
            return .invalidCombination
        }

        for other in AppShortcutAction.allCases where other != action {
            if let existing = currentBindings[other] ?? nil, existing == candidate {
                return .blocked(.appShortcut(other))
            }
        }

        for entry in mainMenuEntriesProvider() where entry.combo == candidate {
            if entry.managedAction == action {
                continue
            }
            if entry.managedAction == nil {
                return .blocked(.reservedMenuItem(title: entry.title))
            }
        }

        if !Self.isBareF12(candidate) {
            let systemShortcuts = systemShortcutsProvider().filter { !Self.isBareF12($0) }
            if systemShortcuts.contains(candidate) {
                return .systemWarning
            }
        }

        return .valid
    }

    @MainActor
    public func scanConflicts(
        for currentBindings: [AppShortcutAction: ShortcutKeyCombo?]
    ) -> [AppShortcutAction: [ShortcutConflict]] {
        let menuEntries = mainMenuEntriesProvider()
        let systemShortcuts = Set(systemShortcutsProvider().filter { !Self.isBareF12($0) })

        var result: [AppShortcutAction: [ShortcutConflict]] = [:]

        for action in AppShortcutAction.allCases {
            guard let combo = currentBindings[action] ?? nil else {
                continue
            }

            var conflictsForAction: [ShortcutConflict] = []

            for other in AppShortcutAction.allCases where other != action {
                if let otherCombo = currentBindings[other] ?? nil, otherCombo == combo {
                    conflictsForAction.append(.appShortcut(other))
                }
            }

            for entry in menuEntries where entry.combo == combo && entry.managedAction == nil {
                let reserved = ShortcutConflict.reservedMenuItem(title: entry.title)
                if !conflictsForAction.contains(reserved) {
                    conflictsForAction.append(reserved)
                }
            }

            if !Self.isBareF12(combo), systemShortcuts.contains(combo) {
                conflictsForAction.append(.systemShortcut)
            }

            if !conflictsForAction.isEmpty {
                result[action] = conflictsForAction
            }
        }

        return result
    }

    public static func liveSystemShortcuts() -> [ShortcutKeyCombo] {
        var shortcutsUnmanaged: Unmanaged<CFArray>?
        guard
            CopySymbolicHotKeys(&shortcutsUnmanaged) == noErr,
            let shortcuts = shortcutsUnmanaged?.takeRetainedValue() as? [[String: Any]]
        else {
            return []
        }

        return shortcuts.compactMap { entry in
            guard
                (entry[kHISymbolicHotKeyEnabled] as? Bool) == true,
                let carbonKeyCode = entry[kHISymbolicHotKeyCode] as? Int,
                let carbonModifiers = entry[kHISymbolicHotKeyModifiers] as? Int
            else {
                return nil
            }

            let combo = ShortcutKeyCombo(
                carbonKeyCode: carbonKeyCode,
                carbonModifiers: carbonModifiers
            )
            return isBareF12(combo) ? nil : combo
        }
    }

    public static let fallbackReservedMenuEntries: [MainMenuShortcutEntry] = [
        MainMenuShortcutEntry(title: "Quit", combo: ShortcutKeyCombo(key: .q, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Settings…", combo: ShortcutKeyCombo(key: .comma, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Close", combo: ShortcutKeyCombo(key: .w, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Hide", combo: ShortcutKeyCombo(key: .h, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Hide Others", combo: ShortcutKeyCombo(key: .h, modifiers: [.option, .command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Minimize", combo: ShortcutKeyCombo(key: .m, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Undo", combo: ShortcutKeyCombo(key: .z, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Redo", combo: ShortcutKeyCombo(key: .z, modifiers: [.shift, .command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Cut", combo: ShortcutKeyCombo(key: .x, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Copy", combo: ShortcutKeyCombo(key: .c, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Paste", combo: ShortcutKeyCombo(key: .v, modifiers: [.command]), managedAction: nil),
        MainMenuShortcutEntry(title: "Select All", combo: ShortcutKeyCombo(key: .a, modifiers: [.command]), managedAction: nil)
    ]

    @MainActor
    public static func liveMainMenuEntries() -> [MainMenuShortcutEntry] {
        mergedMainMenuEntries(from: NSApp?.mainMenu)
    }

    @MainActor
    public static func mergedMainMenuEntries(from menu: NSMenu?) -> [MainMenuShortcutEntry] {
        guard let menu else {
            return fallbackReservedMenuEntries
        }
        let scanned = mainMenuEntries(in: menu)
        let scannedCombos = Set(scanned.map(\.combo))
        let missingFallbacks = fallbackReservedMenuEntries.filter { !scannedCombos.contains($0.combo) }
        return scanned + missingFallbacks
    }

    @MainActor
    public static func mainMenuEntries(in menu: NSMenu) -> [MainMenuShortcutEntry] {
        let characterMap = currentKeyEquivalentLookupTable()
        var entries: [MainMenuShortcutEntry] = []
        collectMenuEntries(from: menu, characterMap: characterMap, into: &entries)
        return entries
    }

    @MainActor
    public static func registerManagedMenuTitles(_ titlesByAction: [AppShortcutAction: String]) {
        registerManagedMenuTitles(titlesByAction.mapValues { Set([$0]) })
    }

    @MainActor
    @_disfavoredOverload
    public static func registerManagedMenuTitles(_ titlesByAction: [AppShortcutAction: Set<String>]) {
        var lookup: [String: AppShortcutAction] = [:]
        for (action, titles) in titlesByAction {
            for title in titles where !title.isEmpty {
                lookup[title] = action
            }
        }
        managedActionByMenuTitle = lookup
    }

    private static func isBareF12(_ combo: ShortcutKeyCombo) -> Bool {
        combo.carbonKeyCode == kVK_F12 && combo.carbonModifiers == 0
    }

    @MainActor
    private static func collectMenuEntries(
        from menu: NSMenu,
        characterMap: [String: Int],
        into entries: inout [MainMenuShortcutEntry]
    ) {
        for item in menu.items {
            guard !item.isHidden else {
                continue
            }

            if let combo = shortcutCombo(for: item, characterMap: characterMap) {
                entries.append(
                    MainMenuShortcutEntry(
                        title: item.title,
                        combo: combo,
                        managedAction: managedActionByMenuTitle[item.title]
                    )
                )
            }

            if let submenu = item.submenu {
                collectMenuEntries(from: submenu, characterMap: characterMap, into: &entries)
            }
        }
    }

    @MainActor
    private static func shortcutCombo(
        for item: NSMenuItem,
        characterMap: [String: Int]
    ) -> ShortcutKeyCombo? {
        var keyEquivalent = item.keyEquivalent
        guard !keyEquivalent.isEmpty else {
            return nil
        }

        var modifiers = item.keyEquivalentModifierMask
        let lowercased = keyEquivalent.lowercased()
        if lowercased != keyEquivalent {
            keyEquivalent = lowercased
            modifiers.insert(.shift)
        }

        guard let keyCode = carbonKeyCode(forMenuKeyEquivalent: keyEquivalent, characterMap: characterMap) else {
            return nil
        }

        return ShortcutKeyCombo(key: KeyboardShortcuts.Key(rawValue: keyCode), modifiers: modifiers)
    }

    @MainActor
    private static func currentKeyEquivalentLookupTable() -> [String: Int] {
        var table = ansiFallbackKeyCodeByCharacter
        for key in printableKeys {
            let shortcut = KeyboardShortcuts.Shortcut(key, modifiers: [])
            if let equivalent = shortcut.nsMenuItemKeyEquivalent?.lowercased(), !equivalent.isEmpty {
                table[equivalent] = key.rawValue
            }
        }
        return table
    }

    private static func carbonKeyCode(
        forMenuKeyEquivalent keyEquivalent: String,
        characterMap: [String: Int]
    ) -> Int? {
        if let mapped = characterMap[keyEquivalent] {
            return mapped
        }

        switch keyEquivalent {
        case "\r", "\n", "↩":
            return kVK_Return
        case "\u{1b}", "⎋":
            return kVK_Escape
        case "\u{08}", "\u{7f}", "⌫":
            return kVK_Delete
        case "⌦":
            return kVK_ForwardDelete
        case "\t", "⇥":
            return kVK_Tab
        case " ":
            return kVK_Space
        case "↖":
            return kVK_Home
        case "↘":
            return kVK_End
        case "⇞":
            return kVK_PageUp
        case "⇟":
            return kVK_PageDown
        case "↑":
            return kVK_UpArrow
        case "↓":
            return kVK_DownArrow
        case "←":
            return kVK_LeftArrow
        case "→":
            return kVK_RightArrow
        default:
            break
        }

        guard keyEquivalent.unicodeScalars.count == 1,
              let scalarValue = keyEquivalent.unicodeScalars.first.map({ Int($0.value) }) else {
            return nil
        }

        switch scalarValue {
        case NSDeleteFunctionKey:
            return kVK_ForwardDelete
        case NSHomeFunctionKey:
            return kVK_Home
        case NSEndFunctionKey:
            return kVK_End
        case NSPageUpFunctionKey:
            return kVK_PageUp
        case NSPageDownFunctionKey:
            return kVK_PageDown
        case NSUpArrowFunctionKey:
            return kVK_UpArrow
        case NSDownArrowFunctionKey:
            return kVK_DownArrow
        case NSLeftArrowFunctionKey:
            return kVK_LeftArrow
        case NSRightArrowFunctionKey:
            return kVK_RightArrow
        case NSHelpFunctionKey:
            return kVK_Help
        case NSF1FunctionKey:
            return kVK_F1
        case NSF2FunctionKey:
            return kVK_F2
        case NSF3FunctionKey:
            return kVK_F3
        case NSF4FunctionKey:
            return kVK_F4
        case NSF5FunctionKey:
            return kVK_F5
        case NSF6FunctionKey:
            return kVK_F6
        case NSF7FunctionKey:
            return kVK_F7
        case NSF8FunctionKey:
            return kVK_F8
        case NSF9FunctionKey:
            return kVK_F9
        case NSF10FunctionKey:
            return kVK_F10
        case NSF11FunctionKey:
            return kVK_F11
        case NSF12FunctionKey:
            return kVK_F12
        case NSF13FunctionKey:
            return kVK_F13
        case NSF14FunctionKey:
            return kVK_F14
        case NSF15FunctionKey:
            return kVK_F15
        case NSF16FunctionKey:
            return kVK_F16
        case NSF17FunctionKey:
            return kVK_F17
        case NSF18FunctionKey:
            return kVK_F18
        case NSF19FunctionKey:
            return kVK_F19
        case NSF20FunctionKey:
            return kVK_F20
        default:
            return nil
        }
    }
}

@MainActor
public final class AppShortcutStore: ObservableObject {
    private static let disabledSentinel = "disabled"
    private static let globalShortcutChangedNotification = Notification.Name("KeyboardShortcuts_shortcutByNameDidChange")

    @Published public private(set) var bindings: [AppShortcutAction: ShortcutKeyCombo?]
    @Published public private(set) var conflicts: [AppShortcutAction: [ShortcutConflict]]

    private let defaults: UserDefaults
    private let globalBacking: any GlobalShortcutBacking
    private let conflictDetector: ShortcutConflictDetector
    private let ephemeralSuiteName: String?
    private nonisolated(unsafe) var globalNotificationObserver: NSObjectProtocol?

    public convenience init(
        defaults: UserDefaults = .standard,
        globalBacking: any GlobalShortcutBacking = LiveGlobalShortcutBacking(),
        conflictDetector: ShortcutConflictDetector = ShortcutConflictDetector()
    ) {
        self.init(
            defaults: defaults,
            globalBacking: globalBacking,
            conflictDetector: conflictDetector,
            ephemeralSuiteName: nil
        )
    }

    private init(
        defaults: UserDefaults,
        globalBacking: any GlobalShortcutBacking,
        conflictDetector: ShortcutConflictDetector,
        ephemeralSuiteName: String?
    ) {
        self.defaults = defaults
        self.globalBacking = globalBacking
        self.conflictDetector = conflictDetector
        self.ephemeralSuiteName = ephemeralSuiteName

        var initialBindings: [AppShortcutAction: ShortcutKeyCombo?] = [:]
        for action in AppShortcutAction.allCases {
            let resolved: ShortcutKeyCombo?
            if action.scope == .global {
                resolved = globalBacking.shortcut(for: action)
            } else {
                resolved = Self.loadNonGlobalCombo(for: action, from: defaults)
            }
            initialBindings.updateValue(resolved, forKey: action)
        }

        self.bindings = initialBindings
        self.conflicts = conflictDetector.scanConflicts(for: initialBindings)

        if globalBacking is LiveGlobalShortcutBacking {
            self.globalNotificationObserver = NotificationCenter.default.addObserver(
                forName: Self.globalShortcutChangedNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.syncGlobalBindingsFromBacking()
                }
            }
        }
    }

    deinit {
        if let observer = globalNotificationObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let suiteName = ephemeralSuiteName {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
    }

    public static func makeEphemeralDefault(
        conflictDetector: ShortcutConflictDetector = ShortcutConflictDetector(
            systemShortcutsProvider: { [] },
            mainMenuEntriesProvider: { [] }
        )
    ) -> AppShortcutStore {
        let suiteName = "io.github.czen0002.quietslip.shortcuts.ephemeral.\(UUID().uuidString)"
        let isolatedDefaults = UserDefaults(suiteName: suiteName) ?? UserDefaults()
        return AppShortcutStore(
            defaults: isolatedDefaults,
            globalBacking: InMemoryGlobalShortcutBacking(),
            conflictDetector: conflictDetector,
            ephemeralSuiteName: suiteName
        )
    }

    public func combo(for action: AppShortcutAction) -> ShortcutKeyCombo? {
        bindings[action] ?? nil
    }

    public func displayString(for action: AppShortcutAction) -> String? {
        combo(for: action)?.displayString
    }

    public func swiftUIShortcut(for action: AppShortcutAction) -> SwiftUI.KeyboardShortcut? {
        combo(for: action)?.swiftUIKeyboardShortcut
    }

    public var hasCustomOrDisabledBindings: Bool {
        AppShortcutAction.allCases.contains { combo(for: $0) != $0.defaultCombo }
    }

    public func validate(
        _ candidate: ShortcutKeyCombo,
        for action: AppShortcutAction
    ) -> ShortcutValidationResult {
        conflictDetector.validate(candidate, for: action, currentBindings: bindings)
    }

    public func set(_ combo: ShortcutKeyCombo?, for action: AppShortcutAction) {
        if action.scope == .global {
            globalBacking.setShortcut(combo, for: action)
            let updated = globalBacking.shortcut(for: action)
            bindings.updateValue(updated, forKey: action)
        } else {
            Self.persistNonGlobalCombo(combo, for: action, in: defaults)
            bindings.updateValue(combo, forKey: action)
        }
        refreshConflicts()
    }

    public func reset(_ action: AppShortcutAction) {
        if action.scope == .global {
            globalBacking.reset(action)
            let updated = globalBacking.shortcut(for: action)
            bindings.updateValue(updated, forKey: action)
        } else {
            defaults.removeObject(forKey: Self.defaultsKey(for: action))
            bindings.updateValue(action.defaultCombo, forKey: action)
        }
        refreshConflicts()
    }

    public func resetAll() {
        for action in AppShortcutAction.allCases {
            if action.scope == .global {
                globalBacking.reset(action)
                let updated = globalBacking.shortcut(for: action)
                bindings.updateValue(updated, forKey: action)
            } else {
                defaults.removeObject(forKey: Self.defaultsKey(for: action))
                bindings.updateValue(action.defaultCombo, forKey: action)
            }
        }
        refreshConflicts()
    }

    public func refreshConflicts() {
        conflicts = conflictDetector.scanConflicts(for: bindings)
    }

    private func syncGlobalBindingsFromBacking() {
        var didChange = false
        for action in AppShortcutAction.actions(in: .global) {
            let current = globalBacking.shortcut(for: action)
            let existing = bindings[action] ?? nil
            if current != existing {
                bindings.updateValue(current, forKey: action)
                didChange = true
            }
        }
        if didChange {
            refreshConflicts()
        }
    }

    private static func defaultsKey(for action: AppShortcutAction) -> String {
        "quietslip.shortcuts.\(action.rawValue)"
    }

    private static func loadNonGlobalCombo(
        for action: AppShortcutAction,
        from defaults: UserDefaults
    ) -> ShortcutKeyCombo? {
        let key = defaultsKey(for: action)
        guard let rawObject = defaults.object(forKey: key) else {
            return action.defaultCombo
        }

        if let stringValue = rawObject as? String {
            if stringValue == disabledSentinel {
                return nil
            }
            if let data = stringValue.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(ShortcutKeyCombo.self, from: data),
               decoded.isValidCustomShortcut,
               decoded.supportsSwiftUIBinding {
                return decoded
            }
            return action.defaultCombo
        }

        if let dataValue = rawObject as? Data {
            if let decoded = try? JSONDecoder().decode(ShortcutKeyCombo.self, from: dataValue),
               decoded.isValidCustomShortcut,
               decoded.supportsSwiftUIBinding {
                return decoded
            }
            return action.defaultCombo
        }

        return action.defaultCombo
    }

    private static func persistNonGlobalCombo(
        _ combo: ShortcutKeyCombo?,
        for action: AppShortcutAction,
        in defaults: UserDefaults
    ) {
        let key = defaultsKey(for: action)
        guard let combo else {
            defaults.set(disabledSentinel, forKey: key)
            return
        }

        if combo == action.defaultCombo {
            defaults.removeObject(forKey: key)
            return
        }

        if let encoded = try? JSONEncoder().encode(combo) {
            defaults.set(encoded, forKey: key)
        }
    }
}
