import AppKit
import QuartzCore
import SwiftUI

// MARK: - Placement & Geometry

internal enum TooltipPlacement: Equatable, Sendable {
    case trailing
    case below
}

internal enum TooltipGeometry {
    static let defaultGap: CGFloat = 6
    static let defaultScreenMargin: CGFloat = 8

    static func panelFrame(
        anchorScreenRect: CGRect,
        bubbleSize: CGSize,
        visibleScreenFrame: CGRect,
        placement: TooltipPlacement,
        gap: CGFloat = defaultGap,
        screenMargin: CGFloat = defaultScreenMargin
    ) -> CGRect {
        let safeVisible = CGRect(
            x: visibleScreenFrame.origin.x.isFinite ? visibleScreenFrame.origin.x : 0,
            y: visibleScreenFrame.origin.y.isFinite ? visibleScreenFrame.origin.y : 0,
            width: visibleScreenFrame.size.width.isFinite ? max(0, visibleScreenFrame.size.width) : 1280,
            height: visibleScreenFrame.size.height.isFinite ? max(0, visibleScreenFrame.size.height) : 800
        )
        let safeGap = gap.isFinite ? max(0, gap) : defaultGap
        let safeMargin = screenMargin.isFinite ? max(0, screenMargin) : defaultScreenMargin

        let safeAnchor = CGRect(
            x: anchorScreenRect.origin.x.isFinite ? anchorScreenRect.origin.x : safeVisible.minX,
            y: anchorScreenRect.origin.y.isFinite ? anchorScreenRect.origin.y : safeVisible.minY,
            width: anchorScreenRect.size.width.isFinite ? max(0, anchorScreenRect.size.width) : 0,
            height: anchorScreenRect.size.height.isFinite ? max(0, anchorScreenRect.size.height) : 0
        )

        let rawWidth = bubbleSize.width.isFinite ? max(0, bubbleSize.width) : 0
        let rawHeight = bubbleSize.height.isFinite ? max(0, bubbleSize.height) : 0

        let availableWidth = max(0, safeVisible.width - safeMargin * 2)
        let availableHeight = max(0, safeVisible.height - safeMargin * 2)
        let finalWidth = min(rawWidth, availableWidth)
        let finalHeight = min(rawHeight, availableHeight)

        let minAllowedX = safeVisible.minX + safeMargin
        let maxAllowedX = safeVisible.maxX - safeMargin - finalWidth
        let minAllowedY = safeVisible.minY + safeMargin
        let maxAllowedY = safeVisible.maxY - safeMargin - finalHeight

        let originX: CGFloat
        let originY: CGFloat

        switch placement {
        case .trailing:
            let rightX = safeAnchor.maxX + safeGap
            if rightX + finalWidth <= safeVisible.maxX - safeMargin {
                originX = rightX
                originY = safeAnchor.midY - finalHeight / 2
            } else {
                originX = safeAnchor.minX
                let belowY = safeAnchor.minY - safeGap - finalHeight
                if belowY >= minAllowedY {
                    originY = belowY
                } else {
                    originY = safeAnchor.maxY + safeGap
                }
            }

        case .below:
            originX = safeAnchor.minX
            let belowY = safeAnchor.minY - safeGap - finalHeight
            if belowY >= minAllowedY {
                originY = belowY
            } else {
                originY = safeAnchor.maxY + safeGap
            }
        }

        let clampedX = maxAllowedX >= minAllowedX
            ? min(max(originX, minAllowedX), maxAllowedX)
            : safeVisible.midX
        let clampedY = maxAllowedY >= minAllowedY
            ? min(max(originY, minAllowedY), maxAllowedY)
            : safeVisible.midY

        return CGRect(x: clampedX, y: clampedY, width: finalWidth, height: finalHeight)
    }
}

// MARK: - Truncation Evaluation

internal enum TextTruncationEvaluator {
    static let defaultTolerance: CGFloat = 0.5
    static let trailingEllipsisReserve: CGFloat = 12

    static func isTruncated(
        intrinsicWidth: CGFloat,
        renderedWidth: CGFloat,
        tolerance: CGFloat = defaultTolerance
    ) -> Bool {
        guard intrinsicWidth.isFinite,
              renderedWidth.isFinite,
              tolerance.isFinite,
              intrinsicWidth > 0,
              renderedWidth > 0
        else {
            return false
        }
        let safeTolerance = max(0, tolerance)
        return intrinsicWidth > renderedWidth + safeTolerance
    }

