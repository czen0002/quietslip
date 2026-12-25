import AppKit
import Foundation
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

        // At/beyond 0.25s after dismiss (0.26s) -> coldDelay (0.30)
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
            notificationCenter: center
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
            notificationCenter: center
        )
        defer { controller.dismiss() }

        let triggers: [(label: String, name: Notification.Name, object: AnyObject?)] = [
            ("windowDidResignKey", NSWindow.didResignKeyNotification, window),
            ("windowDidMove", NSWindow.didMoveNotification, window),
            ("windowDidResize", NSWindow.didResizeNotification, window),
            ("windowWillClose", NSWindow.willCloseNotification, window),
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
}
