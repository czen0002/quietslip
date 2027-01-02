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

@Suite("MainWindow Sage Archive Shell & Layout", .serialized)
@MainActor
struct MainWindowLayoutAlignmentTests {
    @Test("MainWindowLayout constants match Sage Archive collapsible shell metrics and accommodate expanded panes")
    func mainWindowLayoutConstantsMatchSageArchiveShell() {
        #expect(MainWindowLayout.sidebarWidth == 256)
        #expect(MainWindowLayout.highlightListMinWidth == 320)
        #expect(MainWindowLayout.inspectorMinWidth == 420)
        #expect(MainWindowLayout.splitDividerThickness == 1)
        #expect(MainWindowLayout.expandedMinimumContentWidth == 998)
        #expect(MainWindowView.minimumWindowWidth == 1000)
        #expect(MainWindowView.minimumWindowHeight == 600)
        #expect(MainWindowView.minimumWindowWidth >= MainWindowLayout.expandedMinimumContentWidth)
        #expect(MainWindowLayout.paneHeaderHeight == 56)
        #expect(MainWindowLayout.paneFooterHeight == 36)
        #expect(MainWindowLayout.trafficLightClearance == 76)
    }

    @Test("Expanding sidebar at minimum window width does not snap the window wider")
    func expandingSidebarAtMinimumWindowWidthDoesNotSnapWindowWider() throws {
        let (appState, _, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.isSidebarCollapsed = true

        let minSize = NSSize(
            width: MainWindowView.minimumWindowWidth,
            height: MainWindowView.minimumWindowHeight
        )
        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: minSize
        )
        defer { window.close() }

        // Resize explicitly to minimum window width after initial hosting layout (simulating user resize to minWidth)
        window.setContentSize(minSize)
        relayout(window)

        let collapsedWidth = window.contentLayoutRect.width
        #expect(abs(collapsedWidth - MainWindowView.minimumWindowWidth) <= 1)

        session.vm.toggleSidebar()
        #expect(session.vm.isSidebarCollapsed == false)
        relayout(window)

        let expandedWidth = window.contentLayoutRect.width
        #expect(
            expandedWidth <= MainWindowView.minimumWindowWidth + 1,
            "Expanding sidebar from minimum width snapped window outward from \(collapsedWidth)pt to \(expandedWidth)pt"
        )
    }

    @Test("Window command guard scopes ⌘1, ⌘2, and ⌘F to the active non-sheet main window")
    func windowCommandGuardScopesToActiveNonSheetMainWindow() {
        _ = NSApplication.shared

        let mainWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 600),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        let otherWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 580),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        let modalSheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let sheetHostingWindow = StubAttachedSheetWindow(stubbedAttachedSheet: modalSheet)

        // 1. Headless / nil keyWindow preserves unit test execution
        #expect(MainWindowContentView.shouldHandleWindowCommand(hostWindow: mainWindow, keyWindow: nil) == true)
        #expect(MainWindowContentView.shouldHandleWindowCommand(hostWindow: nil, keyWindow: nil) == true)

        // 2. Main window is key and has no attached sheet
        #expect(MainWindowContentView.shouldHandleWindowCommand(hostWindow: mainWindow, keyWindow: mainWindow) == true)

        // 3. Main window is key but presenting a modal sheet (QuickEdit / Rename / Merge)
        #expect(
            MainWindowContentView.shouldHandleWindowCommand(
                hostWindow: sheetHostingWindow,
                keyWindow: sheetHostingWindow
            ) == false
        )
        #expect(
            MainWindowContentView.shouldHandleWindowCommand(
                hostWindow: nil,
                keyWindow: sheetHostingWindow
            ) == false
        )

        // 4. Another window (Settings, Onboarding, QuickNote) is key
        #expect(MainWindowContentView.shouldHandleWindowCommand(hostWindow: mainWindow, keyWindow: otherWindow) == false)
    }

    @Test("MainWindowContentView switches between expanded status pill and collapsed filter bar while hosting Master-Detail HSplitView")
    func mainWindowShellSwitchesTopbarModesAndHostsMasterDetailSideBySide() throws {
        let (appState, _, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        session.vm.reload()

        // Expanded sidebar state: hosts SidebarView + topbar status pill + HSplitView(HighlightListView, HighlightInspectorView)
        session.vm.isSidebarCollapsed = false
        let expandedContent = MainWindowContentView(
            appState: appState,
            vm: session.vm,
            revisionBridge: session.revisionBridge
        )
        let expandedTypeDesc = String(describing: type(of: expandedContent.body))
        #expect(!expandedTypeDesc.contains("NavigationSplitView"))
        #expect(expandedTypeDesc.contains("HSplitView"))
        #expect(expandedTypeDesc.contains("HighlightListView"))
        #expect(expandedTypeDesc.contains("HighlightInspectorView"))
        #expect(MainWindowContentView.usesCollapsedTopbarFilters(for: session.vm) == false)

        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            ),
            size: NSSize(width: 1240, height: 780)
        )
        defer { window.close() }

        let splitView = try #require(
            locateMasterDetailSplitView(in: window),
            "Expected HSplitView hosting HighlightListView and HighlightInspectorView side-by-side"
        )
        #expect(splitView.arrangedSubviews.count == 2)
        let expandedSplitWidth = splitView.bounds.width
        #expect(splitView.arrangedSubviews[0].bounds.width >= 300)
        #expect(splitView.arrangedSubviews[1].bounds.width >= 380)
        #expect(!descendants(of: splitView.arrangedSubviews[0], matching: NSScrollView.self).isEmpty)
        #expect(descendants(of: splitView.arrangedSubviews[0], matching: NSTableView.self).isEmpty)

        // Collapse sidebar: switches to collapsed topbar filter bar and widens Master-Detail workspace
        session.vm.toggleSidebar()
        #expect(session.vm.isSidebarCollapsed == true)
        #expect(MainWindowContentView.usesCollapsedTopbarFilters(for: session.vm) == true)

        window.layoutIfNeeded()
        pumpMainRunLoop()
        window.layoutIfNeeded()
        pumpMainRunLoop()

        let collapsedSplitView = try #require(locateMasterDetailSplitView(in: window))
        #expect(collapsedSplitView.arrangedSubviews.count == 2)
        #expect(collapsedSplitView.bounds.width > expandedSplitWidth + 150)

        // Switching to Board mode keeps sidebar collapsed
        session.vm.toggleBoardMode()
        #expect(session.vm.viewMode == .board)
        #expect(session.vm.isSidebarCollapsed == true)
        #expect(MainWindowContentView.usesCollapsedTopbarFilters(for: session.vm) == true)
    }

    @Test("Collapsed topbar popovers support source filtering, Cmd-click multi-source selection, tag selection, and localized chip labels")
    func collapsedTopbarPopoverFilteringAndMultiSourceSelection() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let sourceA = CapturedSource(
            kind: .web,
            title: "Tools for Thought",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tools"
        )
        let sourceB = CapturedSource(
            kind: .pdf,
            title: "Elements of Typographic Style",
            url: nil,
            filePath: "/books/elements.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/elements.pdf"
        )
        let hA = try repo.saveCaptured(
            CapturedPayload(quote: "Quote A", source: sourceA, capturedAt: Date(timeIntervalSince1970: 10)),
            note: "",
            tagNames: ["workflow"]
        )
        let hB = try repo.saveCaptured(
            CapturedPayload(quote: "Quote B", source: sourceB, capturedAt: Date(timeIntervalSince1970: 20)),
            note: "Note B",
            tagNames: ["typography"]
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        // Popover source filtering
        #expect(MainWindowContentView.filteredPopoverSources(vm.sources, query: "  ").count == 2)
        let filtered = MainWindowContentView.filteredPopoverSources(vm.sources, query: "typo")
        #expect(filtered.map(\.id) == [hB.source.id])

        // Default chip titles
        #expect(MainWindowContentView.collapsedSourcesChipTitle(for: vm, language: .en) == "Sources")
        #expect(MainWindowContentView.collapsedSourcesChipTitle(for: vm, language: .zhHans) == "来源")
        #expect(MainWindowContentView.collapsedTagsChipTitle(for: vm, language: .en) == "Tags")
        #expect(MainWindowContentView.collapsedTagsChipTitle(for: vm, language: .zhHant) == "標籤")

        // Plain-click selects single source and dismisses popover (preserving orthogonal unannotated + tag filters)
        let workflowTagID = try #require(vm.tags.first(where: { $0.tag.normalizedName == "workflow" })?.id)
        let typographyTagID = try #require(vm.tags.first(where: { $0.tag.normalizedName == "typography" })?.id)
        let orthogonalBase = HighlightFilter(annotationScope: .unannotated, tagIDs: [workflowTagID])

        let singleTap = MainWindowContentView.resolveSourcePopoverTap(
            currentFilter: orthogonalBase,
            tappedSourceID: hA.source.id,
            isCommandPressed: false
        )
        #expect(
            singleTap.nextFilter == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hA.source.id],
                tagIDs: [workflowTagID]
            )
        )
        #expect(singleTap.shouldDismissPopover == true)
        vm.filter = singleTap.nextFilter
        #expect(MainWindowContentView.collapsedSourcesChipTitle(for: vm, language: .en) == "Tools for Thought")

        // Cmd-click adds second source and keeps popover open while preserving orthogonal filters
        let multiTap = MainWindowContentView.resolveSourcePopoverTap(
            currentFilter: vm.filter,
            tappedSourceID: hB.source.id,
            isCommandPressed: true
        )
        #expect(
            multiTap.nextFilter == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hA.source.id, hB.source.id],
                tagIDs: [workflowTagID]
            )
        )
        #expect(multiTap.shouldDismissPopover == false)
        vm.filter = multiTap.nextFilter
        #expect(MainWindowContentView.collapsedSourcesChipTitle(for: vm, language: .en) == "2 Selected Sources")

        // Cmd-click toggles source off cleanly while preserving orthogonal filters
        let deselectA = MainWindowContentView.resolveSourcePopoverTap(
            currentFilter: vm.filter,
            tappedSourceID: hA.source.id,
            isCommandPressed: true
        )
        #expect(
            deselectA.nextFilter == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hB.source.id],
                tagIDs: [workflowTagID]
            )
        )
        #expect(deselectA.shouldDismissPopover == false)

        // Plain-click on sole selected source clears ONLY sources (preserving unannotated + tag filters)
        let resetTap = MainWindowContentView.resolveSourcePopoverTap(
            currentFilter: deselectA.nextFilter,
            tappedSourceID: hB.source.id,
            isCommandPressed: false
        )
        #expect(resetTap.nextFilter == orthogonalBase)
        #expect(resetTap.shouldDismissPopover == true)

        // Unknown single source fallback title
        vm.filter = .source(UUID())
        #expect(
            MainWindowContentView.collapsedSourcesChipTitle(for: vm, language: .en)
                == L10n.MainWindow.sourceHeaderFallback(language: .en)
        )

        // Tag popover multi-select toggles orthogonally and stays open; "All Tags" (nil) clears only tags and dismisses
        let sourceAndUnannotated = HighlightFilter(annotationScope: .unannotated, sourceIDs: [hA.source.id])
        let firstTagTap = MainWindowContentView.resolveTagPopoverTap(
            currentFilter: sourceAndUnannotated,
            tappedTagID: workflowTagID
        )
        #expect(
            firstTagTap.nextFilter == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hA.source.id],
                tagIDs: [workflowTagID]
            )
        )
        #expect(firstTagTap.shouldDismissPopover == false)
        vm.filter = firstTagTap.nextFilter
        #expect(MainWindowContentView.collapsedTagsChipTitle(for: vm, language: .en) == "#workflow")

        let secondTagTap = MainWindowContentView.resolveTagPopoverTap(
            currentFilter: vm.filter,
            tappedTagID: typographyTagID
        )
        #expect(
            secondTagTap.nextFilter == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hA.source.id],
                tagIDs: [workflowTagID, typographyTagID]
            )
        )
        #expect(secondTagTap.shouldDismissPopover == false)
        vm.filter = secondTagTap.nextFilter
        let firstSelectedTagName = try #require(vm.selectedTagSummaries.first?.tag.name)
        #expect(
            MainWindowContentView.collapsedTagsChipTitle(for: vm, language: .en)
                == "#\(firstSelectedTagName) +1"
        )

        // Fallback when selected tag IDs are absent from vm.tags
        vm.filter = HighlightFilter(tagIDs: [UUID(), UUID()])
        #expect(MainWindowContentView.collapsedTagsChipTitle(for: vm, language: .en) == "2 Selected Tags")
        vm.filter = HighlightFilter(tagIDs: [UUID()])
        #expect(
            MainWindowContentView.collapsedTagsChipTitle(for: vm, language: .en)
                == L10n.MainWindow.tagHeaderFallback(language: .en)
        )

        // Toggling one tag off leaves remaining tag + keeps popover open
        let toggleOffFirst = MainWindowContentView.resolveTagPopoverTap(
            currentFilter: secondTagTap.nextFilter,
            tappedTagID: workflowTagID
        )
        #expect(
            toggleOffFirst.nextFilter == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hA.source.id],
                tagIDs: [typographyTagID]
            )
        )
        #expect(toggleOffFirst.shouldDismissPopover == false)

        // "All Tags" (nil) clears ONLY tagIDs and dismisses popover
        let clearTagsTap = MainWindowContentView.resolveTagPopoverTap(
            currentFilter: secondTagTap.nextFilter,
            tappedTagID: nil
        )
        #expect(clearTagsTap.nextFilter == sourceAndUnannotated)
        #expect(clearTagsTap.shouldDismissPopover == true)

        // Popover source & tag taps preserve annotationScope: .annotated
        let annotatedBase = HighlightFilter(annotationScope: .annotated, tagIDs: [workflowTagID])
        let annotatedSourceTap = MainWindowContentView.resolveSourcePopoverTap(
            currentFilter: annotatedBase,
            tappedSourceID: hA.source.id,
            isCommandPressed: false
        )
        #expect(
            annotatedSourceTap.nextFilter == HighlightFilter(
                annotationScope: .annotated,
                sourceIDs: [hA.source.id],
                tagIDs: [workflowTagID]
            )
        )
        #expect(annotatedSourceTap.shouldDismissPopover == true)

        let annotatedMultiSourceTap = MainWindowContentView.resolveSourcePopoverTap(
            currentFilter: annotatedSourceTap.nextFilter,
            tappedSourceID: hB.source.id,
            isCommandPressed: true
        )
        #expect(
            annotatedMultiSourceTap.nextFilter == HighlightFilter(
                annotationScope: .annotated,
                sourceIDs: [hA.source.id, hB.source.id],
                tagIDs: [workflowTagID]
            )
        )
        #expect(annotatedMultiSourceTap.shouldDismissPopover == false)

        let annotatedClearSourceTap = MainWindowContentView.resolveSourcePopoverTap(
            currentFilter: annotatedSourceTap.nextFilter,
            tappedSourceID: hA.source.id,
            isCommandPressed: false
        )
        #expect(annotatedClearSourceTap.nextFilter == annotatedBase)
        #expect(annotatedClearSourceTap.shouldDismissPopover == true)

        let annotatedAddTagTap = MainWindowContentView.resolveTagPopoverTap(
            currentFilter: annotatedSourceTap.nextFilter,
            tappedTagID: typographyTagID
        )
        #expect(
            annotatedAddTagTap.nextFilter == HighlightFilter(
                annotationScope: .annotated,
                sourceIDs: [hA.source.id],
                tagIDs: [workflowTagID, typographyTagID]
            )
        )
        #expect(annotatedAddTagTap.shouldDismissPopover == false)

        let annotatedClearTagsTap = MainWindowContentView.resolveTagPopoverTap(
            currentFilter: annotatedAddTagTap.nextFilter,
            tappedTagID: nil
        )
        #expect(
            annotatedClearTagsTap.nextFilter == HighlightFilter(
                annotationScope: .annotated,
                sourceIDs: [hA.source.id],
                tagIDs: []
            )
        )
        #expect(annotatedClearTagsTap.shouldDismissPopover == true)
    }

    @Test("Expanded active filter chips render in canonical order, dismiss orthogonally, and show Clear only for 2+ chips")
    func expandedActiveFilterChipsOrderActionsAndClearVisibility() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let sourceA = CapturedSource(
            kind: .web,
            title: "Tools for Thought",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tools"
        )
        let sourceB = CapturedSource(
            kind: .pdf,
            title: "Elements of Typographic Style",
            url: nil,
            filePath: "/books/elements.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/elements.pdf"
        )
        let hA = try repo.saveCaptured(
            CapturedPayload(quote: "Quote A", source: sourceA, capturedAt: Date(timeIntervalSince1970: 10)),
            note: "",
            tagNames: ["workflow"]
        )
        let hB = try repo.saveCaptured(
            CapturedPayload(quote: "Quote B", source: sourceB, capturedAt: Date(timeIntervalSince1970: 20)),
            note: "",
            tagNames: ["typography"]
        )

        let suiteName = "quietslip.tests.expandedchips.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        let stubAX = LayoutStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: LayoutStubFrontmostAppProvider(),
            textExtractor: LayoutStubTextExtractor(),
            sourceResolver: LayoutStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/expanded-chips-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: LayoutStubHotkeyService()
        )
        let session = MainWindowSession(appState: appState)
        let vm = session.vm
        vm.reload()

        let workflowTag = try #require(vm.tags.first(where: { $0.tag.normalizedName == "workflow" }))
        let typographyTag = try #require(vm.tags.first(where: { $0.tag.normalizedName == "typography" }))

        // 1. .all -> empty chips, Clear button absent
        vm.filter = .all
        vm.reload()
        #expect(MainWindowContentView.expandedActiveFilterChips(for: vm, language: .en).isEmpty)
        let allStrings = collectSwiftUITextStrings(
            for: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge),
            language: .en
        )
        #expect(allStrings.contains(L10n.Sidebar.allHighlights(language: .en)))
        #expect(!allStrings.contains(L10n.MainWindow.clearAllFilters(language: .en)))

        // 2. Single chip (.unannotated) -> 1 chip with "note" icon, Clear button absent
        vm.filter = .unannotated
        vm.reload()
        let singleChips = MainWindowContentView.expandedActiveFilterChips(for: vm, language: .en)
        #expect(singleChips == [
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "annotation.unannotated",
                title: L10n.Sidebar.unannotated(language: .en),
                systemImage: "note",
                style: .standard,
                maxTitleWidth: nil,
                action: .clearAnnotationScope
            ),
        ])
        let oneChipStrings = collectSwiftUITextStrings(
            for: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge),
            language: .en
        )
        #expect(!oneChipStrings.contains(L10n.MainWindow.clearAllFilters(language: .en)))

        // 2b. Single chip (.annotated) -> 1 chip with "note.text" icon, Clear button absent
        vm.filter = .annotated
        vm.reload()
        let singleAnnotatedChips = MainWindowContentView.expandedActiveFilterChips(for: vm, language: .en)
        #expect(singleAnnotatedChips == [
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "annotation.annotated",
                title: L10n.Sidebar.annotated(language: .en),
                systemImage: "note.text",
                style: .standard,
                maxTitleWidth: nil,
                action: .clearAnnotationScope
            ),
        ])
        let oneAnnotatedChipStrings = collectSwiftUITextStrings(
            for: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge),
            language: .en
        )
        #expect(oneAnnotatedChipStrings.contains(L10n.Sidebar.annotated(language: .en)))
        #expect(!oneAnnotatedChipStrings.contains(L10n.MainWindow.clearAllFilters(language: .en)))

        // 3. Single source + single tag -> 2 chips (source, #tag), Clear button shown
        vm.filter = HighlightFilter(sourceIDs: [hA.source.id], tagIDs: [workflowTag.id])
        vm.reload()
        let twoChips = MainWindowContentView.expandedActiveFilterChips(for: vm, language: .en)
        #expect(twoChips == [
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "sources",
                title: "Tools for Thought",
                systemImage: SourceDisplayCategory.web.symbolName,
                style: .standard,
                maxTitleWidth: 180,
                action: .clearSources
            ),
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "tag.\(workflowTag.id.uuidString)",
                title: "#workflow",
                systemImage: nil,
                style: .tag,
                maxTitleWidth: 150,
                action: .removeTag(workflowTag.id)
            ),
        ])
        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let rendered = collectSwiftUITextStrings(
                for: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge),
                language: lang
            )
            #expect(rendered.contains("Tools for Thought"))
            #expect(rendered.contains("#workflow"))
            #expect(rendered.contains(L10n.MainWindow.clearAllFilters(language: lang)))
        }

        // 4. Unannotated + 2 sources + 2 tags -> 4 chips in canonical order [unannotated, aggregated sources, #tag1, #tag2]
        let fullFilter = HighlightFilter(
            annotationScope: .unannotated,
            sourceIDs: [hA.source.id, hB.source.id],
            tagIDs: [workflowTag.id, typographyTag.id]
        )
        vm.filter = fullFilter
        vm.reload()
        let orderedTagSummaries = vm.selectedTagSummaries
        #expect(orderedTagSummaries.count == 2)

        let fourChips = MainWindowContentView.expandedActiveFilterChips(for: vm, language: .en)
        #expect(fourChips == [
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "annotation.unannotated",
                title: L10n.Sidebar.unannotated(language: .en),
                systemImage: "note",
                style: .standard,
                maxTitleWidth: nil,
                action: .clearAnnotationScope
            ),
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "sources",
                title: L10n.MainWindow.selectedSourcesHeader(2, language: .en),
                systemImage: "folder",
                style: .standard,
                maxTitleWidth: nil,
                action: .clearSources
            ),
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "tag.\(orderedTagSummaries[0].id.uuidString)",
                title: "#\(orderedTagSummaries[0].tag.name)",
                systemImage: nil,
                style: .tag,
                maxTitleWidth: 150,
                action: .removeTag(orderedTagSummaries[0].id)
            ),
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "tag.\(orderedTagSummaries[1].id.uuidString)",
                title: "#\(orderedTagSummaries[1].tag.name)",
                systemImage: nil,
                style: .tag,
                maxTitleWidth: 150,
                action: .removeTag(orderedTagSummaries[1].id)
            ),
        ])

        // 4b. Annotated + 2 sources + 2 tags -> 4 chips in canonical order [annotated, aggregated sources, #tag1, #tag2]
        let fullAnnotatedFilter = HighlightFilter(
            annotationScope: .annotated,
            sourceIDs: [hA.source.id, hB.source.id],
            tagIDs: [workflowTag.id, typographyTag.id]
        )
        vm.filter = fullAnnotatedFilter
        vm.reload()
        let fourAnnotatedChips = MainWindowContentView.expandedActiveFilterChips(for: vm, language: .en)
        #expect(fourAnnotatedChips == [
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "annotation.annotated",
                title: L10n.Sidebar.annotated(language: .en),
                systemImage: "note.text",
                style: .standard,
                maxTitleWidth: nil,
                action: .clearAnnotationScope
            ),
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "sources",
                title: L10n.MainWindow.selectedSourcesHeader(2, language: .en),
                systemImage: "folder",
                style: .standard,
                maxTitleWidth: nil,
                action: .clearSources
            ),
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "tag.\(orderedTagSummaries[0].id.uuidString)",
                title: "#\(orderedTagSummaries[0].tag.name)",
                systemImage: nil,
                style: .tag,
                maxTitleWidth: 150,
                action: .removeTag(orderedTagSummaries[0].id)
            ),
            MainWindowContentView.ExpandedActiveFilterChipItem(
                id: "tag.\(orderedTagSummaries[1].id.uuidString)",
                title: "#\(orderedTagSummaries[1].tag.name)",
                systemImage: nil,
                style: .tag,
                maxTitleWidth: 150,
                action: .removeTag(orderedTagSummaries[1].id)
            ),
        ])
        let afterClearAnnotatedScope = MainWindowContentView.applyExpandedFilterChipAction(
            .clearAnnotationScope,
            to: fullAnnotatedFilter
        )
        #expect(
            afterClearAnnotatedScope == HighlightFilter(
                annotationScope: .all,
                sourceIDs: [hA.source.id, hB.source.id],
                tagIDs: [workflowTag.id, typographyTag.id]
            )
        )

        // Removing aggregated sources clears ONLY sourceIDs so re-selecting another source preserves unannotated + tags
        let afterClearSources = MainWindowContentView.applyExpandedFilterChipAction(.clearSources, to: fullFilter)
        #expect(
            afterClearSources == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [],
                tagIDs: [workflowTag.id, typographyTag.id]
            )
        )
        let afterReselectSource = afterClearSources.settingSources([hB.source.id])
        #expect(
            afterReselectSource == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hB.source.id],
                tagIDs: [workflowTag.id, typographyTag.id]
            )
        )

        // Removing one tag leaves the other tag, unannotated, and sources intact
        let afterRemoveOneTag = MainWindowContentView.applyExpandedFilterChipAction(
            .removeTag(workflowTag.id),
            to: fullFilter
        )
        #expect(
            afterRemoveOneTag == HighlightFilter(
                annotationScope: .unannotated,
                sourceIDs: [hA.source.id, hB.source.id],
                tagIDs: [typographyTag.id]
            )
        )

        // Clearing annotation scope leaves sources and tags intact
        let afterClearAnnotation = MainWindowContentView.applyExpandedFilterChipAction(
            .clearAnnotationScope,
            to: fullFilter
        )
        #expect(
            afterClearAnnotation == HighlightFilter(
                annotationScope: .all,
                sourceIDs: [hA.source.id, hB.source.id],
                tagIDs: [workflowTag.id, typographyTag.id]
            )
        )

        // 5. Fallback chips for unmatched source ID and unmatched tag IDs (sorted by uuidString)
        let missingTagB = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let missingTagA = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        vm.filter = HighlightFilter(sourceIDs: [UUID()], tagIDs: [workflowTag.id, missingTagB, missingTagA])
        let fallbackChips = MainWindowContentView.expandedActiveFilterChips(for: vm, language: .en)
        #expect(fallbackChips.count == 4)
        #expect(fallbackChips[0].title == L10n.MainWindow.sourceHeaderFallback(language: .en))
        #expect(fallbackChips[0].systemImage == "folder")
        #expect(fallbackChips[1].id == "tag.\(workflowTag.id.uuidString)")
        #expect(fallbackChips[2] == MainWindowContentView.ExpandedActiveFilterChipItem(
            id: "tag.\(missingTagA.uuidString)",
            title: L10n.MainWindow.tagHeaderFallback(language: .en),
            systemImage: nil,
            style: .tag,
            maxTitleWidth: nil,
            action: .removeTag(missingTagA)
        ))
        #expect(fallbackChips[3] == MainWindowContentView.ExpandedActiveFilterChipItem(
            id: "tag.\(missingTagB.uuidString)",
            title: L10n.MainWindow.tagHeaderFallback(language: .en),
            systemImage: nil,
            style: .tag,
            maxTitleWidth: nil,
            action: .removeTag(missingTagB)
        ))

        // 6. SageActiveFilterChip hugs short titles tightly, caps long titles cleanly, and expanded 4-chip bar does not widen minimum-width window
        let shortChipController = NSHostingController(
            rootView: SageActiveFilterChip(
                title: "#ui",
                style: .tag,
                maxTitleWidth: 150,
                removeAccessibilityLabel: L10n.MainWindow.removeFilterAccessibility("#ui", language: .en),
                onRemove: {}
            )
        )
        let longChipController = NSHostingController(
            rootView: SageActiveFilterChip(
                title: "#extraordinarily-long-archival-taxonomy-tag-name-that-must-truncate",
                style: .tag,
                maxTitleWidth: 150,
                removeAccessibilityLabel: L10n.MainWindow.removeFilterAccessibility("#long", language: .en),
                onRemove: {}
            )
        )
        #expect(shortChipController.view.fittingSize.width < 100)
        #expect(longChipController.view.fittingSize.width <= 190)

        vm.isSidebarCollapsed = false
        vm.filter = fullFilter
        vm.reload()
        let minSize = NSSize(
            width: MainWindowView.minimumWindowWidth,
            height: MainWindowView.minimumWindowHeight
        )
        let expandedWindow = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en),
            size: minSize
        )
        defer { expandedWindow.close() }
        expandedWindow.setContentSize(minSize)
        relayout(expandedWindow)
        #expect(expandedWindow.contentLayoutRect.width <= MainWindowView.minimumWindowWidth + 1)
    }

    @Test("applyExpandedFilterChipAction(.removeTag) is strictly idempotent when tag is already absent")
    func applyExpandedFilterChipActionRemoveTagIsIdempotent() {
        let sourceID = UUID()
        let keptTagID = UUID()
        let removedTagID = UUID()

        let filterWithoutTag = HighlightFilter(
            annotationScope: .unannotated,
            sourceIDs: [sourceID],
            tagIDs: [keptTagID]
        )

        let afterRemovingAbsentTag = MainWindowContentView.applyExpandedFilterChipAction(
            .removeTag(removedTagID),
            to: filterWithoutTag
        )
        #expect(afterRemovingAbsentTag == filterWithoutTag)
        #expect(!afterRemovingAbsentTag.tagIDs.contains(removedTagID))

        let filterWithTag = HighlightFilter(
            annotationScope: .unannotated,
            sourceIDs: [sourceID],
            tagIDs: [keptTagID, removedTagID]
        )
        let afterFirstRemoval = MainWindowContentView.applyExpandedFilterChipAction(
            .removeTag(removedTagID),
            to: filterWithTag
        )
        let afterSecondRemoval = MainWindowContentView.applyExpandedFilterChipAction(
            .removeTag(removedTagID),
            to: afterFirstRemoval
        )
        #expect(afterFirstRemoval == filterWithoutTag)
        #expect(afterSecondRemoval == filterWithoutTag)
    }

    @Test("Expanded topbar active filter chips bar omits redundant highlight count while All Highlights pill retains it")
    func expandedTopbarActiveFilterChipsOmitCountWhileStatusPillRetainsIt() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let sourceA = CapturedSource(
            kind: .web,
            title: "Tools for Thought",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tools"
        )
        let sourceB = CapturedSource(
            kind: .pdf,
            title: "Elements of Typographic Style",
            url: nil,
            filePath: "/books/elements.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/elements.pdf"
        )
        let hA1 = try repo.saveCaptured(
            CapturedPayload(quote: "Quote A1", source: sourceA, capturedAt: Date(timeIntervalSince1970: 10)),
            note: "Annotated note",
            tagNames: ["workflow"]
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Quote A2", source: sourceA, capturedAt: Date(timeIntervalSince1970: 20)),
            note: "",
            tagNames: ["workflow"]
        )
        _ = try repo.saveCaptured(
            CapturedPayload(quote: "Quote B1", source: sourceB, capturedAt: Date(timeIntervalSince1970: 30)),
            note: "",
            tagNames: ["typography"]
        )

        let suiteName = "quietslip.tests.topbarcount.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        let stubAX = LayoutStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: LayoutStubFrontmostAppProvider(),
            textExtractor: LayoutStubTextExtractor(),
            sourceResolver: LayoutStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/topbar-filter-count-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: LayoutStubHotkeyService()
        )
        let session = MainWindowSession(appState: appState)
        let vm = session.vm
        vm.isSidebarCollapsed = false
        vm.reload()

        let workflowTag = try #require(vm.tags.first(where: { $0.tag.normalizedName == "workflow" }))
        let clearTitle = L10n.MainWindow.clearAllFilters(language: .en)

        // 1. Single active filter (.source): shows chip title, omits Clear and omits highlight count
        vm.filter = .source(hA1.source.id)
        vm.reload()
        #expect(vm.highlights.count == 2)
        let singleSourceStrings = collectSwiftUITextStrings(
            in: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge).unifiedTopCommandBar,
            language: .en
        )
        #expect(singleSourceStrings.contains("Tools for Thought"))
        #expect(!singleSourceStrings.contains(clearTitle))
        #expect(!singleSourceStrings.contains("\(vm.highlights.count)"))

        // 2. Single active filter (.unannotated): shows chip title, omits Clear and omits highlight count
        vm.filter = .unannotated
        vm.reload()
        #expect(vm.highlights.count == 2)
        let singleUnannotatedStrings = collectSwiftUITextStrings(
            in: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge).unifiedTopCommandBar,
            language: .en
        )
        #expect(singleUnannotatedStrings.contains(L10n.Sidebar.unannotated(language: .en)))
        #expect(!singleUnannotatedStrings.contains(clearTitle))
        #expect(!singleUnannotatedStrings.contains("\(vm.highlights.count)"))

        // 3. Multiple active filters (2+ chips) in both .list and .board modes: shows all chips + Clear, omits count
        vm.filter = HighlightFilter(
            annotationScope: .unannotated,
            sourceIDs: [hA1.source.id],
            tagIDs: [workflowTag.id]
        )
        vm.reload()
        #expect(vm.highlights.count == 1)

        for mode in [MiddleViewMode.list, .board] {
            vm.viewMode = mode
            let multiChipStrings = collectSwiftUITextStrings(
                in: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge).unifiedTopCommandBar,
                language: .en
            )
            #expect(multiChipStrings.contains(L10n.Sidebar.unannotated(language: .en)))
            #expect(multiChipStrings.contains("Tools for Thought"))
            #expect(multiChipStrings.contains("#workflow"))
            #expect(multiChipStrings.contains(clearTitle))
            #expect(!multiChipStrings.contains("\(vm.highlights.count)"))
        }

        // 4. .all filter: unifiedTopCommandBar routes to activeFilterStatusPill, retaining header title and total count
        vm.viewMode = .list
        vm.filter = .all
        vm.reload()
        #expect(vm.highlights.count == 3)
        let statusPillStrings = collectSwiftUITextStrings(
            in: MainWindowContentView(appState: appState, vm: vm, revisionBridge: session.revisionBridge).unifiedTopCommandBar,
            language: .en
        )
        #expect(statusPillStrings.contains(vm.headerTitle(language: .en)))
        #expect(statusPillStrings.contains("\(vm.highlights.count)"))
        #expect(!statusPillStrings.contains(clearTitle))
    }

    @Test("SageActiveFilterChip maxTitleWidth fits short titles tightly and caps long titles inside a finite-width HStack")
    func activeFilterChipMaxTitleWidthIsNonGreedyInFiniteWidthHStack() throws {
        let frameBox = ActiveChipFrameBox()
        let maxTitleWidth: CGFloat = 180
        // Chrome: leading 10 + trailing 7 + HStack spacing 5 + remove button 14 = 36pt (allow modest layout tolerance)
        let expectedMaxCappedChipWidth = maxTitleWidth + 44

        let hostView = VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                SageActiveFilterChip(
                    title: "#AI",
                    style: .tag,
                    maxTitleWidth: maxTitleWidth,
                    removeAccessibilityLabel: "Remove #AI",
                    onRemove: {}
                )
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ActiveChipTestFramesKey.self,
                            value: ["short": proxy.frame(in: .global)]
                        )
                    }
                )

                Spacer(minLength: 0)
            }
            .frame(width: 460, alignment: .leading)

            HStack(spacing: 8) {
                SageActiveFilterChip(
                    title: "#extraordinarily-long-archival-taxonomy-tag-name-that-must-truncate-cleanly",
                    style: .tag,
                    maxTitleWidth: maxTitleWidth,
                    removeAccessibilityLabel: "Remove long tag",
                    onRemove: {}
                )
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ActiveChipTestFramesKey.self,
                            value: ["long": proxy.frame(in: .global)]
                        )
                    }
                )

                Spacer(minLength: 0)
            }
            .frame(width: 460, alignment: .leading)
        }
        .padding(16)
        .onPreferenceChange(ActiveChipTestFramesKey.self) { frames in
            frameBox.frames = frames
        }

        let window = makeHostedWindow(
            rootView: hostView,
            size: NSSize(width: 520, height: 140)
        )
        defer { window.close() }
        relayout(window)

        let shortFrame = try #require(frameBox.frames["short"])
        let longFrame = try #require(frameBox.frames["long"])

        #expect(
            shortFrame.width < 110,
            "Short chip '#AI' width (\(shortFrame.width)pt) must hug tightly (< 110pt, well below maxTitleWidth 180pt)"
        )
        #expect(
            longFrame.width <= expectedMaxCappedChipWidth,
            "Long chip width (\(longFrame.width)pt) must cap cleanly at <= \(expectedMaxCappedChipWidth)pt"
        )
        #expect(
            longFrame.width > shortFrame.width + 60,
            "Long chip width (\(longFrame.width)pt) should expand up to its cap beyond short chip (\(shortFrame.width)pt)"
        )
    }

    @Test("HighlightListView resolves and renders 3-state empty views across all languages with independent clearing")
    func highlightListViewRendersThreeStateEmptyViewsAcrossLanguages() throws {
        // Pure state resolver coverage
        let sampleID = UUID()
        #expect(LibraryEmptyStateKind.resolve(searchQuery: "", filter: .all) == .emptyLibrary)
        #expect(LibraryEmptyStateKind.resolve(searchQuery: "   \n ", filter: .all) == .emptyLibrary)
        #expect(LibraryEmptyStateKind.resolve(searchQuery: "", filter: .annotated) == .emptyFiltered)
        #expect(LibraryEmptyStateKind.resolve(searchQuery: "", filter: .unannotated) == .emptyFiltered)
        #expect(
            LibraryEmptyStateKind.resolve(
                searchQuery: "  ",
                filter: HighlightFilter(sourceIDs: [sampleID], tagIDs: [UUID()])
            ) == .emptyFiltered
        )
        #expect(
            LibraryEmptyStateKind.resolve(searchQuery: "needle", filter: .all)
                == .emptySearch(hasActiveFilters: false)
        )
        #expect(
            LibraryEmptyStateKind.resolve(searchQuery: "needle", filter: .tag(sampleID))
                == .emptySearch(hasActiveFilters: true)
        )

        let populatedRepo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let sourceA = CapturedSource(
            kind: .web,
            title: "Tools for Thought",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tools"
        )
        let sourceB = CapturedSource(
            kind: .pdf,
            title: "Elements of Typographic Style",
            url: nil,
            filePath: "/books/elements.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/elements.pdf"
        )
        _ = try populatedRepo.saveCaptured(
            CapturedPayload(quote: "Quote A", source: sourceA, capturedAt: Date(timeIntervalSince1970: 10)),
            note: "Annotated note",
            tagNames: ["workflow"]
        )
        let savedB = try populatedRepo.saveCaptured(
            CapturedPayload(quote: "Quote B", source: sourceB, capturedAt: Date(timeIntervalSince1970: 20)),
            note: "",
            tagNames: ["typography"]
        )

        let emptyRepo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let emptyLibraryVM = LibraryViewModel(repository: emptyRepo)
        emptyLibraryVM.reload()

        let vm = LibraryViewModel(repository: populatedRepo)
        vm.reload()
        let workflowTagID = try #require(vm.tags.first(where: { $0.tag.normalizedName == "workflow" })?.id)
        let zeroResultFilter = HighlightFilter(
            annotationScope: .unannotated,
            sourceIDs: [savedB.source.id],
            tagIDs: [workflowTagID]
        )

        let unannotatedOnlyRepo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        _ = try unannotatedOnlyRepo.saveCaptured(
            CapturedPayload(quote: "Only unannotated quote", source: sourceB, capturedAt: Date(timeIntervalSince1970: 30)),
            note: "",
            tagNames: ["typography"]
        )
        let unannotatedOnlyVM = LibraryViewModel(repository: unannotatedOnlyRepo)
        unannotatedOnlyVM.filter = .annotated
        unannotatedOnlyVM.reload()

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            // 1. Truly empty library
            let emptyLibStrings = collectSwiftUITextStrings(for: HighlightListView(vm: emptyLibraryVM), language: lang)
            #expect(emptyLibStrings.contains(L10n.HighlightList.emptyTitle(language: lang)))
            #expect(emptyLibStrings.contains(L10n.HighlightList.emptyDescription(language: lang)))
            #expect(!emptyLibStrings.contains(L10n.HighlightList.emptyFilteredTitle(language: lang)))
            #expect(!emptyLibStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
            #expect(!emptyLibStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))

            // 1b. Pure .annotated filter yielding 0 highlights renders emptyFiltered state
            #expect(unannotatedOnlyVM.highlights.isEmpty)
            let emptyAnnotatedStrings = collectSwiftUITextStrings(for: HighlightListView(vm: unannotatedOnlyVM), language: lang)
            #expect(emptyAnnotatedStrings.contains(L10n.HighlightList.emptyFilteredTitle(language: lang)))
            #expect(emptyAnnotatedStrings.contains(L10n.HighlightList.emptyFilteredDescription(language: lang)))
            #expect(emptyAnnotatedStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
            #expect(!emptyAnnotatedStrings.contains(L10n.HighlightList.emptyTitle(language: lang)))
            #expect(!emptyAnnotatedStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))

            // 2. Active orthogonal filter with 0 results (no search query)
            vm.searchQuery = ""
            vm.filter = zeroResultFilter
            vm.reload()
            #expect(vm.highlights.isEmpty)
            let filteredStrings = collectSwiftUITextStrings(for: HighlightListView(vm: vm), language: lang)
            #expect(filteredStrings.contains(L10n.HighlightList.emptyFilteredTitle(language: lang)))
            #expect(filteredStrings.contains(L10n.HighlightList.emptyFilteredDescription(language: lang)))
            #expect(filteredStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
            #expect(!filteredStrings.contains(L10n.HighlightList.emptyTitle(language: lang)))
            #expect(!filteredStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))

            // 3. Active search + active filter with 0 results -> BOTH Clear Search and Clear Filters rendered
            vm.searchQuery = "no-such-highlight"
            vm.filter = zeroResultFilter
            vm.reload()
            #expect(vm.highlights.isEmpty)
            let searchAndFilterStrings = collectSwiftUITextStrings(for: HighlightListView(vm: vm), language: lang)
            #expect(searchAndFilterStrings.contains(L10n.HighlightList.emptySearchTitle(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.HighlightList.emptySearchDescription(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))

            // Independent clearing: clearing search preserves active filter
            vm.searchQuery = ""
            vm.reload()
            #expect(vm.filter == zeroResultFilter)
            #expect(LibraryEmptyStateKind.resolve(searchQuery: vm.searchQuery, filter: vm.filter) == .emptyFiltered)

            // Independent clearing: clearing filters preserves search query
            vm.searchQuery = "no-such-highlight"
            vm.filter = zeroResultFilter
            vm.reload()
            vm.filter = .all
            vm.reload()
            #expect(vm.searchQuery == "no-such-highlight")
            #expect(
                LibraryEmptyStateKind.resolve(searchQuery: vm.searchQuery, filter: vm.filter)
                    == .emptySearch(hasActiveFilters: false)
            )
            let searchOnlyStrings = collectSwiftUITextStrings(for: HighlightListView(vm: vm), language: lang)
            #expect(searchOnlyStrings.contains(L10n.HighlightList.emptySearchTitle(language: lang)))
            #expect(searchOnlyStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))
            #expect(!searchOnlyStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
        }
    }

    @Test("Master-Detail stream subheader and inspector action toolbar align at 56pt and render Sage Archive elements")
    func masterDetailPaneHeadersAlignAt56ptAndRenderSageElements() throws {
        let (appState, detail, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.selectedHighlightIDs = [detail.id]

        let paneHeaderBox = PaneHeaderFrameBox()
        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en)
            .onPreferenceChange(WorkspacePaneHeaderFramesKey.self) { frames in
                paneHeaderBox.frames = frames
            },
            size: NSSize(width: 1240, height: 780)
        )
        defer { window.close() }

        relayout(window)

        let listSubheaderFrame = try #require(
            paneHeaderBox.frames[.highlightListSubheader],
            "Expected HighlightListView subheader frame via WorkspacePaneHeaderFramesKey"
        )
        let listDividerFrame = try #require(
            paneHeaderBox.frames[.highlightListDivider],
            "Expected HighlightListView bottom divider frame via WorkspacePaneHeaderFramesKey"
        )
        let inspectorToolbarFrame = try #require(
            paneHeaderBox.frames[.inspectorToolbar],
            "Expected HighlightInspectorView action toolbar frame via WorkspacePaneHeaderFramesKey"
        )
        let inspectorDividerFrame = try #require(
            paneHeaderBox.frames[.inspectorDivider],
            "Expected HighlightInspectorView bottom divider frame via WorkspacePaneHeaderFramesKey"
        )

        #expect(abs(listSubheaderFrame.height - MainWindowLayout.paneHeaderHeight) <= 1.5)
        #expect(abs(inspectorToolbarFrame.height - MainWindowLayout.paneHeaderHeight) <= 1.5)
        #expect(abs(listSubheaderFrame.minY - inspectorToolbarFrame.minY) <= 1.5)
        #expect(abs(listDividerFrame.minY - inspectorDividerFrame.minY) <= 1.5)
        #expect(abs((listDividerFrame.minY - listSubheaderFrame.minY) - MainWindowLayout.paneHeaderHeight) <= 1.5)
        #expect(abs((inspectorDividerFrame.minY - inspectorToolbarFrame.minY) - MainWindowLayout.paneHeaderHeight) <= 1.5)

        let splitView = try #require(
            locateMasterDetailSplitView(in: window),
            "Expected HSplitView hosting HighlightListView and HighlightInspectorView"
        )
        #expect(splitView.arrangedSubviews.count == 2)

        let listPane = splitView.arrangedSubviews[0]
        let inspectorPane = splitView.arrangedSubviews[1]

        let listScrollView = try #require(
            descendants(of: listPane, matching: NSScrollView.self).first,
            "Expected HighlightListView List NSScrollView inside left split pane"
        )
        let inspectorScrollView = try #require(
            descendants(of: inspectorPane, matching: NSScrollView.self).max { lhs, rhs in
                lhs.convert(lhs.bounds, to: nil).maxY < rhs.convert(rhs.bounds, to: nil).maxY
            },
            "Expected HighlightInspectorView ScrollView inside right split pane"
        )

        let windowContentHeight = try #require(window.contentView?.bounds.height)
        let listContentTopY = listScrollView.convert(listScrollView.bounds, to: nil).maxY
        let inspectorContentTopY = inspectorScrollView.convert(inspectorScrollView.bounds, to: nil).maxY

        // Convert AppKit bottom-left Y to top-down window coordinates matching SwiftUI .global frames
        let listScrollTopFromTop = windowContentHeight - listContentTopY
        let inspectorScrollTopFromTop = windowContentHeight - inspectorContentTopY
        let expectedHeaderSpan = MainWindowLayout.paneHeaderHeight + SageBorder.hairline
        let listHeaderSpan = listScrollTopFromTop - listSubheaderFrame.minY
        let inspectorHeaderSpan = inspectorScrollTopFromTop - inspectorToolbarFrame.minY

        #expect(
            abs(listHeaderSpan - expectedHeaderSpan) <= 1.5,
            "HighlightListView stream subheader + divider (\(listHeaderSpan)pt) must equal \(expectedHeaderSpan)pt"
        )
        #expect(
            abs(inspectorHeaderSpan - expectedHeaderSpan) <= 1.5,
            "HighlightInspectorView action toolbar + divider (\(inspectorHeaderSpan)pt) must equal \(expectedHeaderSpan)pt"
        )
        #expect(
            abs(listScrollTopFromTop - listDividerFrame.maxY) <= 1.5,
            "HighlightListView List top (\(listScrollTopFromTop)pt) must sit directly below its bottom divider (\(listDividerFrame.maxY)pt)"
        )
        #expect(
            abs(inspectorScrollTopFromTop - inspectorDividerFrame.maxY) <= 1.5,
            "HighlightInspectorView ScrollView top (\(inspectorScrollTopFromTop)pt) must sit directly below its bottom divider (\(inspectorDividerFrame.maxY)pt)"
        )
        #expect(
            abs(listContentTopY - inspectorContentTopY) <= 1.5,
            "Stream subheader divider (y=\(listContentTopY)) and inspector toolbar divider (y=\(inspectorContentTopY)) must align horizontally"
        )

        // Verify expected Sage Archive copy in both panes
        let listStrings = collectSwiftUITextStrings(for: HighlightListView(vm: session.vm), language: .en)
        #expect(!listStrings.contains(where: { $0.contains("⌘1") }))
        #expect(listStrings.contains(L10n.MainWindow.highlightCount(1, language: .en)))
        #expect(listStrings.contains(session.vm.headerTitle(language: .en)))

        let inspectorStrings = collectSwiftUITextStrings(for: HighlightInspectorView(vm: session.vm), language: .en)
        #expect(inspectorStrings.contains(L10n.Inspector.quoteTitle(language: .en)))
        #expect(inspectorStrings.contains(L10n.Inspector.noteTitle(language: .en)))
        #expect(inspectorStrings.contains(L10n.Inspector.noteAutoSaved(language: .en)))

        // Empty search state in HighlightListView renders Clear Search action
        session.vm.searchQuery = "no-such-highlight-query"
        session.vm.reload()
        let emptySearchStrings = collectSwiftUITextStrings(for: HighlightListView(vm: session.vm), language: .en)
        #expect(emptySearchStrings.contains(L10n.HighlightList.emptySearchTitle(language: .en)))
        #expect(emptySearchStrings.contains(L10n.HighlightList.clearSearchButton(language: .en)))

        // Empty library state in HighlightListView renders shortcut pills
        let emptyRepo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let emptyVM = LibraryViewModel(repository: emptyRepo)
        emptyVM.reload()
        let emptyLibraryStrings = collectSwiftUITextStrings(for: HighlightListView(vm: emptyVM), language: .en)
        #expect(emptyLibraryStrings.contains(L10n.HighlightList.emptyTitle(language: .en)))
        #expect(emptyLibraryStrings.contains(where: { $0.contains(L10n.Settings.quickSaveLabel(language: .en)) }))
        #expect(emptyLibraryStrings.contains(where: { $0.contains(L10n.Settings.captureWithNoteLabel(language: .en)) }))
    }

    @Test("Board View subheader aligns at 56pt and footer aligns at 36pt with Sidebar footer across populated, empty, and cleared-shortcut states")
    func boardSubheaderAndFooterAlignWithListAndSidebarAcrossStates() throws {
        let (appState, _, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        session.vm.isSidebarCollapsed = false
        session.vm.viewMode = .list
        session.vm.reload()

        let paneHeaderBox = PaneHeaderFrameBox()
        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en)
            .onPreferenceChange(WorkspacePaneHeaderFramesKey.self) { frames in
                paneHeaderBox.frames = frames
            },
            size: NSSize(width: 1240, height: 780)
        )
        defer { window.close() }

        // 1. Measure List mode subheader baseline
        relayout(window)
        let listSubheaderFrame = try #require(
            paneHeaderBox.frames[.highlightListSubheader],
            "Expected HighlightListView subheader frame in List mode"
        )
        let listDividerFrame = try #require(
            paneHeaderBox.frames[.highlightListDivider],
            "Expected HighlightListView divider frame in List mode"
        )

        // 2. Switch to Board mode (populated) and verify 56pt subheader + 36pt aligned footer
        session.vm.viewMode = .board
        relayout(window)

        let boardSubheader = try #require(
            paneHeaderBox.frames[.boardSubheader],
            "Expected BoardGridView subheader frame in Board mode"
        )
        let boardSubheaderDivider = try #require(
            paneHeaderBox.frames[.boardSubheaderDivider],
            "Expected BoardGridView subheader divider frame in Board mode"
        )
        let boardFooterDivider = try #require(
            paneHeaderBox.frames[.boardFooterDivider],
            "Expected BoardGridView footer divider frame in Board mode"
        )
        let boardFooterBar = try #require(
            paneHeaderBox.frames[.boardFooterBar],
            "Expected BoardGridView footer bar frame in Board mode"
        )
        let sidebarFooterDivider = try #require(
            paneHeaderBox.frames[.sidebarFooterDivider],
            "Expected SidebarView footer divider frame in Board mode"
        )
        let sidebarFooterBar = try #require(
            paneHeaderBox.frames[.sidebarFooterBar],
            "Expected SidebarView footer bar frame in Board mode"
        )

        #expect(abs(boardSubheader.height - MainWindowLayout.paneHeaderHeight) <= 1.5)
        #expect(abs(boardSubheader.minY - listSubheaderFrame.minY) <= 1.5)
        #expect(abs((boardSubheaderDivider.minY - boardSubheader.minY) - MainWindowLayout.paneHeaderHeight) <= 1.5)
        #expect(abs(boardSubheaderDivider.minY - listDividerFrame.minY) <= 1.5)

        #expect(abs(boardFooterBar.height - MainWindowLayout.paneFooterHeight) <= 1.5)
        #expect(abs(sidebarFooterBar.height - MainWindowLayout.paneFooterHeight) <= 1.5)
        #expect(abs(boardFooterDivider.minY - sidebarFooterDivider.minY) <= 1.5)
        #expect(abs(boardFooterBar.minY - sidebarFooterBar.minY) <= 1.5)

        // 3. Empty filtered and empty search states keep boardFooterBar permanently mounted and aligned with sidebarFooterBar
        for (filter, query) in [(HighlightFilter.unannotated, ""), (HighlightFilter.all, "no-such-match")] {
            session.vm.filter = filter
            session.vm.searchQuery = query
            session.vm.reload()
            #expect(session.vm.highlights.isEmpty)
            relayout(window)

            let emptyBoardSubheader = try #require(paneHeaderBox.frames[.boardSubheader])
            let emptyBoardFooterDivider = try #require(paneHeaderBox.frames[.boardFooterDivider])
            let emptyBoardFooterBar = try #require(paneHeaderBox.frames[.boardFooterBar])
            let emptySidebarFooterDivider = try #require(paneHeaderBox.frames[.sidebarFooterDivider])
            let emptySidebarFooterBar = try #require(paneHeaderBox.frames[.sidebarFooterBar])

            #expect(abs(emptyBoardSubheader.height - MainWindowLayout.paneHeaderHeight) <= 1.5)
            #expect(abs(emptyBoardFooterBar.height - MainWindowLayout.paneFooterHeight) <= 1.5)
            #expect(abs(emptySidebarFooterBar.height - MainWindowLayout.paneFooterHeight) <= 1.5)
            #expect(abs(emptyBoardFooterDivider.minY - emptySidebarFooterDivider.minY) <= 1.5)
            #expect(abs(emptyBoardFooterBar.minY - emptySidebarFooterBar.minY) <= 1.5)
        }

        // 4. Clearing .captureSilent shortcut preserves 36pt sidebarFooterBar and divider alignment
        session.vm.filter = .all
        session.vm.searchQuery = ""
        session.vm.reload()
        appState.shortcutStore.set(nil, for: .captureSilent)
        #expect(appState.shortcutStore.displayString(for: .captureSilent) == nil)
        relayout(window)

        let clearedBoardFooterDivider = try #require(paneHeaderBox.frames[.boardFooterDivider])
        let clearedBoardFooterBar = try #require(paneHeaderBox.frames[.boardFooterBar])
        let clearedSidebarFooterDivider = try #require(paneHeaderBox.frames[.sidebarFooterDivider])
        let clearedSidebarFooterBar = try #require(paneHeaderBox.frames[.sidebarFooterBar])

        #expect(abs(clearedSidebarFooterBar.height - MainWindowLayout.paneFooterHeight) <= 1.5)
        #expect(abs(clearedBoardFooterBar.height - MainWindowLayout.paneFooterHeight) <= 1.5)
        #expect(abs(clearedBoardFooterDivider.minY - clearedSidebarFooterDivider.minY) <= 1.5)
        #expect(abs(clearedBoardFooterBar.minY - clearedSidebarFooterBar.minY) <= 1.5)

        // 5. Narrow hosted BoardGridView (640x500) with long single-source title gives title all remaining subheader width
        let narrowRepo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let longTitle = "An Exceptionally Long Archival Monograph About Distributed Knowledge Systems, Quiet Margins, and Visual Craft (Revised Edition).pdf"
        let longSource = CapturedSource(
            kind: .pdf,
            title: longTitle,
            url: nil,
            filePath: "/books/long-archival-monograph.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/long-archival-monograph.pdf"
        )
        let savedLong = try narrowRepo.saveCaptured(
            CapturedPayload(
                quote: "Margins invite contemplation.",
                source: longSource,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "",
            tagNames: []
        )
        let narrowVM = LibraryViewModel(repository: narrowRepo)
        narrowVM.reload()
        narrowVM.filter = .source(savedLong.source.id)
        narrowVM.reload()

        let narrowWindow = makeHostedWindow(
            rootView: BoardGridView(vm: narrowVM)
                .frame(width: 640, height: 500)
                .environment(\.appLanguage, .en),
            size: NSSize(width: 640, height: 500),
            styleMask: [.borderless]
        )
        defer { narrowWindow.close() }
        relayout(narrowWindow)

        let titleAnchor = try #require(
            collectPassThroughAnchorViews(in: narrowWindow.contentView).first,
            "Expected LibraryHeaderTitleView TooltipAnchorView (PassThroughAnchorNSView) in narrow BoardGridView"
        )
        let anchorWidth = titleAnchor.bounds.width
        #expect(
            anchorWidth > 360,
            "Expected long Board header title anchor width (\(anchorWidth)pt) to exceed 360pt in 640pt window now that dragHintShort moved to footer"
        )
    }

    @Test("HighlightInspectorView tag mutation helpers reject stale highlight IDs and normalize valid commits")
    func inspectorTagMutationGuardsRejectStaleHighlightIDs() {
        let highlightA = UUID()
        let highlightB = UUID()

        #expect(HighlightInspectorView.canMutateTags(editingHighlightID: nil, targetHighlightID: highlightA) == false)
        #expect(HighlightInspectorView.canMutateTags(editingHighlightID: highlightA, targetHighlightID: highlightB) == false)
        #expect(HighlightInspectorView.canMutateTags(editingHighlightID: highlightA, targetHighlightID: highlightA) == true)

        // Stale or nil editingHighlightID must never produce a tag commit
        #expect(
            HighlightInspectorView.resolveTagCommit(
                editingHighlightID: nil,
                targetHighlightID: highlightA,
                rawInput: "workflow",
                existingTags: []
            ) == nil
        )
        #expect(
            HighlightInspectorView.resolveTagCommit(
                editingHighlightID: highlightA,
                targetHighlightID: highlightB,
                rawInput: "workflow, calm-ui",
                existingTags: []
            ) == nil
        )

        // Matching editingHighlightID normalizes and deduplicates comma/Chinese-comma/newline inputs
        #expect(
            HighlightInspectorView.resolveTagCommit(
                editingHighlightID: highlightA,
                targetHighlightID: highlightA,
                rawInput: "#Workflow, calm-ui，WORKFLOW\narchival",
                existingTags: ["existing"]
            ) == ["existing", "Workflow", "calm-ui", "archival"]
        )

        // Duplicate-only or empty input yields nil (no-op)
        #expect(
            HighlightInspectorView.resolveTagCommit(
                editingHighlightID: highlightA,
                targetHighlightID: highlightA,
                rawInput: "   , existing ",
                existingTags: ["existing"]
            ) == nil
        )
    }

    @Test("Notification names for sidebar toggle and search focus are defined")
    func windowCommandNotificationNamesExist() {
        #expect(Notification.Name.quietslipToggleSidebar != Notification.Name.quietslipFocusSearch)
        #expect(Notification.Name.quietslipToggleSidebar != Notification.Name.quietslipFlushPendingEdits)
    }

    @Test("Collapsed topbar filter chips stay tightly sized, cap long source/tag titles, and never crush at minimum width")
    func collapsedTopbarChipsStayTightCapLongTitlesAndNeverCrushAtMinimumWidth() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let longTitle = "An Exceptionally Long Archival Monograph Title That Must Ellipsize Cleanly Without Expanding"
        let longTag = "extraordinarily-long-archival-taxonomy-tag-name"
        let longSource = CapturedSource(
            kind: .pdf,
            title: longTitle,
            url: nil,
            filePath: "/books/long-monograph.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/long-monograph.pdf"
        )
        let saved = try repo.saveCaptured(
            CapturedPayload(
                quote: "Typography exists to honor content.",
                source: longSource,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "",
            tagNames: [longTag]
        )

        let suiteName = "quietslip.tests.topbar.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        let stubAX = LayoutStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: LayoutStubFrontmostAppProvider(),
            textExtractor: LayoutStubTextExtractor(),
            sourceResolver: LayoutStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/topbar-layout-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: LayoutStubHotkeyService()
        )

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.isSidebarCollapsed = true

        let frameBox = ChipFrameBox()
        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.appLanguage, .en)
            .onPreferenceChange(CollapsedTopbarChipFramesKey.self) { frames in
                frameBox.frames = frames
            },
            size: NSSize(width: 1240, height: 780)
        )
        defer { window.close() }

        // 1. Default state at 1240pt: all 5 chips appear in strict left-to-right order and Sources hugs intrinsic width
        relayout(window)
        let allChip = try #require(frameBox.frames[.all])
        let annotatedChip = try #require(frameBox.frames[.annotated])
        let unannotatedChip = try #require(frameBox.frames[.unannotated])
        let sourcesChip = try #require(frameBox.frames[.sources])
        let tagsChip = try #require(frameBox.frames[.tags])

        #expect(allChip.maxX < annotatedChip.minX)
        #expect(annotatedChip.maxX < unannotatedChip.minX)
        #expect(unannotatedChip.maxX < sourcesChip.minX)
        #expect(sourcesChip.maxX < tagsChip.minX)

        #expect(
            sourcesChip.width < 150,
            "Default 'Sources' chip (\(sourcesChip.width)pt) must stay tight to its intrinsic width instead of greedily stretching to 184pt"
        )
        let sourcesToTagsGap = tagsChip.minX - sourcesChip.maxX
        #expect(
            sourcesToTagsGap >= 0 && sourcesToTagsGap <= 12,
            "Gap between Sources and Tags chips (\(sourcesToTagsGap)pt) must be tight without dead space"
        )

        // 2. Selecting long source title caps Sources chip non-greedily
        session.vm.filter = .source(saved.source.id)
        relayout(window)
        let longSourcesChip = try #require(frameBox.frames[.sources])
        let defaultTagsChip = try #require(frameBox.frames[.tags])
        #expect(
            longSourcesChip.width <= 186,
            "Long source chip (\(longSourcesChip.width)pt) must cap at <= 184pt"
        )
        #expect(
            defaultTagsChip.width < 130,
            "Default Tags chip (\(defaultTagsChip.width)pt) must stay tight"
        )

        // 3. Selecting long tag caps Tags chip non-greedily while Sources returns to tight width
        let longTagID = try #require(session.vm.tags.first?.id)
        session.vm.filter = .tag(longTagID)
        relayout(window)
        let unselectedSourcesChip = try #require(frameBox.frames[.sources])
        let longTagsChip = try #require(frameBox.frames[.tags])
        #expect(
            unselectedSourcesChip.width < 150,
            "Sources chip (\(unselectedSourcesChip.width)pt) must shrink back to intrinsic width when unselected"
        )
        #expect(
            longTagsChip.width <= 170,
            "Long tag chip (\(longTagsChip.width)pt) must cap at <= 168pt"
        )

        // 4. At minWidth (1000pt), all 5 filter chips must remain in strict left-to-right order and uncrushed
        session.vm.filter = .all
        window.setContentSize(
            NSSize(
                width: MainWindowView.minimumWindowWidth,
                height: MainWindowView.minimumWindowHeight
            )
        )
        relayout(window)

        let compactAll = try #require(frameBox.frames[.all])
        let compactAnnotated = try #require(frameBox.frames[.annotated])
        let compactUnannotated = try #require(frameBox.frames[.unannotated])
        let compactSources = try #require(frameBox.frames[.sources])
        let compactTags = try #require(frameBox.frames[.tags])
        #expect(compactAll.maxX < compactAnnotated.minX)
        #expect(compactAnnotated.maxX < compactUnannotated.minX)
        #expect(compactUnannotated.maxX < compactSources.minX)
        #expect(compactSources.maxX < compactTags.minX)
        #expect(
            compactAll.width >= allChip.width - 2,
            "All Highlights chip at minWidth (\(compactAll.width)pt) must not crush below its intrinsic width (\(allChip.width)pt)"
        )
        #expect(
            compactAnnotated.width >= annotatedChip.width - 2,
            "Annotated chip at minWidth (\(compactAnnotated.width)pt) must not crush below its intrinsic width (\(annotatedChip.width)pt)"
        )
        #expect(
            compactUnannotated.width >= unannotatedChip.width - 2,
            "Unannotated chip at minWidth (\(compactUnannotated.width)pt) must not crush below its intrinsic width (\(unannotatedChip.width)pt)"
        )
        #expect(
            compactSources.width >= sourcesChip.width - 2,
            "Sources chip at minWidth (\(compactSources.width)pt) must not crush below its intrinsic width (\(sourcesChip.width)pt)"
        )
        #expect(
            compactTags.width >= tagsChip.width - 2,
            "Tags chip at minWidth (\(compactTags.width)pt) must not crush below its intrinsic width (\(tagsChip.width)pt)"
        )
    }

    @Test("Posting .quietslipToggleSidebar toggles MainWindowContentView sidebar state end-to-end")
    func toggleSidebarNotificationTogglesCollapsedStateEndToEnd() throws {
        let (appState, _, cleanup) = try makeAppStateAndDetail()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        #expect(session.vm.isSidebarCollapsed == false)

        let window = makeHostedWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            ),
            size: NSSize(width: 1240, height: 780)
        )
        defer { window.close() }

        NotificationCenter.default.post(name: .quietslipToggleSidebar, object: nil)
        relayout(window)
        #expect(session.vm.isSidebarCollapsed == true)

        NotificationCenter.default.post(name: .quietslipToggleSidebar, object: nil)
        relayout(window)
        #expect(session.vm.isSidebarCollapsed == false)
    }

    @Test("bundle-app.sh resolves deployment target from Info.plist and active SDK version from SDKROOT")
    func bundleAppResolvesActiveMacOSSDKVersion() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scriptURL = repoRoot.appendingPathComponent("scripts/bundle-app.sh")
        let infoPlistURL = repoRoot.appendingPathComponent("AppSupport/Info.plist")

        let plistData = try Data(contentsOf: infoPlistURL)
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        )
        let expectedMinOS = try #require(plist["LSMinimumSystemVersion"] as? String)

        // Create a temporary fake SDK directory with SDKSettings.json to verify deterministic SDK resolution.
        let tempSDKDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("quietslip-sdk-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempSDKDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempSDKDir) }

        let settingsJSON = Data(#"{"Version":"26.5"}"#.utf8)
        try settingsJSON.write(to: tempSDKDir.appendingPathComponent("SDKSettings.json"))

        let stdoutURL = tempSDKDir.appendingPathComponent("stdout.txt")
        let stderrURL = tempSDKDir.appendingPathComponent("stderr.txt")
        FileManager.default.createFile(atPath: stdoutURL.path, contents: nil)
        FileManager.default.createFile(atPath: stderrURL.path, contents: nil)
        let stdoutHandle = try FileHandle(forWritingTo: stdoutURL)
        let stderrHandle = try FileHandle(forWritingTo: stderrURL)
        defer {
            try? stdoutHandle.close()
            try? stderrHandle.close()
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [scriptURL.path, "--print-platform-version"]
        var env = ProcessInfo.processInfo.environment
        env["SDKROOT"] = tempSDKDir.path
        process.environment = env
        process.standardOutput = stdoutHandle
        process.standardError = stderrHandle

        try process.run()
        process.waitUntilExit()
        try stdoutHandle.close()
        try stderrHandle.close()

        let stdout = String(
            decoding: try Data(contentsOf: stdoutURL),
            as: UTF8.self
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        let stderr = String(
            decoding: try Data(contentsOf: stderrURL),
            as: UTF8.self
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        #expect(
            process.terminationStatus == 0,
            "bundle-app.sh --print-platform-version failed with status \(process.terminationStatus): \(stderr)"
        )
        #expect(stdout == "minos=\(expectedMinOS) sdk=26.5")
    }

    // MARK: - Hosting & Measurement Helpers

    private func makeHostedWindow<Content: View>(
        rootView: Content,
        size: NSSize,
        styleMask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    ) -> NSWindow {
        _ = NSApplication.shared
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sceneBridgingOptions = .all
        let window = NSWindow(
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

    private func locateMasterDetailSplitView(in window: NSWindow) -> NSSplitView? {
        guard let rootView = window.contentView else { return nil }
        let splitViews = descendants(of: rootView, matching: NSSplitView.self)
        return splitViews.first(where: { $0.arrangedSubviews.count == 2 })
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

    @MainActor
    private final class ChipFrameBox {
        var frames: [CollapsedTopbarChipID: CGRect] = [:]
    }

    @MainActor
    private final class PaneHeaderFrameBox {
        var frames: [WorkspacePaneHeaderID: CGRect] = [:]
    }

    @MainActor
    private final class ActiveChipFrameBox {
        var frames: [String: CGRect] = [:]
    }

    private struct ActiveChipTestFramesKey: PreferenceKey {
        static let defaultValue: [String: CGRect] = [:]

        static func reduce(
            value: inout [String: CGRect],
            nextValue: () -> [String: CGRect]
        ) {
            value.merge(nextValue(), uniquingKeysWith: { _, new in new })
        }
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

    private func collectSwiftUITextStrings<V: View>(
        for view: @autoclosure () -> V,
        language: ResolvedLanguage
    ) -> Set<String> {
        AppLocalization.withLanguage(language) {
            var result = Set<String>()
            walkSwiftUIValue(view().body, depth: 0, into: &result)
            return result
        }
    }

    private func collectSwiftUITextStrings(
        in value: @autoclosure () -> Any,
        language: ResolvedLanguage
    ) -> Set<String> {
        AppLocalization.withLanguage(language) {
            var result = Set<String>()
            walkSwiftUIValue(value(), depth: 0, into: &result)
            return result
        }
    }

    private func walkSwiftUIValue(_ value: Any, depth: Int, into result: inout Set<String>) {
        guard depth < 120 else { return }

        if value is Text {
            extractStringsInsideText(value, depth: 0, into: &result)
            return
        }

        if let header = value as? SageSectionHeader {
            walkSwiftUIValue(header.body, depth: depth + 1, into: &result)
            return
        }

        if let activeChip = value as? SageActiveFilterChip {
            walkSwiftUIValue(activeChip.body, depth: depth + 1, into: &result)
            return
        }

        if let headerTitle = value as? LibraryHeaderTitleView {
            walkSwiftUIValue(headerTitle.body, depth: depth + 1, into: &result)
            return
        }

        if let forEach = value as? any MainWindowTestForEachInspectable {
            forEach.inspectMainWindowElements { elementView in
                walkSwiftUIValue(elementView, depth: depth + 1, into: &result)
            }
            return
        }

        if value is AppState
            || value is AppSettings
            || value is AppShortcutStore
            || value is LibraryViewModel
            || value is Image {
            return
        }

        let mirror = Mirror(reflecting: value)
        for child in mirror.children {
            if child.label == "action"
                || child.label == "onDismiss"
                || child.label == "onSave"
                || child.label == "onRemove" {
                continue
            }
            walkSwiftUIValue(child.value, depth: depth + 1, into: &result)
        }
    }

    private func extractStringsInsideText(_ value: Any, depth: Int, into result: inout Set<String>) {
        guard depth < 24 else { return }
        if let localizedKey = value as? LocalizedStringKey,
           let resolved = resolveLocalizedStringKey(localizedKey),
           !resolved.isEmpty {
            result.insert(resolved)
            return
        }
        if let text = value as? String, !text.isEmpty {
            result.insert(text)
            return
        }
        for child in Mirror(reflecting: value).children {
            extractStringsInsideText(child.value, depth: depth + 1, into: &result)
        }
    }

    private func resolveLocalizedStringKey(_ localizedKey: LocalizedStringKey) -> String? {
        let mirror = Mirror(reflecting: localizedKey)
        guard let formatKey = mirror.children.first(where: { $0.label == "key" })?.value as? String else {
            return nil
        }
        guard let rawArguments = mirror.children.first(where: { $0.label == "arguments" })?.value else {
            return formatKey
        }
        let argumentChildren = Array(Mirror(reflecting: rawArguments).children)
        guard !argumentChildren.isEmpty else {
            return formatKey
        }

        var stringifiedArgs: [String] = []
        stringifiedArgs.reserveCapacity(argumentChildren.count)
        for argChild in argumentChildren {
            guard let stringified = extractLocalizedFormatArgumentString(argChild.value) else {
                return formatKey
            }
            stringifiedArgs.append(stringified)
        }

        return substituteFormatSpecifiers(in: formatKey, arguments: stringifiedArgs) ?? formatKey
    }

    private func extractLocalizedFormatArgumentString(_ argument: Any) -> String? {
        let argMirror = Mirror(reflecting: argument)
        guard let storage = argMirror.children.first(where: { $0.label == "storage" })?.value else {
            return nil
        }
        let storageMirror = Mirror(reflecting: storage)
        guard let valueCase = storageMirror.children.first(where: { $0.label == "value" })?.value else {
            return nil
        }

        let payload: Any
        let valueCaseMirror = Mirror(reflecting: valueCase)
        if valueCaseMirror.displayStyle == .tuple,
           let first = valueCaseMirror.children.first?.value {
            payload = first
        } else {
            payload = valueCase
        }

        switch payload {
        case let value as String:
            return value
        case let value as Int:
            return String(value)
        case let value as Int64:
            return String(value)
        case let value as Int32:
            return String(value)
        case let value as UInt:
            return String(value)
        case let value as UInt64:
            return String(value)
        case let value as Double:
            return String(value)
        case let value as Float:
            return String(value)
        default:
            return nil
        }
    }

    private func substituteFormatSpecifiers(in format: String, arguments: [String]) -> String? {
        var output = ""
        output.reserveCapacity(format.count)

        let scalars = Array(format.unicodeScalars)
        var i = 0
        var sequentialCount = 0
        var referencedPositionalIndices = Set<Int>()
        var sawPositional = false
        var sawSequential = false

        let flags: Set<UnicodeScalar> = ["-", "+", " ", "#", "0"]
        let conversions: Set<UnicodeScalar> = [
            "@", "d", "i", "u", "o", "x", "X", "f", "F", "e", "E", "g", "G", "a", "A", "c", "s", "p",
        ]

        while i < scalars.count {
            let scalar = scalars[i]
            guard scalar == "%" else {
                output.unicodeScalars.append(scalar)
                i += 1
                continue
            }

            guard i + 1 < scalars.count else {
                return nil
            }
            if scalars[i + 1] == "%" {
                output.append("%")
                i += 2
                continue
            }

            var cursor = i + 1

            // Optional positional argument index: [1-9][0-9]*$
            var positionalIndex: Int?
            var digitsEnd = cursor
            while digitsEnd < scalars.count, scalars[digitsEnd] >= "0", scalars[digitsEnd] <= "9" {
                digitsEnd += 1
            }
            if digitsEnd > cursor, digitsEnd < scalars.count, scalars[digitsEnd] == "$" {
                let digits = String(String.UnicodeScalarView(scalars[cursor..<digitsEnd]))
                guard let parsed = Int(digits), parsed >= 1 else {
                    return nil
                }
                positionalIndex = parsed
                cursor = digitsEnd + 1
            }

            // Optional flags
            while cursor < scalars.count, flags.contains(scalars[cursor]) {
                cursor += 1
            }

            // Optional width (digits only; reject dynamic '*')
            while cursor < scalars.count, scalars[cursor] >= "0", scalars[cursor] <= "9" {
                cursor += 1
            }

            // Optional precision ('.' followed by digits)
            if cursor < scalars.count, scalars[cursor] == "." {
                cursor += 1
                while cursor < scalars.count, scalars[cursor] >= "0", scalars[cursor] <= "9" {
                    cursor += 1
                }
            }

            // Optional length modifier (hh, h, ll, l, q, L, z, t, j)
            if cursor < scalars.count {
                let c = scalars[cursor]
                if c == "h" || c == "l" {
                    cursor += 1
                    if cursor < scalars.count, scalars[cursor] == c {
                        cursor += 1
                    }
                } else if c == "q" || c == "L" || c == "z" || c == "t" || c == "j" {
                    cursor += 1
                }
            }

            // Conversion specifier
            guard cursor < scalars.count, conversions.contains(scalars[cursor]) else {
                return nil
            }

            if let pos = positionalIndex {
                sawPositional = true
                guard pos >= 1, pos <= arguments.count else {
                    return nil
                }
                referencedPositionalIndices.insert(pos - 1)
                output.append(arguments[pos - 1])
            } else {
                sawSequential = true
                guard sequentialCount < arguments.count else {
                    return nil
                }
                output.append(arguments[sequentialCount])
                sequentialCount += 1
            }

            i = cursor + 1
        }

        if sawPositional && sawSequential {
            return nil
        }
        if sawPositional {
            guard referencedPositionalIndices.count == arguments.count else {
                return nil
            }
        } else {
            guard sequentialCount == arguments.count else {
                return nil
            }
        }

        return output
    }

    // MARK: - Fixtures

    private func makeAppStateAndDetail() throws -> (AppState, HighlightDetail, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "SwiftUI NavigationSplitView Guide",
            url: "https://example.com/swiftui",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/swiftui"
        )
        let saved = try repo.saveCaptured(
            CapturedPayload(
                quote: "Aligning column chrome keeps three-column macOS layouts visually calm.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "Layout alignment check",
            tagNames: ["ui"]
        )
        let detail = try #require(
            try repo.fetchHighlights(filter: .all, searchQuery: "").first(where: { $0.id == saved.id })
        )

        let suiteName = "quietslip.tests.layout.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        let stubAX = LayoutStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: LayoutStubFrontmostAppProvider(),
            textExtractor: LayoutStubTextExtractor(),
            sourceResolver: LayoutStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/layout-alignment-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: LayoutStubHotkeyService()
        )
        return (appState, detail, { defaults.removePersistentDomain(forName: suiteName) })
    }
}

@MainActor
private final class StubAttachedSheetWindow: NSWindow {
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

private struct LayoutStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct LayoutStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct LayoutStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct LayoutStubSourceResolver: SourceResolving, Sendable {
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

private struct LayoutStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}

private protocol MainWindowTestForEachInspectable {
    @MainActor func inspectMainWindowElements(into visitor: (Any) -> Void)
}

extension ForEach: MainWindowTestForEachInspectable {
    @MainActor func inspectMainWindowElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}