    static func isSingleSourceHeaderTruncated(
        fullHeaderIntrinsicWidth: CGFloat,
        sourcePrefixIntrinsicWidth: CGFloat,
        renderedWidth: CGFloat,
        hasTrailingSegments: Bool,
        tolerance: CGFloat = defaultTolerance,
        ellipsisReserve: CGFloat = trailingEllipsisReserve
    ) -> Bool {
        guard isTruncated(
            intrinsicWidth: fullHeaderIntrinsicWidth,
            renderedWidth: renderedWidth,
            tolerance: tolerance
        ) else {
            return false
        }

        if !hasTrailingSegments {
            return true
        }

        guard sourcePrefixIntrinsicWidth.isFinite,
              ellipsisReserve.isFinite,
              sourcePrefixIntrinsicWidth > 0
        else {
            return false
        }

        let safeTolerance = max(0, tolerance)
        let safeReserve = max(0, ellipsisReserve)
        return sourcePrefixIntrinsicWidth + safeReserve > renderedWidth - safeTolerance
    }
}

// MARK: - Hover Delay Policy

internal struct TooltipHoverTimings: Equatable, Sendable {
    static let `default` = TooltipHoverTimings()

    let coldDelay: TimeInterval
    let warmDelay: TimeInterval
    let warmWindow: TimeInterval
    let fadeInDuration: TimeInterval

    init(
        coldDelay: TimeInterval = 0.30,
        warmDelay: TimeInterval = 0.06,
        warmWindow: TimeInterval = 0.25,
        fadeInDuration: TimeInterval = 0.12
    ) {
        self.coldDelay = coldDelay
        self.warmDelay = warmDelay
        self.warmWindow = warmWindow
        self.fadeInDuration = fadeInDuration
    }
}

internal enum TooltipHoverDelayPolicy {
    static func delay(
        now: TimeInterval,
        isCurrentlyVisible: Bool,
        lastDismissedAt: TimeInterval?,
        timings: TooltipHoverTimings
    ) -> TimeInterval {
        if isCurrentlyVisible {
            return timings.warmDelay
        }
        if let lastDismissedAt, now.isFinite, lastDismissedAt.isFinite {
            let elapsed = now - lastDismissedAt
            if elapsed >= 0, elapsed < timings.warmWindow {
                return timings.warmDelay
            }
        }
        return timings.coldDelay
    }
}

// MARK: - Non-Activating Panel & Bubble View

internal final class NonActivatingTooltipPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .floating
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        isMovable = false
        isFloatingPanel = true
        hidesOnDeactivate = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

internal struct CappedTooltipBubbleLayout: Layout {
    let maxWidth: CGFloat
    let maxHeight: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let proposedWidth = min(proposal.width ?? maxWidth, maxWidth)
        let proposedHeight = min(proposal.height ?? maxHeight, maxHeight)
        let measured = child.sizeThatFits(
            ProposedViewSize(width: proposedWidth, height: proposedHeight)
        )
        let rawWidth = measured.width.isFinite ? max(0, measured.width) : 0
        let rawHeight = measured.height.isFinite ? max(0, measured.height) : 0
        return CGSize(
            width: min(ceil(rawWidth), maxWidth),
            height: min(ceil(rawHeight), maxHeight)
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard let child = subviews.first else { return }
        child.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}

internal struct FloatingTooltipBubbleView: View {
    static let maxBubbleWidth: CGFloat = 360
    static let maxBubbleHeight: CGFloat = 200
    static let horizontalPadding: CGFloat = 10
    static let verticalPadding: CGFloat = 6

    let text: String

    init(text: String) {
        self.text = text
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)

        CappedTooltipBubbleLayout(
            maxWidth: Self.maxBubbleWidth,
            maxHeight: Self.maxBubbleHeight
        ) {
            Text(text)
                .sageText(.bodySm, color: SageColors.onSurface)
                .multilineTextAlignment(.leading)
                .truncationMode(.tail)
                .padding(.horizontal, Self.horizontalPadding)
                .padding(.vertical, Self.verticalPadding)
        }
        .background(shape.fill(SageColors.surface))
        .overlay(shape.strokeBorder(SageColors.primary, lineWidth: SageBorder.hairline))
        .clipShape(shape)
    }
}

