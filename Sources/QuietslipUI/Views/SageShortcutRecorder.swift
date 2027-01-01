import AppKit
import AppLocalization
import CaptureCoordinator
import Carbon.HIToolbox
import Combine
import Foundation
import KeyboardShortcuts
import SwiftUI

// MARK: - AppShortcutAction Localization Helpers

public extension AppShortcutAction {
    func localizedTitle(language: ResolvedLanguage? = nil) -> String {
        switch self {
        case .captureSilent:
            return L10n.Settings.quickSaveLabel(language: language)
        case .captureWithNote:
            return L10n.Settings.captureWithNoteLabel(language: language)
        case .openMainWindow:
            return L10n.Settings.openMainWindowShortcutLabel(language: language)
        case .toggleSidebar:
            return L10n.Settings.toggleSidebarShortcutLabel(language: language)
        case .toggleBoardMode:
            return L10n.Settings.toggleBoardModeShortcutLabel(language: language)
        case .focusSearch:
            return L10n.Settings.focusSearchShortcutLabel(language: language)
        case .quickSave:
            return L10n.Settings.quickSaveNoteShortcutLabel(language: language)
        case .quickSaveAndView:
            return L10n.Settings.quickSaveAndViewShortcutLabel(language: language)
        }
    }

    func localizedDescription(language: ResolvedLanguage? = nil) -> String {
        switch self {
        case .captureSilent:
            return L10n.Onboarding.quickSaveDescription(language: language)
        case .captureWithNote:
            return L10n.Onboarding.captureWithNoteDescription(language: language)
        case .openMainWindow:
            return L10n.Settings.openMainWindowShortcutDescription(language: language)
        case .toggleSidebar:
            return L10n.Settings.toggleSidebarShortcutDescription(language: language)
        case .toggleBoardMode:
            return L10n.Settings.toggleBoardModeShortcutDescription(language: language)
        case .focusSearch:
            return L10n.Settings.focusSearchShortcutDescription(language: language)
        case .quickSave:
            return L10n.Settings.quickSaveNoteShortcutDescription(language: language)
        case .quickSaveAndView:
            return L10n.Settings.quickSaveAndViewShortcutDescription(language: language)
        }
    }
}

// MARK: - Alert Types

internal enum RecorderAlertKind: Equatable, Sendable {
    case appConflict(AppShortcutAction)
    case menuConflict(String)
    case systemConflict
}

internal enum RecorderAlertDecision: Equatable, Sendable {
    case cancel
    case useAnyway
}

// MARK: - Ref-Counted Global Hotkey Pause Coordinator

@MainActor
internal final class ShortcutRecordingPauseCoordinator {
    static let shared = ShortcutRecordingPauseCoordinator()

    private(set) var activePauseCount: Int = 0
    private var savedGlobalEnabledState: Bool?

    init() {}

    func acquirePause() {
        if activePauseCount == 0 {
            savedGlobalEnabledState = KeyboardShortcuts.isEnabled
            KeyboardShortcuts.isEnabled = false
        }
        activePauseCount += 1
    }

    func releasePause() {
        guard activePauseCount > 0 else { return }
        activePauseCount -= 1
        if activePauseCount == 0 {
            let previousState = savedGlobalEnabledState ?? true
            savedGlobalEnabledState = nil
            KeyboardShortcuts.isEnabled = previousState
        }
    }
}

// MARK: - SwiftUI Wrapper

public struct SageShortcutRecorder: View {
    private let action: AppShortcutAction
    @ObservedObject private var store: AppShortcutStore
    @Environment(\.appLanguage) private var language

    public init(action: AppShortcutAction, store: AppShortcutStore) {
        self.action = action
        self._store = ObservedObject(wrappedValue: store)
    }

    public var body: some View {
        SageShortcutRecorderRepresentable(
            action: action,
            store: store,
            language: language,
            displayText: store.displayString(for: action),
            hasConflict: !(store.conflicts[action] ?? []).isEmpty
        )
        .frame(
            width: SageShortcutRecorderNSView.preferredSize.width,
            height: SageShortcutRecorderNSView.preferredSize.height
        )
        .fixedSize()
    }
}

