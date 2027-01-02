import AppKit
import AppLocalization
import CaptureCoordinator
import CoreModel
import Foundation
import Storage
import SwiftUI
import Testing
@testable import QuietslipUI

@Suite("BoardGridView & QuickEditHighlightSheet Sage Archive Redesign", .serialized)
@MainActor
struct BoardAndQuickEditViewTests {
    // MARK: - BoardGridView

    @Test("BoardGridView renders localized subheader, card counts, drag guidance, undo badge, and cards across all languages")
    func boardGridViewRendersLocalizedSubheaderAndCardsAcrossLanguages() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let sourceA = CapturedSource(
            kind: .web,
            title: "Tools for Thought & Quiet Margins",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tools"
        )
        let sourceB = CapturedSource(
            kind: .pdf,
            title: "The Elements of Typographic Style",
            url: nil,
            filePath: "/books/elements.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/elements.pdf"
        )
        let first = try repo.saveCaptured(
            CapturedPayload(
                quote: "Good tools disappear into the rhythm of thought.",
                source: sourceA,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "Core capture principle",
            tagNames: ["workflow"]
        )
        let second = try repo.saveCaptured(
            CapturedPayload(
                quote: "Typography exists to honor content.",
                source: sourceB,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_200)
            ),
            note: "",
            tagNames: ["typography"]
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()
        let workflowTagID = try #require(vm.tags.first(where: { $0.tag.normalizedName == "workflow" })?.id)

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            vm.filter = .all
            vm.searchQuery = ""
            vm.reload()

            let board = BoardGridView(vm: vm)
            let window = makeHostedWindow(
                rootView: board
                    .frame(width: 980, height: 700)
                    .environment(\.appLanguage, lang),
                size: NSSize(width: 980, height: 700)
            )
            defer { window.close() }

            let rendered = collectSwiftUITextStrings(for: board, language: lang)
            #expect(vm.headerTitle(language: lang) == L10n.Sidebar.allHighlights(language: lang))
            #expect(rendered.contains(vm.headerTitle(language: lang)))
            #expect(!rendered.contains(L10n.MainWindow.boardMode(language: lang)))
            #expect(rendered.contains(L10n.Board.cardCount(2, language: lang)))
            #expect(rendered.contains(L10n.Board.dragHintShort(language: lang)))
            #expect(rendered.contains(L10n.Board.undoBadge(language: lang)))
            #expect(rendered.contains("Tools for Thought & Quiet Margins"))
            #expect(rendered.contains("Good tools disappear into the rhythm of thought."))
            #expect(rendered.contains("Core capture principle"))
            #expect(rendered.contains("#workflow"))
            #expect(rendered.contains("#typography"))

            // Singular count & dynamic title check when filtered to one source
            vm.filter = .source(second.source.id)
            vm.reload()
            let singularRendered = collectSwiftUITextStrings(for: BoardGridView(vm: vm), language: lang)
            #expect(singularRendered.contains(vm.headerTitle(language: lang)))
            #expect(singularRendered.contains(L10n.Board.cardCount(1, language: lang)))

            // Multi-source filter renders dynamic header title across languages
            vm.filter = HighlightFilter(sourceIDs: [first.source.id, second.source.id])
            vm.reload()
            let multiSourceRendered = collectSwiftUITextStrings(for: BoardGridView(vm: vm), language: lang)
            #expect(multiSourceRendered.contains(vm.headerTitle(language: lang)))
            #expect(!multiSourceRendered.contains(L10n.MainWindow.boardMode(language: lang)))

            // Combined orthogonal filter (annotated + source + tag) renders dynamic header title across languages
            vm.filter = HighlightFilter(
                annotationScope: .annotated,
                sourceIDs: [first.source.id],
                tagIDs: [workflowTagID]
            )
            vm.reload()
            let combinedRendered = collectSwiftUITextStrings(for: BoardGridView(vm: vm), language: lang)
            #expect(combinedRendered.contains(vm.headerTitle(language: lang)))
            #expect(!combinedRendered.contains(L10n.MainWindow.boardMode(language: lang)))
        }
    }

    @Test("BoardGridView separates subheader and right-aligned footer bar across all languages")
    func boardGridViewSeparatesSubheaderAndRightAlignedFooterBarAcrossLanguages() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "Tools for Thought & Quiet Margins",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/tools"
        )
        _ = try repo.saveCaptured(
            CapturedPayload(
                quote: "Good tools disappear into the rhythm of thought.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "",
            tagNames: ["workflow"]
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let board = BoardGridView(vm: vm)
            let expectedTitle = vm.headerTitle(language: lang)
            let expectedCardCount = L10n.Board.cardCount(1, language: lang)
            let expectedUndoBadge = L10n.Board.undoBadge(language: lang)
            let expectedDragHint = L10n.Board.dragHintShort(language: lang)

            let subheaderStrings = collectSwiftUITextStrings(for: board.boardSubheader, language: lang)
            #expect(subheaderStrings.contains(expectedTitle))
            #expect(subheaderStrings.contains(expectedCardCount))
            #expect(subheaderStrings.contains(expectedUndoBadge))
            #expect(
                !subheaderStrings.contains(expectedDragHint),
                "Expected boardSubheader not to contain dragHintShort in \(lang.rawValue)"
            )

            let footerStrings = collectSwiftUITextStrings(for: board.boardFooterBar, language: lang)
            #expect(footerStrings.contains(expectedDragHint))
            #expect(
                !footerStrings.contains(expectedUndoBadge),
                "Expected boardFooterBar not to contain undoBadge in \(lang.rawValue)"
            )

            let footerOrder = inspectFooterElements(
                for: board.boardFooterBar,
                expectedDragHint: expectedDragHint,
                language: lang
            )
            #expect(
                footerOrder == [.spacer, .dragHintText],
                "Expected boardFooterBar HStack order [spacer, dragHintText] for right alignment in \(lang.rawValue), found \(footerOrder)"
            )
        }
    }

    @Test("BoardGridView renders localized 3-state empty views across all languages with independent clearing")
    func boardGridViewRendersLocalizedEmptyStatesAcrossLanguages() throws {
        let populatedRepo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let sourceA = CapturedSource(
            kind: .web,
            title: "Local-First Software",
            url: "https://example.com/local-first",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/local-first"
        )
        let sourceB = CapturedSource(
            kind: .pdf,
            title: "Quiet Margins",
            url: nil,
            filePath: "/books/quiet-margins.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/quiet-margins.pdf"
        )
        _ = try populatedRepo.saveCaptured(
            CapturedPayload(
                quote: "Ownership means your notes live on your own machine.",
                source: sourceA,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "Annotated",
            tagNames: ["workflow"]
        )
        let savedB = try populatedRepo.saveCaptured(
            CapturedPayload(
                quote: "Margins invite contemplation.",
                source: sourceB,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "",
            tagNames: ["typography"]
        )

        let vm = LibraryViewModel(repository: populatedRepo)
        vm.reload()
        let workflowTagID = try #require(vm.tags.first(where: { $0.tag.normalizedName == "workflow" })?.id)
        let zeroResultFilter = HighlightFilter(
            annotationScope: .unannotated,
            sourceIDs: [savedB.source.id],
            tagIDs: [workflowTagID]
        )

        let emptyRepo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let emptyLibraryVM = LibraryViewModel(repository: emptyRepo)
        emptyLibraryVM.reload()

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            // 1. Truly empty library state
            let emptyView = BoardGridView(vm: emptyLibraryVM)
            let emptyWindow = makeHostedWindow(
                rootView: emptyView
                    .frame(width: 900, height: 640)
                    .environment(\.appLanguage, lang),
                size: NSSize(width: 900, height: 640)
            )
            defer { emptyWindow.close() }

            let emptyStrings = collectSwiftUITextStrings(for: emptyView, language: lang)
            #expect(emptyLibraryVM.headerTitle(language: lang) == L10n.Sidebar.allHighlights(language: lang))
            #expect(emptyStrings.contains(emptyLibraryVM.headerTitle(language: lang)))
            #expect(!emptyStrings.contains(L10n.MainWindow.boardMode(language: lang)))
            #expect(emptyStrings.contains(L10n.Board.cardCount(0, language: lang)))
            #expect(emptyStrings.contains(L10n.Board.dragHintShort(language: lang)))
            #expect(emptyStrings.contains(L10n.Board.emptyTitle(language: lang)))
            #expect(emptyStrings.contains(L10n.HighlightList.emptyDescription(language: lang)))
            #expect(emptyStrings.contains(L10n.Board.returnToListButton(language: lang)))
            #expect(!emptyStrings.contains(L10n.HighlightList.emptyFilteredTitle(language: lang)))
            #expect(!emptyStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
            #expect(!emptyStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))

            // 2. Active orthogonal filter with 0 results (no search query)
            vm.searchQuery = ""
            vm.filter = zeroResultFilter
            vm.reload()
            #expect(vm.highlights.isEmpty)
            let filteredView = BoardGridView(vm: vm)
            let filteredWindow = makeHostedWindow(
                rootView: filteredView
                    .frame(width: 900, height: 640)
                    .environment(\.appLanguage, lang),
                size: NSSize(width: 900, height: 640)
            )
            defer { filteredWindow.close() }

            let filteredStrings = collectSwiftUITextStrings(for: filteredView, language: lang)
            #expect(filteredStrings.contains(vm.headerTitle(language: lang)))
            #expect(filteredStrings.contains(L10n.Board.cardCount(0, language: lang)))
            #expect(filteredStrings.contains(L10n.Board.dragHintShort(language: lang)))
            #expect(filteredStrings.contains(L10n.HighlightList.emptyFilteredTitle(language: lang)))
            #expect(filteredStrings.contains(L10n.HighlightList.emptyFilteredDescription(language: lang)))
            #expect(filteredStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
            #expect(filteredStrings.contains(L10n.Board.returnToListButton(language: lang)))
            #expect(!filteredStrings.contains(L10n.Board.emptyTitle(language: lang)))
            #expect(!filteredStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))

            // 3. Active search + active filter with 0 results -> BOTH Clear Search & Clear Filters rendered
            vm.searchQuery = "no-such-match-xyz"
            vm.filter = zeroResultFilter
            vm.reload()
            let searchAndFilterView = BoardGridView(vm: vm)
            let searchAndFilterWindow = makeHostedWindow(
                rootView: searchAndFilterView
                    .frame(width: 900, height: 640)
                    .environment(\.appLanguage, lang),
                size: NSSize(width: 900, height: 640)
            )
            defer { searchAndFilterWindow.close() }

            let searchAndFilterStrings = collectSwiftUITextStrings(for: searchAndFilterView, language: lang)
            #expect(searchAndFilterStrings.contains(vm.headerTitle(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.Board.cardCount(0, language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.Board.dragHintShort(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.HighlightList.emptySearchTitle(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.Board.emptySearchDescription(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
            #expect(searchAndFilterStrings.contains(L10n.Board.returnToListButton(language: lang)))

            // Independent clearing: clearing search preserves active filter
            vm.searchQuery = ""
            vm.reload()
            #expect(vm.filter == zeroResultFilter)
            #expect(LibraryEmptyStateKind.resolve(searchQuery: vm.searchQuery, filter: vm.filter) == .emptyFiltered)

            // Independent clearing: clearing filters preserves search query (search-only empty state)
            vm.searchQuery = "no-such-match-xyz"
            vm.filter = zeroResultFilter
            vm.reload()
            vm.filter = .all
            vm.reload()
            #expect(vm.searchQuery == "no-such-match-xyz")
            let searchOnlyStrings = collectSwiftUITextStrings(for: BoardGridView(vm: vm), language: lang)
            #expect(searchOnlyStrings.contains(L10n.HighlightList.emptySearchTitle(language: lang)))
            #expect(searchOnlyStrings.contains(L10n.Board.emptySearchDescription(language: lang)))
            #expect(searchOnlyStrings.contains(L10n.HighlightList.clearSearchButton(language: lang)))
            #expect(searchOnlyStrings.contains(L10n.Board.returnToListButton(language: lang)))
            #expect(!searchOnlyStrings.contains(L10n.HighlightList.clearFiltersButton(language: lang)))
        }
    }

    // MARK: - QuickEditHighlightSheet

    @Test("QuickEditHighlightSheet renders 560pt modal with localized header, read-only source title, note cleanup, suggestions, and Save Changes across all languages")
    func quickEditHighlightSheetRendersLocalizedCopyAnd560WidthAcrossLanguages() {
        let (detail, availableTags) = makeSampleDetailAndTags()

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let sheet = QuickEditHighlightSheet(
                detail: detail,
                availableTags: availableTags
            ) { _, _, _ in }

            let hostingController = NSHostingController(
                rootView: sheet.environment(\.appLanguage, lang)
            )
            hostingController.sceneBridgingOptions = .all
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 680),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentViewController = hostingController
            window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
            window.orderBack(nil)
            renderWindow(window)
            defer { window.close() }

            let fittingWidth = hostingController.view.fittingSize.width
            #expect(
                abs(fittingWidth - 560) <= 2,
                "Expected QuickEditHighlightSheet width to be 560pt, got \(fittingWidth)pt"
            )

            let rendered = collectSwiftUITextStrings(for: sheet, language: lang)
            #expect(rendered.contains(L10n.QuickEdit.title(language: lang)))
            #expect(rendered.contains(L10n.QuickNote.sourceTitleLabel(language: lang)))
            #expect(rendered.contains(detail.source.title))
            #expect(rendered.contains(L10n.Inspector.quoteTitle(language: lang)))
            #expect(rendered.contains(L10n.Inspector.noteTitle(language: lang)))
            #expect(rendered.contains(L10n.Inspector.tagsTitle(language: lang)))
            #expect(rendered.contains(L10n.QuickEdit.tagsSuggestedLabel(language: lang)))
            #expect(!rendered.contains("Optional"))
            #expect(!rendered.contains("可选"))
            #expect(!rendered.contains("選填"))
            #expect(!rendered.contains(where: { $0.contains("Esc") || $0.contains("⌘↩") }))
            #expect(rendered.contains(L10n.App.cancel(language: lang)))
            #expect(rendered.contains(L10n.QuickEdit.saveChanges(language: lang)))
            #expect(rendered.contains("#workflow"))
            #expect(rendered.contains("#typography"))
            #expect(
                !rendered.contains { $0.hasPrefix("· ") },
                "Expected QuickEditHighlightSheet header not to render a '· ' timestamp separator in \(lang.rawValue)"
            )
            #expect(
                !rendered.contains {
                    $0.range(of: #"\d{4}-\d{2}-\d{2} \d{2}:\d{2}"#, options: .regularExpression) != nil
                },
                "Expected QuickEditHighlightSheet header not to render a formatted timestamp in \(lang.rawValue)"
            )

            let headerStrings = collectSwiftUITextStrings(for: sheet.headerSection, language: lang)
            #expect(headerStrings.contains(L10n.QuickEdit.title(language: lang)))
            #expect(
                !headerStrings.contains(detail.source.title),
                "Expected QuickEditHighlightSheet.headerSection not to render source title in \(lang.rawValue)"
            )

            let sourceTitleStrings = collectSwiftUITextStrings(for: sheet.sourceTitleSection, language: lang)
            #expect(sourceTitleStrings.contains(L10n.QuickNote.sourceTitleLabel(language: lang)))
            #expect(sourceTitleStrings.contains(detail.source.title))
        }
    }

    @Test("QuickEditHighlightSheet has no header close button and footer Cancel/Save actions remain interactive")
    func quickEditHighlightSheetHasNoHeaderCloseButtonAndFooterActionsRemainInteractive() throws {
        let (detail, availableTags) = makeSampleDetailAndTags()

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            var saveCallCount = 0
            let sheet = QuickEditHighlightSheet(
                detail: detail,
                availableTags: availableTags
            ) { _, _, _ in
                saveCallCount += 1
            }

            let window = makeHostedWindow(
                rootView: sheet.environment(\.appLanguage, lang),
                size: NSSize(width: 560, height: 640)
            )
            defer { window.close() }

            let contentView = try #require(window.contentView)
            let contentBounds = contentView.convert(contentView.bounds, to: nil)
            let actionProxies = hostedActionProxies(in: window)

            let headerProxies = actionProxies.filter { view in
                let frame = view.convert(view.bounds, to: nil)
                return frame.maxY > contentView.bounds.maxY - 72
            }
            #expect(
                headerProxies.isEmpty,
                "Expected zero interactive button proxies in QuickEditHighlightSheet top header band in \(lang.rawValue), found \(headerProxies.count)"
            )

            let footerProxies = actionProxies
                .filter { view in
                    let frame = view.convert(view.bounds, to: nil)
                    return frame.minY < 64
                }
                .sorted { lhs, rhs in
                    lhs.convert(lhs.bounds, to: nil).minX < rhs.convert(rhs.bounds, to: nil).minX
                }
            #expect(
                footerProxies.count == 2,
                "Expected exactly 2 interactive footer action proxies (Cancel and Save Changes) in \(lang.rawValue), found \(footerProxies.count)"
            )

            if footerProxies.count == 2 {
                let cancelProxy = footerProxies[0]
                let saveProxy = footerProxies[1]
                let cancelFrame = cancelProxy.convert(cancelProxy.bounds, to: nil)
                let saveFrame = saveProxy.convert(saveProxy.bounds, to: nil)

                #expect(
                    contentBounds.contains(cancelFrame),
                    "Expected Cancel button \(cancelFrame) to be strictly inside \(contentBounds) in \(lang.rawValue)"
                )
                #expect(
                    contentBounds.contains(saveFrame),
                    "Expected Save Changes button \(saveFrame) to be strictly inside \(contentBounds) in \(lang.rawValue)"
                )
                #expect(
                    cancelFrame.maxX < saveFrame.minX,
                    "Expected Cancel button to be to the left of Save Changes in \(lang.rawValue)"
                )
                #expect(
                    cancelFrame.midX < contentBounds.midX,
                    "Expected Cancel button \(cancelFrame) to sit in leading half (< \(contentBounds.midX)) in \(lang.rawValue)"
                )
                #expect(
                    saveFrame.midX > contentBounds.midX,
                    "Expected Save Changes button \(saveFrame) to sit in trailing half (> \(contentBounds.midX)) in \(lang.rawValue)"
                )

                #expect(window.isVisible == true)
                clickViewCenter(cancelProxy, in: window)
                renderWindow(window)
                #expect(saveCallCount == 0, "Clicking Cancel must not invoke onSave in \(lang.rawValue)")
                #expect(window.isVisible == false, "Clicking Cancel must dismiss the hosted sheet in \(lang.rawValue)")
            }
        }

        // Verify clicking Save Changes in a fresh hosted sheet triggers onSave
        var saveCallCount = 0
        let saveSheet = QuickEditHighlightSheet(
            detail: detail,
            availableTags: availableTags
        ) { _, _, _ in
            saveCallCount += 1
        }
        let saveWindow = makeHostedWindow(
            rootView: saveSheet.environment(\.appLanguage, .en),
            size: NSSize(width: 560, height: 640)
        )
        defer { saveWindow.close() }

        let saveFooterProxies = hostedActionProxies(in: saveWindow)
            .filter { $0.convert($0.bounds, to: nil).minY < 64 }
            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        #expect(saveFooterProxies.count == 2)
        if saveFooterProxies.count == 2 {
            clickViewCenter(saveFooterProxies[1], in: saveWindow)
            renderWindow(saveWindow)
            #expect(saveCallCount == 1, "Clicking Save Changes must invoke onSave")
        }
    }

    @Test("QuickEditHighlightSheet commits pending tag input on Save across all languages")
    func quickEditHighlightSheetCommitsPendingTagInputOnSaveAcrossLanguages() throws {
        let (detail, availableTags) = makeSampleDetailAndTags()

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            var savedPayload: (quote: String, note: String, tagNames: [String])?

            let sheet = QuickEditHighlightSheet(
                detail: detail,
                availableTags: availableTags
            ) { quote, note, tagNames in
                savedPayload = (quote, note, tagNames)
            }

            let window = makeHostedWindow(
                rootView: sheet.environment(\.appLanguage, lang),
                size: NSSize(width: 560, height: 640)
            )
            defer { window.close() }

            let rootView = try #require(window.contentView)

            // Enter an unsubmitted tag into the tag NSTextField (without pressing Return or comma)
            let tagField = try #require(
                descendants(of: rootView, matching: NSTextField.self).first(where: { $0.isEditable }),
                "Expected editable tag NSTextField in hosted QuickEditHighlightSheet"
            )
            tagField.stringValue = "archival"
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: tagField)
            renderWindow(window)

            // Trigger Save Changes button (bottom-right action in footer)
            let saveButtonProxy = try #require(
                hostedBottomRightActionProxy(in: window),
                "Expected Save Changes button proxy in hosted QuickEditHighlightSheet footer"
            )
            clickViewCenter(saveButtonProxy, in: window)
            renderWindow(window)

            let payload = try #require(
                savedPayload,
                "Expected onSave to be invoked when clicking Save Changes in language \(lang.rawValue)"
            )
            #expect(payload.quote == detail.highlight.quote)
            #expect(payload.note == detail.highlight.note)
            #expect(payload.tagNames == ["workflow", "archival"])
        }
    }

    @Test("BoardCardView maintains identical card height when toggling isDropTargeted and stretches evenly across a grid row")
    func boardCardViewDropTargetHeightStabilityAndEqualRowStretch() throws {
        let (detail, _) = makeSampleDetailAndTags()

        // 1. Toggling isDropTargeted must not shift card height, and renders localized Drop to Merge badge
        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let normalCard = BoardCardView(detail: detail, isDropTargeted: false)
                .frame(width: 320)
                .environment(\.appLanguage, lang)
            let targetedCard = BoardCardView(detail: detail, isDropTargeted: true)
                .frame(width: 320)
                .environment(\.appLanguage, lang)

            let normalController = NSHostingController(rootView: normalCard)
            let targetedController = NSHostingController(rootView: targetedCard)
            let normalHeight = normalController.view.fittingSize.height
            let targetedHeight = targetedController.view.fittingSize.height

            #expect(normalHeight >= 168, "Expected BoardCardView minHeight >= 168pt, got \(normalHeight)pt")
            #expect(
                abs(targetedHeight - normalHeight) <= 0.5,
                "Toggling isDropTargeted shifted BoardCardView height from \(normalHeight)pt to \(targetedHeight)pt in \(lang.rawValue)"
            )

            let targetedStrings = collectSwiftUITextStrings(
                for: BoardCardView(detail: detail, isDropTargeted: true),
                language: lang
            )
            #expect(targetedStrings.contains(L10n.Board.dropToMergeBadge(language: lang)))
        }

        // 2. Short card and tall card in the same LazyVGrid row stretch to identical height
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let shortDetail = HighlightDetail(
            highlight: Highlight(
                id: UUID(),
                sourceID: detail.source.id,
                quote: "Short quote.",
                note: "",
                createdAt: now,
                updatedAt: now
            ),
            source: detail.source,
            tags: []
        )
        let tallDetail = HighlightDetail(
            highlight: Highlight(
                id: UUID(),
                sourceID: detail.source.id,
                quote: "Good tools disappear into the rhythm of thought; they preserve the spark of a passage without demanding your attention or polluting your clipboard across long reading sessions and deep archival curation workflows.",
                note: "Detailed personal annotation attached to the taller card in the row.",
                createdAt: now,
                updatedAt: now
            ),
            source: detail.source,
            tags: [
                CoreModel.Tag(id: UUID(), name: "workflow", normalizedName: "workflow"),
                CoreModel.Tag(id: UUID(), name: "calm-ui", normalizedName: "calm-ui"),
                CoreModel.Tag(id: UUID(), name: "archival", normalizedName: "archival"),
            ]
        )

        let heightBox = CardHeightBox()
        let gridView = LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 280, maximum: 420), spacing: SageSpacing.gutterLG)],
            alignment: .leading,
            spacing: SageSpacing.gutterLG
        ) {
            ForEach([shortDetail, tallDetail]) { item in
                BoardCardView(detail: item, isDropTargeted: false)
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: CardHeightsPreferenceKey.self,
                                value: [item.id: proxy.size.height]
                            )
                        }
                    )
            }
        }
        .padding(SageSpacing.pageMargin)
        .frame(width: 720, alignment: .topLeading)
        .onPreferenceChange(CardHeightsPreferenceKey.self) { heights in
            heightBox.heights = heights
        }

        let window = makeHostedWindow(rootView: gridView, size: NSSize(width: 720, height: 420))
        defer { window.close() }

        let shortHeight = try #require(heightBox.heights[shortDetail.id])
        let tallHeight = try #require(heightBox.heights[tallDetail.id])
        #expect(shortHeight >= 168)
        #expect(tallHeight >= 168)
        #expect(
            abs(shortHeight - tallHeight) <= 1.0,
            "Expected short card (\(shortHeight)pt) and tall card (\(tallHeight)pt) in the same row to stretch evenly"
        )
    }

    @Test("QuickEditHighlightSheet renders removable tag chips, guards blank quote, and normalizes tag commits")
    func quickEditHighlightSheetRendersRemovableTagChipsGuardsBlankQuoteAndNormalizesTags() throws {
        // 1. Tag merge helper handles English/Chinese commas, newlines, # prefixes, and case-insensitive dedup
        let merged = QuickEditHighlightSheet.mergePendingTagInput(
            " #Archival, calm-ui，WORKFLOW\nreading ",
            into: ["workflow"]
        )
        #expect(merged == ["workflow", "Archival", "calm-ui", "reading"])

        // 2. Hosted sheet with active tags renders removable SageTagChip (onRemove != nil) and focuses Note field
        let (detail, availableTags) = makeSampleDetailAndTags()
        var saveCallCount = 0
        let sheet = QuickEditHighlightSheet(
            detail: detail,
            availableTags: availableTags
        ) { _, _, _ in
            saveCallCount += 1
        }
        let hasRemovableTagChip = containsRemovableTagChip(in: sheet)
        #expect(hasRemovableTagChip == true)

        let window = makeHostedWindow(
            rootView: sheet.environment(\.appLanguage, .en),
            size: NSSize(width: 560, height: 640)
        )
        defer { window.close() }

        // Blank quote disables Save Changes and prevents onSave invocation
        let rootView = try #require(window.contentView)
        let textViews = descendants(of: rootView, matching: NSTextView.self)
        let quoteTextView = try #require(
            textViews.first(where: { $0.isEditable && $0.string == detail.highlight.quote }),
            "Expected editable Quote NSTextView in hosted QuickEditHighlightSheet"
        )
        quoteTextView.string = "   \n  "
        quoteTextView.didChangeText()
        renderWindow(window)

        let saveButtonProxy = try #require(hostedBottomRightActionProxy(in: window))
        clickViewCenter(saveButtonProxy, in: window)
        renderWindow(window)
        #expect(saveCallCount == 0)
    }

    @Test("QuickEdit sections maintain strict 5:3:2 vertical ratio with read-only Source Title and editable Quote across standard and compact screens")
    func quickEditSectionsMaintainStrictFiveThreeTwoRatioAndReadOnlySourceTitleAcrossScreens() throws {
        _ = NSApplication.shared

        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)
        let standardScreen = NSRect(origin: baseOrigin, size: NSSize(width: 1440, height: 900))
        let compactScreen = NSRect(
            x: baseOrigin.x + 40,
            y: baseOrigin.y + 40,
            width: 800,
            height: 460
        )

        let (shortDetail, shortTags) = makeQuickEditFixture(heavy: false)
        let (heavyDetail, heavyTags) = makeQuickEditFixture(heavy: true)

        // 1. Live QuickEditPanel sizes on standard screen for short vs heavy content
        let shortStandardSize: NSSize
        do {
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in standardScreen }
            controller.present(
                for: shortDetail,
                availableTags: shortTags,
                shortcutStore: AppShortcutStore.makeEphemeralDefault(),
                language: .en,
                parentWindow: nil,
                onSave: { _, _, _ in },
                onDismiss: {}
            )
            let panel = try #require(controller.currentPanel)
            renderWindow(panel)
            #expect(panel.frame.width == QuickEditPanelController.panelWidth)
            #expect(standardScreen.contains(panel.frame))
            shortStandardSize = panel.frame.size
        }

        let heavyStandardSize: NSSize
        do {
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in standardScreen }
            controller.present(
                for: heavyDetail,
                availableTags: heavyTags,
                shortcutStore: AppShortcutStore.makeEphemeralDefault(),
                language: .en,
                parentWindow: nil,
                onSave: { _, _, _ in },
                onDismiss: {}
            )
            let panel = try #require(controller.currentPanel)
            renderWindow(panel)
            #expect(panel.frame.width == QuickEditPanelController.panelWidth)
            #expect(standardScreen.contains(panel.frame))
            heavyStandardSize = panel.frame.size
        }

        #expect(
            abs(shortStandardSize.height - heavyStandardSize.height) <= 1,
            "Expected standard-screen QuickEdit height to stay consistent between short (\(shortStandardSize.height)pt) and heavy (\(heavyStandardSize.height)pt) content"
        )

        // 2. Live QuickEditPanel sizes on compact 460pt screen
        let shortCompactSize: NSSize
        do {
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in compactScreen }
            controller.present(
                for: shortDetail,
                availableTags: shortTags,
                shortcutStore: AppShortcutStore.makeEphemeralDefault(),
                language: .en,
                parentWindow: nil,
                onSave: { _, _, _ in },
                onDismiss: {}
            )
            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            #expect(panel.frame.width == QuickEditPanelController.panelWidth)
            #expect(compactScreen.contains(panel.frame))
            #expect(hostedNonScrollHeaderActionProxies(in: panel).isEmpty)
            let footerProxies = hostedNonScrollFooterActionProxies(in: panel)
            #expect(footerProxies.count == 2)
            for proxy in footerProxies {
                #expect(contentView.bounds.contains(proxy.convert(proxy.bounds, to: nil)))
            }
            shortCompactSize = panel.frame.size
        }

        let heavyCompactSize: NSSize
        do {
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in compactScreen }
            controller.present(
                for: heavyDetail,
                availableTags: heavyTags,
                shortcutStore: AppShortcutStore.makeEphemeralDefault(),
                language: .en,
                parentWindow: nil,
                onSave: { _, _, _ in },
                onDismiss: {}
            )
            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            #expect(panel.frame.width == QuickEditPanelController.panelWidth)
            #expect(compactScreen.contains(panel.frame))
            #expect(hostedNonScrollHeaderActionProxies(in: panel).isEmpty)
            let footerProxies = hostedNonScrollFooterActionProxies(in: panel)
            #expect(footerProxies.count == 2)
            for proxy in footerProxies {
                #expect(contentView.bounds.contains(proxy.convert(proxy.bounds, to: nil)))
            }
            heavyCompactSize = panel.frame.size
        }

        // 3. Strict 5:3:2 ratio and vertical order across all 4 live sizes
        let cases: [(label: String, detail: HighlightDetail, tags: [CoreModel.Tag], size: NSSize)] = [
            ("standard-short", shortDetail, shortTags, shortStandardSize),
            ("standard-heavy", heavyDetail, heavyTags, heavyStandardSize),
            ("compact-short", shortDetail, shortTags, shortCompactSize),
            ("compact-heavy", heavyDetail, heavyTags, heavyCompactSize),
        ]

        for testCase in cases {
            let capturedFrames = captureQuickEditRegionFrames(
                detail: testCase.detail,
                availableTags: testCase.tags,
                size: testCase.size
            )
            let quoteFrame = try #require(
                capturedFrames[.quoteSection],
                "Missing quoteSection frame for \(testCase.label)"
            )
            let noteFrame = try #require(
                capturedFrames[.noteSection],
                "Missing noteSection frame for \(testCase.label)"
            )
            let tagsFrame = try #require(
                capturedFrames[.tagsSection],
                "Missing tagsSection frame for \(testCase.label)"
            )

            #expect(quoteFrame.height > 0, "Expected quoteFrame.height > 0 for \(testCase.label)")
            #expect(noteFrame.height > 0, "Expected noteFrame.height > 0 for \(testCase.label)")
            #expect(tagsFrame.height > 0, "Expected tagsFrame.height > 0 for \(testCase.label)")

            let total = quoteFrame.height + noteFrame.height + tagsFrame.height
            #expect(
                abs(quoteFrame.height / total - 0.5) <= 0.015,
                "Expected Quote ratio ~0.5 for \(testCase.label), got \(quoteFrame.height / total) (\(quoteFrame.height)/\(total))"
            )
            #expect(
                abs(noteFrame.height / total - 0.3) <= 0.015,
                "Expected Note ratio ~0.3 for \(testCase.label), got \(noteFrame.height / total) (\(noteFrame.height)/\(total))"
            )
            #expect(
                abs(tagsFrame.height / total - 0.2) <= 0.015,
                "Expected Tags ratio ~0.2 for \(testCase.label), got \(tagsFrame.height / total) (\(tagsFrame.height)/\(total))"
            )
            #expect(
                quoteFrame.maxY <= noteFrame.minY + 0.5,
                "Expected Quote above Note for \(testCase.label): quote.maxY=\(quoteFrame.maxY), note.minY=\(noteFrame.minY)"
            )
            #expect(
                noteFrame.maxY <= tagsFrame.minY + 0.5,
                "Expected Note above Tags for \(testCase.label): note.maxY=\(noteFrame.maxY), tags.minY=\(tagsFrame.minY)"
            )
        }

        // 4. Surface & editability hierarchy on hosted QuickEditHighlightSheet
        let sheet = QuickEditHighlightSheet(
            detail: heavyDetail,
            availableTags: heavyTags
        ) { _, _, _ in }

        let sourceColors = collectSwiftUIColors(for: sheet.sourceTitleSection, language: .en)
        let quoteColors = collectSwiftUIColors(for: sheet.quoteSection, language: .en)
        let noteColors = collectSwiftUIColors(for: sheet.noteSection, language: .en)

        #expect(sourceColors.contains(SageColors.surfaceContainerLow))
        #expect(!sourceColors.contains(SageColors.surfaceContainerLowest))
        #expect(quoteColors.contains(SageColors.surfaceContainerLowest))
        #expect(noteColors.contains(SageColors.surfaceContainerLowest))

        let hostedWindow = makeHostedWindow(
            rootView: sheet.environment(\.appLanguage, .en),
            size: heavyStandardSize
        )
        defer { hostedWindow.close() }

        let hostedContent = try #require(hostedWindow.contentView)
        let editableTextViews = descendants(of: hostedContent, matching: NSTextView.self)
            .filter(\.isEditable)
        #expect(
            editableTextViews.count == 2,
            "Expected 2 editable NSTextViews (Quote and Note), found \(editableTextViews.count)"
        )
        #expect(editableTextViews.contains(where: { $0.string == heavyDetail.highlight.quote }))
        #expect(editableTextViews.contains(where: { $0.string == heavyDetail.highlight.note }))

        let editableTextFields = descendants(of: hostedContent, matching: NSTextField.self)
            .filter(\.isEditable)
        #expect(
            editableTextFields.count == 1,
            "Expected 1 editable NSTextField (inline capsule tag input), found \(editableTextFields.count)"
        )
        #expect(
            editableTextFields.allSatisfy { $0.stringValue != heavyDetail.source.title },
            "Source Title must be strictly read-only and never rendered in an editable NSTextField"
        )
    }

    // MARK: - Fixtures

    private func makeSampleDetailAndTags() -> (HighlightDetail, [CoreModel.Tag]) {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let source = Source(
            id: UUID(),
            kind: .web,
            canonicalKey: "web:https://example.com/tools",
            title: "Tools for Thought & Quiet Margins",
            url: "https://example.com/tools",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            createdAt: now,
            updatedAt: now
        )
        let highlight = Highlight(
            id: UUID(),
            sourceID: source.id,
            quote: "Good tools disappear into the rhythm of thought.",
            note: "Silent by default, reviewable later.",
            createdAt: now,
            updatedAt: now
        )
        let workflowTag = CoreModel.Tag(id: UUID(), name: "workflow", normalizedName: "workflow")
        let typographyTag = CoreModel.Tag(id: UUID(), name: "typography", normalizedName: "typography")
        let zettelkastenTag = CoreModel.Tag(id: UUID(), name: "zettelkasten", normalizedName: "zettelkasten")

        let detail = HighlightDetail(
            highlight: highlight,
            source: source,
            tags: [workflowTag]
        )
        return (detail, [workflowTag, typographyTag, zettelkastenTag])
    }

    private func makeQuickEditFixture(heavy: Bool) -> (HighlightDetail, [CoreModel.Tag]) {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let title = heavy
            ? (String(repeating: "QuietMarginsSourceTitle-", count: 5) + "01234567890123456789")
            : "Tools for Thought & Quiet Margins"
        let source = Source(
            id: UUID(),
            kind: .web,
            canonicalKey: "web:https://example.com/quick-edit-fixture",
            title: title,
            url: "https://example.com/quick-edit-fixture",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            createdAt: now,
            updatedAt: now
        )
        let quoteText = heavy
            ? Array(
                repeating: "Good tools disappear into the rhythm of thought; they preserve the spark of a passage without demanding your attention or polluting your clipboard across deep archival sessions.",
                count: 6
            ).joined(separator: "\n\n")
            : "Good tools disappear into the rhythm of thought."
        let highlight = Highlight(
            id: UUID(),
            sourceID: source.id,
            quote: quoteText,
            note: "Silent by default, reviewable later.",
            createdAt: now,
            updatedAt: now
        )
        let selectedTags = [
            CoreModel.Tag(id: UUID(), name: "workflow", normalizedName: "workflow"),
            CoreModel.Tag(id: UUID(), name: "calm-ui", normalizedName: "calm-ui"),
            CoreModel.Tag(id: UUID(), name: "archival-design", normalizedName: "archival-design"),
            CoreModel.Tag(id: UUID(), name: "typography", normalizedName: "typography"),
            CoreModel.Tag(id: UUID(), name: "reading-notes", normalizedName: "reading-notes"),
            CoreModel.Tag(id: UUID(), name: "local-first", normalizedName: "local-first"),
        ]
        let suggestedTags = [
            CoreModel.Tag(id: UUID(), name: "zettelkasten", normalizedName: "zettelkasten"),
            CoreModel.Tag(id: UUID(), name: "research", normalizedName: "research"),
            CoreModel.Tag(id: UUID(), name: "marginalia", normalizedName: "marginalia"),
            CoreModel.Tag(id: UUID(), name: "swiftui", normalizedName: "swiftui"),
            CoreModel.Tag(id: UUID(), name: "macos-native", normalizedName: "macos-native"),
            CoreModel.Tag(id: UUID(), name: "evergreen", normalizedName: "evergreen"),
        ]
        let activeSelected = heavy ? selectedTags : Array(selectedTags.prefix(1))
        let activeAvailable = heavy
            ? (selectedTags + suggestedTags)
            : (activeSelected + Array(suggestedTags.prefix(2)))
        return (
            HighlightDetail(highlight: highlight, source: source, tags: activeSelected),
            activeAvailable
        )
    }

    // MARK: - Hosting & Inspection Helpers

    private func makeHostedWindow<Content: View>(
        rootView: Content,
        size: NSSize
    ) -> NSWindow {
        _ = NSApplication.shared
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sceneBridgingOptions = .all
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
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

    private func renderWindow(_ window: NSWindow) {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))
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

    private func hostedActionProxies(in window: NSWindow) -> [NSView] {
        guard let rootView = window.contentView else { return [] }
        return descendants(of: rootView, matching: NSView.self).filter { view in
            (String(describing: type(of: view)).contains("KeyViewProxy") || view is NSButton)
                && view.bounds.width > 0
                && view.bounds.height > 0
        }
    }

    private func isInsideScrollView(_ view: NSView) -> Bool {
        var cursor = view.superview
        while let current = cursor {
            if current is NSScrollView {
                return true
            }
            cursor = current.superview
        }
        return false
    }

    private func hostedNonScrollHeaderActionProxies(in window: NSWindow) -> [NSView] {
        guard let contentView = window.contentView else { return [] }
        let headerBottom = contentView.bounds.maxY - 60
        return hostedActionProxies(in: window).filter { view in
            guard !isInsideScrollView(view) else { return false }
            return view.convert(view.bounds, to: nil).maxY > headerBottom
        }
    }

    private func hostedNonScrollFooterActionProxies(in window: NSWindow) -> [NSView] {
        hostedActionProxies(in: window)
            .filter { !isInsideScrollView($0) && $0.convert($0.bounds, to: nil).minY < 64 }
            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }

    private func captureQuickEditRegionFrames(
        detail: HighlightDetail,
        availableTags: [CoreModel.Tag],
        size: NSSize
    ) -> [QuickEditLayoutRegionID: CGRect] {
        final class FrameBox {
            var frames: [QuickEditLayoutRegionID: CGRect] = [:]
        }

        let box = FrameBox()
        let rootView = QuickEditHighlightSheet(
            detail: detail,
            availableTags: availableTags
        ) { _, _, _ in }
        .onPreferenceChange(QuickEditLayoutRegionFramesKey.self) { frames in
            box.frames = frames
        }
        .environment(\.appLanguage, .en)

        let window = makeHostedWindow(rootView: rootView, size: size)
        defer { window.close() }
        renderWindow(window)
        return box.frames
    }

    private func collectSwiftUIColors<V: View>(
        for view: @autoclosure () -> V,
        language: ResolvedLanguage
    ) -> [Color] {
        AppLocalization.withLanguage(language) {
            var colors: [Color] = []
            walkSwiftUIColors(view(), depth: 0, into: &colors)
            return colors
        }
    }

    private func walkSwiftUIColors(_ value: Any, depth: Int, into result: inout [Color]) {
        guard depth < 120 else { return }

        if let color = value as? Color {
            result.append(color)
            return
        }

        if value is LibraryViewModel
            || value is AppShortcutStore
            || value is QuickEditSaveShortcutMonitor
            || value is QuickEditSaveShortcutMonitorNSView
            || value is Image {
            return
        }

        if let view = value as? any View {
            if expandCompositeViewForColors(view, depth: depth, into: &result) {
                return
            }
        }

        for child in Mirror(reflecting: value).children {
            if child.label == "action"
                || child.label == "onSave"
                || child.label == "onSaveIfEnabled"
                || child.label == "onDismiss"
                || child.label == "onRemove"
                || child.label == "onTap" {
                continue
            }
            walkSwiftUIColors(child.value, depth: depth + 1, into: &result)
        }
    }

    private func expandCompositeViewForColors<V: View>(
        _ view: V,
        depth: Int,
        into result: inout [Color]
    ) -> Bool {
        guard V.Body.self != Never.self else { return false }
        let typeName = String(reflecting: V.self)
        guard typeName.hasPrefix("QuietslipUI.") else { return false }
        walkSwiftUIColors(view.body, depth: depth + 1, into: &result)
        return true
    }

    private func hostedBottomRightActionProxy(in window: NSWindow) -> NSView? {
        hostedActionProxies(in: window).max { lhs, rhs in
            let lhsFrame = lhs.convert(lhs.bounds, to: nil)
            let rhsFrame = rhs.convert(rhs.bounds, to: nil)
            if abs(lhsFrame.minY - rhsFrame.minY) > 10 {
                return lhsFrame.minY > rhsFrame.minY
            }
            return lhsFrame.maxX < rhsFrame.maxX
        }
    }

    private func clickViewCenter(_ view: NSView, in window: NSWindow) {
        let centerInView = NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        let pointInWindow = view.convert(centerInView, to: nil)
        let timestamp = ProcessInfo.processInfo.systemUptime
        if let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: pointInWindow,
            modifierFlags: [],
            timestamp: timestamp,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1.0
        ) {
            window.sendEvent(down)
        }
        if let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: pointInWindow,
            modifierFlags: [],
            timestamp: timestamp + 0.01,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 0.0
        ) {
            window.sendEvent(up)
        }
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

        if value is LibraryViewModel
            || value is AppShortcutStore
            || value is QuickEditSaveShortcutMonitor
            || value is QuickEditSaveShortcutMonitorNSView
            || value is Image
            || value is Color {
            return
        }

        if let forEach = value as? any BoardTestForEachInspectable {
            forEach.inspectBoardElements { elementView in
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
                || child.label == "onSave"
                || child.label == "onSaveIfEnabled"
                || child.label == "onRemove"
                || child.label == "onTap" {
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
        guard typeName.hasPrefix("QuietslipUI.") else { return false }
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

    private enum BoardFooterElementKind: Equatable {
        case spacer
        case dragHintText
    }

    private func inspectFooterElements<V: View>(
        for view: @autoclosure () -> V,
        expectedDragHint: String,
        language: ResolvedLanguage
    ) -> [BoardFooterElementKind] {
        AppLocalization.withLanguage(language) {
            var result: [BoardFooterElementKind] = []
            walkFooterStructure(view(), expectedDragHint: expectedDragHint, depth: 0, into: &result)
            return result
        }
    }

    private func walkFooterStructure(
        _ value: Any,
        expectedDragHint: String,
        depth: Int,
        into result: inout [BoardFooterElementKind]
    ) {
        guard depth < 60 else { return }

        if value is Spacer {
            result.append(.spacer)
            return
        }

        if value is Text {
            var texts = Set<String>()
            extractStringsInsideText(value, depth: 0, into: &texts)
            if texts.contains(expectedDragHint) {
                result.append(.dragHintText)
            }
            return
        }

        if value is LibraryViewModel
            || value is AppShortcutStore
            || value is Image
            || value is Color {
            return
        }

        for child in Mirror(reflecting: value).children {
            walkFooterStructure(
                child.value,
                expectedDragHint: expectedDragHint,
                depth: depth + 1,
                into: &result
            )
        }
    }

    private func containsRemovableTagChip<V: View>(in view: V) -> Bool {
        var found = false
        findRemovableTagChip(view, depth: 0, found: &found)
        return found
    }

    private func findRemovableTagChip(_ value: Any, depth: Int, found: inout Bool) {
        guard depth < 120, !found else { return }
        if let chip = value as? SageTagChip {
            if chip.onRemove != nil {
                found = true
            }
            return
        }
        if value is LibraryViewModel
            || value is AppShortcutStore
            || value is QuickEditSaveShortcutMonitor
            || value is QuickEditSaveShortcutMonitorNSView
            || value is Image
            || value is Color
            || value is Text {
            return
        }
        if let forEach = value as? any BoardTestForEachInspectable {
            forEach.inspectBoardElements { elementView in
                findRemovableTagChip(elementView, depth: depth + 1, found: &found)
            }
            return
        }
        if let view = value as? any View {
            if expandForTagChipSearch(view, depth: depth, found: &found) {
                return
            }
        }
        for child in Mirror(reflecting: value).children {
            if child.label == "action"
                || child.label == "onSave"
                || child.label == "onSaveIfEnabled" {
                continue
            }
            findRemovableTagChip(child.value, depth: depth + 1, found: &found)
        }
    }

    private func expandForTagChipSearch<V: View>(_ view: V, depth: Int, found: inout Bool) -> Bool {
        guard V.Body.self != Never.self else { return false }
        let typeName = String(reflecting: V.self)
        guard typeName.hasPrefix("QuietslipUI.") else { return false }
        findRemovableTagChip(view.body, depth: depth + 1, found: &found)
        return true
    }
}

@MainActor
private final class CardHeightBox {
    var heights: [UUID: CGFloat] = [:]
}

private struct CardHeightsPreferenceKey: PreferenceKey {
    static let defaultValue: [UUID: CGFloat] = [:]

    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private protocol BoardTestForEachInspectable {
    @MainActor func inspectBoardElements(into visitor: (Any) -> Void)
}

extension ForEach: BoardTestForEachInspectable {
    @MainActor func inspectBoardElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}