// MARK: - Floating Tooltip Panel Controller

@MainActor
internal final class FloatingTooltipPanelController {
    static let shared = FloatingTooltipPanelController()

    private struct PendingTarget {
        let targetID: String
        var text: String
        var placement: TooltipPlacement
        weak var anchorView: NSView?
    }

    private final class ObserverBag: @unchecked Sendable {
        private let lock = NSLock()
        private let notificationCenter: NotificationCenter
        private var tokens: [NSObjectProtocol] = []

        init(notificationCenter: NotificationCenter) {
            self.notificationCenter = notificationCenter
        }

        func replace(with newTokens: [NSObjectProtocol]) {
            lock.lock()
            let oldTokens = tokens
            tokens = newTokens
            lock.unlock()

            for token in oldTokens {
                notificationCenter.removeObserver(token)
            }
        }

        func removeAll() {
            replace(with: [])
        }

        deinit {
            removeAll()
        }
    }

    private let timings: TooltipHoverTimings
    private let now: () -> TimeInterval
    private let notificationCenter: NotificationCenter
    private let canPresentInWindow: @MainActor (NSWindow) -> Bool
    private let observerBag: ObserverBag

    internal private(set) var panel: NonActivatingTooltipPanel?
    private(set) var activeTargetID: String?
    private(set) var pendingTargetID: String?
    private(set) var displayedText: String?

    private weak var activeAnchorView: NSView?
    private var activePlacement: TooltipPlacement?
    private var pendingTarget: PendingTarget?
    private var pendingTask: Task<Void, Never>?
    private var pendingToken: UUID?
    private var lastDismissedAt: TimeInterval?

    var isVisible: Bool {
        activeTargetID != nil && (panel?.isVisible ?? false)
    }

    internal static func defaultCanPresentInWindow(_ window: NSWindow) -> Bool {
        guard let app = NSApp, app.isActive else { return false }
        return window.isKeyWindow && window.attachedSheet == nil
    }

    init(
        timings: TooltipHoverTimings = .default,
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        notificationCenter: NotificationCenter = .default,
        canPresentInWindow: @escaping @MainActor (NSWindow) -> Bool = FloatingTooltipPanelController.defaultCanPresentInWindow
    ) {
        self.timings = timings
        self.now = now
        self.notificationCenter = notificationCenter
        self.canPresentInWindow = canPresentInWindow
        self.observerBag = ObserverBag(notificationCenter: notificationCenter)
    }

    func hoverEntered(
        targetID: String,
        text: String,
        placement: TooltipPlacement,
        anchorView: NSView?
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let anchorView,
              let window = anchorView.window,
              canPresentInWindow(window)
        else {
            return
        }

        if activeTargetID == targetID, isVisible {
            cancelPending()
            if displayedText != text || activePlacement != placement || activeAnchorView !== anchorView {
                show(
                    targetID: targetID,
                    text: text,
                    placement: placement,
                    anchorView: anchorView,
                    window: window
                )
            } else {
                refreshObservers()
            }
            return
        }

        cancelPending()

        let token = UUID()
        pendingToken = token
        pendingTarget = PendingTarget(
            targetID: targetID,
            text: text,
            placement: placement,
            anchorView: anchorView
        )
        pendingTargetID = targetID
        refreshObservers()

        let delay = TooltipHoverDelayPolicy.delay(
            now: now(),
            isCurrentlyVisible: isVisible,
            lastDismissedAt: lastDismissedAt,
            timings: timings
        )

        pendingTask = Task { @MainActor [weak self] in
            if delay > 0 {
                do {
                    try await Task.sleep(for: .seconds(delay))
                } catch {
                    return
                }
            }
            guard let self, self.pendingToken == token else { return }
            self.commitPendingTarget()
        }
    }

    func hoverExited(targetID: String) {
        dismiss(targetID: targetID)
    }