private struct SageShortcutRecorderRepresentable: NSViewRepresentable {
    let action: AppShortcutAction
    let store: AppShortcutStore
    let language: ResolvedLanguage
    let displayText: String?
    let hasConflict: Bool

    func makeNSView(context: Context) -> SageShortcutRecorderNSView {
        let view = SageShortcutRecorderNSView(
            action: action,
            store: store,
            language: language
        )
        view.configure(
            action: action,
            store: store,
            language: language,
            hasConflict: hasConflict
        )
        return view
    }

    func updateNSView(_ nsView: SageShortcutRecorderNSView, context: Context) {
        nsView.configure(
            action: action,
            store: store,
            language: language,
            hasConflict: hasConflict
        )
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: SageShortcutRecorderNSView,
        context: Context
    ) -> CGSize? {
        SageShortcutRecorderNSView.preferredSize
    }
}

// MARK: - AppKit Recorder Control

@MainActor
internal final class SageShortcutRecorderNSView: NSView {
    static let preferredSize = NSSize(width: 140, height: 28)
    private static let outsideClickMargin: CGFloat = 3
    private static let relevantModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    private var action: AppShortcutAction
    private var store: AppShortcutStore
    private let pauseCoordinator: ShortcutRecordingPauseCoordinator

    private var _language: ResolvedLanguage

    internal var language: ResolvedLanguage {
        get { _language }
        set {
            guard _language != newValue else { return }
            _language = newValue
            refreshPresentation()
        }
    }

    internal private(set) var isRecording: Bool = false
    internal var onAlertPresentation: ((RecorderAlertKind) -> RecorderAlertDecision)?

    internal var displayedText: String {
        labelField.stringValue
    }

    internal var isClearButtonVisible: Bool {
        !clearButton.isHidden
    }

    private var hasConflict: Bool = false
    private var isHovered: Bool = false
    private var isPresentingAlert: Bool = false
    private var canBecomeKey: Bool = false
    private var hoverTrackingArea: NSTrackingArea?
    private var storeCancellable: AnyCancellable?

    private nonisolated(unsafe) var localEventMonitor: Any?
    private nonisolated(unsafe) var windowResignObserver: NSObjectProtocol?
    private nonisolated(unsafe) var windowBecomeKeyObserver: NSObjectProtocol?
    private nonisolated(unsafe) var hasAcquiredPause: Bool = false

    private let labelField: NSTextField
    internal let clearButton: NSButton
    private var labelTrailingConstraint: NSLayoutConstraint?

