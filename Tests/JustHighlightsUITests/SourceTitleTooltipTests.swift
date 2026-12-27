import AppKit
import AppLocalization
import CaptureEngine
import CoreModel
import Foundation
import Storage
import SwiftUI
import Testing
@testable import JustHighlightsUI

@Suite("Source Title Hover Tooltip", .serialized)
@MainActor
struct SourceTitleTooltipTests {
    // MARK: - 1. TooltipGeometry

    @Test("TooltipGeometry computes trailing and below placements with boundary fallbacks and clamping")
    func tooltipGeometryComputesTrailingAndBelowPlacementsWithBoundaryFallbacks() {
        let primaryVisible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let bubbleSize = CGSize(width: 300, height: 44)

        // 1. `.trailing` places frame at x = anchor.maxX + 6, vertically centered on anchor.midY when space permits.
        let standardAnchor = CGRect(x: 20, y: 400, width: 220, height: 32)
        let trailingFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: standardAnchor,
            bubbleSize: bubbleSize,
            visibleScreenFrame: primaryVisible,
            placement: .trailing
        )
        #expect(trailingFrame.origin.x == standardAnchor.maxX + TooltipGeometry.defaultGap)
        #expect(trailingFrame.origin.y == standardAnchor.midY - bubbleSize.height / 2)
        #expect(trailingFrame.size == bubbleSize)

