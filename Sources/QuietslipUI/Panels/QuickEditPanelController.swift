import AppKit
import AppLocalization
import CaptureCoordinator
import CoreModel
import SwiftUI

private final class QuickEditPanel: NSPanel {
    var onCancelShortcut: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        title = L10n.QuickEdit.title()
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .normal
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        minSize = NSSize(width: 1, height: 1)
        maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        let hasMarkedText = (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
        guard !hasMarkedText else { return }
        onCancelShortcut?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown {
            let hasMarkedText = (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && flags.isEmpty {
                if hasMarkedText {
                    return false
                }
                onCancelShortcut?()
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let hasMarkedText = (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && flags.isEmpty {
                if !hasMarkedText {
                    onCancelShortcut?()
                    return
                }
            }
        }
        super.sendEvent(event)
    }
}

@MainActor
public final class QuickEditPanelController: NSObject, NSWindowDelegate, ObservableObject {
    internal static let panelWidth: CGFloat = 560

    private static let screenMargin: CGFloat = 24

    internal static func clampedPanelFrame(
        for desiredSize: NSSize,
        in visibleFrame: NSRect,
        parentFrame: NSRect? = nil,
        existingFrame: NSRect? = nil
    ) -> NSRect {
        let horizontalMargin = floor(min(screenMargin, max(0, visibleFrame.width * 0.05)))
        let verticalMargin = floor(min(screenMargin, max(0, visibleFrame.height * 0.05)))
        let maxAvailableWidth = max(1, floor(visibleFrame.width - horizontalMargin * 2))
        let maxAvailableHeight = max(1, floor(visibleFrame.height - verticalMargin * 2))

        let width = min(round(max(1, desiredSize.width)), maxAvailableWidth)
        let height = min(round(max(1, desiredSize.height)), maxAvailableHeight)

        let rawOriginX: CGFloat
        let rawOriginY: CGFloat
        if let existingFrame {
            rawOriginX = existingFrame.midX - width / 2
            rawOriginY = existingFrame.maxY - height
        } else if let parentFrame {
            rawOriginX = parentFrame.midX - width / 2
            rawOriginY = parentFrame.midY - height / 2
        } else {
            rawOriginX = visibleFrame.midX - width / 2
            rawOriginY = visibleFrame.midY - height / 2
        }

        let minX = visibleFrame.minX + horizontalMargin
        let maxX = max(minX, visibleFrame.maxX - width - horizontalMargin)
        let minY = visibleFrame.minY + verticalMargin
        let maxY = max(minY, visibleFrame.maxY - height - verticalMargin)

        let originX = min(max(round(rawOriginX), minX), maxX)
        let originY = min(max(round(rawOriginY), minY), maxY)

        return NSRect(x: originX, y: originY, width: width, height: height)
    }

    private var panel: QuickEditPanel?
    private weak var attachedParentWindow: NSWindow?
    private nonisolated(unsafe) var parentWindowCloseObserver: NSObjectProtocol?
    private var onDismissHandler: (() -> Void)?
    private var didFinish = true
    private var activeDetailID: UUID?
    private var presentationToken = UUID()

    internal var visibleFrameProvider: ((NSPanel) -> NSRect)?

    internal var currentPanel: NSPanel? {
        panel
    }

    internal var isPresented: Bool {
        !didFinish && activeDetailID != nil
    }

    public override init() {
        super.init()
    }

    deinit {
        if let observer = parentWindowCloseObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public func focusIfPresented() {
        guard isPresented, let panel else { return }
        panel.makeKeyAndOrderFront(nil)
    }

    public func present(
        for detail: HighlightDetail,
        availableTags: [Tag],
        shortcutStore: AppShortcutStore,
        language: ResolvedLanguage,
        parentWindow: NSWindow?,
        onSave: @escaping (_ quote: String, _ note: String, _ tagNames: [String]) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        let token = UUID()
        presentationToken = token
        activeDetailID = detail.id
        onDismissHandler = onDismiss
        didFinish = false

        guard NSApp != nil else { return }

        let targetPanel = ensurePanel()
        targetPanel.title = L10n.QuickEdit.title(language: language)
        targetPanel.onCancelShortcut = { [weak self] in
            self?.dismiss()
        }

        let cardShape = RoundedRectangle(cornerRadius: SageRadius.lg, style: .continuous)
        let rootView = QuickEditHighlightSheet(
            detail: detail,
            availableTags: availableTags,
            shortcutStore: shortcutStore,
            onDismiss: { [weak self] in
                self?.dismiss()
            },
            onSave: onSave
        )
        .enablesCancelKeyboardShortcut(false)
        .onPreferredHeightChange { [weak self] desiredHeight in
            guard let controller = self else { return }
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    guard controller.presentationToken == token else { return }
                    controller.resizePanel(toDesiredHeight: desiredHeight, animated: true)
                }
            }
        }
        .frame(width: Self.panelWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(cardShape.fill(SageColors.surface))
        .clipShape(cardShape)
        .overlay(
            cardShape.strokeBorder(SageColors.outlineVariant, lineWidth: SageBorder.hairline)
        )
        .ignoresSafeArea()
        .environment(\.appLanguage, language)

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = [.intrinsicContentSize]
        hostingView.frame = NSRect(
            origin: .zero,
            size: NSSize(width: Self.panelWidth, height: 2000)
        )
        hostingView.layoutSubtreeIfNeeded()
        let fittedHeight = ceil(hostingView.fittingSize.height)
        hostingView.sizingOptions = []

        let desiredSize = NSSize(
            width: Self.panelWidth,
            height: max(1, fittedHeight)
        )
        let visibleFrame = currentVisibleFrame(for: targetPanel, preferredParent: parentWindow)
        let frame = Self.clampedPanelFrame(
            for: desiredSize,
            in: visibleFrame,
            parentFrame: parentWindow?.frame
        )

        targetPanel.minSize = NSSize(width: 1, height: 1)
        hostingView.frame = NSRect(origin: .zero, size: frame.size)
        targetPanel.contentView = hostingView
        targetPanel.recalculateKeyViewLoop()
        targetPanel.setFrame(frame, display: true)
        targetPanel.invalidateShadow()

        removeParentWindowCloseObserver()
        if attachedParentWindow !== parentWindow {
            attachedParentWindow?.removeChildWindow(targetPanel)
            attachedParentWindow = nil
        }
        if let existingParent = targetPanel.parent, existingParent !== parentWindow {
            existingParent.removeChildWindow(targetPanel)
        }
        if let parentWindow {
            if !(parentWindow.childWindows?.contains(targetPanel) ?? false) {
                parentWindow.addChildWindow(targetPanel, ordered: .above)
            }
            attachedParentWindow = parentWindow
            observeParentWindowClose(parentWindow)
        }

        targetPanel.makeKeyAndOrderFront(nil)
    }

    public func dismiss() {
        teardownAndNotifyDismiss(shouldOrderOut: true)
    }

    public func windowWillClose(_ notification: Notification) {
        teardownAndNotifyDismiss(shouldOrderOut: false)
    }

    // MARK: - Private Helpers

    private func teardownAndNotifyDismiss(shouldOrderOut: Bool) {
        removeParentWindowCloseObserver()
        if let panel {
            attachedParentWindow?.removeChildWindow(panel)
            panel.parent?.removeChildWindow(panel)
            if shouldOrderOut {
                panel.orderOut(nil)
            }
            panel.contentView = nil
        }
        attachedParentWindow = nil

        guard !didFinish else { return }
        didFinish = true
        activeDetailID = nil
        let handler = onDismissHandler
        onDismissHandler = nil
        handler?()
    }

    private func observeParentWindowClose(_ parentWindow: NSWindow) {
        removeParentWindowCloseObserver()
        parentWindowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: parentWindow,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self.dismiss()
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.dismiss()
                }
            }
        }
    }