    func updateTargetIfActive(
        targetID: String,
        text: String,
        isTruncated: Bool,
        placement: TooltipPlacement,
        anchorView: NSView?
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if pendingTargetID == targetID {
            if !isTruncated || trimmed.isEmpty {
                cancelPending()
                refreshObservers()
            } else if let resolvedAnchor = anchorView ?? pendingTarget?.anchorView,
                      let window = resolvedAnchor.window,
                      canPresentInWindow(window) {
                pendingTarget = PendingTarget(
                    targetID: targetID,
                    text: text,
                    placement: placement,
                    anchorView: resolvedAnchor
                )
                refreshObservers()
            } else {
                cancelPending()
                refreshObservers()
            }
        }

        if activeTargetID == targetID {
            if !isTruncated || trimmed.isEmpty {
                hideActivePanel(recordDismissTimestamp: true)
                refreshObservers()
            } else if let resolvedAnchor = anchorView ?? activeAnchorView,
                      let window = resolvedAnchor.window,
                      canPresentInWindow(window) {
                show(
                    targetID: targetID,
                    text: text,
                    placement: placement,
                    anchorView: resolvedAnchor,
                    window: window
                )
            } else {
                hideActivePanel(recordDismissTimestamp: true)
                refreshObservers()
            }
        }
    }

    func dismiss(targetID: String? = nil) {
        if let targetID {
            var didChange = false
            if pendingTargetID == targetID {
                cancelPending()
                didChange = true
            }
            if activeTargetID == targetID {
                hideActivePanel(recordDismissTimestamp: true)
                didChange = true
            }
            if didChange {
                refreshObservers()
            }
            return
        }

        cancelPending()
        hideActivePanel(recordDismissTimestamp: true)
        observerBag.removeAll()
    }

    // MARK: - Internal Presentation Helpers

    private func commitPendingTarget() {
        let target = pendingTarget
        pendingTarget = nil
        pendingTargetID = nil
        pendingTask = nil
        pendingToken = nil

        guard let target,
              let anchorView = target.anchorView,
              let window = anchorView.window,
              canPresentInWindow(window),
              !target.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            refreshObservers()
            return
        }