        // 2. `.trailing` near right edge falls back below left-aligned (x = anchor.minX, y = anchor.minY - 6 - height).
        let rightEdgeAnchor = CGRect(x: 1120, y: 400, width: 240, height: 32)
        let rightFallbackFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: rightEdgeAnchor,
            bubbleSize: bubbleSize,
            visibleScreenFrame: primaryVisible,
            placement: .trailing
        )
        #expect(rightFallbackFrame.origin.x == rightEdgeAnchor.minX)
        #expect(rightFallbackFrame.origin.y == rightEdgeAnchor.minY - TooltipGeometry.defaultGap - bubbleSize.height)
        #expect(rightFallbackFrame.size == bubbleSize)

        // 3. `.trailing` near bottom-right corner falls back above left-aligned (y = anchor.maxY + 6)
        //    and clamps horizontally within [visible.minX + 8, visible.maxX - width - 8].
        let bottomRightAnchor = CGRect(x: 1220, y: 20, width: 200, height: 32)
        let bottomRightFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: bottomRightAnchor,
            bubbleSize: bubbleSize,
            visibleScreenFrame: primaryVisible,
            placement: .trailing
        )
        let minAllowedX = primaryVisible.minX + TooltipGeometry.defaultScreenMargin
        let maxAllowedX = primaryVisible.maxX - bubbleSize.width - TooltipGeometry.defaultScreenMargin
        #expect(bottomRightFrame.origin.y == bottomRightAnchor.maxY + TooltipGeometry.defaultGap)
        #expect(bottomRightFrame.origin.x >= minAllowedX)
        #expect(bottomRightFrame.origin.x <= maxAllowedX)
        #expect(bottomRightFrame.origin.x == maxAllowedX)

        // 4. `.below` places frame at x = anchor.minX, y = anchor.minY - 6 - height;
        //    flips above when anchor.minY - 6 - height < visible.minY + 8.
        let headerAnchor = CGRect(x: 320, y: 760, width: 280, height: 24)
        let belowFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: headerAnchor,
            bubbleSize: CGSize(width: 340, height: 60),
            visibleScreenFrame: primaryVisible,
            placement: .below
        )
        #expect(belowFrame.origin.x == headerAnchor.minX)
        #expect(belowFrame.origin.y == headerAnchor.minY - TooltipGeometry.defaultGap - 60)

        let lowAnchor = CGRect(x: 320, y: 24, width: 280, height: 24)
        let flippedAboveFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: lowAnchor,
            bubbleSize: CGSize(width: 340, height: 60),
            visibleScreenFrame: primaryVisible,
            placement: .below
        )
        #expect(flippedAboveFrame.origin.x == lowAnchor.minX)
        #expect(flippedAboveFrame.origin.y == lowAnchor.maxY + TooltipGeometry.defaultGap)

        // 5. Secondary display with non-zero origin and oversized / non-finite inputs clamp cleanly within margins.
        let secondaryVisible = CGRect(x: 1440, y: 100, width: 1200, height: 800)
        let secondaryAnchor = CGRect(x: 2500, y: 120, width: 120, height: 28)
        let oversizedFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: secondaryAnchor,
            bubbleSize: CGSize(width: 1800, height: 1100),
            visibleScreenFrame: secondaryVisible,
            placement: .trailing
        )
        assertFiniteAndWithinMargins(oversizedFrame, visibleFrame: secondaryVisible, margin: TooltipGeometry.defaultScreenMargin)

        let nonFiniteFrame = TooltipGeometry.panelFrame(
            anchorScreenRect: CGRect(
                x: CGFloat.nan,
                y: CGFloat.infinity,
                width: -CGFloat.infinity,
                height: CGFloat.nan
            ),
            bubbleSize: CGSize(width: CGFloat.infinity, height: CGFloat.nan),
            visibleScreenFrame: secondaryVisible,
            placement: .below,
            gap: .nan,
            screenMargin: .infinity
        )
        assertFiniteAndWithinMargins(nonFiniteFrame, visibleFrame: secondaryVisible, margin: TooltipGeometry.defaultScreenMargin)
    }

    // MARK: - 2. TextTruncationEvaluator

    @Test("TextTruncationEvaluator handles standard tolerance and combined header filters")
    func textTruncationEvaluatorHandlesStandardToleranceAndCombinedHeaderFilters() {
        #expect(TextTruncationEvaluator.defaultTolerance == 0.5)
        #expect(TextTruncationEvaluator.trailingEllipsisReserve == 12)

        // Invalid / non-positive / non-finite widths never report truncated.
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: 0, renderedWidth: 100) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: 100, renderedWidth: 0) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: -10, renderedWidth: 100) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: 100, renderedWidth: -5) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: .nan, renderedWidth: 100) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: 100, renderedWidth: .infinity) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: .infinity, renderedWidth: 100) == false)

        // Exact fit & within 0.5pt tolerance -> false; beyond tolerance -> true.
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: 180, renderedWidth: 180) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: 180.4, renderedWidth: 180) == false)
        #expect(TextTruncationEvaluator.isTruncated(intrinsicWidth: 181.0, renderedWidth: 180) == true)

        // Combined single-source header evaluation:
        // a) Full header fits -> false
        #expect(
            TextTruncationEvaluator.isSingleSourceHeaderTruncated(
                fullHeaderIntrinsicWidth: 180,
                sourcePrefixIntrinsicWidth: 180,
                renderedWidth: 200,
                hasTrailingSegments: false
            ) == false
        )

        // b) Pure single source overflows -> true
        #expect(
            TextTruncationEvaluator.isSingleSourceHeaderTruncated(
                fullHeaderIntrinsicWidth: 260,
                sourcePrefixIntrinsicWidth: 260,
                renderedWidth: 200,
                hasTrailingSegments: false
            ) == true
        )

        // c) Short source + long trailing tag -> false (source fits completely before ellipsis)
        #expect(
            TextTruncationEvaluator.isSingleSourceHeaderTruncated(
                fullHeaderIntrinsicWidth: 260,
                sourcePrefixIntrinsicWidth: 110,
                renderedWidth: 200,
                hasTrailingSegments: true
            ) == false
        )

        // d) Source + annotation + trailing tag where 195 + 12 > 200 - 0.5 -> true
        #expect(
            TextTruncationEvaluator.isSingleSourceHeaderTruncated(
                fullHeaderIntrinsicWidth: 310,
                sourcePrefixIntrinsicWidth: 195,
                renderedWidth: 200,
                hasTrailingSegments: true
            ) == true
        )
    }

    // MARK: - 3. TooltipHoverDelayPolicy

    @Test("TooltipHoverDelayPolicy switches between cold and warm delays")
    func hoverDelayPolicySwitchesBetweenColdAndWarmDelays() {
        let timings = TooltipHoverTimings.default
        #expect(timings.coldDelay == 0.30)
        #expect(timings.warmDelay == 0.06)
        #expect(timings.warmWindow == 0.25)
        #expect(timings.fadeInDuration == 0.12)

        // Initially -> coldDelay (0.30)
        #expect(
            TooltipHoverDelayPolicy.delay(
                now: 10.0,
                isCurrentlyVisible: false,
                lastDismissedAt: nil,
                timings: timings
            ) == 0.30
        )

        // While visible -> warmDelay (0.06)
        #expect(
            TooltipHoverDelayPolicy.delay(
                now: 10.0,
                isCurrentlyVisible: true,
                lastDismissedAt: nil,
                timings: timings
            ) == 0.06
        )

        // Within 0.25s after dismiss (0.15s) -> warmDelay (0.06)
        #expect(
            TooltipHoverDelayPolicy.delay(
                now: 10.15,
                isCurrentlyVisible: false,
                lastDismissedAt: 10.0,
                timings: timings
            ) == 0.06
        )

        // Exact warm-window half-open boundary (0.25s) -> coldDelay (0.30)
        #expect(
            TooltipHoverDelayPolicy.delay(
                now: 10.25,
                isCurrentlyVisible: false,
                lastDismissedAt: 10.0,
                timings: timings
            ) == 0.30
        )

        // Beyond 0.25s after dismiss (0.26s) -> coldDelay (0.30)
        #expect(
            TooltipHoverDelayPolicy.delay(
                now: 10.26,
                isCurrentlyVisible: false,
                lastDismissedAt: 10.0,
                timings: timings
            ) == 0.30
        )
    }

    // MARK: - 4. Panel Controller Lifecycle & Reuse

    @Test("FloatingTooltipPanelController respects delays, cancels pending, updates active, and reuses a single panel")
    func panelControllerRespectsDelaysCancelsPendingAndReusesSinglePanel() async {
        let (window, anchorA, anchorB) = makeHostedAnchors()
        defer { window.close() }

        var currentTime: TimeInterval = 100.0
        let timings = TooltipHoverTimings(
            coldDelay: 0.04,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )
        let center = NotificationCenter()
        let controller = FloatingTooltipPanelController(
            timings: timings,
            now: { currentTime },
            notificationCenter: center,
            canPresentInWindow: { _ in true }
        )
        defer { controller.dismiss() }

        // Empty or whitespace-only text is ignored.
        controller.hoverEntered(targetID: "row.empty", text: "", placement: .trailing, anchorView: anchorA)
        #expect(controller.pendingTargetID == nil)
        #expect(controller.isVisible == false)

        controller.hoverEntered(targetID: "row.space", text: "   \n\t  ", placement: .trailing, anchorView: anchorA)
        #expect(controller.pendingTargetID == nil)
        #expect(controller.isVisible == false)

        // hoverEntered sets pendingTargetID and does NOT show immediately; hoverExited before delay cancels.
        controller.hoverEntered(targetID: "row.cancel", text: "Cancelled Title", placement: .trailing, anchorView: anchorA)
        #expect(controller.pendingTargetID == "row.cancel")
        #expect(controller.isVisible == false)

        controller.hoverExited(targetID: "row.cancel")
        #expect(controller.pendingTargetID == nil)
        try? await Task.sleep(for: .milliseconds(60))
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)

        // Waiting past coldDelay displays the tooltip and configures non-activating panel attributes.
        controller.hoverEntered(targetID: "row.1", text: "Long Title 1", placement: .trailing, anchorView: anchorA)
        #expect(controller.pendingTargetID == "row.1")
        #expect(controller.isVisible == false)

        await waitUntil { controller.isVisible && controller.activeTargetID == "row.1" }
        #expect(controller.isVisible == true)
        #expect(controller.activeTargetID == "row.1")
        #expect(controller.displayedText == "Long Title 1")
        #expect(controller.pendingTargetID == nil)

        let firstPanel = controller.panel
        #expect(firstPanel != nil)
        let shortHeight = firstPanel?.frame.height ?? 0
        if let firstPanel {
            #expect(firstPanel.ignoresMouseEvents == true)
            #expect(firstPanel.canBecomeKey == false)
            #expect(firstPanel.canBecomeMain == false)
            #expect(firstPanel.hasShadow == true)
            #expect(firstPanel.hidesOnDeactivate == true)
            #expect(firstPanel.frame.width > 40)
            #expect(firstPanel.frame.width < FloatingTooltipBubbleView.maxBubbleWidth)
            #expect(shortHeight > 20)
            #expect(shortHeight < 50)
        }

        // Switching to row.2 while visible reuses the same panel instance and updates after warmDelay.
        currentTime += 0.05
        let longWrappingTitle = "A Very Long Research Paper Title About Knowledge Management Systems, Typography, and Archival Reading Workflows in Desktop Applications"
        controller.hoverEntered(targetID: "row.2", text: longWrappingTitle, placement: .trailing, anchorView: anchorB)
        #expect(controller.pendingTargetID == "row.2")

        await waitUntil { controller.activeTargetID == "row.2" }
        #expect(controller.isVisible == true)
        #expect(controller.activeTargetID == "row.2")
        #expect(controller.displayedText == longWrappingTitle)
        #expect(controller.panel === firstPanel)
        if let panel = controller.panel {
            #expect(panel.frame.width <= FloatingTooltipBubbleView.maxBubbleWidth)
            #expect(panel.frame.height > shortHeight + 12)
            #expect(panel.frame.height <= FloatingTooltipBubbleView.maxBubbleHeight)
        }

        // Extremely long text safely caps within maxBubbleWidth x maxBubbleHeight and syncs host appearance.
        window.appearance = NSAppearance(named: .darkAqua)
        let extremeTitle = String(repeating: "ArchivalHighlightSourceTitleSegment ", count: 60)
        controller.updateTargetIfActive(
            targetID: "row.2",
            text: extremeTitle,
            isTruncated: true,
            placement: .trailing,
            anchorView: anchorB
        )
        if let panel = controller.panel {
            #expect(panel.frame.width <= FloatingTooltipBubbleView.maxBubbleWidth)
            #expect(panel.frame.height <= FloatingTooltipBubbleView.maxBubbleHeight)
            #expect(panel.frame.height > 100)
            #expect(panel.appearance?.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        }

        // updateTargetIfActive updates displayedText when still truncated, and dismisses when no longer truncated.
        controller.updateTargetIfActive(
            targetID: "row.2",
            text: "Renamed Title",
            isTruncated: true,
            placement: .trailing,
            anchorView: anchorB
        )
        #expect(controller.isVisible == true)
        #expect(controller.activeTargetID == "row.2")
        #expect(controller.displayedText == "Renamed Title")

        controller.updateTargetIfActive(
            targetID: "row.2",
            text: "Renamed Title",
            isTruncated: false,
            placement: .trailing,
            anchorView: anchorB
        )
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.displayedText == nil)

        // updateTargetIfActive cancels a pending delayed tooltip when it becomes non-truncated.
        currentTime += 1.0
        controller.hoverEntered(targetID: "row.pending", text: "Pending Title", placement: .trailing, anchorView: anchorA)
        #expect(controller.pendingTargetID == "row.pending")
        controller.updateTargetIfActive(
            targetID: "row.pending",
            text: "Pending Title",
            isTruncated: false,
            placement: .trailing,
            anchorView: anchorA
        )
        #expect(controller.pendingTargetID == nil)
        try? await Task.sleep(for: .milliseconds(60))
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
    }

    // MARK: - 5. Auto-Dismiss Notifications

    @Test("FloatingTooltipPanelController auto-dismisses active and pending tooltips on window, app, menu, and scroll events")
    func panelControllerAutoDismissesOnWindowAppMenuAndScrollEvents() async {
        let (window, scrollView, anchorView) = makeHostedScrollableAnchor()
        defer { window.close() }

        let timings = TooltipHoverTimings(
            coldDelay: 0.03,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )
        let center = NotificationCenter()
        let controller = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: center,
            canPresentInWindow: { _ in true }
        )
        defer { controller.dismiss() }

        let triggers: [(label: String, name: Notification.Name, object: AnyObject?)] = [
            ("windowDidResignKey", NSWindow.didResignKeyNotification, window),
            ("windowDidMove", NSWindow.didMoveNotification, window),
            ("windowDidResize", NSWindow.didResizeNotification, window),
            ("windowWillClose", NSWindow.willCloseNotification, window),
            ("windowWillBeginSheet", NSWindow.willBeginSheetNotification, window),
            ("appDidResignActive", NSApplication.didResignActiveNotification, NSApp),
            ("menuDidBeginTracking", NSMenu.didBeginTrackingNotification, NSMenu()),
            ("scrollBoundsDidChange", NSView.boundsDidChangeNotification, scrollView.contentView)
        ]

        for trigger in triggers {
            // Active visible tooltip dismisses immediately.
            let activeID = "active.\(trigger.label)"
            controller.hoverEntered(
                targetID: activeID,
                text: "Active Tooltip \(trigger.label)",
                placement: .trailing,
                anchorView: anchorView
            )
            await waitUntil { controller.isVisible && controller.activeTargetID == activeID }
            #expect(controller.isVisible == true, "Expected active tooltip before \(trigger.label)")
            #expect(controller.activeTargetID == activeID)

            center.post(name: trigger.name, object: trigger.object)
            #expect(controller.isVisible == false, "Expected active tooltip dismissed on \(trigger.label)")
            #expect(controller.activeTargetID == nil)
            #expect(controller.pendingTargetID == nil)

            // Pending delayed tooltip cancels immediately and does not appear after waiting past coldDelay.
            controller.hoverEntered(
                targetID: "pending.\(trigger.label)",
                text: "Pending Tooltip \(trigger.label)",
                placement: .trailing,
                anchorView: anchorView
            )
            #expect(controller.pendingTargetID == "pending.\(trigger.label)")
            #expect(controller.isVisible == false)

            center.post(name: trigger.name, object: trigger.object)
            #expect(controller.pendingTargetID == nil, "Expected pending tooltip cancelled on \(trigger.label)")

            try? await Task.sleep(for: .milliseconds(55))
            await Task.yield()
            #expect(controller.isVisible == false, "Expected cancelled pending tooltip to stay hidden after \(trigger.label)")
            #expect(controller.activeTargetID == nil)
        }
    }

    // MARK: - 5b. Host Window Eligibility & Sheet Guard

    @Test("FloatingTooltipPanelController guards against inactive, non-key, and sheet-occluded windows")
    func panelControllerGuardsAgainstIneligibleAndSheetOccludedWindows() async {
        let (window, anchorA, _) = makeHostedAnchors()
        defer { window.close() }

        // 1. Default presentation guard rejects inactive app / non-key headless window.
        #expect(FloatingTooltipPanelController.defaultCanPresentInWindow(window) == false)

        let timings = TooltipHoverTimings(
            coldDelay: 0.03,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )

        // 2. hoverEntered ignores an ineligible window without scheduling or presenting.
        let blockedController = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: NotificationCenter(),
            canPresentInWindow: { _ in false }
        )
        defer { blockedController.dismiss() }

        blockedController.hoverEntered(
            targetID: "row.blocked",
            text: "Should Not Present",
            placement: .trailing,
            anchorView: anchorA
        )
        #expect(blockedController.pendingTargetID == nil)
        #expect(blockedController.isVisible == false)
        try? await Task.sleep(for: .milliseconds(55))
        #expect(blockedController.isVisible == false)
        #expect(blockedController.activeTargetID == nil)

        // 3. updateTargetIfActive dismisses an active tooltip and cancels a pending tooltip if eligibility turns false.
        var isWindowEligible = true
        let center = NotificationCenter()
        let dynamicController = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: center,
            canPresentInWindow: { _ in isWindowEligible }
        )
        defer { dynamicController.dismiss() }

        dynamicController.hoverEntered(
            targetID: "row.dynamic",
            text: "Initially Eligible Title",
            placement: .trailing,
            anchorView: anchorA
        )
        await waitUntil { dynamicController.isVisible && dynamicController.activeTargetID == "row.dynamic" }
        #expect(dynamicController.isVisible == true)

        isWindowEligible = false
        dynamicController.updateTargetIfActive(
            targetID: "row.dynamic",
            text: "Updated While Ineligible",
            isTruncated: true,
            placement: .trailing,
            anchorView: anchorA
        )
        #expect(dynamicController.isVisible == false)
        #expect(dynamicController.activeTargetID == nil)
        #expect(dynamicController.displayedText == nil)

        // Pending tooltip also cancels when eligibility flips to false before commit.
        isWindowEligible = true
        dynamicController.hoverEntered(
            targetID: "row.pending.dynamic",
            text: "Pending Before Ineligible",
            placement: .trailing,
            anchorView: anchorA
        )
        #expect(dynamicController.pendingTargetID == "row.pending.dynamic")
        isWindowEligible = false
        dynamicController.updateTargetIfActive(
            targetID: "row.pending.dynamic",
            text: "Pending Updated While Ineligible",
            isTruncated: true,
            placement: .trailing,
            anchorView: anchorA
        )
        #expect(dynamicController.pendingTargetID == nil)
        try? await Task.sleep(for: .milliseconds(55))
        #expect(dynamicController.isVisible == false)

        // 4. NSWindow.willBeginSheetNotification immediately dismisses active and cancels pending tooltips.
        isWindowEligible = true
        dynamicController.hoverEntered(
            targetID: "row.sheet.active",
            text: "Visible Before Sheet",
            placement: .trailing,
            anchorView: anchorA
        )
        await waitUntil { dynamicController.isVisible && dynamicController.activeTargetID == "row.sheet.active" }
        #expect(dynamicController.isVisible == true)

        center.post(name: NSWindow.willBeginSheetNotification, object: window)
        #expect(dynamicController.isVisible == false)
        #expect(dynamicController.activeTargetID == nil)
        #expect(dynamicController.pendingTargetID == nil)

        dynamicController.hoverEntered(
            targetID: "row.sheet.pending",
            text: "Pending Before Sheet",
            placement: .trailing,
            anchorView: anchorA
        )
        #expect(dynamicController.pendingTargetID == "row.sheet.pending")

        center.post(name: NSWindow.willBeginSheetNotification, object: window)
        #expect(dynamicController.pendingTargetID == nil)
        try? await Task.sleep(for: .milliseconds(55))
        #expect(dynamicController.isVisible == false)
        #expect(dynamicController.activeTargetID == nil)

        // 5. Returning to the active target clears scroll observers attached only for a canceled pending target.
        let scrollWindow = NSWindow(
            contentRect: NSRect(x: 100, y: 200, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        scrollWindow.isReleasedWhenClosed = false
        defer { scrollWindow.close() }
        let rootContainer = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let staticAnchor = NSView(frame: NSRect(x: 16, y: 250, width: 220, height: 32))
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 220))
        let docView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        let scrollAnchor = NSView(frame: NSRect(x: 16, y: 120, width: 220, height: 32))
        docView.addSubview(scrollAnchor)
        scrollView.documentView = docView
        rootContainer.addSubview(staticAnchor)
        rootContainer.addSubview(scrollView)
        scrollWindow.contentView = rootContainer
        scrollWindow.orderBack(nil)

        dynamicController.hoverEntered(
            targetID: "header.static",
            text: "Static Header Title",
            placement: .below,
            anchorView: staticAnchor
        )
        await waitUntil { dynamicController.isVisible && dynamicController.activeTargetID == "header.static" }
        #expect(dynamicController.isVisible == true)

        // Start pending hover on a scrollable anchor, then immediately return to the active static anchor.
        dynamicController.hoverEntered(
            targetID: "row.scrollable",
            text: "Scrollable Row Title",
            placement: .trailing,
            anchorView: scrollAnchor
        )
        #expect(dynamicController.pendingTargetID == "row.scrollable")

        dynamicController.hoverEntered(
            targetID: "header.static",
            text: "Static Header Title",
            placement: .below,
            anchorView: staticAnchor
        )
        #expect(dynamicController.pendingTargetID == nil)
        #expect(dynamicController.isVisible == true)

        // Scrolling the canceled pending anchor's clipView must not dismiss the unrelated active tooltip.
        center.post(name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        #expect(dynamicController.isVisible == true)
        #expect(dynamicController.activeTargetID == "header.static")
    }

    // MARK: - 6. TooltipAnchorView Hit-Testing

    @Test("TooltipAnchorView captures anchor NSView and does not intercept hit testing")
    func tooltipAnchorViewDoesNotInterceptHitTesting() {
        let anchorBox = TooltipAnchorBox()
        let rootView = ZStack {
            Button("Source Row Action") {}
                .frame(width: 180, height: 32)
                .overlay(TooltipAnchorView(anchorBox: anchorBox))
        }
        .frame(width: 220, height: 60)

        let window = makeHostedSwiftUIWindow(rootView: rootView, size: NSSize(width: 220, height: 60))
        defer { window.close() }

        #expect(anchorBox.view != nil)
        #expect(anchorBox.view?.window === window)
        #expect(anchorBox.view?.hitTest(NSPoint(x: 10, y: 10)) == nil)
    }

    // MARK: - 7. SingleLineTruncationObserver

    @Test("SingleLineTruncationObserver detects long English and CJK titles while ignoring short titles and updates on container resize")
    func singleLineTruncationObserverDetectsLongEnglishAndCJKWhileIgnoringShortTitles() async {
        SageFontRegistrar.registerFontsIfNeeded()

        final class HarnessState: ObservableObject {
            @Published var title: String
            @Published var width: CGFloat

            init(title: String, width: CGFloat) {
                self.title = title
                self.width = width
            }
        }

        struct HarnessView: View {
            @ObservedObject var state: HarnessState
            let onTruncationChange: (Bool) -> Void

            var body: some View {
                HStack(spacing: 0) {
                    Text(state.title)
                        .sageText(.bodySm)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .observeSingleLineTruncation(
                            text: state.title,
                            style: .bodySm,
                            onChange: onTruncationChange
                        )
                    Spacer(minLength: 0)
                }
                .frame(width: state.width, alignment: .leading)
                .padding(8)
            }
        }

        let state = HarnessState(title: "Apple Notes", width: 150)
        var latestTruncation: Bool?

        let window = makeHostedSwiftUIWindow(
            rootView: HarnessView(state: state) { truncated in
                latestTruncation = truncated
            },
            size: NSSize(width: 700, height: 80)
        )
        defer { window.close() }

        // 1. Short English title: "Apple Notes" -> not truncated at 150pt
        renderHostedWindow(window)
        await waitUntil { latestTruncation != nil }
        #expect(latestTruncation == false)

        // 2. Medium-short English title: "SwiftUI Layout Guide" -> not truncated at 150pt
        state.title = "SwiftUI Layout Guide"
        renderHostedWindow(window)
        await waitUntil(timeout: .milliseconds(200)) { latestTruncation == true }
        #expect(latestTruncation == false)

        // 3. Long English PDF title -> truncated at 150pt
        let longEnglishTitle = "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"
        state.title = longEnglishTitle
        renderHostedWindow(window)
        await waitUntil { latestTruncation == true }
        #expect(latestTruncation == true)

        // Reset to short title so CJK proves a genuine false -> true transition
        state.title = "Apple Notes"
        renderHostedWindow(window)
        await waitUntil { latestTruncation == false }
        #expect(latestTruncation == false)

        // 4. Long CJK PDF title -> truncated at 150pt
        state.title = "深度阅读与知识卡片工作流：从摘录到长文写作的系统化实践指南（2026修订版）.pdf"
        renderHostedWindow(window)
        await waitUntil { latestTruncation == true }
        #expect(latestTruncation == true)

        // 5. Switch back to long English title and widen container to 600pt -> flips back to false
        state.title = longEnglishTitle
        renderHostedWindow(window)
        await waitUntil { latestTruncation == true }
        #expect(latestTruncation == true)

        state.width = 600
        renderHostedWindow(window)
        await waitUntil { latestTruncation == false }
        #expect(latestTruncation == false)
    }

    // MARK: - 8. SidebarSourceRow Integration & Tooltip Helper

    @Test("SidebarSourceRow tooltip target tracks truncation and dismisses on click or menu hover")
    func sidebarSourceRowTooltipTargetTracksTruncationAndDismissesOnClickOrMenuHover() async throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let shortTitle = "Apple Notes"
        let longTitle = "Distributed Systems: Principles and Paradigms (3rd Edition).pdf"

        let shortCaptured = CapturedSource(
            kind: .app,
            title: shortTitle,
            url: nil,
            filePath: nil,
            appName: "Notes",
            appBundleID: "com.apple.Notes",
            canonicalKey: "app:notes"
        )
        let longCaptured = CapturedSource(
            kind: .pdf,
            title: longTitle,
            url: nil,
            filePath: "/books/distributed-systems.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/distributed-systems.pdf"
        )

        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Short quote", source: shortCaptured, capturedAt: Date(timeIntervalSince1970: 100)),
            note: "",
            tagNames: []
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Long quote", source: longCaptured, capturedAt: Date(timeIntervalSince1970: 200)),
            note: "",
            tagNames: []
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let shortSummary = try #require(vm.sources.first(where: { $0.source.title == shortTitle }))
        let longSummary = try #require(vm.sources.first(where: { $0.source.title == longTitle }))

        let timings = TooltipHoverTimings(
            coldDelay: 0.03,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )
        let center = NotificationCenter()
        let controller = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: center,
            canPresentInWindow: { _ in true }
        )
        defer { controller.dismiss() }

        let sidebarRoot = SidebarView(vm: vm)
            .frame(width: MainWindowLayout.sidebarWidth, height: 600)
            .environment(\.floatingTooltipControllerOverride, controller)

        let window = makeHostedSwiftUIWindow(
            rootView: sidebarRoot,
            size: NSSize(width: MainWindowLayout.sidebarWidth, height: 600)
        )
        defer { window.close() }

        // Verify sidebar renders both sources cleanly and clicking selects the source via vm.filter.
        #expect(vm.filteredSourcesForSidebar.map(\.source.title).contains(shortTitle))
        #expect(vm.filteredSourcesForSidebar.map(\.source.title).contains(longTitle))

        let anchorViews = collectPassThroughAnchorViews(in: window.contentView)
            .sorted { lhs, rhs in
                lhs.convert(lhs.bounds, to: nil).midY > rhs.convert(rhs.bounds, to: nil).midY
            }
        #expect(anchorViews.count >= 2)
        for anchor in anchorViews {
            #expect(anchor.hitTest(NSPoint(x: 10, y: 10)) == nil)
        }

        let topSourceID = try #require(vm.filteredSourcesForSidebar.first?.id)
        let topRowAnchor = try #require(anchorViews.first)
        let longRowAnchor = topSourceID == longSummary.id ? topRowAnchor : anchorViews[1]

        // Clicking the hosted SidebarSourceRow passes through TooltipAnchorView and selects the source via vm.filter.
        let clickPointInWindow = longRowAnchor.convert(
            NSPoint(x: longRowAnchor.bounds.minX + 36, y: longRowAnchor.bounds.midY),
            to: nil
        )
        sendLeftClick(to: window, atWindowPoint: clickPointInWindow)
        await waitUntil { vm.filter == .source(longSummary.id) }
        #expect(vm.filter == .source(longSummary.id))

        // Verify unique stable target IDs per source UUID.
        let shortTargetID = SidebarSourceRowTooltipHelper.targetID(for: shortSummary.id)
        let longTargetID = SidebarSourceRowTooltipHelper.targetID(for: longSummary.id)
        #expect(shortTargetID == SidebarSourceRowTooltipHelper.targetID(for: shortSummary.id))
        #expect(longTargetID == SidebarSourceRowTooltipHelper.targetID(for: longSummary.id))
        #expect(shortTargetID != longTargetID)

        let rowAnchor = longRowAnchor

        // Hovering a non-truncated source does NOT schedule or display a tooltip.
        SidebarSourceRowTooltipHelper.handleMainHoverChanged(
            isHovering: true,
            isTruncated: false,
            summary: shortSummary,
            anchorView: rowAnchor,
            controller: controller
        )
        #expect(controller.pendingTargetID == nil)
        #expect(controller.isVisible == false)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(controller.isVisible == false)

        // Hovering a truncated source schedules and shows the full source title.
        SidebarSourceRowTooltipHelper.handleMainHoverChanged(
            isHovering: true,
            isTruncated: true,
            summary: longSummary,
            anchorView: rowAnchor,
            controller: controller
        )
        #expect(controller.pendingTargetID == longTargetID)
        await waitUntil { controller.isVisible && controller.activeTargetID == longTargetID }
        #expect(controller.isVisible == true)
        #expect(controller.displayedText == longTitle)

        // Hovering the trailing `···` menu immediately dismisses the active tooltip.
        SidebarSourceRowTooltipHelper.handleTrailingMenuHoverChanged(
            isHovering: true,
            sourceID: longSummary.id,
            controller: controller
        )
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // Re-show and verify clicking the source immediately dismisses the tooltip.
        SidebarSourceRowTooltipHelper.handleMainHoverChanged(
            isHovering: true,
            isTruncated: true,
            summary: longSummary,
            anchorView: rowAnchor,
            controller: controller
        )
        await waitUntil { controller.isVisible && controller.activeTargetID == longTargetID }
        #expect(controller.isVisible == true)

        SidebarSourceRowTooltipHelper.handleSourceClicked(
            sourceID: longSummary.id,
            controller: controller
        )
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)
    }

    // MARK: - 9. Middle Pane Single-Source Header Context

    @Test("singleSourceHeaderTooltipContext resolves accurately across all filter states")
    func singleSourceHeaderTooltipContextResolvesAcrossAllFilterStates() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let title1 = "Distributed Systems: Principles and Paradigms (3rd Edition).pdf"
        let title2 = "Apple Notes"
        let tagName = "systems"

        let source1 = CapturedSource(
            kind: .pdf,
            title: title1,
            url: nil,
            filePath: "/books/distributed-systems.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/distributed-systems.pdf"
        )
        let source2 = CapturedSource(
            kind: .app,
            title: title2,
            url: nil,
            filePath: nil,
            appName: "Notes",
            appBundleID: "com.apple.Notes",
            canonicalKey: "app:notes"
        )

        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Consensus quote", source: source1, capturedAt: Date(timeIntervalSince1970: 100)),
            note: "Important note",
            tagNames: [tagName]
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Short note quote", source: source2, capturedAt: Date(timeIntervalSince1970: 200)),
            note: "",
            tagNames: []
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let s1 = try #require(vm.sources.first(where: { $0.source.title == title1 }))
        let s2 = try #require(vm.sources.first(where: { $0.source.title == title2 }))
        let t1 = try #require(vm.tags.first(where: { $0.tag.name == tagName }))
        let annotatedLabel = L10n.Sidebar.annotated(language: .en)

        // 1. `.all` -> nil
        vm.filter = .all
        #expect(HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en) == nil)

        // 2. Annotated only -> nil
        vm.filter = HighlightFilter(annotationScope: .annotated)
        #expect(HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en) == nil)

        // 3. Multi-source selection -> nil
        vm.filter = HighlightFilter(sourceIDs: [s1.id, s2.id])
        #expect(HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en) == nil)

        // 4. Pure single source -> non-nil
        vm.filter = HighlightFilter(sourceIDs: [s1.id])
        let pureContext = try #require(HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en))
        #expect(pureContext.fullSourceTitle == s1.source.title)
        #expect(pureContext.displayedHeaderTitle == s1.source.title)
        #expect(pureContext.sourcePrefixTitle == s1.source.title)
        #expect(pureContext.hasTrailingSegments == false)

        // 5. Single source + annotated
        vm.filter = HighlightFilter(annotationScope: .annotated, sourceIDs: [s1.id])
        let annotatedContext = try #require(HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en))
        #expect(annotatedContext.fullSourceTitle == s1.source.title)
        #expect(annotatedContext.sourcePrefixTitle == "\(annotatedLabel) · \(s1.source.title)")
        #expect(annotatedContext.displayedHeaderTitle == "\(annotatedLabel) · \(s1.source.title)")
        #expect(annotatedContext.hasTrailingSegments == false)

        // 6. Single source + annotated + tag
        vm.filter = HighlightFilter(annotationScope: .annotated, sourceIDs: [s1.id], tagIDs: [t1.id])
        let combinedContext = try #require(HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en))
        #expect(combinedContext.fullSourceTitle == s1.source.title)
        #expect(combinedContext.sourcePrefixTitle == "\(annotatedLabel) · \(s1.source.title)")
        #expect(combinedContext.displayedHeaderTitle == "\(annotatedLabel) · \(s1.source.title) · #\(t1.tag.name)")
        #expect(combinedContext.hasTrailingSegments == true)

        // 7. Transient missing activeSourceSummary (unknown source UUID) -> nil
        vm.filter = HighlightFilter(sourceIDs: [UUID()])
        #expect(HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en) == nil)
    }

    // MARK: - 10. Middle Header Truncation Observer (Combined Filters & Live Resize)

    @Test("Middle header truncation ignores trailing tag overflow for short source and flips on live resize")
    func middleHeaderTruncationHandlesCombinedShortSourceWithLongTagAndLiveResize() async {
        SageFontRegistrar.registerFontsIfNeeded()

        final class HeaderHarnessState: ObservableObject {
            @Published var context: SingleSourceHeaderTooltipContext
            @Published var width: CGFloat

            init(context: SingleSourceHeaderTooltipContext, width: CGFloat) {
                self.context = context
                self.width = width
            }
        }

        struct HeaderHarnessView: View {
            @ObservedObject var state: HeaderHarnessState
            let onTruncationChange: (Bool) -> Void

            var body: some View {
                HStack(spacing: 0) {
                    Text(state.context.displayedHeaderTitle)
                        .sageText(.titleLg, color: SageColors.onSurface)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .observeSingleLineTruncation(
                            text: state.context.displayedHeaderTitle,
                            style: .titleLg,
                            prefixText: state.context.sourcePrefixTitle,
                            hasTrailingSegments: state.context.hasTrailingSegments,
                            onChange: onTruncationChange
                        )
                    Spacer(minLength: 0)
                }
                .frame(width: state.width, alignment: .leading)
                .padding(.horizontal, SageSpacing.gutterXL)
            }
        }

        let shortSourceTitle = "Apple Notes"
        let longTagSuffix = "#very-long-tag-name-that-overflows-the-subheader-width"
        let shortSourceWithLongTag = SingleSourceHeaderTooltipContext(
            fullSourceTitle: shortSourceTitle,
            displayedHeaderTitle: "\(shortSourceTitle) · \(longTagSuffix)",
            sourcePrefixTitle: shortSourceTitle,
            hasTrailingSegments: true
        )

        let annotatedLabel = L10n.Sidebar.annotated(language: .en)
        let longSourceTitle = "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"
        let longSourcePrefix = "\(annotatedLabel) · \(longSourceTitle)"
        let longSourceCombined = SingleSourceHeaderTooltipContext(
            fullSourceTitle: longSourceTitle,
            displayedHeaderTitle: "\(longSourcePrefix) · #systems",
            sourcePrefixTitle: longSourcePrefix,
            hasTrailingSegments: true
        )

        let state = HeaderHarnessState(context: shortSourceWithLongTag, width: 320)
        var latestTruncation: Bool?

        let window = makeHostedSwiftUIWindow(
            rootView: HeaderHarnessView(state: state) { truncated in
                latestTruncation = truncated
            },
            size: NSSize(width: 1080, height: 80)
        )
        defer { window.close() }

        // 1. Narrow 320pt header with short source + long trailing tag -> false (only tag overflows)
        renderHostedWindow(window)
        await waitUntil { latestTruncation != nil }
        await waitUntil(timeout: .milliseconds(200)) { latestTruncation == true }
        #expect(latestTruncation == false)

        // 2. Narrow 320pt header with long source + annotated + tag -> true
        state.context = longSourceCombined
        renderHostedWindow(window)
        await waitUntil { latestTruncation == true }
        #expect(latestTruncation == true)

        // 3. Widening the same long single-source header from 320pt to 960pt flips isTruncated to false
        state.width = 960
        renderHostedWindow(window)
        await waitUntil { latestTruncation == false }
        #expect(latestTruncation == false)
    }

    // MARK: - 11. HighlightListView Header Tooltip Integration & Lifecycle

    @Test("HighlightListView header tooltip shows fullSourceTitle below anchor and dismisses on resize or filter change")
    func highlightListHeaderTooltipLifecycleFollowsSingleSourceSelectionAndTruncation() async throws {
        SageFontRegistrar.registerFontsIfNeeded()

        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let longTitle = "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"
        let secondTitle = "Apple Notes"

        let source1 = CapturedSource(
            kind: .pdf,
            title: longTitle,
            url: nil,
            filePath: "/books/distributed-systems.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/distributed-systems.pdf"
        )
        let source2 = CapturedSource(
            kind: .app,
            title: secondTitle,
            url: nil,
            filePath: nil,
            appName: "Notes",
            appBundleID: "com.apple.Notes",
            canonicalKey: "app:notes"
        )

        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Consensus quote", source: source1, capturedAt: Date(timeIntervalSince1970: 100)),
            note: "Annotated note",
            tagNames: ["systems"]
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Notes quote", source: source2, capturedAt: Date(timeIntervalSince1970: 200)),
            note: "",
            tagNames: []
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let s1 = try #require(vm.sources.first(where: { $0.source.title == longTitle }))
        let s2 = try #require(vm.sources.first(where: { $0.source.title == secondTitle }))
        let t1 = try #require(vm.tags.first(where: { $0.tag.name == "systems" }))

        vm.filter = HighlightFilter(annotationScope: .annotated, sourceIDs: [s1.id], tagIDs: [t1.id])
        vm.reload()

        let timings = TooltipHoverTimings(
            coldDelay: 0.03,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )
        let center = NotificationCenter()
        let controller = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: center,
            canPresentInWindow: { _ in true }
        )
        defer { controller.dismiss() }

        let rootView = HighlightListView(vm: vm)
            .frame(width: 320, height: 600)
            .environment(\.appLanguage, .en)
            .environment(\.floatingTooltipControllerOverride, controller)

        let window = makeHostedSwiftUIWindow(
            rootView: rootView,
            size: NSSize(width: 320, height: 600)
        )
        defer { window.close() }

        let headerAnchors = collectPassThroughAnchorViews(in: window.contentView)
        let headerAnchor = try #require(headerAnchors.first)
        #expect(headerAnchor.window === window)
        #expect(headerAnchor.hitTest(NSPoint(x: 10, y: 10)) == nil)

        let combinedContext = try #require(
            HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )
        #expect(combinedContext.fullSourceTitle == longTitle)
        #expect(combinedContext.displayedHeaderTitle != longTitle)

        // 1. Hovered + truncated displays fullSourceTitle (not combined annotated/tag string) below the header anchor.
        HighlightListView.syncHeaderTooltip(
            isHovered: true,
            isTruncated: true,
            context: combinedContext,
            anchorView: headerAnchor,
            controller: controller
        )
        #expect(controller.pendingTargetID == HighlightListView.headerSourceTooltipTargetID)
        await waitUntil {
            controller.isVisible && controller.activeTargetID == HighlightListView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)
        #expect(controller.displayedText == longTitle)

        let panel = try #require(controller.panel)
        let anchorScreenRect = window.convertToScreen(headerAnchor.convert(headerAnchor.bounds, to: nil))
        #expect(panel.frame.maxY <= anchorScreenRect.minY)

        // 2. Flipping isTruncated to false (simulating split-view widening) dismisses immediately.
        HighlightListView.syncHeaderTooltip(
            isHovered: true,
            isTruncated: false,
            context: combinedContext,
            anchorView: headerAnchor,
            controller: controller
        )
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // 3. Re-show and switch vm.filter from single source to .all -> dismisses via live filter change.
        HighlightListView.syncHeaderTooltip(
            isHovered: true,
            isTruncated: true,
            context: combinedContext,
            anchorView: headerAnchor,
            controller: controller
        )
        await waitUntil {
            controller.isVisible && controller.activeTargetID == HighlightListView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)

        vm.filter = .all
        renderHostedWindow(window)
        await waitUntil { !controller.isVisible }
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // 4. Re-select single source, show tooltip, then switch to multi-source -> dismisses immediately.
        vm.filter = HighlightFilter(sourceIDs: [s1.id])
        renderHostedWindow(window)
        let pureContext = try #require(
            HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )
        HighlightListView.syncHeaderTooltip(
            isHovered: true,
            isTruncated: true,
            context: pureContext,
            anchorView: headerAnchor,
            controller: controller
        )
        await waitUntil {
            controller.isVisible && controller.activeTargetID == HighlightListView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)

        vm.filter = HighlightFilter(sourceIDs: [s1.id, s2.id])
        renderHostedWindow(window)
        await waitUntil { !controller.isVisible }
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // 5. Toggling sidebar collapse (⌥⌘S) dismisses an active header tooltip.
        vm.filter = HighlightFilter(sourceIDs: [s1.id])
        renderHostedWindow(window)
        HighlightListView.syncHeaderTooltip(
            isHovered: true,
            isTruncated: true,
            context: pureContext,
            anchorView: headerAnchor,
            controller: controller
        )
        await waitUntil {
            controller.isVisible && controller.activeTargetID == HighlightListView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)

        vm.toggleSidebar()
        renderHostedWindow(window)
        await waitUntil { !controller.isVisible }
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)
    }

    // MARK: - 12. Retina Fractional Sizing & Panel Layout Cycle Stability

    @Test("CappedTooltipBubbleLayout ceils fractional measurements, sanitizes non-finite/negative sizes, and enforces caps")
    func cappedTooltipBubbleLayoutCeilsSanitizesAndCapsSizes() {
        struct FixedChildLayout: Layout {
            let reportedSize: CGSize

            func sizeThatFits(
                proposal: ProposedViewSize,
                subviews: Subviews,
                cache: inout ()
            ) -> CGSize {
                reportedSize
            }

            func placeSubviews(
                in bounds: CGRect,
                proposal: ProposedViewSize,
                subviews: Subviews,
                cache: inout ()
            ) {}
        }

        struct ProbeHost: View {
            let maxWidth: CGFloat
            let maxHeight: CGFloat
            let childSize: CGSize
            let onMeasure: (CGSize) -> Void

            var body: some View {
                ZStack(alignment: .topLeading) {
                    CappedTooltipBubbleLayout(maxWidth: maxWidth, maxHeight: maxHeight) {
                        FixedChildLayout(reportedSize: childSize) {
                            Color.clear
                        }
                    }
                    .background(
                        GeometryReader { proxy in
                            Color.clear.onAppear {
                                onMeasure(proxy.size)
                            }
                        }
                    )
                }
                .frame(width: 420, height: 240, alignment: .topLeading)
                .environment(\.displayScale, 2.0)
            }
        }

        let cases: [(label: String, child: CGSize, expected: CGSize)] = [
            ("fractional-retina", CGSize(width: 173.5, height: 29.5), CGSize(width: 174, height: 30)),
            ("sub-half-fractional", CGSize(width: 100.1, height: 18.2), CGSize(width: 101, height: 19)),
            ("near-cap-fractional", CGSize(width: 359.5, height: 199.5), CGSize(width: 360, height: 200)),
            ("oversized-fractional", CGSize(width: 412.5, height: 260.5), CGSize(width: 360, height: 200)),
            ("negative", CGSize(width: -12.5, height: -4.0), CGSize(width: 0, height: 0)),
            ("non-finite", CGSize(width: CGFloat.nan, height: CGFloat.infinity), CGSize(width: 0, height: 0))
        ]

        for testCase in cases {
            var measured: CGSize = CGSize(width: -1, height: -1)
            let window = makeHostedSwiftUIWindow(
                rootView: ProbeHost(
                    maxWidth: FloatingTooltipBubbleView.maxBubbleWidth,
                    maxHeight: FloatingTooltipBubbleView.maxBubbleHeight,
                    childSize: testCase.child
                ) { size in
                    measured = size
                },
                size: NSSize(width: 420, height: 240)
            )
            window.close()

            #expect(
                measured == testCase.expected,
                "[\(testCase.label)] expected \(testCase.expected), got \(measured)"
            )
        }
    }

    @Test("FloatingTooltipBubbleView returns integral ceiled sizes under Retina scale and does not shrink across repeated passes")
    func tooltipBubbleViewReturnsIntegralCeiledSizesUnderRetinaScaleWithoutShrinking() {
        SageFontRegistrar.registerFontsIfNeeded()

        struct MeasuredBubbleHost: View {
            let text: String
            let proposedWidth: CGFloat?
            let proposedHeight: CGFloat?
            let onMeasure: (CGSize) -> Void

            var body: some View {
                ZStack(alignment: .topLeading) {
                    FloatingTooltipBubbleView(text: text)
                        .frame(maxWidth: proposedWidth, maxHeight: proposedHeight)
                        .background(
                            GeometryReader { proxy in
                                Color.clear.onAppear {
                                    onMeasure(proxy.size)
                                }
                            }
                        )
                }
                .frame(width: 420, height: 240, alignment: .topLeading)
                .environment(\.displayScale, 2.0)
            }
        }

        let samples: [String] = [
            "Apple Notes",
            "SwiftUI Layout Guide 2026",
            "Designing Data-Intensive Applications",
            "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf",
            "The Art of Doing Science and Engineering: Learning to Learn",
            "深度阅读与知识卡片工作流：从摘录到长文写作的系统化实践指南（2026修订版）.pdf",
            "Notes · 知识卡片与长文写作（2026）",
            String(repeating: "ArchivalHighlightSourceTitleSegment ", count: 40)
        ]

        for sample in samples {
            var measuredSwiftUISize: CGSize = .zero
            let window = makeHostedSwiftUIWindow(
                rootView: MeasuredBubbleHost(
                    text: sample,
                    proposedWidth: nil,
                    proposedHeight: nil
                ) { size in
                    measuredSwiftUISize = size
                },
                size: NSSize(width: 420, height: 240)
            )
            window.close()

            #expect(measuredSwiftUISize.width.isFinite, "Expected finite width for sample: \(sample)")
            #expect(measuredSwiftUISize.height.isFinite, "Expected finite height for sample: \(sample)")
            #expect(measuredSwiftUISize.width > 0 && measuredSwiftUISize.width <= FloatingTooltipBubbleView.maxBubbleWidth)
            #expect(measuredSwiftUISize.height > 0 && measuredSwiftUISize.height <= FloatingTooltipBubbleView.maxBubbleHeight)
            #expect(
                measuredSwiftUISize.width == ceil(measuredSwiftUISize.width),
                "Expected integral ceiled SwiftUI width for '\(sample)' at 2x scale, got \(measuredSwiftUISize.width)"
            )
            #expect(
                measuredSwiftUISize.height == ceil(measuredSwiftUISize.height),
                "Expected integral ceiled SwiftUI height for '\(sample)' at 2x scale, got \(measuredSwiftUISize.height)"
            )

            // Re-proposing the measured size (and fractional Retina proposals) must remain integral and never shrink.
            var remeasuredSize: CGSize = .zero
            let remeasureWindow = makeHostedSwiftUIWindow(
                rootView: MeasuredBubbleHost(
                    text: sample,
                    proposedWidth: measuredSwiftUISize.width,
                    proposedHeight: measuredSwiftUISize.height
                ) { size in
                    remeasuredSize = size
                },
                size: NSSize(width: 420, height: 240)
            )
            remeasureWindow.close()

            #expect(
                remeasuredSize.width == ceil(remeasuredSize.width) && remeasuredSize.height == ceil(remeasuredSize.height),
                "Re-proposed size was fractional for '\(sample)': \(remeasuredSize)"
            )
            #expect(
                remeasuredSize.width == measuredSwiftUISize.width && remeasuredSize.height == measuredSwiftUISize.height,
                "Size shrank or drifted on re-proposal for '\(sample)': initial=\(measuredSwiftUISize), remeasured=\(remeasuredSize)"
            )
        }
    }

    @Test("FloatingTooltipPanelController isolates NSHostingView inside a plain container and keeps panel size stable across layout cycles")
    func panelControllerIsolatesHostingViewInContainerAndStaysStableAcrossLayoutCycles() async throws {
        SageFontRegistrar.registerFontsIfNeeded()

        let (window, anchorA, _) = makeHostedAnchors()
        defer { window.close() }

        let timings = TooltipHoverTimings(
            coldDelay: 0.02,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )
        let controller = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: NotificationCenter(),
            canPresentInWindow: { _ in true }
        )
        defer { controller.dismiss() }

        controller.hoverEntered(
            targetID: "row.stability",
            text: "Designing Data-Intensive Applications (2026)",
            placement: .trailing,
            anchorView: anchorA
        )
        await waitUntil { controller.isVisible && controller.activeTargetID == "row.stability" }

        let panel = try #require(controller.panel)
        let baselineMinSize = panel.contentMinSize
        let baselineMaxSize = panel.contentMaxSize

        func verifyContainerAndStability(label: String) throws {
            let contentView = try #require(panel.contentView)
            #expect(
                !(contentView is NSHostingView<FloatingTooltipBubbleView>),
                "[\(label)] panel.contentView must be a plain container NSView, not NSHostingView"
            )
            #expect(
                type(of: contentView) == NSView.self,
                "[\(label)] panel.contentView should be a plain NSView"
            )
            #expect(contentView.subviews.count == 1)

            let hostingView = try #require(contentView.subviews.first as? NSHostingView<FloatingTooltipBubbleView>)
            #expect(hostingView.sizingOptions == [], "[\(label)] embedded hostingView must have empty sizingOptions")
            #expect(hostingView.autoresizingMask.contains(.width))
            #expect(hostingView.autoresizingMask.contains(.height))
            #expect(hostingView.frame == contentView.bounds)

            let expectedSize = panel.frame.size
            #expect(expectedSize.width == ceil(expectedSize.width))
            #expect(expectedSize.height == ceil(expectedSize.height))
            #expect(contentView.bounds.size == expectedSize)

            // Repeated layout/display cycles must not mutate panel size or window min/max constraints.
            for pass in 1...8 {
                panel.layoutIfNeeded()
                contentView.layoutSubtreeIfNeeded()
                hostingView.layoutSubtreeIfNeeded()
                panel.displayIfNeeded()
                if let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
                    contentView.cacheDisplay(in: contentView.bounds, to: rep)
                }
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))

                #expect(
                    panel.frame.size == expectedSize,
                    "[\(label)] panel.frame.size mutated on pass \(pass): expected \(expectedSize), got \(panel.frame.size)"
                )
                #expect(
                    panel.contentMinSize == baselineMinSize,
                    "[\(label)] panel.contentMinSize mutated on pass \(pass)"
                )
                #expect(
                    panel.contentMaxSize == baselineMaxSize,
                    "[\(label)] panel.contentMaxSize mutated on pass \(pass)"
                )
                #expect(hostingView.frame == contentView.bounds)
            }
        }

        try verifyContainerAndStability(label: "initial")

        // Rapid transitions across short English, CJK, multi-line, oversized, and back to short.
        let transitions: [(String, String)] = [
            ("short-english", "Notes"),
            ("cjk", "深度阅读与知识卡片工作流：从摘录到长文写作的系统化实践指南（2026修订版）.pdf"),
            ("multiline-english", "A Very Long Research Paper Title About Knowledge Management Systems, Typography, and Archival Reading Workflows in Desktop Applications"),
            ("oversized", String(repeating: "ArchivalHighlightSourceTitleSegment ", count: 60)),
            ("short-again", "Hi")
        ]

        for (label, text) in transitions {
            controller.updateTargetIfActive(
                targetID: "row.stability",
                text: text,
                isTruncated: true,
                placement: .trailing,
                anchorView: anchorA
            )
            try verifyContainerAndStability(label: label)
        }

        // Narrow-screen clamped frame: resizing the panel smaller than intrinsic size must remain stable without layout cycles.
        controller.updateTargetIfActive(
            targetID: "row.stability",
            text: "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf",
            isTruncated: true,
            placement: .trailing,
            anchorView: anchorA
        )
        let clampedSize = NSSize(width: 140, height: 48)
        panel.setFrame(NSRect(origin: panel.frame.origin, size: clampedSize), display: true)
        try verifyContainerAndStability(label: "narrow-clamped")

        controller.dismiss()
        #expect(panel.contentView == nil)
    }

    // MARK: - 13. Shared LibraryHeaderTitleView

    @Test("LibraryHeaderTitleView resolves context identically to HighlightListView and isolates tooltip target IDs")
    func libraryHeaderTitleViewResolvesContextAndIsolatesTooltipTargetIDs() async throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let longTitle = "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"
        let secondTitle = "Apple Notes"
        let tagName = "systems"

        let source1 = CapturedSource(
            kind: .pdf,
            title: longTitle,
            url: nil,
            filePath: "/books/distributed-systems.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/distributed-systems.pdf"
        )
        let source2 = CapturedSource(
            kind: .app,
            title: secondTitle,
            url: nil,
            filePath: nil,
            appName: "Notes",
            appBundleID: "com.apple.Notes",
            canonicalKey: "app:notes"
        )

        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Consensus quote", source: source1, capturedAt: Date(timeIntervalSince1970: 100)),
            note: "Annotated note",
            tagNames: [tagName]
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Notes quote", source: source2, capturedAt: Date(timeIntervalSince1970: 200)),
            note: "",
            tagNames: []
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let s1 = try #require(vm.sources.first(where: { $0.source.title == longTitle }))
        let s2 = try #require(vm.sources.first(where: { $0.source.title == secondTitle }))
        let t1 = try #require(vm.tags.first(where: { $0.tag.name == tagName }))
        let annotatedLabel = L10n.Sidebar.annotated(language: .en)

        // 1. `.all` -> nil and matches HighlightListView
        vm.filter = .all
        #expect(LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en) == nil)
        #expect(
            LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en)
                == HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )

        // 2. Single source -> matches HighlightListView
        vm.filter = HighlightFilter(sourceIDs: [s1.id])
        let singleContext = try #require(
            LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )
        #expect(singleContext == HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en))
        #expect(singleContext.fullSourceTitle == longTitle)
        #expect(singleContext.displayedHeaderTitle == longTitle)
        #expect(singleContext.sourcePrefixTitle == longTitle)
        #expect(singleContext.hasTrailingSegments == false)

        // 3. Single source + annotated + tag -> matches HighlightListView with trailing segment flag
        vm.filter = HighlightFilter(annotationScope: .annotated, sourceIDs: [s1.id], tagIDs: [t1.id])
        let combinedContext = try #require(
            LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )
        #expect(combinedContext == HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en))
        #expect(combinedContext.fullSourceTitle == longTitle)
        #expect(combinedContext.sourcePrefixTitle == "\(annotatedLabel) · \(longTitle)")
        #expect(combinedContext.displayedHeaderTitle == "\(annotatedLabel) · \(longTitle) · #\(t1.tag.name)")
        #expect(combinedContext.hasTrailingSegments == true)

        // 4. Multi-source -> nil and matches HighlightListView
        vm.filter = HighlightFilter(sourceIDs: [s1.id, s2.id])
        #expect(LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en) == nil)
        #expect(
            LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en)
                == HighlightListView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )

        // 5. Tooltip target ID isolation between boardGrid.header.source and highlightList.header.source
        let (window, anchor, _) = makeHostedAnchors()
        defer { window.close() }

        let timings = TooltipHoverTimings(
            coldDelay: 0.03,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )
        let controller = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: NotificationCenter(),
            canPresentInWindow: { _ in true }
        )
        defer { controller.dismiss() }

        let boardTargetID = "boardGrid.header.source"
        #expect(boardTargetID != HighlightListView.headerSourceTooltipTargetID)

        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: boardTargetID,
            isHovered: true,
            isTruncated: true,
            context: combinedContext,
            anchorView: anchor,
            controller: controller
        )
        await waitUntil { controller.isVisible && controller.activeTargetID == boardTargetID }
        #expect(controller.isVisible == true)
        #expect(controller.activeTargetID == boardTargetID)
        #expect(controller.displayedText == longTitle)

        // Dismissing HighlightListView's target ID must leave boardGrid.header.source untouched.
        controller.dismiss(targetID: HighlightListView.headerSourceTooltipTargetID)
        #expect(controller.isVisible == true)
        #expect(controller.activeTargetID == boardTargetID)
        #expect(controller.displayedText == longTitle)

        // Hover exit on boardGrid.header.source dismisses it cleanly.
        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: boardTargetID,
            isHovered: false,
            isTruncated: true,
            context: combinedContext,
            anchorView: anchor,
            controller: controller
        )
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)
    }

    @Test("Hosted LibraryHeaderTitleView detects live single-source truncation alongside TooltipAnchorView")
    func hostedLibraryHeaderTitleViewDetectsLiveTruncationWithTooltipAnchor() async throws {
        SageFontRegistrar.registerFontsIfNeeded()

        final class ContainerState: ObservableObject {
            @Published var width: CGFloat

            init(width: CGFloat) {
                self.width = width
            }
        }

        struct HostedHeaderHarness: View {
            @ObservedObject var vm: LibraryViewModel
            @ObservedObject var container: ContainerState
            let onTruncationStateChanged: (Bool) -> Void

            var body: some View {
                HStack(spacing: SageSpacing.gutterSM) {
                    HStack(alignment: .firstTextBaseline, spacing: SageSpacing.gutterSM) {
                        LibraryHeaderTitleView(
                            vm: vm,
                            tooltipTargetID: HighlightListView.headerSourceTooltipTargetID,
                            onTruncationStateChanged: onTruncationStateChanged
                        )

                        Text(L10n.MainWindow.highlightCount(vm.highlights.count, language: .en))
                            .sageText(.monoSm, color: SageColors.onSurfaceVariant, tabularNums: true)
                            .lineLimit(1)
                            .fixedSize()
                    }

                    Spacer(minLength: SageSpacing.gutterSM)
                }
                .padding(.horizontal, SageSpacing.gutterXL)
                .frame(width: container.width, height: MainWindowLayout.paneHeaderHeight, alignment: .leading)
                .environment(\.appLanguage, .en)
            }
        }

        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let longTitle = "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"
        let shortTitle = "Apple Notes"
        let longTagName = "very-long-tag-name-that-overflows-the-subheader-width"
        let shortTagName = "systems"

        let longSource = CapturedSource(
            kind: .pdf,
            title: longTitle,
            url: nil,
            filePath: "/books/distributed-systems.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/distributed-systems.pdf"
        )
        let shortSource = CapturedSource(
            kind: .app,
            title: shortTitle,
            url: nil,
            filePath: nil,
            appName: "Notes",
            appBundleID: "com.apple.Notes",
            canonicalKey: "app:notes"
        )

        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Consensus quote", source: longSource, capturedAt: Date(timeIntervalSince1970: 100)),
            note: "Annotated note",
            tagNames: [shortTagName]
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Short note quote", source: shortSource, capturedAt: Date(timeIntervalSince1970: 200)),
            note: "",
            tagNames: [longTagName]
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let longSummary = try #require(vm.sources.first(where: { $0.source.title == longTitle }))
        let shortSummary = try #require(vm.sources.first(where: { $0.source.title == shortTitle }))
        let longTag = try #require(vm.tags.first(where: { $0.tag.name == longTagName }))
        let shortTag = try #require(vm.tags.first(where: { $0.tag.name == shortTagName }))

        let container = ContainerState(width: 320)
        var latestTruncation: Bool?

        let window = makeHostedSwiftUIWindow(
            rootView: HostedHeaderHarness(vm: vm, container: container) { truncated in
                latestTruncation = truncated
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading),
            size: NSSize(width: 1160, height: 80)
        )
        defer { window.close() }

        // a. Initial `.all` state -> not truncated
        renderHostedWindow(window)
        await waitUntil { latestTruncation != nil }
        #expect(latestTruncation == false)

        // b. Switching to a long single source -> live LibraryHeaderTitleView reports truncated
        vm.filter = HighlightFilter(sourceIDs: [longSummary.id])
        renderHostedWindow(window)
        await waitUntil(timeout: .seconds(1)) { latestTruncation == true }
        #expect(latestTruncation == true)

        // c. Switching to a short single source -> flips back to false
        vm.filter = HighlightFilter(sourceIDs: [shortSummary.id])
        renderHostedWindow(window)
        await waitUntil(timeout: .seconds(1)) { latestTruncation == false }
        #expect(latestTruncation == false)

        // d. Combined filters:
        //    - short source + long trailing tag -> false (only trailing tag overflows)
        vm.filter = HighlightFilter(sourceIDs: [shortSummary.id], tagIDs: [longTag.id])
        renderHostedWindow(window)
        await waitUntil(timeout: .milliseconds(200)) { latestTruncation == true }
        #expect(latestTruncation == false)

        //    - long source + annotated + tag -> true
        vm.filter = HighlightFilter(
            annotationScope: .annotated,
            sourceIDs: [longSummary.id],
            tagIDs: [shortTag.id]
        )
        renderHostedWindow(window)
        await waitUntil(timeout: .seconds(1)) { latestTruncation == true }
        #expect(latestTruncation == true)

        // e. Widening container so the long header fits -> flips to false; narrowing back -> flips to true
        container.width = 1100
        renderHostedWindow(window)
        await waitUntil(timeout: .seconds(1)) { latestTruncation == false }
        #expect(latestTruncation == false)

        container.width = 320
        renderHostedWindow(window)
        await waitUntil(timeout: .seconds(1)) { latestTruncation == true }
        #expect(latestTruncation == true)

        // f. TooltipAnchorView (PassThroughAnchorNSView) remains attached with non-zero bounds and ignores hitTest
        let headerAnchors = collectPassThroughAnchorViews(in: window.contentView)
        #expect(headerAnchors.count == 1)
        let headerAnchor = try #require(headerAnchors.first)
        #expect(headerAnchor.window === window)
        #expect(headerAnchor.bounds.width > 0)
        #expect(headerAnchor.bounds.height > 0)
        #expect(headerAnchor.hitTest(NSPoint(x: headerAnchor.bounds.midX, y: headerAnchor.bounds.midY)) == nil)
    }

    // MARK: - 14. BoardGridView Header Tooltip Integration & Lifecycle

    @Test("BoardGridView header tooltip shows fullSourceTitle below anchor and dismisses on resize, filter change, or sidebar collapse")
    func boardGridHeaderTooltipLifecycleFollowsSingleSourceSelectionAndTruncation() async throws {
        SageFontRegistrar.registerFontsIfNeeded()

        #expect(BoardGridView.headerSourceTooltipTargetID == "boardGrid.header.source")
        #expect(BoardGridView.headerSourceTooltipTargetID != HighlightListView.headerSourceTooltipTargetID)

        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let longTitle = "Distributed Systems: Principles and Paradigms (3rd Edition) — Andrew S. Tanenbaum.pdf"
        let secondTitle = "Apple Notes"

        let source1 = CapturedSource(
            kind: .pdf,
            title: longTitle,
            url: nil,
            filePath: "/books/distributed-systems.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/distributed-systems.pdf"
        )
        let source2 = CapturedSource(
            kind: .app,
            title: secondTitle,
            url: nil,
            filePath: nil,
            appName: "Notes",
            appBundleID: "com.apple.Notes",
            canonicalKey: "app:notes"
        )

        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Consensus quote", source: source1, capturedAt: Date(timeIntervalSince1970: 100)),
            note: "Annotated note",
            tagNames: ["systems"]
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Notes quote", source: source2, capturedAt: Date(timeIntervalSince1970: 200)),
            note: "",
            tagNames: []
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let s1 = try #require(vm.sources.first(where: { $0.source.title == longTitle }))
        let s2 = try #require(vm.sources.first(where: { $0.source.title == secondTitle }))
        let t1 = try #require(vm.tags.first(where: { $0.tag.name == "systems" }))

        vm.filter = HighlightFilter(annotationScope: .annotated, sourceIDs: [s1.id], tagIDs: [t1.id])
        vm.reload()

        let timings = TooltipHoverTimings(
            coldDelay: 0.03,
            warmDelay: 0.01,
            warmWindow: 0.20,
            fadeInDuration: 0
        )
        let controller = FloatingTooltipPanelController(
            timings: timings,
            now: { ProcessInfo.processInfo.systemUptime },
            notificationCenter: NotificationCenter(),
            canPresentInWindow: { _ in true }
        )
        defer { controller.dismiss() }

        let rootView = BoardGridView(vm: vm)
            .frame(width: 320, height: 600)
            .environment(\.appLanguage, .en)
            .environment(\.floatingTooltipControllerOverride, controller)

        let window = makeHostedSwiftUIWindow(
            rootView: rootView,
            size: NSSize(width: 320, height: 600)
        )
        defer { window.close() }

        let headerAnchors = collectPassThroughAnchorViews(in: window.contentView)
        let headerAnchor = try #require(headerAnchors.first)
        #expect(headerAnchor.window === window)
        #expect(headerAnchor.hitTest(NSPoint(x: 10, y: 10)) == nil)

        let combinedContext = try #require(
            LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )
        #expect(combinedContext.fullSourceTitle == longTitle)
        #expect(combinedContext.displayedHeaderTitle != longTitle)

        // 1. Hovered + truncated displays fullSourceTitle below the Board header anchor.
        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: BoardGridView.headerSourceTooltipTargetID,
            isHovered: true,
            isTruncated: true,
            context: combinedContext,
            anchorView: headerAnchor,
            controller: controller
        )
        #expect(controller.pendingTargetID == BoardGridView.headerSourceTooltipTargetID)
        await waitUntil {
            controller.isVisible && controller.activeTargetID == BoardGridView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)
        #expect(controller.displayedText == longTitle)

        let panel = try #require(controller.panel)
        let anchorScreenRect = window.convertToScreen(headerAnchor.convert(headerAnchor.bounds, to: nil))
        #expect(panel.frame.maxY <= anchorScreenRect.minY)

        // 2. Flipping isTruncated to false (simulating resize wider) dismisses immediately.
        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: BoardGridView.headerSourceTooltipTargetID,
            isHovered: true,
            isTruncated: false,
            context: combinedContext,
            anchorView: headerAnchor,
            controller: controller
        )
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // 3. Re-show and switch vm.filter from single source to .all -> dismisses via live filter change.
        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: BoardGridView.headerSourceTooltipTargetID,
            isHovered: true,
            isTruncated: true,
            context: combinedContext,
            anchorView: headerAnchor,
            controller: controller
        )
        await waitUntil {
            controller.isVisible && controller.activeTargetID == BoardGridView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)

        vm.filter = .all
        renderHostedWindow(window)
        await waitUntil { !controller.isVisible }
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // 4. Re-select single source, show tooltip, then switch to multi-source -> dismisses immediately.
        vm.filter = HighlightFilter(sourceIDs: [s1.id])
        renderHostedWindow(window)
        let pureContext = try #require(
            LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: .en)
        )
        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: BoardGridView.headerSourceTooltipTargetID,
            isHovered: true,
            isTruncated: true,
            context: pureContext,
            anchorView: headerAnchor,
            controller: controller
        )
        await waitUntil {
            controller.isVisible && controller.activeTargetID == BoardGridView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)

        vm.filter = HighlightFilter(sourceIDs: [s1.id, s2.id])
        renderHostedWindow(window)
        await waitUntil { !controller.isVisible }
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // 5. Toggling sidebar collapse (⌥⌘S) dismisses an active Board header tooltip.
        vm.filter = HighlightFilter(sourceIDs: [s1.id])
        renderHostedWindow(window)
        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: BoardGridView.headerSourceTooltipTargetID,
            isHovered: true,
            isTruncated: true,
            context: pureContext,
            anchorView: headerAnchor,
            controller: controller
        )
        await waitUntil {
            controller.isVisible && controller.activeTargetID == BoardGridView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)

        vm.toggleSidebar()
        renderHostedWindow(window)
        await waitUntil { !controller.isVisible }
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)

        // 6. Live List -> Board unmount cleanup dismisses HighlightListView's active header tooltip.
        struct ModeSwitchHost: View {
            @ObservedObject var vm: LibraryViewModel

            var body: some View {
                Group {
                    if vm.viewMode == .list {
                        HighlightListView(vm: vm)
                    } else {
                        BoardGridView(vm: vm)
                    }
                }
            }
        }

        vm.filter = HighlightFilter(sourceIDs: [s1.id])
        vm.viewMode = .list
        vm.reload()

        let switchWindow = makeHostedSwiftUIWindow(
            rootView: ModeSwitchHost(vm: vm)
                .frame(width: 320, height: 600)
                .environment(\.appLanguage, .en)
                .environment(\.floatingTooltipControllerOverride, controller),
            size: NSSize(width: 320, height: 600)
        )
        defer { switchWindow.close() }

        let listAnchor = try #require(collectPassThroughAnchorViews(in: switchWindow.contentView).first)
        HighlightListView.syncHeaderTooltip(
            isHovered: true,
            isTruncated: true,
            context: pureContext,
            anchorView: listAnchor,
            controller: controller
        )
        await waitUntil {
            controller.isVisible && controller.activeTargetID == HighlightListView.headerSourceTooltipTargetID
        }
        #expect(controller.isVisible == true)
        #expect(controller.activeTargetID == HighlightListView.headerSourceTooltipTargetID)

        vm.viewMode = .board
        renderHostedWindow(switchWindow)
        await waitUntil { !controller.isVisible }
        #expect(controller.isVisible == false)
        #expect(controller.activeTargetID == nil)
        #expect(controller.pendingTargetID == nil)
    }

    // MARK: - Helpers

    private func waitUntil(
        timeout: Duration = .seconds(5),
        condition: () -> Bool
    ) async {
        let deadline = ContinuousClock.now + timeout
        while !condition() && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func assertFiniteAndWithinMargins(
        _ frame: CGRect,
        visibleFrame: CGRect,
        margin: CGFloat
    ) {
        #expect(frame.origin.x.isFinite)
        #expect(frame.origin.y.isFinite)
        #expect(frame.size.width.isFinite)
        #expect(frame.size.height.isFinite)
        #expect(frame.size.width >= 0)
        #expect(frame.size.height >= 0)
        #expect(frame.minX >= visibleFrame.minX + margin)
        #expect(frame.maxX <= visibleFrame.maxX - margin)
        #expect(frame.minY >= visibleFrame.minY + margin)
        #expect(frame.maxY <= visibleFrame.maxY - margin)
    }

    private func makeHostedAnchors() -> (NSWindow, NSView, NSView) {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 200, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let anchorA = NSView(frame: NSRect(x: 16, y: 200, width: 220, height: 32))
        let anchorB = NSView(frame: NSRect(x: 16, y: 160, width: 220, height: 32))
        container.addSubview(anchorA)
        container.addSubview(anchorB)
        window.contentView = container
        window.orderBack(nil)
        return (window, anchorA, anchorB)
    }

    private func makeHostedScrollableAnchor() -> (NSWindow, NSScrollView, NSView) {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 200, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let documentView = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 800))
        let anchor = NSView(frame: NSRect(x: 16, y: 200, width: 220, height: 32))
        documentView.addSubview(anchor)
        scrollView.documentView = documentView
        window.contentView = scrollView
        window.orderBack(nil)
        return (window, scrollView, anchor)
    }

    private func makeHostedSwiftUIWindow<Content: View>(
        rootView: Content,
        size: NSSize
    ) -> NSWindow {
        _ = NSApplication.shared
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 200, width: size.width, height: size.height),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        window.orderBack(nil)
        renderHostedWindow(window)
        return window
    }

    private func renderHostedWindow(_ window: NSWindow) {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
    }

    private func collectPassThroughAnchorViews(in root: NSView?) -> [NSView] {
        guard let root else { return [] }
        var matches: [NSView] = []
        if String(describing: type(of: root)).contains("PassThroughAnchorNSView") {
            matches.append(root)
        }
        for subview in root.subviews {
            matches.append(contentsOf: collectPassThroughAnchorViews(in: subview))
        }
        return matches
    }

    private func sendLeftClick(to window: NSWindow, atWindowPoint point: NSPoint) {
        let now = ProcessInfo.processInfo.systemUptime
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: point,
            modifierFlags: [],
            timestamp: now,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1
        ) {
            window.sendEvent(down)
        }
        if let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: point,
            modifierFlags: [],
            timestamp: now + 0.01,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 0
        ) {
            window.sendEvent(up)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    }
}