    private func removeParentWindowCloseObserver() {
        if let observer = parentWindowCloseObserver {
            NotificationCenter.default.removeObserver(observer)
            parentWindowCloseObserver = nil
        }
    }

    private func resizePanel(toDesiredHeight desiredHeight: CGFloat, animated: Bool) {
        guard !didFinish, let panel else { return }
        let desiredSize = NSSize(
            width: Self.panelWidth,
            height: max(1, ceil(desiredHeight))
        )
        let visibleFrame = currentVisibleFrame(for: panel, preferredParent: nil)
        let nextFrame = Self.clampedPanelFrame(
            for: desiredSize,
            in: visibleFrame,
            existingFrame: panel.frame
        )
        guard abs(nextFrame.height - panel.frame.height) > 0.5
            || abs(nextFrame.origin.y - panel.frame.origin.y) > 0.5
            || abs(nextFrame.origin.x - panel.frame.origin.x) > 0.5 else {
            return
        }
        panel.setFrame(nextFrame, display: true, animate: animated)
        panel.invalidateShadow()
    }

    private func ensurePanel() -> QuickEditPanel {
        if let panel {
            return panel
        }
        let created = QuickEditPanel(
            contentRect: NSRect(
                origin: .zero,
                size: NSSize(width: Self.panelWidth, height: 600)
            )
        )
        created.delegate = self
        panel = created
        return created
    }

    private func currentVisibleFrame(
        for panel: NSPanel,
        preferredParent: NSWindow?
    ) -> NSRect {
        if let visibleFrameProvider {
            return visibleFrameProvider(panel)
        }
        return preferredParent?.screen?.visibleFrame
            ?? (panel.isVisible ? panel.screen?.visibleFrame : nil)
            ?? attachedParentWindow?.screen?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSScreen.screens.first?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
    }
}