        show(
            targetID: target.targetID,
            text: target.text,
            placement: target.placement,
            anchorView: anchorView,
            window: window
        )
    }

    private func show(
        targetID: String,
        text: String,
        placement: TooltipPlacement,
        anchorView: NSView,
        window: NSWindow
    ) {
        guard NSApp != nil, canPresentInWindow(window) else {
            if activeTargetID == targetID {
                hideActivePanel(recordDismissTimestamp: true)
                refreshObservers()
            }
            return
        }

        let wasVisible = isVisible
        let hostingView = NSHostingView(rootView: FloatingTooltipBubbleView(text: text))
        hostingView.sizingOptions = [.intrinsicContentSize]
        hostingView.frame = NSRect(
            x: 0,
            y: 0,
            width: FloatingTooltipBubbleView.maxBubbleWidth,
            height: FloatingTooltipBubbleView.maxBubbleHeight
        )
        hostingView.layoutSubtreeIfNeeded()

        let fittingSize = hostingView.fittingSize
        let bubbleSize = CGSize(
            width: min(max(1, ceil(fittingSize.width)), FloatingTooltipBubbleView.maxBubbleWidth),
            height: min(max(1, ceil(fittingSize.height)), FloatingTooltipBubbleView.maxBubbleHeight)
        )

        let anchorInWindow = anchorView.convert(anchorView.bounds, to: nil)
        let anchorScreenRect = window.convertToScreen(anchorInWindow)
        let visibleScreenFrame = resolvedVisibleScreenFrame(for: anchorScreenRect, window: window)
        let targetFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: anchorScreenRect,
            bubbleSize: bubbleSize,
            visibleScreenFrame: visibleScreenFrame,
            placement: placement
        )

        hostingView.sizingOptions = []
        let container = NSView(frame: NSRect(origin: .zero, size: targetFrame.size))
        hostingView.frame = container.bounds
        hostingView.autoresizingMask = [.width, .height]
        container.addSubview(hostingView)

        let targetPanel = ensurePanel(initialRect: targetFrame)
        targetPanel.appearance = window.effectiveAppearance
        targetPanel.contentView = container
        targetPanel.setFrame(targetFrame, display: true)
        targetPanel.invalidateShadow()

        activeTargetID = targetID
        activeAnchorView = anchorView
        activePlacement = placement
        displayedText = text
        refreshObservers()

        let orderPanelFront = {
            if NSApp?.isActive == true {
                targetPanel.orderFront(nil)
            } else {
                targetPanel.orderFrontRegardless()
            }
        }

        if !wasVisible && timings.fadeInDuration > 0 {
            targetPanel.alphaValue = 0
            orderPanelFront()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = timings.fadeInDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                targetPanel.animator().alphaValue = 1
            }
        } else {
            targetPanel.alphaValue = 1
            orderPanelFront()
        }
    }

    private func ensurePanel(initialRect: NSRect) -> NonActivatingTooltipPanel {
        if let panel {
            return panel
        }
        let created = NonActivatingTooltipPanel(contentRect: initialRect)
        panel = created
        return created
    }

    private func resolvedVisibleScreenFrame(
        for anchorScreenRect: CGRect,
        window: NSWindow
    ) -> CGRect {
        let screens = NSScreen.screens
        let midpoint = CGPoint(x: anchorScreenRect.midX, y: anchorScreenRect.midY)
        if let containingScreen = screens.first(where: { $0.frame.contains(midpoint) }) {
            return containingScreen.visibleFrame
        }
        if let bestIntersecting = screens
            .map({ screen -> (NSScreen, CGFloat) in
                let intersection = screen.frame.intersection(anchorScreenRect)
                let area = intersection.isNull ? 0 : intersection.width * intersection.height
                return (screen, area)
            })
            .filter({ $0.1 > 0 })
            .max(by: { $0.1 < $1.1 })?.0 {
            return bestIntersecting.visibleFrame
        }
        return window.screen?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? screens.first?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
    }

    private func cancelPending() {
        pendingTask?.cancel()
        pendingTask = nil
        pendingToken = nil
        pendingTarget = nil
        pendingTargetID = nil
    }

    private func hideActivePanel(recordDismissTimestamp: Bool) {
        let wasVisible = isVisible
        panel?.orderOut(nil)
        panel?.contentView = nil
        activeTargetID = nil
        activeAnchorView = nil
        activePlacement = nil
        displayedText = nil
        if recordDismissTimestamp && wasVisible {
            lastDismissedAt = now()
        }
    }

    private func refreshObservers() {
        var anchors: [NSView] = []
        if let activeAnchorView {
            anchors.append(activeAnchorView)
        }
        if let pendingAnchorView = pendingTarget?.anchorView {
            anchors.append(pendingAnchorView)
        }

        guard !anchors.isEmpty else {
            observerBag.removeAll()
            return
        }

        var tokens: [NSObjectProtocol] = []
        var observedWindowIDs = Set<ObjectIdentifier>()
        var observedClipViewIDs = Set<ObjectIdentifier>()

        let windowNotifications: [Notification.Name] = [
            NSWindow.didResignKeyNotification,
            NSWindow.didMoveNotification,
            NSWindow.didResizeNotification,
            NSWindow.willCloseNotification,
            NSWindow.willBeginSheetNotification
        ]

        for anchor in anchors {
            if let window = anchor.window {
                let windowID = ObjectIdentifier(window)
                if observedWindowIDs.insert(windowID).inserted {
                    for name in windowNotifications {
                        tokens.append(observeDismiss(name: name, object: window))
                    }
                }
            }

            var currentView: NSView? = anchor
            while let scrollView = currentView?.enclosingScrollView {
                let clipView = scrollView.contentView
                let clipViewID = ObjectIdentifier(clipView)
                if observedClipViewIDs.insert(clipViewID).inserted {
                    clipView.postsBoundsChangedNotifications = true
                    tokens.append(
                        observeDismiss(name: NSView.boundsDidChangeNotification, object: clipView)
                    )
                }
                currentView = scrollView.superview
            }
        }

        tokens.append(observeDismiss(name: NSApplication.didResignActiveNotification, object: nil))
        tokens.append(observeDismiss(name: NSMenu.didBeginTrackingNotification, object: nil))

        observerBag.replace(with: tokens)
    }

    private func observeDismiss(name: Notification.Name, object: AnyObject?) -> NSObjectProtocol {
        notificationCenter.addObserver(
            forName: name,
            object: object,
            queue: nil
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.dismiss()
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.dismiss()
                }
            }
        }
    }
}