    internal init(
        action: AppShortcutAction,
        store: AppShortcutStore,
        language: ResolvedLanguage = AppLocalization.activeLanguage,
        pauseCoordinator: ShortcutRecordingPauseCoordinator? = nil
    ) {
        self.action = action
        self.store = store
        self._language = language
        self.pauseCoordinator = pauseCoordinator ?? .shared
        self.labelField = NSTextField(labelWithString: "")
        self.clearButton = NSButton(frame: .zero)

        super.init(frame: NSRect(origin: .zero, size: Self.preferredSize))

        setUpView()
        subscribeToStore()
        refreshPresentation()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        let monitor = localEventMonitor
        let resignObserver = windowResignObserver
        let becomeKeyObserver = windowBecomeKeyObserver
        let heldPause = hasAcquiredPause
        let coordinator = pauseCoordinator

        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
        if let becomeKeyObserver {
            NotificationCenter.default.removeObserver(becomeKeyObserver)
        }
        if heldPause {
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    coordinator.releasePause()
                }
            } else {
                DispatchQueue.main.async {
                    coordinator.releasePause()
                }
            }
        }
    }

    // MARK: - Sizing & Appearance

    override var intrinsicContentSize: NSSize {
        Self.preferredSize
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override var canBecomeKeyView: Bool {
        canBecomeKey
    }

    override func updateLayer() {
        super.updateLayer()
        applyLayerColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyLayerColors()
        applyContentColors()
    }

    // MARK: - Configuration

    internal func configure(
        action: AppShortcutAction,
        store: AppShortcutStore,
        language: ResolvedLanguage,
        hasConflict: Bool
    ) {
        let actionChanged = self.action != action
        let storeChanged = self.store !== store
        if (actionChanged || storeChanged) && isRecording {
            endRecording()
        }

        self.action = action
        self.store = store
        self._language = language
        self.hasConflict = hasConflict

        if storeChanged {
            subscribeToStore()
        }
        refreshPresentation()
    }

    // MARK: - Window & Tracking Lifecycle

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        if let existingObserver = windowResignObserver {
            NotificationCenter.default.removeObserver(existingObserver)
            windowResignObserver = nil
        }
        if let existingBecomeObserver = windowBecomeKeyObserver {
            NotificationCenter.default.removeObserver(existingBecomeObserver)
            windowBecomeKeyObserver = nil
        }

        guard let window else {
            canBecomeKey = false
            endRecording()
            return
        }

        suppressInitialKeyViewFocus()

        windowResignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: window,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self.handleWindowDidResignKey()
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.handleWindowDidResignKey()
                }
            }
        }

        windowBecomeKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: window,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self.handleWindowDidBecomeKey()
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.handleWindowDidBecomeKey()
                }
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()

        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }

        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        needsDisplay = true
        applyLayerColors()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        needsDisplay = true
        applyLayerColors()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !clearButton.isHidden, clearButton.frame.contains(point) {
            return
        }

        guard !isRecording else { return }

        if let window {
            let became = window.makeFirstResponder(self)
            if !became {
                beginRecording()
            }
        } else {
            beginRecording()
        }
    }

    override func becomeFirstResponder() -> Bool {
        guard window != nil else { return false }
        let became = super.becomeFirstResponder()
        if became {
            beginRecording()
        }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned && !isPresentingAlert {
            endRecording()
        }
        return resigned
    }

    // MARK: - Recording State Machine

    internal func beginRecording() {
        guard !isRecording else { return }

        isRecording = true
        if !hasAcquiredPause {
            pauseCoordinator.acquirePause()
            hasAcquiredPause = true
        }
        installEventMonitor()
        refreshPresentation()
    }

    internal func endRecording() {
        removeEventMonitor()

        if hasAcquiredPause {
            hasAcquiredPause = false
            pauseCoordinator.releasePause()
        }

        if isRecording {
            isRecording = false
        }

        refreshPresentation()
    }

    internal func clearShortcut() {
        store.set(nil, for: action)
        endRecording()
        resignFocus()
        refreshPresentation()
    }

    internal func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        guard isRecording else { return event }

        if event.type == .leftMouseUp || event.type == .rightMouseUp {
            if event.window !== window {
                endRecording()
                resignFocus()
                return event
            }

            let clickPoint = convert(event.locationInWindow, from: nil)
            let hitBounds = bounds.insetBy(
                dx: -Self.outsideClickMargin,
                dy: -Self.outsideClickMargin
            )
            if !hitBounds.contains(clickPoint) {
                endRecording()
                resignFocus()
            }
            return event
        }

        guard event.type == .keyDown else {
            return event
        }

        let activeModifiers = event.modifierFlags.intersection(Self.relevantModifiers)
        let keyCode = Int(event.keyCode)

        if activeModifiers.isEmpty {
            switch keyCode {
            case kVK_Escape:
                endRecording()
                resignFocus()
                return nil
            case kVK_Tab:
                endRecording()
                resignFocus()
                return event
            case kVK_Delete, kVK_ForwardDelete:
                clearShortcut()
                return nil
            default:
                break
            }
        }

        guard let combo = ShortcutKeyCombo(event: event) else {
            NSSound.beep()
            return nil
        }

        switch store.validate(combo, for: action) {
        case .valid:
            store.set(combo, for: action)
            endRecording()
            resignFocus()
            return nil

        case .invalidCombination:
            NSSound.beep()
            return nil

        case .blocked(.appShortcut(let otherAction)):
            _ = presentConflictAlert(.appConflict(otherAction))
            resumeRecordingAfterAlert()
            return nil

        case .blocked(.reservedMenuItem(let title)):
            _ = presentConflictAlert(.menuConflict(title))
            resumeRecordingAfterAlert()
            return nil

        case .systemWarning:
            let decision = presentConflictAlert(.systemConflict)
            switch decision {
            case .useAnyway:
                store.set(combo, for: action)
                endRecording()
                resignFocus()
            case .cancel:
                resumeRecordingAfterAlert()
            }
            return nil

        case .blocked(.systemShortcut):
            let decision = presentConflictAlert(.systemConflict)
            switch decision {
            case .useAnyway:
                store.set(combo, for: action)
                endRecording()
                resignFocus()
            case .cancel:
                resumeRecordingAfterAlert()
            }
            return nil
        }
    }

    // MARK: - Private Setup & Helpers

    private func setUpView() {
        wantsLayer = true
        layer?.cornerRadius = SageRadius.defaultRadius
        layer?.borderWidth = SageBorder.hairline
        layer?.masksToBounds = true

        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)

        labelField.translatesAutoresizingMaskIntoConstraints = false
        labelField.font = SageTypography.nsFont(for: .monoSm)
        labelField.alignment = .center
        labelField.lineBreakMode = .byTruncatingTail
        labelField.usesSingleLineMode = true
        labelField.isEditable = false
        labelField.isSelectable = false
        labelField.isBordered = false
        labelField.drawsBackground = false

        clearButton.translatesAutoresizingMaskIntoConstraints = false
        clearButton.isBordered = false
        clearButton.bezelStyle = .inline
        clearButton.focusRingType = .none
        clearButton.imagePosition = .imageOnly
        clearButton.target = self
        clearButton.action = #selector(handleClearButtonClicked)
        if let symbol = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: L10n.ShortcutRecorder.clearAccessibilityLabel(language: language)
        ) {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
            clearButton.image = symbol.withSymbolConfiguration(config)
        } else {
            clearButton.title = "×"
            clearButton.imagePosition = .noImage
        }

        addSubview(labelField)
        addSubview(clearButton)

        let trailingConstraint = labelField.trailingAnchor.constraint(
            equalTo: trailingAnchor,
            constant: -8
        )
        self.labelTrailingConstraint = trailingConstraint

        NSLayoutConstraint.activate([
            labelField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            trailingConstraint,
            labelField.centerYAnchor.constraint(equalTo: centerYAnchor),

            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: 20),
            clearButton.heightAnchor.constraint(equalToConstant: 20)
        ])

        setAccessibilityRole(.group)
    }

    private func subscribeToStore() {
        storeCancellable = Publishers.CombineLatest(store.$bindings, store.$conflicts)
            .sink { [weak self] _, _ in
                guard let self else { return }
                if Thread.isMainThread {
                    MainActor.assumeIsolated {
                        self.refreshPresentation()
                    }
                } else {
                    Task { @MainActor [weak self] in
                        self?.refreshPresentation()
                    }
                }
            }
    }

    private func refreshPresentation() {
        let currentDisplay = store.displayString(for: action)
        let hasBinding = currentDisplay.map { !$0.isEmpty } ?? false
        hasConflict = !(store.conflicts[action] ?? []).isEmpty

        if isRecording {
            labelField.stringValue = L10n.ShortcutRecorder.pressPlaceholder(language: language)
        } else if let currentDisplay, !currentDisplay.isEmpty {
            labelField.stringValue = currentDisplay
        } else {
            labelField.stringValue = L10n.ShortcutRecorder.recordPlaceholder(language: language)
        }

        let showsClear = !isRecording && hasBinding
        clearButton.isHidden = !showsClear
        let clearLabel = L10n.ShortcutRecorder.clearAccessibilityLabel(language: language)
        clearButton.setAccessibilityLabel(clearLabel)
        clearButton.toolTip = clearLabel
        labelTrailingConstraint?.constant = showsClear ? -24 : -8

        setAccessibilityLabel(action.localizedTitle(language: language))

        applyContentColors()
        applyLayerColors()
        needsDisplay = true
    }

    private func applyContentColors() {
        let hasBinding = store.combo(for: action) != nil
        if isRecording {
            labelField.textColor = SageNSColors.primary
        } else if hasBinding {
            labelField.textColor = SageNSColors.onSurface
        } else {
            labelField.textColor = SageNSColors.onSurfaceVariant
        }
        clearButton.contentTintColor = SageNSColors.onSurfaceVariant
    }

    private func applyLayerColors() {
        guard let layer else { return }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer.backgroundColor = SageNSColors.surfaceContainerLowest.cgColor
            layer.cornerRadius = SageRadius.defaultRadius
            layer.borderWidth = SageBorder.hairline

            if isRecording {
                layer.borderColor = SageNSColors.primary.cgColor
            } else if hasConflict {
                layer.borderColor = SageNSColors.onSecondaryContainer.withAlphaComponent(0.65).cgColor
            } else if isHovered {
                layer.borderColor = SageNSColors.outline.cgColor
            } else {
                layer.borderColor = SageNSColors.outlineVariant.cgColor
            }
        }
    }

    private func installEventMonitor() {
        guard localEventMonitor == nil else { return }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .leftMouseUp, .rightMouseUp]
        ) { [weak self] event in
            let incoming = UncheckedEventBox(event: event)
            let outgoing = MainActor.assumeIsolated { () -> UncheckedEventBox? in
                guard let self else { return incoming }
                return self.handleKeyEvent(incoming.event).map(UncheckedEventBox.init(event:))
            }
            return outgoing?.event
        }
    }

    private func removeEventMonitor() {
        if let monitor = localEventMonitor {
            NSEvent.removeMonitor(monitor)
            localEventMonitor = nil
        }
    }

    private func handleWindowDidResignKey() {
        guard !isPresentingAlert else { return }
        endRecording()
        resignFocus()
    }

    private func handleWindowDidBecomeKey() {
        suppressInitialKeyViewFocus()
    }

    private func suppressInitialKeyViewFocus() {
        guard !isRecording, !isPresentingAlert else { return }
        canBecomeKey = false
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil else { return }
            self.canBecomeKey = true
        }
    }

    private func resignFocus() {
        if let window, window.firstResponder === self {
            window.makeFirstResponder(nil)
        }
    }

    private func presentConflictAlert(_ kind: RecorderAlertKind) -> RecorderAlertDecision {
        removeEventMonitor()
        isPresentingAlert = true
        defer {
            isPresentingAlert = false
        }

        if let handler = onAlertPresentation {
            return handler(kind)
        }
        return runNativeAlert(for: kind)
    }

    private func resumeRecordingAfterAlert() {
        guard isRecording else { return }
        installEventMonitor()
        if onAlertPresentation == nil, let window {
            window.makeFirstResponder(self)
        }
        refreshPresentation()
    }

    internal func makeNativeAlert(for kind: RecorderAlertKind) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning

        switch kind {
        case .appConflict(let otherAction):
            alert.messageText = L10n.ShortcutRecorder.alertAppConflictTitle(
                otherAction.localizedTitle(language: language),
                language: language
            )
            alert.addButton(withTitle: L10n.ShortcutRecorder.alertRecordAgainButton(language: language))

        case .menuConflict(let menuTitle):
            alert.messageText = L10n.ShortcutRecorder.alertMenuConflictTitle(
                menuTitle,
                language: language
            )
            alert.addButton(withTitle: L10n.ShortcutRecorder.alertRecordAgainButton(language: language))

        case .systemConflict:
            alert.messageText = L10n.ShortcutRecorder.alertSystemConflictTitle(language: language)
            alert.informativeText = L10n.ShortcutRecorder.alertSystemConflictMessage(language: language)
            alert.addButton(withTitle: L10n.ShortcutRecorder.alertRecordAgainButton(language: language))
            alert.addButton(withTitle: L10n.ShortcutRecorder.alertUseAnywayButton(language: language))
        }

        return alert
    }

    private func runNativeAlert(for kind: RecorderAlertKind) -> RecorderAlertDecision {
        let alert = makeNativeAlert(for: kind)
        let response: NSApplication.ModalResponse
        if let window, let app = NSApp {
            alert.beginSheetModal(for: window) { modalResponse in
                app.stopModal(withCode: modalResponse)
            }
            response = app.runModal(for: window)
        } else {
            response = alert.runModal()
        }

        switch kind {
        case .appConflict, .menuConflict:
            return .cancel
        case .systemConflict:
            return response == .alertSecondButtonReturn ? .useAnyway : .cancel
        }
    }

    @objc
    private func handleClearButtonClicked() {
        clearShortcut()
    }
}

private struct UncheckedEventBox: @unchecked Sendable {
    let event: NSEvent
}
