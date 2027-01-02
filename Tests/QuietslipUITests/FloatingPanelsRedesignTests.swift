import AppKit
import AppLocalization
import CaptureCoordinator
import CoreModel
import Foundation
import SwiftUI
import Testing
@testable import QuietslipUI

@Suite("Floating Panels Sage Archive Redesign", .serialized)
@MainActor
struct FloatingPanelsRedesignTests {
    // MARK: - Toast Constants & Shortcuts

    @Test("ToastPanelController uses 380pt width, non-activating panel, FirstMouseHostingView, source icons, and omits shortcut badges")
    func toastLayoutConstantsFirstMouseAndOmitsShortcutBadge() {
        #expect(ToastPanelController.panelWidth == 380)

        let panel = NonActivatingToastPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 120))
        #expect(panel.canBecomeKey == false)
        #expect(panel.canBecomeMain == false)
        #expect(panel.isOpaque == false)
        #expect(panel.hasShadow == true)

        let hostingView = FirstMouseHostingView(rootView: EmptyView())
        #expect(hostingView.acceptsFirstMouse(for: nil) == true)

        #expect(SourceDisplayCategory.web.symbolName == "globe")
        #expect(SourceDisplayCategory.document.symbolName == "doc.text")
        #expect(SourceDisplayCategory.app.symbolName == "app")

        let customCombo = ShortcutKeyCombo(key: .k, modifiers: [.command, .shift])
        let toastController = ToastPanelController()
        let (detail, _) = makeRichQuickNoteDetail(longQuote: false)
        toastController.showSaved(detail, onOpen: {}, onAnnotate: {}, onUndo: {})
        toastController.dismiss()

        let savedToast = ToastSavedView(
            quote: detail.highlight.quote,
            sourceTitle: detail.source.title,
            sourceDisplayCategory: detail.source.displayCategory,
            onOpen: {},
            onAnnotate: {},
            onUndo: {},
            onHoverChanged: { _ in }
        )
        let savedToastStrings = collectSwiftUITextStrings(for: savedToast, language: .en)
        #expect(!savedToastStrings.contains("⌥⇧H"))
        #expect(!savedToastStrings.contains(customCombo.displayString))
        #expect(containsShortcutBadge(in: savedToast, language: .en) == false)
    }

    // MARK: - ToastSavedView Localization

    @Test("ToastSavedView renders localized title, Undo, Add Note, quote, and source title without shortcut badge across all languages")
    func toastSavedViewRendersLocalizedCopyAcrossLanguages() {
        let quote = "Good tools disappear into the rhythm of thought."
        let sourceTitle = "Tools for Thought & Quiet Margins"

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let view = ToastSavedView(
                quote: quote,
                sourceTitle: sourceTitle,
                sourceDisplayCategory: .web,
                onOpen: {},
                onAnnotate: {},
                onUndo: {},
                onHoverChanged: { _ in }
            )

            let rendered = collectSwiftUITextStrings(for: view, language: lang)
            #expect(rendered.contains(L10n.Toast.savedTitle(language: lang)))
            #expect(rendered.contains(L10n.Toast.undoButton(language: lang)))
            #expect(rendered.contains(L10n.Toast.addNoteButton(language: lang)))
            #expect(rendered.contains(quote))
            #expect(rendered.contains(sourceTitle))
            #expect(!rendered.contains("⌥⇧H"))
            #expect(containsShortcutBadge(in: view, language: lang) == false)

            let window = makeHostedWindow(
                rootView: view.environment(\.appLanguage, lang),
                size: NSSize(width: ToastPanelController.panelWidth, height: 180)
            )
            defer { window.close() }
            let fittingWidth = window.contentView?.fittingSize.width ?? 0
            #expect(abs(fittingWidth - ToastPanelController.panelWidth) <= 2)
        }
    }

    // MARK: - ToastNoticeView Localization

    @Test("ToastNoticeView renders localized Reveal button only when onTap is provided across all languages")
    func toastNoticeViewRendersRevealButtonOnlyWhenClickableAcrossLanguages() {
        let message = "Exported 12 highlights"
        let subtitle = "~/Documents/highlights-2026-12.md"

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let clickableView = ToastNoticeView(
                message: message,
                subtitle: subtitle,
                isError: false,
                onTap: {},
                onHoverChanged: { _ in }
            )
            let clickableStrings = collectSwiftUITextStrings(for: clickableView, language: lang)
            #expect(clickableStrings.contains(message))
            #expect(clickableStrings.contains(subtitle))
            #expect(clickableStrings.contains(L10n.Toast.noticeReveal(language: lang)))

            let plainView = ToastNoticeView(
                message: message,
                subtitle: subtitle,
                isError: true,
                onTap: nil,
                onHoverChanged: { _ in }
            )
            let plainStrings = collectSwiftUITextStrings(for: plainView, language: lang)
            #expect(plainStrings.contains(message))
            #expect(plainStrings.contains(subtitle))
            #expect(!plainStrings.contains(L10n.Toast.noticeReveal(language: lang)))
        }
    }

    @Test("Non-clickable ToastNoticeView expands vertically for two-line messages from initial 10pt hosting height")
    func nonClickableToastNoticeViewExpandsVerticallyForMultiLineMessage() {
        let singleLineView = ToastNoticeView(
            message: "Saved",
            subtitle: nil,
            isError: true,
            onTap: nil,
            onHoverChanged: { _ in }
        )
        .environment(\.appLanguage, .en)

        let twoLineView = ToastNoticeView(
            message: "Failed to save highlight because the local SQLite database is temporarily locked by another operation.",
            subtitle: nil,
            isError: true,
            onTap: nil,
            onHoverChanged: { _ in }
        )
        .environment(\.appLanguage, .en)

        let singleHost = FirstMouseHostingView(rootView: singleLineView)
        singleHost.frame = NSRect(x: 0, y: 0, width: ToastPanelController.panelWidth, height: 10)
        singleHost.layoutSubtreeIfNeeded()

        let twoLineHost = FirstMouseHostingView(rootView: twoLineView)
        twoLineHost.frame = NSRect(x: 0, y: 0, width: ToastPanelController.panelWidth, height: 10)
        twoLineHost.layoutSubtreeIfNeeded()

        #expect(
            twoLineHost.fittingSize.height > singleHost.fittingSize.height + 10,
            "Expected 2-line non-clickable notice (\(twoLineHost.fittingSize.height)pt) to grow taller than 1-line notice (\(singleHost.fittingSize.height)pt)"
        )
    }

    // MARK: - Hosted Toast Hit-Testing

    @Test("Hosted ToastNoticeView triggers onTap from both Reveal button and card body on first click")
    func hostedToastNoticeViewHitTestingWorksForRevealAndCardBody() throws {
        var tapCount = 0
        let view = ToastNoticeView(
            message: "Exported 12 highlights",
            subtitle: "~/Documents/highlights-2026-12.md",
            isError: false,
            onTap: { tapCount += 1 },
            onHoverChanged: { _ in }
        )
        .environment(\.appLanguage, .en)

        let (window, hostingView) = makeFirstMouseHostedWindow(
            rootView: view,
            width: ToastPanelController.panelWidth
        )
        defer { window.close() }

        #expect(hostingView.acceptsFirstMouse(for: nil) == true)

        // Click on the trailing Reveal button (right side of the card)
        let revealPoint = NSPoint(
            x: hostingView.bounds.maxX - 42,
            y: hostingView.bounds.midY
        )
        clickWindowPoint(hostingView.convert(revealPoint, to: nil), in: window)
        renderWindow(window)
        #expect(tapCount == 1, "Expected clicking Reveal button to trigger onTap")

        // Click on the leading/middle card content area
        let bodyPoint = NSPoint(
            x: hostingView.bounds.minX + 80,
            y: hostingView.bounds.midY
        )
        clickWindowPoint(hostingView.convert(bodyPoint, to: nil), in: window)
        renderWindow(window)
        #expect(tapCount == 2, "Expected clicking notice card body to also trigger onTap")
    }

    @Test("Hosted ToastSavedView triggers onUndo, onAnnotate, and card background onOpen independently")
    func hostedToastSavedViewHitTestingWorksForCardUndoAndAddNote() throws {
        var openCount = 0
        var undoCount = 0
        var annotateCount = 0

        let view = ToastSavedView(
            quote: "Good tools disappear into the rhythm of thought.",
            sourceTitle: "Tools for Thought & Quiet Margins",
            sourceDisplayCategory: .document,
            onOpen: { openCount += 1 },
            onAnnotate: { annotateCount += 1 },
            onUndo: { undoCount += 1 },
            onHoverChanged: { _ in }
        )
        .environment(\.appLanguage, .en)

        let (window, hostingView) = makeFirstMouseHostedWindow(
            rootView: view,
            width: ToastPanelController.panelWidth
        )
        defer { window.close() }

        let proxies = hostedActionProxies(in: window)
        // Bottom-most row of action proxies are Undo (left) and Add Note (right)
        let footerProxies = proxies
            .filter { proxy in
                let frame = proxy.convert(proxy.bounds, to: nil)
                return frame.height < 48 && frame.minY < 60
            }
            .sorted { lhs, rhs in
                lhs.convert(lhs.bounds, to: nil).minX < rhs.convert(rhs.bounds, to: nil).minX
            }

        #expect(footerProxies.count == 2, "Expected Undo and Add Note buttons in ToastSavedView footer, found \(footerProxies.count)")
        let undoProxy = try #require(footerProxies.first)
        let addNoteProxy = try #require(footerProxies.last)

        clickViewCenter(undoProxy, in: window)
        renderWindow(window)
        #expect(undoCount == 1)
        #expect(annotateCount == 0)
        #expect(openCount == 0)

        clickViewCenter(addNoteProxy, in: window)
        renderWindow(window)
        #expect(undoCount == 1)
        #expect(annotateCount == 1)
        #expect(openCount == 0)

        // Click middle-upper quote body region to trigger card onOpen
        let bodyPoint = NSPoint(
            x: hostingView.bounds.midX,
            y: hostingView.bounds.maxY - 64
        )
        clickWindowPoint(hostingView.convert(bodyPoint, to: nil), in: window)
        renderWindow(window)
        #expect(openCount == 1)
        #expect(undoCount == 1)
        #expect(annotateCount == 1)
    }

    // MARK: - QuickNote Layout Constants & Clamping

    @Test("QuickNotePanelController matches QuickEdit 560pt width and margin-only visibleFrame clamping")
    func quickNotePanelWidthAndClampedPanelFrameInvariants() {
        #expect(QuickNotePanelController.panelWidth == 560)
        #expect(QuickNotePanelController.panelWidth == QuickEditPanelController.panelWidth)

        let store = AppShortcutStore.makeEphemeralDefault()
        #expect(store.displayString(for: .captureWithNote) == "⌥⇧N")
        let customNoteCombo = ShortcutKeyCombo(key: .n, modifiers: [.control, .shift])
        store.set(customNoteCombo, for: .captureWithNote)
        #expect(store.displayString(for: .captureWithNote) == customNoteCombo.displayString)
        store.set(nil, for: .captureWithNote)
        #expect(store.displayString(for: .captureWithNote) == nil)

        // 1. Standard display: oversized desired height clamps to visibleFrame.height - 48 (852pt), NOT legacy 580pt
        let standardScreen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let oversizedFrame = QuickNotePanelController.clampedPanelFrame(
            for: NSSize(width: QuickNotePanelController.panelWidth, height: 1200),
            in: standardScreen
        )
        #expect(oversizedFrame.width == 560)
        #expect(oversizedFrame.height == standardScreen.height - 48)
        #expect(standardScreen.contains(oversizedFrame))

        // 2. Compact desired height preserves requested height (no legacy 420pt floor)
        let compactDesiredFrame = QuickNotePanelController.clampedPanelFrame(
            for: NSSize(width: QuickNotePanelController.panelWidth, height: 360),
            in: standardScreen
        )
        #expect(compactDesiredFrame.width == 560)
        #expect(compactDesiredFrame.height == 360)
        #expect(standardScreen.contains(compactDesiredFrame))

        // 3. Dynamic resize with existingFrame preserves top-edge anchor when space permits
        let initialFrame = NSRect(x: 440, y: 260, width: 560, height: 520)
        let resizedFrame = QuickNotePanelController.clampedPanelFrame(
            for: NSSize(width: 560, height: 640),
            in: standardScreen,
            existingFrame: initialFrame
        )
        #expect(resizedFrame.height == 640)
        #expect(abs(resizedFrame.maxY - initialFrame.maxY) <= 1)
        #expect(abs(resizedFrame.midX - initialFrame.midX) <= 1)
        #expect(standardScreen.contains(resizedFrame))

        // 4. Dynamic resize near bottom edge shifts upward so panel never leaves visibleFrame
        let lowExisting = NSRect(x: 440, y: 30, width: 560, height: 520)
        let lowResized = QuickNotePanelController.clampedPanelFrame(
            for: NSSize(width: 560, height: 680),
            in: standardScreen,
            existingFrame: lowExisting
        )
        #expect(lowResized.height == 680)
        #expect(standardScreen.contains(lowResized))

        // 5. Small display clamps width and height strictly inside visibleFrame
        let smallScreen = NSRect(x: 100, y: 50, width: 480, height: 380)
        let smallClamped = QuickNotePanelController.clampedPanelFrame(
            for: NSSize(width: QuickNotePanelController.panelWidth, height: 640),
            in: smallScreen
        )
        #expect(smallClamped.width <= smallScreen.width)
        #expect(smallClamped.height <= smallScreen.height)
        #expect(smallScreen.contains(smallClamped))
    }

    // MARK: - QuickNoteContentView Localization & Proportional Sections

    @Test("QuickNoteContentView renders localized Source/Quote/Note/Tags sections without expand toggle across all languages")
    func quickNoteContentViewRendersLocalizedSectionsWithoutExpandToggleAcrossLanguages() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let multiParagraphQuote = "First paragraph\n\nSecond paragraph"
        let source = Source(
            id: UUID(),
            kind: .web,
            canonicalKey: "web:https://quietmargins.org/essays/tools-for-thought",
            title: "Tools for Thought & Quiet Margins",
            url: "https://quietmargins.org/essays/tools-for-thought",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            createdAt: now,
            updatedAt: now
        )
        let highlight = Highlight(
            id: UUID(),
            sourceID: source.id,
            quote: multiParagraphQuote,
            note: "Silent capture by default.",
            createdAt: now,
            updatedAt: now
        )
        let workflowTag = CoreModel.Tag(id: UUID(), name: "workflow", normalizedName: "workflow")
        let typographyTag = CoreModel.Tag(id: UUID(), name: "typography", normalizedName: "typography")
        let detail = HighlightDetail(highlight: highlight, source: source, tags: [workflowTag])

        for lang in [ResolvedLanguage.en, .zhHans, .zhHant] {
            let draft = QuickNoteDraft(detail: detail, availableTags: [workflowTag, typographyTag])
            let view = QuickNoteContentView(
                draft: draft,
                onSave: {},
                onSaveAndOpen: {},
                onCancel: {}
            )

            let rendered = collectSwiftUITextStrings(for: view, language: lang)
            let expectedTitle = L10n.QuickNote.windowTitle(language: lang)
            #expect(rendered.contains(expectedTitle))
            #expect(rendered.contains(L10n.QuickNote.sourceTitleLabel(language: lang)))
            #expect(rendered.contains(L10n.Inspector.quoteTitle(language: lang)))
            #expect(rendered.contains(L10n.Inspector.noteTitle(language: lang)))
            #expect(rendered.contains(L10n.Inspector.tagsTitle(language: lang)))
            #expect(rendered.contains(L10n.QuickEdit.tagsSuggestedLabel(language: lang)))
            #expect(rendered.contains(L10n.App.cancel(language: lang)))
            #expect(rendered.contains(L10n.QuickNote.saveAndViewButton(language: lang)))
            #expect(rendered.contains(L10n.App.save(language: lang)))
            #expect(rendered.contains("#workflow"))
            #expect(rendered.contains("#typography"))

            // Multi-paragraph quote preserves internal newlines instead of collapsing whitespace
            #expect(rendered.contains(multiParagraphQuote))
            #expect(!rendered.contains("First paragraph Second paragraph"))

            // No expand/collapse toggle labels or shortcut badges
            #expect(!rendered.contains("Show full"))
            #expect(!rendered.contains("展开全文"))
            #expect(!rendered.contains("展開全文"))
            #expect(!rendered.contains("Collapse"))
            #expect(!rendered.contains("收起"))
            #expect(!rendered.contains("⌥⇧N"))
            #expect(!rendered.contains("Esc"))
            #expect(!rendered.contains("⌘↩"))
            #expect(!rendered.contains("⇧⌘↩"))
            #expect(containsShortcutBadge(in: view, language: lang) == false)

            let headerElements = inspectHeaderElements(
                for: view.headerSection,
                expectedTitle: expectedTitle,
                language: lang
            )
            #expect(
                !headerElements.contains(.button),
                "Expected QuickNoteContentView.headerSection to have no close button, found \(headerElements)"
            )
            #expect(
                headerElements == [.titleText, .spacer],
                "Expected QuickNoteContentView.headerSection order [titleText, spacer], found \(headerElements)"
            )
        }
    }

    @Test("QuickNote sections maintain strict 5:3:2 vertical ratio across standard and compact screens with short and overflow content")
    func quickNoteSectionsMaintainStrictFiveThreeTwoRatioAcrossStandardAndCompactScreens() throws {
        _ = NSApplication.shared
        #expect(QuickNoteLayoutMetrics.baseSectionsTotalHeight == 400)
        #expect(QuickNoteLayoutMetrics.quoteWeight == 5)
        #expect(QuickNoteLayoutMetrics.noteWeight == 3)
        #expect(QuickNoteLayoutMetrics.tagsWeight == 2)
        #expect(QuickNoteLayoutMetrics.totalWeight == 10)

        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)
        let standardScreen = NSRect(origin: baseOrigin, size: NSSize(width: 1440, height: 900))
        let compactScreen = NSRect(
            x: baseOrigin.x + 40,
            y: baseOrigin.y + 40,
            width: 800,
            height: 460
        )

        let (shortDetail, shortTags) = makeRichQuickNoteDetail(
            longQuote: false,
            heavyWrappingTags: false
        )
        let (heavyDetail, heavyTags) = makeRichQuickNoteDetail(
            longQuote: true,
            heavyWrappingTags: true,
            longSourceTitle: true
        )

        // 1. Measure live QuickNotePanel sizes on standard screen for short vs heavy content
        let shortStandardSize: NSSize
        do {
            let controller = QuickNotePanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in standardScreen }
            controller.present(for: shortDetail, availableTags: shortTags) { _, _, _ in }
            let panel = try #require(controller.currentPanel)
            renderWindow(panel)
            #expect(panel.frame.width == QuickNotePanelController.panelWidth)
            #expect(standardScreen.contains(panel.frame))
            shortStandardSize = panel.frame.size
        }

        let heavyStandardSize: NSSize
        do {
            let controller = QuickNotePanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in standardScreen }
            controller.present(for: heavyDetail, availableTags: heavyTags) { _, _, _ in }
            let panel = try #require(controller.currentPanel)
            renderWindow(panel)
            #expect(panel.frame.width == QuickNotePanelController.panelWidth)
            #expect(standardScreen.contains(panel.frame))
            heavyStandardSize = panel.frame.size
        }

        #expect(
            abs(shortStandardSize.height - heavyStandardSize.height) <= 1,
            "Expected standard-screen QuickNote height to stay consistent between short (\(shortStandardSize.height)pt) and heavy (\(heavyStandardSize.height)pt) content"
        )

        // 2. Measure live QuickNotePanel sizes on compact 460pt screen & verify footer interactivity
        let shortCompactSize: NSSize
        do {
            let controller = QuickNotePanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in compactScreen }
            controller.present(for: shortDetail, availableTags: shortTags) { _, _, _ in }
            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            #expect(panel.frame.height <= compactScreen.height)
            #expect(compactScreen.contains(panel.frame))
            #expect(hostedHeaderActionProxies(in: panel).isEmpty)
            let cancelProxy = try #require(hostedBottomLeftActionProxy(in: panel))
            let saveProxy = try #require(hostedBottomRightActionProxy(in: panel))
            #expect(contentView.bounds.contains(cancelProxy.convert(cancelProxy.bounds, to: nil)))
            #expect(contentView.bounds.contains(saveProxy.convert(saveProxy.bounds, to: nil)))
            shortCompactSize = panel.frame.size
        }

        let heavyCompactSize: NSSize
        do {
            let controller = QuickNotePanelController()
            defer { controller.dismiss() }
            controller.visibleFrameProvider = { _ in compactScreen }
            var savedCount = 0
            controller.present(for: heavyDetail, availableTags: heavyTags) { _, _, mode in
                if mode == .saveOnly {
                    savedCount += 1
                }
            }
            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            #expect(panel.frame.height <= compactScreen.height)
            #expect(compactScreen.contains(panel.frame))
            #expect(hostedHeaderActionProxies(in: panel).isEmpty)
            let cancelProxy = try #require(hostedBottomLeftActionProxy(in: panel))
            let saveProxy = try #require(hostedBottomRightActionProxy(in: panel))
            #expect(contentView.bounds.contains(cancelProxy.convert(cancelProxy.bounds, to: nil)))
            #expect(contentView.bounds.contains(saveProxy.convert(saveProxy.bounds, to: nil)))
            heavyCompactSize = panel.frame.size

            clickViewCenter(saveProxy, in: panel)
            renderWindow(panel)
            #expect(savedCount == 1)
        }

        // 3. Verify strict 5:3:2 ratio and vertical ordering across all 4 (content x screen) combinations
        let cases: [(label: String, detail: HighlightDetail, tags: [CoreModel.Tag], size: NSSize)] = [
            ("standard-short", shortDetail, shortTags, shortStandardSize),
            ("standard-heavy", heavyDetail, heavyTags, heavyStandardSize),
            ("compact-short", shortDetail, shortTags, shortCompactSize),
            ("compact-heavy", heavyDetail, heavyTags, heavyCompactSize),
        ]

        for testCase in cases {
            let capturedFrames = captureQuickNoteRegionFrames(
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

            // Non-overlapping vertical order: Quote above Note above Tags (SwiftUI global coordinates grow downward)
            #expect(
                quoteFrame.maxY <= noteFrame.minY + 0.5,
                "Expected Quote above Note for \(testCase.label): quote.maxY=\(quoteFrame.maxY), note.minY=\(noteFrame.minY)"
            )
            #expect(
                noteFrame.maxY <= tagsFrame.minY + 0.5,
                "Expected Note above Tags for \(testCase.label): note.maxY=\(noteFrame.maxY), tags.minY=\(tagsFrame.minY)"
            )
        }
    }

    @Test("QuickNote Quote box uses read-only surfaceContainerLow distinct from editable white Note editor")
    func quickNoteQuoteBoxUsesReadOnlySurfaceDistinctFromEditableNoteEditor() throws {
        let (detail, tags) = makeRichQuickNoteDetail(longQuote: true, heavyWrappingTags: false)
        let draft = QuickNoteDraft(detail: detail, availableTags: tags)
        let view = QuickNoteContentView(
            draft: draft,
            onSave: {},
            onSaveAndOpen: {},
            onCancel: {}
        )

        let sourceColors = collectSwiftUIColors(for: view.sourceTitleSection, language: .en)
        let quoteColors = collectSwiftUIColors(for: view.capturedPassageSection, language: .en)
        let noteColors = collectSwiftUIColors(for: view.noteSection, language: .en)

        #expect(sourceColors.contains(SageColors.surfaceContainerLow))
        #expect(quoteColors.contains(SageColors.surfaceContainerLow))
        #expect(!quoteColors.contains(SageColors.surfaceContainerLowest))
        #expect(noteColors.contains(SageColors.surfaceContainerLowest))

        let window = makeHostedWindow(
            rootView: view.environment(\.appLanguage, .en),
            size: NSSize(width: QuickNotePanelController.panelWidth, height: 660)
        )
        defer { window.close() }

        let contentView = try #require(window.contentView)
        let editableTextViews = descendants(of: contentView, matching: NSTextView.self)
            .filter(\.isEditable)

        #expect(
            editableTextViews.count == 1,
            "Expected only Note section to host an editable NSTextView, found \(editableTextViews.count)"
        )
        #expect(editableTextViews.first?.string == detail.highlight.note)
        #expect(
            editableTextViews.allSatisfy { !$0.string.contains("Good tools disappear") },
            "Quote text must never be rendered inside an editable NSTextView"
        )
    }

    // MARK: - Live QuickNotePanel Safe-Area & Clamping Regressions

    @Test("Live QuickNotePanel uses borderless style mask with zero chrome delta, zero safe-area insets, and stable height across layout cycles")
    func liveQuickNotePanelUsesBorderlessStyleMaskAndStaysHeightStableAcrossLayoutCycles() throws {
        _ = NSApplication.shared
        let controller = QuickNotePanelController()
        defer { controller.dismiss() }

        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)
        let standardFrame = NSRect(origin: baseOrigin, size: NSSize(width: 1440, height: 900))
        controller.visibleFrameProvider = { _ in standardFrame }

        let (detail, tags) = makeRichQuickNoteDetail(longQuote: false)
        controller.present(for: detail, availableTags: tags) { _, _, _ in }

        let panel = try #require(controller.currentPanel)
        let contentView = try #require(panel.contentView)
        renderWindow(panel)

        #expect(panel.styleMask == .borderless)
        #expect(!panel.styleMask.contains(.titled))
        #expect(!panel.styleMask.contains(.closable))
        #expect(!panel.styleMask.contains(.fullSizeContentView))

        let contentRect = NSRect(
            origin: .zero,
            size: NSSize(
                width: QuickNotePanelController.panelWidth,
                height: panel.frame.height
            )
        )
        #expect(panel.frameRect(forContentRect: contentRect).size == contentRect.size)

        let insets = contentView.safeAreaInsets
        #expect(insets.top == 0)
        #expect(insets.bottom == 0)
        #expect(insets.left == 0)
        #expect(insets.right == 0)

        #expect(panel.canBecomeKey == true)
        #expect(panel.canBecomeMain == false)
        #expect(panel.isMovableByWindowBackground == true)

        let baselineHeight = panel.frame.height
        for _ in 0..<6 {
            contentView.needsLayout = true
            contentView.needsUpdateConstraints = true
            panel.layoutIfNeeded()
            panel.displayIfNeeded()
            renderWindow(panel)
            #expect(
                abs(panel.frame.height - baselineHeight) <= 0.5,
                "Expected QuickNotePanel frame height to remain stable at \(baselineHeight)pt across layout/display cycles, got \(panel.frame.height)pt"
            )
        }
    }

    @Test("Live QuickNotePanel clears titlebar safe-area inset with no header close button and bottom-left Cancel dismisses")
    func liveQuickNotePanelHasFlushHeaderWithoutCloseButtonAndCancelButtonDismisses() throws {
        _ = NSApplication.shared
        let controller = QuickNotePanelController()
        defer { controller.dismiss() }

        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)
        let standardFrame = NSRect(origin: baseOrigin, size: NSSize(width: 1440, height: 900))
        controller.visibleFrameProvider = { _ in standardFrame }

        let (detail, tags) = makeRichQuickNoteDetail(longQuote: false)
        controller.present(for: detail, availableTags: tags) { _, _, _ in }

        let panel = try #require(controller.currentPanel)
        let contentView = try #require(panel.contentView)
        renderWindow(panel)

        #expect(contentView.safeAreaInsets.top == 0)
        #expect(
            hostedHeaderActionProxies(in: panel).isEmpty,
            "Expected zero interactive action proxies in QuickNotePanel header band"
        )

        let cancelProxy = try #require(
            hostedBottomLeftActionProxy(in: panel),
            "Expected bottom-left Cancel button proxy in live QuickNotePanel"
        )
        let cancelFrame = cancelProxy.convert(cancelProxy.bounds, to: nil)
        #expect(
            contentView.bounds.contains(cancelFrame),
            "Footer Cancel button clipped: \(cancelFrame) vs \(contentView.bounds)"
        )

        // Clicking bottom-left Cancel button cleanly dismisses the panel
        clickViewCenter(cancelProxy, in: panel)
        renderWindow(panel)
        #expect(controller.isPresented == false)
    }

    @Test("Live QuickNotePanel clamps strictly within compact 460pt visibleFrame without clipping header or footer")
    func liveQuickNotePanelClampsToCompactVisibleFrameWithoutClippingChrome() throws {
        _ = NSApplication.shared
        let controller = QuickNotePanelController()
        defer { controller.dismiss() }

        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)
        let compactFrame = NSRect(
            x: baseOrigin.x + 40,
            y: baseOrigin.y + 40,
            width: 800,
            height: 460
        )
        controller.visibleFrameProvider = { _ in compactFrame }

        var savedCount = 0
        let (detail, tags) = makeRichQuickNoteDetail(longQuote: true)
        controller.present(for: detail, availableTags: tags) { _, _, mode in
            if mode == .saveOnly {
                savedCount += 1
            }
        }

        let panel = try #require(controller.currentPanel)
        let contentView = try #require(panel.contentView)
        renderWindow(panel)

        #expect(
            panel.frame.height <= compactFrame.height,
            "Expected panel height (\(panel.frame.height)pt) <= compact visibleFrame height (\(compactFrame.height)pt)"
        )
        #expect(
            compactFrame.contains(panel.frame),
            "Expected panel frame \(panel.frame) strictly inside compact visibleFrame \(compactFrame)"
        )

        #expect(hostedHeaderActionProxies(in: panel).isEmpty)
        #expect(contentView.safeAreaInsets.top == 0)

        let cancelProxy = try #require(hostedBottomLeftActionProxy(in: panel))
        let saveProxy = try #require(hostedBottomRightActionProxy(in: panel))
        let cancelFrame = cancelProxy.convert(cancelProxy.bounds, to: nil)
        let saveFrame = saveProxy.convert(saveProxy.bounds, to: nil)

        #expect(contentView.bounds.contains(cancelFrame), "Footer Cancel button clipped on compact screen")
        #expect(contentView.bounds.contains(saveFrame), "Footer Save button clipped on compact screen")

        // Verify footer Save button is actually clickable on the compact clamped panel
        clickViewCenter(saveProxy, in: panel)
        renderWindow(panel)
        #expect(savedCount == 1)
    }

    @Test("QuickNoteDraft and ToastSavedView derive unified three-category source icons for web, local document, and pure app sources")
    func quickNoteDraftAndToastSavedViewDeriveUnifiedDisplayCategory() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        // 1. Sublime Text .txt (.app kind with document file path) -> .document ("doc.text")
        let txtCaptured = CapturedSource(
            kind: .app,
            title: "sample3.txt",
            url: nil,
            filePath: "/Users/u/sample3.txt",
            appName: "Sublime Text",
            appBundleID: "com.sublimetext.4",
            canonicalKey: "file:/Users/u/sample3.txt"
        )
        let txtPayload = CapturedPayload(quote: "Plain text excerpt", source: txtCaptured, capturedAt: now)
        let txtPayloadDraft = QuickNoteDraft(payload: txtPayload, initialSourceTitle: "sample3.txt", availableTags: [])
        #expect(txtPayloadDraft.sourceDisplayCategory == .document)
        #expect(txtPayloadDraft.sourceDisplayCategory.symbolName == "doc.text")

        let txtSource = Source(
            id: UUID(),
            kind: .app,
            canonicalKey: "file:/Users/u/sample3.txt",
            title: "sample3.txt",
            url: nil,
            filePath: "/Users/u/sample3.txt",
            appName: "Sublime Text",
            appBundleID: "com.sublimetext.4",
            createdAt: now,
            updatedAt: now
        )
        let txtDetail = HighlightDetail(
            highlight: Highlight(id: UUID(), sourceID: txtSource.id, quote: "Plain text excerpt", note: "", createdAt: now, updatedAt: now),
            source: txtSource,
            tags: []
        )
        let txtDetailDraft = QuickNoteDraft(detail: txtDetail, availableTags: [])
        #expect(txtDetailDraft.sourceDisplayCategory == .document)
        #expect(txtDetailDraft.sourceDisplayCategory.symbolName == "doc.text")

        let txtToast = ToastSavedView(
            quote: txtDetail.highlight.quote,
            sourceTitle: txtDetail.source.title,
            sourceDisplayCategory: txtDetail.source.displayCategory,
            onOpen: {},
            onAnnotate: {},
            onUndo: {},
            onHoverChanged: { _ in }
        )
        #expect(txtToast.sourceDisplayCategory == .document)
        #expect(txtToast.sourceDisplayCategory.symbolName == "doc.text")

        // 2. Readest without path (.app kind, no file path) -> .app ("app")
        let readestCaptured = CapturedSource(
            kind: .app,
            title: "血月",
            url: nil,
            filePath: nil,
            appName: "Readest",
            appBundleID: "com.readest.app",
            canonicalKey: "app:com.readest.app:血月"
        )
        let readestPayload = CapturedPayload(quote: "Book excerpt", source: readestCaptured, capturedAt: now)
        let readestPayloadDraft = QuickNoteDraft(payload: readestPayload, initialSourceTitle: "血月", availableTags: [])
        #expect(readestPayloadDraft.sourceDisplayCategory == .app)
        #expect(readestPayloadDraft.sourceDisplayCategory.symbolName == "app")

        let readestSource = Source(
            id: UUID(),
            kind: .app,
            canonicalKey: "app:com.readest.app:血月",
            title: "血月",
            url: nil,
            filePath: nil,
            appName: "Readest",
            appBundleID: "com.readest.app",
            createdAt: now,
            updatedAt: now
        )
        let readestDetail = HighlightDetail(
            highlight: Highlight(id: UUID(), sourceID: readestSource.id, quote: "Book excerpt", note: "", createdAt: now, updatedAt: now),
            source: readestSource,
            tags: []
        )
        let readestDetailDraft = QuickNoteDraft(detail: readestDetail, availableTags: [])
        #expect(readestDetailDraft.sourceDisplayCategory == .app)
        #expect(readestDetailDraft.sourceDisplayCategory.symbolName == "app")

        // 3. Web source -> .web ("globe")
        let webCaptured = CapturedSource(
            kind: .web,
            title: "Quiet Margins",
            url: "https://quietmargins.org",
            filePath: nil,
            appName: Source.webBrowserAppName,
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://quietmargins.org"
        )
        let webPayload = CapturedPayload(quote: "Web excerpt", source: webCaptured, capturedAt: now)
        let webPayloadDraft = QuickNoteDraft(payload: webPayload, initialSourceTitle: "Quiet Margins", availableTags: [])
        #expect(webPayloadDraft.sourceDisplayCategory == .web)
        #expect(webPayloadDraft.sourceDisplayCategory.symbolName == "globe")

        let (webDetail, _) = makeRichQuickNoteDetail(longQuote: false)
        let webDetailDraft = QuickNoteDraft(detail: webDetail, availableTags: [])
        #expect(webDetailDraft.sourceDisplayCategory == .web)
        #expect(webDetailDraft.sourceDisplayCategory.symbolName == "globe")
    }

    private func makeRichQuickNoteDetail(
        longQuote: Bool,
        heavyWrappingTags: Bool = true,
        longSourceTitle: Bool = false
    ) -> (HighlightDetail, [CoreModel.Tag]) {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let title = longSourceTitle
            ? (String(repeating: "QuietMarginsSourceTitle-", count: 5) + "01234567890123456789")
            : "Tools for Thought & Quiet Margins"
        let source = Source(
            id: UUID(),
            kind: .web,
            canonicalKey: "web:https://quietmargins.org/essays/tools-for-thought",
            title: title,
            url: "https://quietmargins.org/essays/tools-for-thought",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            createdAt: now,
            updatedAt: now
        )
        let quoteText: String
        if longQuote {
            quoteText = Array(
                repeating: "Good tools disappear into the rhythm of thought; they preserve the spark of a passage without demanding your attention or polluting your clipboard across deep archival sessions.",
                count: 6
            ).joined(separator: "\n\n")
        } else {
            quoteText = "Good tools disappear into the rhythm of thought."
        }
        let highlight = Highlight(
            id: UUID(),
            sourceID: source.id,
            quote: quoteText,
            note: "Silent capture by default.",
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
        let activeSelected = heavyWrappingTags ? selectedTags : Array(selectedTags.prefix(2))
        let activeAvailable = heavyWrappingTags
            ? (selectedTags + suggestedTags)
            : (activeSelected + Array(suggestedTags.prefix(3)))
        let detail = HighlightDetail(
            highlight: highlight,
            source: source,
            tags: activeSelected
        )
        return (detail, activeAvailable)
    }

    // MARK: - Hosting & Inspection Helpers

    private func makeFirstMouseHostedWindow<Content: View>(
        rootView: Content,
        width: CGFloat
    ) -> (NSWindow, FirstMouseHostingView<Content>) {
        _ = NSApplication.shared
        let hostingView = FirstMouseHostingView(rootView: rootView)
        hostingView.frame = NSRect(x: 0, y: 0, width: width, height: 10)
        hostingView.layoutSubtreeIfNeeded()
        let height = max(48, ceil(hostingView.fittingSize.height))
        let size = NSSize(width: width, height: height)
        hostingView.frame = NSRect(origin: .zero, size: size)

        let window = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        window.orderBack(nil)
        renderWindow(window)
        return (window, hostingView)
    }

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
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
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

    private func hostedHeaderActionProxies(in window: NSWindow) -> [NSView] {
        guard let contentView = window.contentView else { return [] }
        let headerBottom = contentView.bounds.maxY - 60
        return hostedActionProxies(in: window).filter { view in
            guard !isInsideScrollView(view) else { return false }
            let frame = view.convert(view.bounds, to: nil)
            return frame.maxY > headerBottom
        }
    }

    private func hostedBottomLeftActionProxy(in window: NSWindow) -> NSView? {
        hostedActionProxies(in: window)
            .filter { !isInsideScrollView($0) }
            .min { lhs, rhs in
                let lhsFrame = lhs.convert(lhs.bounds, to: nil)
                let rhsFrame = rhs.convert(rhs.bounds, to: nil)
                if abs(lhsFrame.minY - rhsFrame.minY) > 10 {
                    return lhsFrame.minY < rhsFrame.minY
                }
                return lhsFrame.minX < rhsFrame.minX
            }
    }

    private func hostedBottomRightActionProxy(in window: NSWindow) -> NSView? {
        hostedActionProxies(in: window)
            .filter { !isInsideScrollView($0) }
            .max { lhs, rhs in
                let lhsFrame = lhs.convert(lhs.bounds, to: nil)
                let rhsFrame = rhs.convert(rhs.bounds, to: nil)
                if abs(lhsFrame.minY - rhsFrame.minY) > 10 {
                    return lhsFrame.minY > rhsFrame.minY
                }
                return lhsFrame.maxX < rhsFrame.maxX
            }
    }

    private func captureQuickNoteRegionFrames(
        detail: HighlightDetail,
        availableTags: [CoreModel.Tag],
        size: NSSize
    ) -> [QuickNoteLayoutRegionID: CGRect] {
        final class FrameBox {
            var frames: [QuickNoteLayoutRegionID: CGRect] = [:]
        }

        let box = FrameBox()
        let draft = QuickNoteDraft(detail: detail, availableTags: availableTags)
        let rootView = QuickNoteContentView(
            draft: draft,
            onSave: {},
            onSaveAndOpen: {},
            onCancel: {}
        )
        .onPreferenceChange(QuickNoteLayoutRegionFramesKey.self) { frames in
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

        if value is QuickNoteDraft || value is LibraryViewModel || value is Image {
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
                || child.label == "onSaveAndOpen"
                || child.label == "onCancel"
                || child.label == "onRemove" {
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

    private func clickViewCenter(_ view: NSView, in window: NSWindow) {
        let centerInView = NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        let pointInWindow = view.convert(centerInView, to: nil)
        clickWindowPoint(pointInWindow, in: window)
    }

    private func clickWindowPoint(_ pointInWindow: NSPoint, in window: NSWindow) {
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

    private enum HeaderElementKind: Equatable {
        case titleText
        case spacer
        case shortcutBadge
        case button
    }

    private func inspectHeaderElements<V: View>(
        for view: @autoclosure () -> V,
        expectedTitle: String,
        language: ResolvedLanguage
    ) -> [HeaderElementKind] {
        AppLocalization.withLanguage(language) {
            var result: [HeaderElementKind] = []
            walkHeaderStructure(view(), expectedTitle: expectedTitle, depth: 0, into: &result)
            return result
        }
    }

    private func walkHeaderStructure(
        _ value: Any,
        expectedTitle: String,
        depth: Int,
        into result: inout [HeaderElementKind]
    ) {
        guard depth < 60 else { return }

        if value is Text {
            var texts = Set<String>()
            extractStringsInsideText(value, depth: 0, into: &texts)
            if texts.contains(expectedTitle) {
                result.append(.titleText)
            }
            return
        }

        if value is Spacer {
            result.append(.spacer)
            return
        }

        if value is SageShortcutBadge {
            result.append(.shortcutBadge)
            return
        }

        if String(reflecting: type(of: value)).hasPrefix("SwiftUI.Button<") {
            result.append(.button)
            return
        }

        if value is Image || value is Color {
            return
        }

        for child in Mirror(reflecting: value).children {
            if child.label == "action" || child.label == "onCancel" {
                continue
            }
            walkHeaderStructure(
                child.value,
                expectedTitle: expectedTitle,
                depth: depth + 1,
                into: &result
            )
        }
    }

    private func containsShortcutBadge<V: View>(
        in view: @autoclosure () -> V,
        language: ResolvedLanguage
    ) -> Bool {
        AppLocalization.withLanguage(language) {
            var found = false
            walkForShortcutBadge(view(), depth: 0, found: &found)
            return found
        }
    }

    private func walkForShortcutBadge(_ value: Any, depth: Int, found: inout Bool) {
        guard depth < 120, !found else { return }

        if value is SageShortcutBadge {
            found = true
            return
        }

        if value is QuickNoteDraft || value is LibraryViewModel || value is Image || value is Color {
            return
        }

        if let forEach = value as? any FloatingPanelsTestForEachInspectable {
            forEach.inspectPanelElements { elementView in
                walkForShortcutBadge(elementView, depth: depth + 1, found: &found)
            }
            return
        }

        if let view = value as? any View {
            if expandCompositeViewForBadge(view, depth: depth, found: &found) {
                return
            }
        }

        for child in Mirror(reflecting: value).children {
            if child.label == "action"
                || child.label == "onOpen"
                || child.label == "onAnnotate"
                || child.label == "onUndo"
                || child.label == "onTap"
                || child.label == "onHoverChanged"
                || child.label == "onSave"
                || child.label == "onSaveAndOpen"
                || child.label == "onCancel"
                || child.label == "onRemove" {
                continue
            }
            walkForShortcutBadge(child.value, depth: depth + 1, found: &found)
        }
    }

    private func expandCompositeViewForBadge<V: View>(
        _ view: V,
        depth: Int,
        found: inout Bool
    ) -> Bool {
        guard V.Body.self != Never.self else { return false }
        let typeName = String(reflecting: V.self)
        guard typeName.hasPrefix("QuietslipUI.") else { return false }
        walkForShortcutBadge(view.body, depth: depth + 1, found: &found)
        return true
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

        if value is LibraryViewModel || value is Image || value is Color {
            return
        }

        if let forEach = value as? any FloatingPanelsTestForEachInspectable {
            forEach.inspectPanelElements { elementView in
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
                || child.label == "onOpen"
                || child.label == "onAnnotate"
                || child.label == "onUndo"
                || child.label == "onTap"
                || child.label == "onHoverChanged"
                || child.label == "onSave"
                || child.label == "onSaveAndOpen"
                || child.label == "onCancel"
                || child.label == "onRemove" {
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
}

private protocol FloatingPanelsTestForEachInspectable {
    @MainActor func inspectPanelElements(into visitor: (Any) -> Void)
}

extension ForEach: FloatingPanelsTestForEachInspectable {
    @MainActor func inspectPanelElements(into visitor: (Any) -> Void) {
        for element in data {
            visitor(content(element))
        }
    }
}
