import AppKit
import AppLocalization
import Foundation
import SwiftUI
import Testing
@testable import CaptureCoordinator
@testable import CaptureEngine
@testable import CoreModel
@testable import QuietslipUI
@testable import Storage

@Suite("List SplitView & Inspector Adaptive Layout", .serialized)
@MainActor
struct ListSplitViewAndInspectorLayoutTests {
    @Test("Large screen (2560pt) HSplitView defaults balanced (~50/50), supports bidirectional drag past 560pt, and preserves balance on sidebar toggle")
    func largeScreenSplitViewDefaultsBalancedAndSupportsBidirectionalDrag() throws {
        let (appState, _, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        let largeSize = NSSize(width: 2560, height: 780)

        // 1. Expanded sidebar at 2560 × 780: initial split is balanced (~50/50) and strictly > 560pt (> 1000pt)
        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.isSidebarCollapsed = false

        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: largeSize
        )
        defer { window.close() }

        let splitView = try #require(
            locateMasterDetailSplitView(in: window),
            "Expected Master-Detail HSplitView at 2560 × 780"
        )
        #expect(splitView.arrangedSubviews.count == 2)

        let initialListWidth = splitView.arrangedSubviews[0].bounds.width
        let initialInspectorWidth = splitView.arrangedSubviews[1].bounds.width
        #expect(
            abs(initialListWidth - initialInspectorWidth) <= 4,
            "Expected ~50/50 default split at 2560pt expanded, got list=\(initialListWidth)pt inspector=\(initialInspectorWidth)pt"
        )
        #expect(
            initialListWidth > 560 && initialListWidth > 1000,
            "Expected initial list pane > 1000pt (unlocked from 560pt cap), got \(initialListWidth)pt"
        )

        // 2. Drag divider right to 1600pt -> list pane widens >= 1580pt while inspector >= inspectorMinWidth
        splitView.setPosition(1600, ofDividerAt: 0)
        splitView.layoutSubtreeIfNeeded()
        relayout(window)

        let widenedListWidth = splitView.arrangedSubviews[0].bounds.width
        let narrowedInspectorWidth = splitView.arrangedSubviews[1].bounds.width
        #expect(
            widenedListWidth >= 1580,
            "Expected list pane >= 1580pt after dragging divider to 1600pt, got \(widenedListWidth)pt"
        )
        #expect(
            narrowedInspectorWidth >= MainWindowLayout.inspectorMinWidth,
            "Expected inspector >= \(MainWindowLayout.inspectorMinWidth)pt, got \(narrowedInspectorWidth)pt"
        )

        // 3. Drag divider right past max -> inspector clamps cleanly to >= inspectorMinWidth (420pt)
        splitView.setPosition(splitView.bounds.width - 100, ofDividerAt: 0)
        splitView.layoutSubtreeIfNeeded()
        relayout(window)

        let maxDragInspectorWidth = splitView.arrangedSubviews[1].bounds.width
        #expect(
            maxDragInspectorWidth >= MainWindowLayout.inspectorMinWidth,
            "Expected inspector clamped >= \(MainWindowLayout.inspectorMinWidth)pt on over-drag right, got \(maxDragInspectorWidth)pt"
        )

        // 4. Drag divider left past min -> list pane clamps cleanly to [320, 330]
        splitView.setPosition(200, ofDividerAt: 0)
        splitView.layoutSubtreeIfNeeded()
        relayout(window)

        let minDragListWidth = splitView.arrangedSubviews[0].bounds.width
        #expect(
            minDragListWidth >= MainWindowLayout.highlightListMinWidth && minDragListWidth <= 330,
            "Expected list pane clamped in [\(MainWindowLayout.highlightListMinWidth), 330]pt on over-drag left, got \(minDragListWidth)pt"
        )

        // 5. Fresh 2560 × 780 window: toggling sidebar collapsed widens split symmetrically (~50/50, both > 1200pt)
        // and dragging right to 1750pt widens list >= 1730pt while keeping inspector >= 420pt
        let freshSession = MainWindowSession(appState: appState)
        freshSession.vm.reload()
        freshSession.vm.isSidebarCollapsed = false

        let freshWindow = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: freshSession.vm,
                revisionBridge: freshSession.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: largeSize
        )
        defer { freshWindow.close() }

        let freshExpandedSplit = try #require(locateMasterDetailSplitView(in: freshWindow))
        let freshExpandedListWidth = freshExpandedSplit.arrangedSubviews[0].bounds.width
        let freshExpandedInspectorWidth = freshExpandedSplit.arrangedSubviews[1].bounds.width
        let freshExpandedSplitWidth = freshExpandedSplit.bounds.width
        #expect(abs(freshExpandedListWidth - freshExpandedInspectorWidth) <= 4)

        freshSession.vm.toggleSidebar()
        #expect(freshSession.vm.isSidebarCollapsed == true)
        relayout(freshWindow)

        let freshCollapsedSplit = try #require(locateMasterDetailSplitView(in: freshWindow))
        #expect(freshCollapsedSplit.bounds.width > freshExpandedSplitWidth + 200)
        let collapsedListWidth = freshCollapsedSplit.arrangedSubviews[0].bounds.width
        let collapsedInspectorWidth = freshCollapsedSplit.arrangedSubviews[1].bounds.width
        #expect(
            abs(collapsedListWidth - collapsedInspectorWidth) <= 4,
            "Expected ~50/50 split after collapsing sidebar at 2560pt, got list=\(collapsedListWidth)pt inspector=\(collapsedInspectorWidth)pt"
        )
        #expect(
            collapsedListWidth > 1200 && collapsedInspectorWidth > 1200,
            "Expected both panes > 1200pt when sidebar collapsed at 2560pt, got list=\(collapsedListWidth)pt inspector=\(collapsedInspectorWidth)pt"
        )

        freshCollapsedSplit.setPosition(1750, ofDividerAt: 0)
        freshCollapsedSplit.layoutSubtreeIfNeeded()
        relayout(freshWindow)

        let collapsedDraggedListWidth = freshCollapsedSplit.arrangedSubviews[0].bounds.width
        let collapsedDraggedInspectorWidth = freshCollapsedSplit.arrangedSubviews[1].bounds.width
        #expect(
            collapsedDraggedListWidth >= 1730,
            "Expected list pane >= 1730pt after dragging divider to 1750pt when collapsed, got \(collapsedDraggedListWidth)pt"
        )
        #expect(
            collapsedDraggedInspectorWidth >= MainWindowLayout.inspectorMinWidth,
            "Expected inspector >= \(MainWindowLayout.inspectorMinWidth)pt after collapsed drag, got \(collapsedDraggedInspectorWidth)pt"
        )
    }

    @Test("MacBook (1440pt) and minimum (1000pt) widths support bidirectional drag, balanced sidebar toggle, and inspectorMinWidth protection")
    func macBookAndMinimumWidthSplitViewSupportBidirectionalDragAndSidebarToggle() throws {
        let (appState, _, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        // MARK: 1440 × 780 (MacBook width)
        let macBookSize = NSSize(width: 1440, height: 780)
        let macBookSession = MainWindowSession(appState: appState)
        macBookSession.vm.reload()
        macBookSession.vm.isSidebarCollapsed = false

        let macBookWindow = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: macBookSession.vm,
                revisionBridge: macBookSession.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: macBookSize
        )
        defer { macBookWindow.close() }

        let macBookSplit = try #require(
            locateMasterDetailSplitView(in: macBookWindow),
            "Expected Master-Detail HSplitView at 1440 × 780"
        )
        #expect(macBookSplit.arrangedSubviews.count == 2)

        let macBookInitList = macBookSplit.arrangedSubviews[0].bounds.width
        let macBookInitInspector = macBookSplit.arrangedSubviews[1].bounds.width
        #expect(
            abs(macBookInitList - macBookInitInspector) <= 4,
            "Expected ~50/50 split at 1440pt expanded, got list=\(macBookInitList)pt inspector=\(macBookInitInspector)pt"
        )
        #expect(
            macBookInitList > 560 && macBookInitInspector > 560,
            "Expected both panes > 560pt at 1440pt expanded, got list=\(macBookInitList)pt inspector=\(macBookInitInspector)pt"
        )

        // Drag right to 720 -> list >= 700, inspector >= 420
        macBookSplit.setPosition(720, ofDividerAt: 0)
        macBookSplit.layoutSubtreeIfNeeded()
        relayout(macBookWindow)

        let macBookDragRightList = macBookSplit.arrangedSubviews[0].bounds.width
        let macBookDragRightInspector = macBookSplit.arrangedSubviews[1].bounds.width
        #expect(
            macBookDragRightList >= 700,
            "Expected list pane >= 700pt after dragging to 720pt at 1440pt, got \(macBookDragRightList)pt"
        )
        #expect(
            macBookDragRightInspector >= MainWindowLayout.inspectorMinWidth,
            "Expected inspector >= \(MainWindowLayout.inspectorMinWidth)pt at 1440pt drag right, got \(macBookDragRightInspector)pt"
        )

        // Drag left to 360 -> list <= 380 and >= 320
        macBookSplit.setPosition(360, ofDividerAt: 0)
        macBookSplit.layoutSubtreeIfNeeded()
        relayout(macBookWindow)

        let macBookDragLeftList = macBookSplit.arrangedSubviews[0].bounds.width
        #expect(
            macBookDragLeftList >= MainWindowLayout.highlightListMinWidth && macBookDragLeftList <= 380,
            "Expected list pane in [\(MainWindowLayout.highlightListMinWidth), 380]pt after dragging to 360pt, got \(macBookDragLeftList)pt"
        )

        // Fresh 1440 × 780 window for clean sidebar toggle balance verification
        let freshMacBookSession = MainWindowSession(appState: appState)
        freshMacBookSession.vm.reload()
        freshMacBookSession.vm.isSidebarCollapsed = false

        let freshMacBookWindow = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: freshMacBookSession.vm,
                revisionBridge: freshMacBookSession.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: macBookSize
        )
        defer { freshMacBookWindow.close() }

        freshMacBookSession.vm.toggleSidebar()
        #expect(freshMacBookSession.vm.isSidebarCollapsed == true)
        relayout(freshMacBookWindow)

        let macBookCollapsedSplit = try #require(locateMasterDetailSplitView(in: freshMacBookWindow))
        let macBookCollapsedList = macBookCollapsedSplit.arrangedSubviews[0].bounds.width
        let macBookCollapsedInspector = macBookCollapsedSplit.arrangedSubviews[1].bounds.width
        #expect(
            abs(macBookCollapsedList - macBookCollapsedInspector) <= 4,
            "Expected ~50/50 split when collapsed at 1440pt, got list=\(macBookCollapsedList)pt inspector=\(macBookCollapsedInspector)pt"
        )
        #expect(
            macBookCollapsedList > 700 && macBookCollapsedInspector > 700,
            "Expected both panes > 700pt when collapsed at 1440pt, got list=\(macBookCollapsedList)pt inspector=\(macBookCollapsedInspector)pt"
        )

        freshMacBookSession.vm.toggleSidebar()
        #expect(freshMacBookSession.vm.isSidebarCollapsed == false)
        relayout(freshMacBookWindow)

        let macBookReexpandedSplit = try #require(locateMasterDetailSplitView(in: freshMacBookWindow))
        let macBookReexpandedList = macBookReexpandedSplit.arrangedSubviews[0].bounds.width
        let macBookReexpandedInspector = macBookReexpandedSplit.arrangedSubviews[1].bounds.width
        #expect(
            abs(macBookReexpandedList - macBookReexpandedInspector) <= 4,
            "Expected ~50/50 split when re-expanded at 1440pt, got list=\(macBookReexpandedList)pt inspector=\(macBookReexpandedInspector)pt"
        )
        #expect(
            macBookReexpandedList > 560 && macBookReexpandedInspector > 560,
            "Expected both panes > 560pt when re-expanded at 1440pt, got list=\(macBookReexpandedList)pt inspector=\(macBookReexpandedInspector)pt"
        )

        // MARK: 1000 × 600 (Minimum window width)
        let minSize = NSSize(
            width: MainWindowView.minimumWindowWidth,
            height: MainWindowView.minimumWindowHeight
        )
        let minSession = MainWindowSession(appState: appState)
        minSession.vm.reload()
        minSession.vm.isSidebarCollapsed = false

        let minWindow = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: minSession.vm,
                revisionBridge: minSession.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: minSize
        )
        defer { minWindow.close() }
        minWindow.setContentSize(minSize)
        relayout(minWindow)

        let minExpandedSplit = try #require(
            locateMasterDetailSplitView(in: minWindow),
            "Expected Master-Detail HSplitView at 1000 × 600"
        )
        let minExpandedList = minExpandedSplit.arrangedSubviews[0].bounds.width
        let minExpandedInspector = minExpandedSplit.arrangedSubviews[1].bounds.width
        #expect(
            minExpandedList >= MainWindowLayout.highlightListMinWidth,
            "Expected list >= \(MainWindowLayout.highlightListMinWidth)pt at 1000pt expanded, got \(minExpandedList)pt"
        )
        #expect(
            minExpandedInspector >= MainWindowLayout.inspectorMinWidth,
            "Expected inspector >= \(MainWindowLayout.inspectorMinWidth)pt at 1000pt expanded, got \(minExpandedInspector)pt"
        )

        // Collapse sidebar at 1000pt -> balances panes at ~500 / ~500
        minSession.vm.toggleSidebar()
        #expect(minSession.vm.isSidebarCollapsed == true)
        relayout(minWindow)

        let minCollapsedSplit = try #require(locateMasterDetailSplitView(in: minWindow))
        let minCollapsedList = minCollapsedSplit.arrangedSubviews[0].bounds.width
        let minCollapsedInspector = minCollapsedSplit.arrangedSubviews[1].bounds.width
        #expect(
            abs(minCollapsedList - minCollapsedInspector) <= 4,
            "Expected ~500/~500 balanced split when collapsed at 1000pt, got list=\(minCollapsedList)pt inspector=\(minCollapsedInspector)pt"
        )

        // Expand sidebar back at 1000pt -> does not snap window wider, protects list >= 320 & inspector >= 420
        minSession.vm.toggleSidebar()
        #expect(minSession.vm.isSidebarCollapsed == false)
        relayout(minWindow)

        #expect(
            minWindow.contentLayoutRect.width <= MainWindowView.minimumWindowWidth + 1,
            "Expanding sidebar at 1000pt snapped window wider to \(minWindow.contentLayoutRect.width)pt"
        )
        let minReexpandedSplit = try #require(locateMasterDetailSplitView(in: minWindow))
        let minReexpandedList = minReexpandedSplit.arrangedSubviews[0].bounds.width
        let minReexpandedInspector = minReexpandedSplit.arrangedSubviews[1].bounds.width
        #expect(
            minReexpandedList >= MainWindowLayout.highlightListMinWidth,
            "Expected list >= \(MainWindowLayout.highlightListMinWidth)pt after re-expanding at 1000pt, got \(minReexpandedList)pt"
        )
        #expect(
            minReexpandedInspector >= MainWindowLayout.inspectorMinWidth,
            "Expected inspector >= \(MainWindowLayout.inspectorMinWidth)pt after re-expanding at 1000pt, got \(minReexpandedInspector)pt"
        )
    }

    @Test("Inspector state transitions (empty/single/multi) keep HSplitView right-pane identity and narrowed divider position stable")
    func inspectorStateTransitionsPreserveSplitViewPaneIdentityAndNarrowedDividerPosition() throws {
        let (appState, firstDetail, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        let secondSource = CapturedSource(
            kind: .web,
            title: "AppKit SplitView Layout Guide Stability",
            url: "https://example.com/splitview-stability",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/splitview-stability"
        )
        let secondSaved = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: "Stable right-pane identity prevents NSSplitView preferred and fallback sizes from resetting.",
                source: secondSource,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "Second highlight for multi-selection transition check",
            tagNames: ["layout"]
        )

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.isSidebarCollapsed = false
        session.vm.selectedHighlightIDs = []
        #expect(session.vm.highlights.count >= 2)

        let initialSize = NSSize(width: 1240, height: 780)
        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: initialSize
        )
        defer { window.close() }

        let splitView = try #require(
            locateMasterDetailSplitView(in: window),
            "Expected Master-Detail HSplitView at 1240 × 780"
        )
        #expect(splitView.arrangedSubviews.count == 2)

        // Narrow the middle column to 330pt and settle layout
        splitView.setPosition(330, ofDividerAt: 0)
        splitView.layoutSubtreeIfNeeded()
        relayout(window)

        let initialMiddleWidth = splitView.arrangedSubviews[0].frame.width
        #expect(
            abs(initialMiddleWidth - 330) <= 2,
            "Expected narrowed middle column near 330pt, got \(initialMiddleWidth)pt"
        )

        let initialInspectorPaneID = ObjectIdentifier(splitView.arrangedSubviews[1])

        func splitPaneSizeConstraints(in split: NSSplitView) -> [NSLayoutConstraint] {
            let candidates = split.constraints + split.arrangedSubviews.flatMap(\.constraints)
            return candidates.filter { constraint in
                constraint.identifier == "NSSplitView.PreferredSize.1"
                    || constraint.identifier == "NSSplitView.FallbackSize.1"
            }
        }

        func verifySplitStability(
            stepLabel: String,
            expectedWidthCheck: (CGFloat) -> Bool,
            expectedWidthDescription: String
        ) throws {
            let currentSplitView = try #require(
                locateMasterDetailSplitView(in: window),
                "[\(stepLabel)] Expected Master-Detail HSplitView"
            )
            #expect(currentSplitView.arrangedSubviews.count == 2)

            let currentInspectorPaneID = ObjectIdentifier(currentSplitView.arrangedSubviews[1])
            #expect(
                currentInspectorPaneID == initialInspectorPaneID,
                "[\(stepLabel)] Right inspector pane view was destroyed and recreated across state transition"
            )

            let middleWidth = currentSplitView.arrangedSubviews[0].frame.width
            #expect(
                expectedWidthCheck(middleWidth),
                "[\(stepLabel)] Expected middle column width \(expectedWidthDescription), got \(middleWidth)pt"
            )

            let trackedConstraints = splitPaneSizeConstraints(in: currentSplitView)
            #expect(
                !trackedConstraints.isEmpty,
                "[\(stepLabel)] Expected NSSplitView.PreferredSize.1 / FallbackSize.1 constraints to exist on HSplitView"
            )
            for constraint in trackedConstraints {
                #expect(
                    constraint.constant > 100,
                    "[\(stepLabel)] Expected \(constraint.identifier ?? "constraint") > 100pt (not reset to 100), got \(constraint.constant)pt"
                )
            }
        }

        let transitions: [(String, Set<UUID>)] = [
            ("empty -> single", [firstDetail.id]),
            ("single -> multi", [firstDetail.id, secondSaved.id]),
            ("multi -> single", [secondSaved.id]),
            ("single -> empty", []),
            ("empty -> single (again)", [firstDetail.id])
        ]

        for (label, nextSelection) in transitions {
            session.vm.selectedHighlightIDs = nextSelection
            relayout(window)
            splitView.needsUpdateConstraints = true
            window.updateConstraintsIfNeeded()
            splitView.layoutSubtreeIfNeeded()
            relayout(window)

            try verifySplitStability(
                stepLabel: label,
                expectedWidthCheck: { abs($0 - 330) <= 2 },
                expectedWidthDescription: "near 330pt (±2pt)"
            )
        }

        // Nudge window width by +1pt (1241 × 780) and verify the narrowed split holds without dumping width into middle column
        window.setContentSize(NSSize(width: 1241, height: 780))
        splitView.needsUpdateConstraints = true
        window.updateConstraintsIfNeeded()
        splitView.layoutSubtreeIfNeeded()
        relayout(window)

        try verifySplitStability(
            stepLabel: "+1pt window resize (1241 × 780)",
            expectedWidthCheck: { $0 >= 325 && $0 <= 335 },
            expectedWidthDescription: "within [325, 335]pt after +1pt resize"
        )
    }

    // MARK: - Task 2: Inspector Content-Driven Section Heights, 5:3:2 Caps & Bottom-Pinned Source Card

    @Test("resolvedVerticalSectionLayout computes minimum heights, content growth, 5:3:2 caps, sanitization, and compact scroll threshold")
    func resolvedVerticalSectionLayoutComputesMinHeightsContentGrowthAnd532Caps() {
        #expect(InspectorVerticalLayoutMetrics.baseSectionsTotalHeight == 400)
        #expect(InspectorVerticalLayoutMetrics.quoteWeight == 5)
        #expect(InspectorVerticalLayoutMetrics.noteWeight == 3)
        #expect(InspectorVerticalLayoutMetrics.tagsWeight == 2)
        #expect(InspectorVerticalLayoutMetrics.totalWeight == 10)
        #expect(InspectorVerticalLayoutMetrics.verticalPadding == SageSpacing.section)
        #expect(InspectorVerticalLayoutMetrics.sectionSpacing == SageSpacing.section)
        #expect(InspectorVerticalLayoutMetrics.scrollVerticalChrome == 160)
        #expect(InspectorVerticalLayoutMetrics.sectionHeaderHeight == 18)
        #expect(InspectorVerticalLayoutMetrics.sectionHeaderGutter == SageSpacing.gutterSM)
        #expect(InspectorVerticalLayoutMetrics.sectionHeaderChrome == 26)
        #expect(InspectorVerticalLayoutMetrics.contentHeightSlack == 2)
        #expect(InspectorVerticalLayoutMetrics.quoteDefaultLineCount == 3)
        #expect(
            InspectorVerticalLayoutMetrics.quoteCardVerticalPadding
                == max(36, SageTextStyle.quoteLg.cjkTopOverflowInset * 2)
        )
        #expect(InspectorVerticalLayoutMetrics.quoteMinBodyHeight == 126)
        #expect(InspectorVerticalLayoutMetrics.quoteMinSectionHeight == 152)
        #expect(InspectorVerticalLayoutMetrics.noteDefaultLineCount == 3)
        #expect(InspectorVerticalLayoutMetrics.noteCardVerticalPadding == 24)
        #expect(InspectorVerticalLayoutMetrics.noteMinBodyHeight == 87)
        #expect(InspectorVerticalLayoutMetrics.noteMinSectionHeight == 113)
        #expect(InspectorVerticalLayoutMetrics.tagsMinBodyHeight == 26)
        #expect(InspectorVerticalLayoutMetrics.tagsMinSectionHeight == 52)

        // 1. Invalid inputs across all 5 parameters sanitize cleanly to 0 without NaN or cap sum drift
        let invalidInputs: [CGFloat] = [.nan, .infinity, -.infinity, -100, 0]
        for badValue in invalidInputs {
            let badViewport = HighlightInspectorView.resolvedVerticalSectionLayout(
                availableViewportHeight: badValue,
                sourceCardHeight: 108,
                quoteBodyContentHeight: 0,
                noteBodyContentHeight: 0,
                tagsBodyContentHeight: 0
            )
            #expect(badViewport.totalCapHeight == 400)
            #expect(badViewport.quoteCapHeight == 200)
            #expect(badViewport.noteCapHeight == 120)
            #expect(badViewport.tagsCapHeight == 80)
            #expect(badViewport.quoteHeight == 152)
            #expect(badViewport.noteHeight == 113)
            #expect(badViewport.tagsHeight == 52)
            #expect(badViewport.isCompactWholePageScroll == true)
            #expect(badViewport.quoteCapHeight + badViewport.noteCapHeight + badViewport.tagsCapHeight == badViewport.totalCapHeight)

            let badSource = HighlightInspectorView.resolvedVerticalSectionLayout(
                availableViewportHeight: 1668,
                sourceCardHeight: badValue,
                quoteBodyContentHeight: 320,
                noteBodyContentHeight: 180,
                tagsBodyContentHeight: 90
            )
            #expect(badSource.totalCapHeight == 1508)
            #expect(badSource.quoteHeight == 346)
            #expect(badSource.noteHeight == 206)
            #expect(badSource.tagsHeight == 116)
            #expect(badSource.isCompactWholePageScroll == false)
            #expect(badSource.quoteCapHeight + badSource.noteCapHeight + badSource.tagsCapHeight == badSource.totalCapHeight)

            let badContents = HighlightInspectorView.resolvedVerticalSectionLayout(
                availableViewportHeight: 1668,
                sourceCardHeight: 108,
                quoteBodyContentHeight: badValue,
                noteBodyContentHeight: badValue,
                tagsBodyContentHeight: badValue
            )
            #expect(badContents.totalCapHeight == 1400)
            #expect(badContents.quoteCapHeight == 700)
            #expect(badContents.noteCapHeight == 420)
            #expect(badContents.tagsCapHeight == 280)
            #expect(badContents.quoteHeight == 152)
            #expect(badContents.noteHeight == 113)
            #expect(badContents.tagsHeight == 52)
            #expect(badContents.isCompactWholePageScroll == false)
            #expect(badContents.quoteCapHeight + badContents.noteCapHeight + badContents.tagsCapHeight == badContents.totalCapHeight)
        }

        // 2. Large viewport (1668 / 108 -> totalCap 1400, caps 700/420/280)
        // 2a. Short/empty content stays at fixed minimum section heights 152/113/52
        for (qBody, nBody, tBody) in [(CGFloat(0), CGFloat(0), CGFloat(0)), (60, 40, 20)] {
            let shortLayout = HighlightInspectorView.resolvedVerticalSectionLayout(
                availableViewportHeight: 1668,
                sourceCardHeight: 108,
                quoteBodyContentHeight: qBody,
                noteBodyContentHeight: nBody,
                tagsBodyContentHeight: tBody
            )
            #expect(
                shortLayout == InspectorVerticalSectionLayout(
                    totalCapHeight: 1400,
                    quoteCapHeight: 700,
                    noteCapHeight: 420,
                    tagsCapHeight: 280,
                    quoteHeight: 152,
                    noteHeight: 113,
                    tagsHeight: 52,
                    isCompactWholePageScroll: false
                )
            )
        }

        // 2b. Medium content grows independently to sectionHeaderChrome + bodyContentHeight (346/206/116)
        let mediumLayout = HighlightInspectorView.resolvedVerticalSectionLayout(
            availableViewportHeight: 1668,
            sourceCardHeight: 108,
            quoteBodyContentHeight: 320,
            noteBodyContentHeight: 180,
            tagsBodyContentHeight: 90
        )
        #expect(
            mediumLayout == InspectorVerticalSectionLayout(
                totalCapHeight: 1400,
                quoteCapHeight: 700,
                noteCapHeight: 420,
                tagsCapHeight: 280,
                quoteHeight: 346,
                noteHeight: 206,
                tagsHeight: 116,
                isCompactWholePageScroll: false
            )
        )

        // 2c. Overflowing content caps strictly at 5:3:2 (700/420/280)
        let overflowLayout = HighlightInspectorView.resolvedVerticalSectionLayout(
            availableViewportHeight: 1668,
            sourceCardHeight: 108,
            quoteBodyContentHeight: 1200,
            noteBodyContentHeight: 900,
            tagsBodyContentHeight: 600
        )
        #expect(
            overflowLayout == InspectorVerticalSectionLayout(
                totalCapHeight: 1400,
                quoteCapHeight: 700,
                noteCapHeight: 420,
                tagsCapHeight: 280,
                quoteHeight: 700,
                noteHeight: 420,
                tagsHeight: 280,
                isCompactWholePageScroll: false
            )
        )

        // 3. Compact viewport (486 / 108 -> base cap 400 -> 200/120/80)
        let compactShort = HighlightInspectorView.resolvedVerticalSectionLayout(
            availableViewportHeight: 486,
            sourceCardHeight: 108
        )
        #expect(
            compactShort == InspectorVerticalSectionLayout(
                totalCapHeight: 400,
                quoteCapHeight: 200,
                noteCapHeight: 120,
                tagsCapHeight: 80,
                quoteHeight: 152,
                noteHeight: 113,
                tagsHeight: 52,
                isCompactWholePageScroll: true
            )
        )

        let compactOverflow = HighlightInspectorView.resolvedVerticalSectionLayout(
            availableViewportHeight: 486,
            sourceCardHeight: 108,
            quoteBodyContentHeight: 1200,
            noteBodyContentHeight: 900,
            tagsBodyContentHeight: 600
        )
        #expect(
            compactOverflow == InspectorVerticalSectionLayout(
                totalCapHeight: 400,
                quoteCapHeight: 200,
                noteCapHeight: 120,
                tagsCapHeight: 80,
                quoteHeight: 200,
                noteHeight: 120,
                tagsHeight: 80,
                isCompactWholePageScroll: true
            )
        )

        // 3b. Short-content compact boundary (renderedTotal == 152 + 113 + 52 + 108 + 160 == 585)
        let shortBoundaryFits = HighlightInspectorView.resolvedVerticalSectionLayout(
            availableViewportHeight: 585,
            sourceCardHeight: 108
        )
        #expect(shortBoundaryFits.isCompactWholePageScroll == false)
        #expect(shortBoundaryFits.quoteHeight == 152)
        #expect(shortBoundaryFits.noteHeight == 113)
        #expect(shortBoundaryFits.tagsHeight == 52)

        let shortBoundaryScrolls = HighlightInspectorView.resolvedVerticalSectionLayout(
            availableViewportHeight: 584,
            sourceCardHeight: 108
        )
        #expect(shortBoundaryScrolls.isCompactWholePageScroll == true)
        #expect(shortBoundaryScrolls.quoteHeight == 152)
        #expect(shortBoundaryScrolls.noteHeight == 113)
        #expect(shortBoundaryScrolls.tagsHeight == 52)

        // 4. Source-card height variants (App 58pt, Web/PDF 108pt, Missing-PDF 175pt)
        let sourceVariants: [(sourceHeight: CGFloat, expectedTotalCapAt786: CGFloat, expectedOverflowBoundary: CGFloat)] = [
            (58, 568, 618),
            (108, 518, 668),
            (175, 451, 735),
        ]
        for variant in sourceVariants {
            let at786 = HighlightInspectorView.resolvedVerticalSectionLayout(
                availableViewportHeight: 786,
                sourceCardHeight: variant.sourceHeight,
                quoteBodyContentHeight: 1200,
                noteBodyContentHeight: 900,
                tagsBodyContentHeight: 600
            )
            #expect(at786.totalCapHeight == variant.expectedTotalCapAt786)
            #expect(abs(at786.quoteCapHeight - variant.expectedTotalCapAt786 * 0.5) <= 0.001)
            #expect(abs(at786.noteCapHeight - variant.expectedTotalCapAt786 * 0.3) <= 0.001)
            #expect(abs(at786.tagsCapHeight - (variant.expectedTotalCapAt786 - at786.quoteCapHeight - at786.noteCapHeight)) <= 0.001)
            #expect(at786.quoteCapHeight + at786.noteCapHeight + at786.tagsCapHeight == at786.totalCapHeight)
            #expect(at786.quoteHeight == at786.quoteCapHeight)
            #expect(at786.noteHeight == at786.noteCapHeight)
            #expect(at786.tagsHeight == at786.tagsCapHeight)
            #expect(at786.isCompactWholePageScroll == false)

            let belowBoundary = HighlightInspectorView.resolvedVerticalSectionLayout(
                availableViewportHeight: variant.expectedOverflowBoundary - 1,
                sourceCardHeight: variant.sourceHeight,
                quoteBodyContentHeight: 1200,
                noteBodyContentHeight: 900,
                tagsBodyContentHeight: 600
            )
            #expect(belowBoundary.isCompactWholePageScroll == true)
            #expect(belowBoundary.totalCapHeight == 400)
            #expect(belowBoundary.quoteHeight == 200)
            #expect(belowBoundary.noteHeight == 120)
            #expect(belowBoundary.tagsHeight == 80)

            let atBoundary = HighlightInspectorView.resolvedVerticalSectionLayout(
                availableViewportHeight: variant.expectedOverflowBoundary,
                sourceCardHeight: variant.sourceHeight,
                quoteBodyContentHeight: 1200,
                noteBodyContentHeight: 900,
                tagsBodyContentHeight: 600
            )
            #expect(atBoundary.isCompactWholePageScroll == false)
            #expect(atBoundary.totalCapHeight == 400)
        }
    }

    @Test("Wide & tall inspector viewport keeps short content compact, grows with content, caps at 5:3:2, shrinks on switch, re-wraps on narrowing, and pins source card to bottom")
    func inspectorWideAndTallViewportKeepsShortContentCompactGrowsWithContentCapsAt532AndPinsSourceCardToBottom() async throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "SwiftUI Adaptive Layout Architecture",
            url: "https://example.com/adaptive-layout",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/adaptive-layout"
        )

        // Phase 1: Short highlight (1-line quote, empty note, 1 tag, NO other highlights/suggestions)
        let shortHighlight = try repo.saveCaptured(
            CapturedPayload(
                quote: "Short single-line highlight.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "",
            tagNames: ["concise"]
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()
        vm.selectedHighlightIDs = [shortHighlight.id]

        let regionBox = InspectorRegionFrameBox()
        let windowSize = NSSize(width: 1100, height: 1100)
        let window = makeHostedWindow(
            rootView: HighlightInspectorView(vm: vm)
                .environment(\.appLanguage, .en)
                .onPreferenceChange(InspectorLayoutRegionFramesKey.self) { frames in
                    regionBox.frames = frames
                },
            size: windowSize,
            styleMask: [.borderless]
        )
        defer { window.close() }
        await relayoutAsync(window, passes: 3)

        let shortQuote = try #require(regionBox.frames[.quoteSection], "Expected .quoteSection frame")
        let shortNote = try #require(regionBox.frames[.noteSection], "Expected .noteSection frame")
        let shortTags = try #require(regionBox.frames[.tagsSection], "Expected .tagsSection frame")
        let shortSource = try #require(regionBox.frames[.sourceMetadataCard], "Expected .sourceMetadataCard frame")

        // 1a. All 4 regions span full width (1100 - 32 * 2 = 1036pt, strictly > 900pt) with aligned horizontal edges
        let expectedWidth = windowSize.width - SageSpacing.section * 2
        for (name, frame) in [
            ("quote", shortQuote),
            ("note", shortNote),
            ("tags", shortTags),
            ("source", shortSource),
        ] {
            #expect(
                abs(frame.width - expectedWidth) <= 3,
                "Expected \(name) width ≈ \(expectedWidth)pt, got \(frame.width)pt"
            )
            #expect(
                frame.width > 900,
                "Expected \(name) width > 900pt, got \(frame.width)pt"
            )
            #expect(
                abs(frame.minX - shortQuote.minX) <= 2,
                "Expected \(name) minX (\(frame.minX)pt) aligned with quote minX (\(shortQuote.minX)pt)"
            )
            #expect(
                abs(frame.maxX - shortQuote.maxX) <= 2,
                "Expected \(name) maxX (\(frame.maxX)pt) aligned with quote maxX (\(shortQuote.maxX)pt)"
            )
        }

        // 1b. Short content stays at compact minimum heights (~152 / ~113 / ~52pt)
        #expect(
            abs(shortQuote.height - 152) <= 4,
            "Expected short quote height ≈ 152pt, got \(shortQuote.height)pt"
        )
        #expect(
            abs(shortNote.height - 113) <= 4,
            "Expected short note height ≈ 113pt, got \(shortNote.height)pt"
        )
        #expect(
            abs(shortTags.height - 52) <= 4,
            "Expected short tags height ≈ 52pt, got \(shortTags.height)pt"
        )

        // 1c. Source metadata card stays bottom-pinned (32pt bottom inset) with no outer scroll overflow
        let shortBottomInset = windowSize.height - shortSource.maxY
        #expect(
            abs(shortBottomInset - SageSpacing.section) <= 3,
            "Expected short sourceMetadataCard bottom inset ≈ \(SageSpacing.section)pt, got \(shortBottomInset)pt"
        )
        let contentView = try #require(window.contentView)
        let outerScrollView = try #require(
            locateInspectorOuterScrollView(in: contentView),
            "Expected outer inspector NSScrollView"
        )
        let shortOuterDocHeight = try #require(outerScrollView.documentView?.bounds.height)
        let shortOuterClipHeight = outerScrollView.contentView.bounds.height
        #expect(
            shortOuterDocHeight <= shortOuterClipHeight + 2,
            "Expected no outer scroll overflow for short highlight (doc=\(shortOuterDocHeight)pt, clip=\(shortOuterClipHeight)pt)"
        )

        // Phase 2: Medium highlight (6-line quote, 5-line note, 3 assigned + 6 suggested tags)
        let mediumQuoteText = (1...6).map { "Medium quote line \($0) with steady vertical growth." }.joined(separator: "\n")
        let mediumNoteText = (1...5).map { "Medium note line \($0) documenting editorial context." }.joined(separator: "\n")
        let mediumAssignedTags = ["medium-tag-01", "medium-tag-02", "medium-tag-03"]
        let mediumHighlight = try repo.saveCaptured(
            CapturedPayload(
                quote: mediumQuoteText,
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: mediumNoteText,
            tagNames: mediumAssignedTags
        )
        let mediumHighlightPeer = try repo.saveCaptured(
            CapturedPayload(
                quote: mediumQuoteText,
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_125)
            ),
            note: mediumNoteText,
            tagNames: mediumAssignedTags
        )
        let mediumSuggestionSeed = try repo.saveCaptured(
            CapturedPayload(
                quote: "Suggestion seed highlight for medium tags test.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_150)
            ),
            note: "",
            tagNames: (1...6).map { String(format: "medium-suggestion-topic-%02d", $0) }
        )

        vm.reload()
        vm.selectedHighlightIDs = [mediumHighlight.id]
        await relayoutAsync(window, passes: 3)

        let mediumQuote = try #require(regionBox.frames[.quoteSection])
        let mediumNote = try #require(regionBox.frames[.noteSection])
        let mediumTags = try #require(regionBox.frames[.tagsSection])
        let mediumSource = try #require(regionBox.frames[.sourceMetadataCard])

        #expect(
            mediumQuote.height > 180 && mediumQuote.height < 380,
            "Expected medium quote in (180, 380)pt, got \(mediumQuote.height)pt"
        )
        #expect(
            mediumNote.height > 135 && mediumNote.height < 230,
            "Expected medium note in (135, 230)pt, got \(mediumNote.height)pt"
        )
        #expect(
            mediumTags.height > 72 && mediumTags.height < 160,
            "Expected medium tags in (72, 160)pt, got \(mediumTags.height)pt"
        )
        let mediumBottomInset = windowSize.height - mediumSource.maxY
        #expect(
            abs(mediumBottomInset - SageSpacing.section) <= 3,
            "Expected medium sourceMetadataCard bottom inset ≈ \(SageSpacing.section)pt, got \(mediumBottomInset)pt"
        )

        // Phase 2b: Switch between two distinct highlights with equal medium quote/note/tags heights
        // Neither quote, note, nor tags may collapse to minimum height due to epoch/resetID deduplication
        vm.selectedHighlightIDs = [mediumHighlightPeer.id]
        await relayoutAsync(window, passes: 3)

        let peerQuote = try #require(regionBox.frames[.quoteSection])
        let peerNote = try #require(regionBox.frames[.noteSection])
        let peerTags = try #require(regionBox.frames[.tagsSection])
        let peerSource = try #require(regionBox.frames[.sourceMetadataCard])

        #expect(
            peerQuote.height > 180 && abs(peerQuote.height - mediumQuote.height) <= 4,
            "Expected equal-height peer quote ≈ \(mediumQuote.height)pt (> 180pt), got \(peerQuote.height)pt"
        )
        #expect(
            peerNote.height > 135 && abs(peerNote.height - mediumNote.height) <= 4,
            "Expected equal-height peer note ≈ \(mediumNote.height)pt (> 135pt), got \(peerNote.height)pt"
        )
        #expect(
            peerTags.height > 72 && abs(peerTags.height - mediumTags.height) <= 4,
            "Expected equal-height peer tags ≈ \(mediumTags.height)pt (> 72pt), got \(peerTags.height)pt"
        )
        let peerBottomInset = windowSize.height - peerSource.maxY
        #expect(
            abs(peerBottomInset - SageSpacing.section) <= 3,
            "Expected peer sourceMetadataCard bottom inset ≈ \(SageSpacing.section)pt, got \(peerBottomInset)pt"
        )

        // Phase 2c: Clear selection (non-nil -> empty -> same highlight) recovers full content-driven heights
        vm.selectedHighlightIDs = []
        await relayoutAsync(window, passes: 2)
        vm.selectedHighlightIDs = [mediumHighlightPeer.id]
        await relayoutAsync(window, passes: 3)

        let recoveredQuote = try #require(regionBox.frames[.quoteSection])
        let recoveredNote = try #require(regionBox.frames[.noteSection])
        let recoveredTags = try #require(regionBox.frames[.tagsSection])
        let recoveredSource = try #require(regionBox.frames[.sourceMetadataCard])

        #expect(
            recoveredQuote.height > 180 && abs(recoveredQuote.height - peerQuote.height) <= 4,
            "Expected recovered quote ≈ \(peerQuote.height)pt after empty selection, got \(recoveredQuote.height)pt"
        )
        #expect(
            recoveredNote.height > 135 && abs(recoveredNote.height - peerNote.height) <= 4,
            "Expected recovered note ≈ \(peerNote.height)pt after empty selection, got \(recoveredNote.height)pt"
        )
        #expect(
            recoveredTags.height > 72 && abs(recoveredTags.height - peerTags.height) <= 4,
            "Expected recovered tags ≈ \(peerTags.height)pt after empty selection, got \(recoveredTags.height)pt"
        )
        let recoveredBottomInset = windowSize.height - recoveredSource.maxY
        #expect(
            abs(recoveredBottomInset - SageSpacing.section) <= 3,
            "Expected recovered sourceMetadataCard bottom inset ≈ \(SageSpacing.section)pt, got \(recoveredBottomInset)pt"
        )

        // Phase 3: Overflowing highlight (40-line quote, 30-line note, 18 assigned + 8 suggested tags)
        let overflowingQuoteText = (1...40).map { "Overflowing quote line \($0) designed to exceed the 50% inspector cap." }.joined(separator: "\n")
        let overflowingNoteText = (1...30).map { "Overflowing note line \($0) designed to exceed the 30% inspector cap." }.joined(separator: "\n")
        let overflowingAssignedTags = (1...18).map { String(format: "overflow-assigned-taxonomy-tag-%02d", $0) }
        let overflowingSuggestionSeed = try repo.saveCaptured(
            CapturedPayload(
                quote: "Suggestion seed highlight for overflowing tags test.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_250)
            ),
            note: "",
            tagNames: (1...8).map { String(format: "overflow-suggested-taxonomy-%02d", $0) }
        )
        let overflowingHighlight = try repo.saveCaptured(
            CapturedPayload(
                quote: overflowingQuoteText,
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_300)
            ),
            note: overflowingNoteText,
            tagNames: overflowingAssignedTags
        )

        vm.reload()
        vm.selectedHighlightIDs = [overflowingHighlight.id]
        await relayoutAsync(window, passes: 3)

        let overflowQuote = try #require(regionBox.frames[.quoteSection])
        let overflowNote = try #require(regionBox.frames[.noteSection])
        let overflowTags = try #require(regionBox.frames[.tagsSection])
        let overflowSource = try #require(regionBox.frames[.sourceMetadataCard])

        let overflowTotal = overflowQuote.height + overflowNote.height + overflowTags.height
        #expect(
            overflowTotal > 700,
            "Expected overflowing 5:3:2 capped total > 700pt at 1100×1100, got \(overflowTotal)pt"
        )
        #expect(
            abs(overflowQuote.height / overflowTotal - 0.5) <= 0.01,
            "Expected overflowing quote ratio ≈ 0.5, got \(overflowQuote.height / overflowTotal)"
        )
        #expect(
            abs(overflowNote.height / overflowTotal - 0.3) <= 0.01,
            "Expected overflowing note ratio ≈ 0.3, got \(overflowNote.height / overflowTotal)"
        )
        #expect(
            abs(overflowTags.height / overflowTotal - 0.2) <= 0.01,
            "Expected overflowing tags ratio ≈ 0.2, got \(overflowTags.height / overflowTotal)"
        )

        let overflowBottomInset = windowSize.height - overflowSource.maxY
        #expect(
            abs(overflowBottomInset - SageSpacing.section) <= 3,
            "Expected overflowing sourceMetadataCard bottom inset ≈ \(SageSpacing.section)pt, got \(overflowBottomInset)pt"
        )

        // Internal scrolling active in quote NSTextView, note NSTextView, and inner tags NSScrollView
        let quoteEditorScrollView = try #require(
            locateTextEditorScrollView(in: contentView, matching: overflowQuote),
            "Expected quote TextEditor NSScrollView"
        )
        let quoteTextDocHeight = try #require(quoteEditorScrollView.documentView?.bounds.height)
        let quoteTextClipHeight = quoteEditorScrollView.contentView.bounds.height
        #expect(
            quoteTextDocHeight > quoteTextClipHeight,
            "Expected quote TextEditor internal scroll active (doc=\(quoteTextDocHeight)pt <= clip=\(quoteTextClipHeight)pt)"
        )

        let noteEditorScrollView = try #require(
            locateTextEditorScrollView(in: contentView, matching: overflowNote),
            "Expected note TextEditor NSScrollView"
        )
        let noteTextDocHeight = try #require(noteEditorScrollView.documentView?.bounds.height)
        let noteTextClipHeight = noteEditorScrollView.contentView.bounds.height
        #expect(
            noteTextDocHeight > noteTextClipHeight,
            "Expected note TextEditor internal scroll active (doc=\(noteTextDocHeight)pt <= clip=\(noteTextClipHeight)pt)"
        )

        let overflowOuterScroll = try #require(locateInspectorOuterScrollView(in: contentView))
        let overflowInnerTagsScroll = try #require(
            locateInnerTagsScrollView(
                in: contentView,
                excluding: overflowOuterScroll,
                tagsFrame: overflowTags
            ),
            "Expected inner tags NSScrollView inside tagsSection"
        )
        let overflowTagsDocHeight = try #require(overflowInnerTagsScroll.documentView?.bounds.height)
        let overflowTagsClipHeight = overflowInnerTagsScroll.contentView.bounds.height
        #expect(
            overflowTagsDocHeight > overflowTagsClipHeight,
            "Expected inner tags ScrollView overflow scrolling active (doc=\(overflowTagsDocHeight)pt <= clip=\(overflowTagsClipHeight)pt)"
        )

        // Phase 4: Switch live from overflowing -> short highlight; all 3 sections shrink back to compact min heights
        try repo.deleteHighlights(ids: [
            mediumHighlight.id,
            mediumHighlightPeer.id,
            mediumSuggestionSeed.id,
            overflowingSuggestionSeed.id,
            overflowingHighlight.id,
        ])
        vm.reload()
        vm.selectedHighlightIDs = [shortHighlight.id]
        await relayoutAsync(window, passes: 3)

        let switchedShortQuote = try #require(regionBox.frames[.quoteSection])
        let switchedShortNote = try #require(regionBox.frames[.noteSection])
        let switchedShortTags = try #require(regionBox.frames[.tagsSection])
        let switchedShortSource = try #require(regionBox.frames[.sourceMetadataCard])

        #expect(
            abs(switchedShortQuote.height - 152) <= 4,
            "Expected quote to shrink back ≈ 152pt after switching from overflowing to short, got \(switchedShortQuote.height)pt"
        )
        #expect(
            abs(switchedShortNote.height - 113) <= 4,
            "Expected note to shrink back ≈ 113pt after switching from overflowing to short, got \(switchedShortNote.height)pt"
        )
        #expect(
            abs(switchedShortTags.height - 52) <= 4,
            "Expected tags to shrink back ≈ 52pt after switching from overflowing to short, got \(switchedShortTags.height)pt"
        )
        let switchedBottomInset = windowSize.height - switchedShortSource.maxY
        #expect(
            abs(switchedBottomInset - SageSpacing.section) <= 3,
            "Expected source card still bottom-pinned after switch, got inset \(switchedBottomInset)pt"
        )

        // Phase 5: Horizontal narrowing re-wrap (1100pt -> 460pt) expands a single ~160-char paragraph past 3 lines
        let rewrapHighlight = try repo.saveCaptured(
            CapturedPayload(
                quote: "A thoughtfully composed single paragraph that sits comfortably within two lines across a wide desktop inspector column but wraps past three full lines when the inspector narrows.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_400)
            ),
            note: "",
            tagNames: ["concise"]
        )
        vm.reload()
        vm.selectedHighlightIDs = [rewrapHighlight.id]
        await relayoutAsync(window, passes: 3)

        let wideWrapQuote = try #require(regionBox.frames[.quoteSection])
        #expect(
            wideWrapQuote.height <= 165,
            "Expected ~175-char paragraph to stay <= 165pt at 1100pt width, got \(wideWrapQuote.height)pt"
        )

        window.setContentSize(NSSize(width: 460, height: 1100))
        await relayoutAsync(window, passes: 3)

        let narrowWrapQuote = try #require(regionBox.frames[.quoteSection])
        #expect(
            narrowWrapQuote.height > 175,
            "Expected narrowing width 1100pt -> 460pt to re-wrap paragraph past 3 lines (> 175pt), got \(narrowWrapQuote.height)pt"
        )
    }

    @Test("Compact viewport degrades to whole-page scroll while holding 400pt base caps and bounding overflow tags")
    func inspectorCompactViewportDegradesToWholePageScrollWhileHolding400ptBaseCapsAndBoundingOverflowTags() async throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "Dense Tag Taxonomy Reference",
            url: "https://example.com/tag-taxonomy",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tag-taxonomy"
        )
        let assignedTags = (1...12).map { String(format: "assigned-tag-%02d", $0) }
        let suggestionTags = (1...8).map { String(format: "suggested-topic-%02d", $0) }
        let longQuote = (1...20).map { "Compact viewport overflowing quote line \($0) enforcing 200pt cap." }.joined(separator: "\n")
        let longNote = (1...15).map { "Compact viewport overflowing note line \($0) enforcing 120pt cap." }.joined(separator: "\n")

        let primary = try repo.saveCaptured(
            CapturedPayload(
                quote: longQuote,
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: longNote,
            tagNames: assignedTags
        )
        _ = try repo.saveCaptured(
            CapturedPayload(
                quote: "Secondary highlight seeding suggestion tags.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "",
            tagNames: suggestionTags
        )

        // Part A: Standalone HighlightInspectorView at compact 700 × 520
        let vm = LibraryViewModel(repository: repo)
        vm.reload()
        vm.selectedHighlightIDs = [primary.id]

        let standaloneRegionBox = InspectorRegionFrameBox()
        let compactWindow = makeHostedWindow(
            rootView: HighlightInspectorView(vm: vm)
                .environment(\.appLanguage, .en)
                .onPreferenceChange(InspectorLayoutRegionFramesKey.self) { frames in
                    standaloneRegionBox.frames = frames
                },
            size: NSSize(width: 700, height: 520),
            styleMask: [.borderless]
        )
        defer { compactWindow.close() }
        await relayoutAsync(compactWindow, passes: 3)

        let quoteFrame = try #require(standaloneRegionBox.frames[.quoteSection])
        let noteFrame = try #require(standaloneRegionBox.frames[.noteSection])
        let tagsFrame = try #require(standaloneRegionBox.frames[.tagsSection])
        let sourceFrame = try #require(standaloneRegionBox.frames[.sourceMetadataCard])

        #expect(abs(quoteFrame.height - 200) <= 2, "Expected compact quote height ≈ 200pt, got \(quoteFrame.height)pt")
        #expect(abs(noteFrame.height - 120) <= 2, "Expected compact note height ≈ 120pt, got \(noteFrame.height)pt")
        #expect(
            abs(tagsFrame.height - 80) <= 2,
            "Expected overflowing tags section bounded at ≈ 80pt, got \(tagsFrame.height)pt"
        )
        let tagsToSourceGap = sourceFrame.minY - tagsFrame.maxY
        #expect(
            abs(tagsToSourceGap - SageSpacing.section) <= 3,
            "Expected source card \(SageSpacing.section)pt below tags section, got \(tagsToSourceGap)pt"
        )

        let compactContentView = try #require(compactWindow.contentView)
        let outerScrollView = try #require(
            locateInspectorOuterScrollView(in: compactContentView),
            "Expected outer inspector NSScrollView at 700 × 520"
        )
        let outerDocHeight = try #require(outerScrollView.documentView?.bounds.height)
        let outerClipHeight = outerScrollView.contentView.bounds.height
        #expect(
            outerDocHeight > outerClipHeight + 20,
            "Expected whole-page scroll active at 700 × 520 (docHeight=\(outerDocHeight)pt <= clipHeight=\(outerClipHeight)pt)"
        )

        let innerTagsScrollView = try #require(
            locateInnerTagsScrollView(
                in: compactContentView,
                excluding: outerScrollView,
                tagsFrame: tagsFrame
            ),
            "Expected inner tags NSScrollView bounded inside tagsSection"
        )
        let innerTagsDocHeight = try #require(innerTagsScrollView.documentView?.bounds.height)
        let innerTagsClipHeight = innerTagsScrollView.contentView.bounds.height
        #expect(
            innerTagsDocHeight > innerTagsClipHeight,
            "Expected internal tags ScrollView overflow scrolling active (docHeight=\(innerTagsDocHeight)pt <= clipHeight=\(innerTagsClipHeight)pt)"
        )

        // Part B: Hosted inside MainWindowContentView at minimum window size 1000 × 600
        let suiteName = "quietslip.tests.compactinspector.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        let stubAX = SplitInspectorStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: SplitInspectorStubFrontmostAppProvider(),
            textExtractor: SplitInspectorStubTextExtractor(),
            sourceResolver: SplitInspectorStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/compact-inspector-layout-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: SplitInspectorStubHotkeyService()
        )
        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.selectedHighlightIDs = [primary.id]

        let mainRegionBox = InspectorRegionFrameBox()
        let minSize = NSSize(
            width: MainWindowView.minimumWindowWidth,
            height: MainWindowView.minimumWindowHeight
        )
        let mainWindow = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en)
            .onPreferenceChange(InspectorLayoutRegionFramesKey.self) { frames in
                mainRegionBox.frames = frames
            },
            size: minSize
        )
        defer { mainWindow.close() }
        mainWindow.setContentSize(minSize)
        await relayoutAsync(mainWindow, passes: 3)

        let mainQuote = try #require(mainRegionBox.frames[.quoteSection])
        let mainNote = try #require(mainRegionBox.frames[.noteSection])
        let mainTags = try #require(mainRegionBox.frames[.tagsSection])
        let mainSource = try #require(mainRegionBox.frames[.sourceMetadataCard])

        #expect(abs(mainQuote.height - 200) <= 2, "Expected 1000×600 quote height ≈ 200pt, got \(mainQuote.height)pt")
        #expect(abs(mainNote.height - 120) <= 2, "Expected 1000×600 note height ≈ 120pt, got \(mainNote.height)pt")
        #expect(abs(mainTags.height - 80) <= 2, "Expected 1000×600 tags height ≈ 80pt, got \(mainTags.height)pt")
        #expect(abs((mainSource.minY - mainTags.maxY) - SageSpacing.section) <= 3)

        let splitView = try #require(locateMasterDetailSplitView(in: mainWindow))
        let inspectorPane = splitView.arrangedSubviews[1]
        let mainOuterScroll = try #require(locateInspectorOuterScrollView(in: inspectorPane))
        let mainDocHeight = try #require(mainOuterScroll.documentView?.bounds.height)
        let mainClipHeight = mainOuterScroll.contentView.bounds.height
        #expect(
            mainDocHeight > mainClipHeight + 20,
            "Expected whole-page scroll active in MainWindow 1000×600 (docHeight=\(mainDocHeight)pt <= clipHeight=\(mainClipHeight)pt)"
        )
        let mainInnerTagsScroll = try #require(
            locateInnerTagsScrollView(
                in: inspectorPane,
                excluding: mainOuterScroll,
                tagsFrame: mainTags
            ),
            "Expected inner tags NSScrollView in MainWindow 1000×600"
        )
        let mainInnerTagsDocHeight = try #require(mainInnerTagsScroll.documentView?.bounds.height)
        let mainInnerTagsClipHeight = mainInnerTagsScroll.contentView.bounds.height
        #expect(
            mainInnerTagsDocHeight > mainInnerTagsClipHeight,
            "Expected internal tags ScrollView overflow scrolling active in MainWindow 1000×600 (docHeight=\(mainInnerTagsDocHeight)pt <= clipHeight=\(mainInnerTagsClipHeight)pt)"
        )
    }

    @Test("Missing-PDF warning card dynamically recomputes 5:3:2 caps, bottom alignment, and compact scroll threshold")
    func inspectorMissingPDFWarningDynamicallyRecomputes532CapsAndBottomAlignment() async throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let missingPath = "/tmp/quietslip-missing-pdf-\(UUID().uuidString).pdf"
        let pdfSource = CapturedSource(
            kind: .pdf,
            title: "Relocated Monograph.pdf",
            url: nil,
            filePath: missingPath,
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:\(missingPath)"
        )
        let appSource = CapturedSource(
            kind: .app,
            title: "Standalone Notes Scratchpad",
            url: nil,
            filePath: nil,
            appName: "Notes",
            appBundleID: "com.apple.Notes",
            canonicalKey: "app:com.apple.Notes:Standalone Notes Scratchpad"
        )

        let overflowingQuote = (1...35).map { "Overflowing quote line \($0) testing source-card cap shifts." }.joined(separator: "\n")
        let overflowingNote = (1...25).map { "Overflowing note line \($0) testing source-card cap shifts." }.joined(separator: "\n")
        let pdfAssignedTags = (1...20).map { String(format: "pdf-overflow-taxonomy-tag-%02d", $0) }
        let appAssignedTags = (1...20).map { String(format: "app-overflow-taxonomy-tag-%02d", $0) }

        let saved = try repo.saveCaptured(
            CapturedPayload(
                quote: overflowingQuote,
                source: pdfSource,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: overflowingNote,
            tagNames: pdfAssignedTags
        )
        let savedApp = try repo.saveCaptured(
            CapturedPayload(
                quote: overflowingQuote,
                source: appSource,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: overflowingNote,
            tagNames: appAssignedTags
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()
        vm.selectedHighlightIDs = [saved.id]
        vm.refreshLocalFileStatus(for: saved.source.id)

        let regionBox = InspectorRegionFrameBox()
        let tallSize = NSSize(width: 900, height: 1100)
        let window = makeHostedWindow(
            rootView: HighlightInspectorView(vm: vm)
                .environment(\.appLanguage, .en)
                .onPreferenceChange(InspectorLayoutRegionFramesKey.self) { frames in
                    regionBox.frames = frames
                },
            size: tallSize,
            styleMask: [.borderless]
        )
        defer { window.close() }
        await relayoutAsync(window, passes: 3)

        // 1. Tall viewport (900 × 1100): taller Missing-PDF card stays bottom-aligned and 5:3:2 caps recalculate above it
        let tallQuote = try #require(regionBox.frames[.quoteSection])
        let tallNote = try #require(regionBox.frames[.noteSection])
        let tallTags = try #require(regionBox.frames[.tagsSection])
        let tallSource = try #require(regionBox.frames[.sourceMetadataCard])

        #expect(
            tallSource.height > 140,
            "Expected taller Missing-PDF warning card (> 140pt), got \(tallSource.height)pt"
        )
        let tallBottomInset = tallSize.height - tallSource.maxY
        #expect(
            abs(tallBottomInset - SageSpacing.section) <= 3,
            "Expected Missing-PDF source card bottom inset ≈ \(SageSpacing.section)pt at 900×1100, got \(tallBottomInset)pt"
        )
        let tallTotal = tallQuote.height + tallNote.height + tallTags.height
        #expect(tallTotal > 400, "Expected expanded sections total > 400pt at 900×1100, got \(tallTotal)pt")
        #expect(abs(tallQuote.height / tallTotal - 0.5) <= 0.01)
        #expect(abs(tallNote.height / tallTotal - 0.3) <= 0.01)
        #expect(abs(tallTags.height / tallTotal - 0.2) <= 0.01)

        // 2. Live selection switch at 900 × 1100 from Missing-PDF (~175pt) to App-only (~58pt):
        // measuredSourceCardHeight shrinks cleanly without stale height, expanding 5:3:2 caps & staying bottom-aligned
        vm.selectedHighlightIDs = [savedApp.id]
        await relayoutAsync(window, passes: 3)

        let tallAppQuote = try #require(regionBox.frames[.quoteSection])
        let tallAppNote = try #require(regionBox.frames[.noteSection])
        let tallAppTags = try #require(regionBox.frames[.tagsSection])
        let tallAppSource = try #require(regionBox.frames[.sourceMetadataCard])

        #expect(
            tallAppSource.height < tallSource.height - 50,
            "Expected App-only source card to shrink significantly below Missing-PDF (\(tallSource.height)pt), got \(tallAppSource.height)pt"
        )
        let tallAppTotal = tallAppQuote.height + tallAppNote.height + tallAppTags.height
        #expect(
            tallAppTotal > tallTotal + 40,
            "Expected sections total to reclaim height after shrinking source card (\(tallTotal)pt -> \(tallAppTotal)pt)"
        )
        #expect(abs(tallAppQuote.height / tallAppTotal - 0.5) <= 0.01)
        #expect(abs(tallAppNote.height / tallAppTotal - 0.3) <= 0.01)
        #expect(abs(tallAppTags.height / tallAppTotal - 0.2) <= 0.01)
        let tallAppBottomInset = tallSize.height - tallAppSource.maxY
        #expect(
            abs(tallAppBottomInset - SageSpacing.section) <= 3,
            "Expected App-only source card bottom inset ≈ \(SageSpacing.section)pt at 900×1100, got \(tallAppBottomInset)pt"
        )

        // 3. Switch back to Missing-PDF and resize to 900 × 700 (below the taller Missing-PDF threshold):
        // clamps to 200/120/80 and scrolls whole page
        vm.selectedHighlightIDs = [saved.id]
        let compactSize = NSSize(width: 900, height: 700)
        window.setContentSize(compactSize)
        await relayoutAsync(window, passes: 3)

        let compactQuote = try #require(regionBox.frames[.quoteSection])
        let compactNote = try #require(regionBox.frames[.noteSection])
        let compactTags = try #require(regionBox.frames[.tagsSection])
        let compactSource = try #require(regionBox.frames[.sourceMetadataCard])

        #expect(abs(compactQuote.height - 200) <= 2, "Expected clamped quote ≈ 200pt at 900×700, got \(compactQuote.height)pt")
        #expect(abs(compactNote.height - 120) <= 2, "Expected clamped note ≈ 120pt at 900×700, got \(compactNote.height)pt")
        #expect(abs(compactTags.height - 80) <= 2, "Expected clamped tags ≈ 80pt at 900×700, got \(compactTags.height)pt")
        #expect(abs((compactSource.minY - compactTags.maxY) - SageSpacing.section) <= 3)

        let missingPDFContentView = try #require(window.contentView)
        let outerScrollView = try #require(
            locateInspectorOuterScrollView(in: missingPDFContentView),
            "Expected outer inspector NSScrollView at 900 × 700"
        )
        let docHeight = try #require(outerScrollView.documentView?.bounds.height)
        let clipHeight = outerScrollView.contentView.bounds.height
        #expect(
            docHeight > clipHeight + 20,
            "Expected whole-page scroll active for Missing-PDF at 900×700 (docHeight=\(docHeight)pt <= clipHeight=\(clipHeight)pt)"
        )

        // 4. At 900 × 700, switching live to App-only (~58pt) dynamically exits compact mode into bottom-aligned 5:3:2
        vm.selectedHighlightIDs = [savedApp.id]
        await relayoutAsync(window, passes: 3)

        let compactAppQuote = try #require(regionBox.frames[.quoteSection])
        let compactAppNote = try #require(regionBox.frames[.noteSection])
        let compactAppTags = try #require(regionBox.frames[.tagsSection])
        let compactAppSource = try #require(regionBox.frames[.sourceMetadataCard])

        let compactAppTotal = compactAppQuote.height + compactAppNote.height + compactAppTags.height
        #expect(
            compactAppTotal > 400,
            "Expected App-only source at 900×700 to exit compact floor (> 400pt), got \(compactAppTotal)pt"
        )
        #expect(abs(compactAppQuote.height / compactAppTotal - 0.5) <= 0.01)
        #expect(abs(compactAppNote.height / compactAppTotal - 0.3) <= 0.01)
        #expect(abs(compactAppTags.height / compactAppTotal - 0.2) <= 0.01)
        let compactAppBottomInset = compactSize.height - compactAppSource.maxY
        #expect(
            abs(compactAppBottomInset - SageSpacing.section) <= 3,
            "Expected App-only source card bottom inset ≈ \(SageSpacing.section)pt at 900×700, got \(compactAppBottomInset)pt"
        )
    }

    // MARK: - Reusable Hosting & Measurement Helpers

    @MainActor
    private final class InspectorRegionFrameBox {
        var frames: [InspectorLayoutRegionID: CGRect] = [:]
    }

    private func locateInspectorOuterScrollView(in rootView: NSView) -> NSScrollView? {
        descendants(of: rootView, matching: NSScrollView.self).max { lhs, rhs in
            lhs.convert(lhs.bounds, to: nil).maxY < rhs.convert(rhs.bounds, to: nil).maxY
        }
    }

    private func locateInnerTagsScrollView(
        in rootView: NSView,
        excluding outerScrollView: NSScrollView,
        tagsFrame: CGRect
    ) -> NSScrollView? {
        let rootHeight = rootView.window?.contentView?.bounds.height ?? rootView.bounds.height
        return descendants(of: rootView, matching: NSScrollView.self).first { scrollView in
            guard scrollView !== outerScrollView,
                  !(scrollView.documentView is NSTextView) else {
                return false
            }
            let windowRect = scrollView.convert(scrollView.bounds, to: nil)
            let topDownRect = CGRect(
                x: windowRect.minX,
                y: rootHeight - windowRect.maxY,
                width: windowRect.width,
                height: windowRect.height
            )
            return topDownRect.intersects(tagsFrame)
        }
    }

    private func locateTextEditorScrollView(
        in rootView: NSView,
        matching sectionFrame: CGRect
    ) -> NSScrollView? {
        let rootHeight = rootView.window?.contentView?.bounds.height ?? rootView.bounds.height
        return descendants(of: rootView, matching: NSScrollView.self).first { scrollView in
            guard scrollView.documentView is NSTextView else {
                return false
            }
            let windowRect = scrollView.convert(scrollView.bounds, to: nil)
            let topDownRect = CGRect(
                x: windowRect.minX,
                y: rootHeight - windowRect.maxY,
                width: windowRect.width,
                height: windowRect.height
            )
            return topDownRect.intersects(sectionFrame)
        }
    }

    private func makeHostedWindow<Content: View>(
        rootView: Content,
        size: NSSize,
        styleMask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    ) -> NSWindow {
        _ = NSApplication.shared
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sceneBridgingOptions = .all
        let window = UnconstrainedTestWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = hostingController
        window.setContentSize(size)
        window.orderBack(nil)
        window.layoutIfNeeded()
        pumpMainRunLoop()
        window.layoutIfNeeded()
        pumpMainRunLoop()
        return window
    }

    private func pumpMainRunLoop(duration: TimeInterval = 0.08) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
    }

    private func relayout(_ window: NSWindow) {
        window.layoutIfNeeded()
        pumpMainRunLoop()
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        pumpMainRunLoop()
    }

    private func relayoutAsync(
        _ window: NSWindow,
        passes: Int = 2,
        duration: TimeInterval = 0.08
    ) async {
        let nanoseconds = UInt64(max(0.02, duration) * 1_000_000_000)
        for _ in 0..<max(1, passes) {
            window.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: nanoseconds)
            if let contentView = window.contentView,
               let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
                contentView.cacheDisplay(in: contentView.bounds, to: rep)
            }
            window.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: nanoseconds)
        }
    }

    private func locateMasterDetailSplitView(in window: NSWindow) -> NSSplitView? {
        guard let rootView = window.contentView else { return nil }
        let splitViews = descendants(of: rootView, matching: NSSplitView.self)
        return splitViews.first(where: { $0.arrangedSubviews.count == 2 })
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

    // MARK: - Fixtures

    private func makeAppStateAndDetail() throws -> (AppState, HighlightDetail, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "SwiftUI Adaptive Layout Architecture",
            url: "https://example.com/adaptive-layout",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/adaptive-layout"
        )
        let saved = try repo.saveCaptured(
            CapturedPayload(
                quote: "Balanced split columns adapt smoothly from compact laptops to ultra-wide displays.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "Split view and inspector adaptive layout fixture",
            tagNames: ["layout", "ui"]
        )
        let detail = try #require(
            try repo.fetchHighlights(filter: .all, searchQuery: "").first(where: { $0.id == saved.id })
        )

        let suiteName = "quietslip.tests.splitinspector.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        let stubAX = SplitInspectorStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: SplitInspectorStubFrontmostAppProvider(),
            textExtractor: SplitInspectorStubTextExtractor(),
            sourceResolver: SplitInspectorStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/split-inspector-layout-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: SplitInspectorStubHotkeyService()
        )
        return (appState, detail, { defaults.removePersistentDomain(forName: suiteName) })
    }
}

private struct SplitInspectorStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct SplitInspectorStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct SplitInspectorStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct SplitInspectorStubSourceResolver: SourceResolving, Sendable {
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

private struct SplitInspectorStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}

/// Prevents AppKit from clamping wide test windows (e.g., 1440pt or 2560pt) down to the host
/// machine's physical display width when running UI layout tests against a live WindowServer.
@MainActor
private final class UnconstrainedTestWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
