import AppKit
import Foundation
import SwiftUI
import Testing
@testable import JustHighlightsUI

@Suite("TextEditor Content Height Observer", .serialized)
@MainActor
struct TextEditorContentHeightObserverTests {
    @Test("measureContentHeight reflects line count, trailing newline, wrapped CJK, and textContainerInset without mutation")
    func measureContentHeightReflectsLineCountTrailingNewlineCJKAndTextContainerInset() throws {
        // Test default TextKit 2 NSTextView as well as TextKit 1 fallback.
        for useTextKit2 in [true, false] {
            let (window, textView) = makeHostedTextView(
                width: 360,
                height: 160,
                style: .quoteLg,
                usingTextLayoutManager: useTextKit2
            )
            defer { window.close() }

            if useTextKit2 {
                #expect(textView.textLayoutManager != nil)
            } else {
                #expect(textView.textLayoutManager == nil)
                #expect(textView.layoutManager != nil)
            }

            setStyledText("Single line quote", on: textView, style: .quoteLg)
            let h1 = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)

            setStyledText("Line 1\nLine 2\nLine 3", on: textView, style: .quoteLg)
            let h3 = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)

            let eightLines = (1...8).map { "Line \($0)" }.joined(separator: "\n")
            setStyledText(eightLines, on: textView, style: .quoteLg)
            let h8 = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)

            #expect(h1 > 0, "Expected positive 1-line height (TK2=\(useTextKit2))")
            #expect(h1 < h3, "Expected 1-line (\(h1)) < 3-line (\(h3)) (TK2=\(useTextKit2))")
            #expect(h3 < h8, "Expected 3-line (\(h3)) < 8-line (\(h8)) (TK2=\(useTextKit2))")

            // Trailing newline MUST grow measured height by at least one line (> 10pt)
            setStyledText("Line 1\nLine 2\nLine 3\n", on: textView, style: .quoteLg)
            let h3TrailingNewline = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)
            #expect(
                h3TrailingNewline - h3 > 10,
                "Expected trailing newline to add > 10pt (h3=\(h3), h3Trailing=\(h3TrailingNewline), TK2=\(useTextKit2))"
            )

            // Verify no double-counting of trailing newline: 3 lines + trailing '\n' should be close to 4 full lines
            setStyledText("Line 1\nLine 2\nLine 3\nLine 4", on: textView, style: .quoteLg)
            let h4 = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)
            #expect(
                abs(h3TrailingNewline - h4) <= 12,
                "Expected trailing newline height (\(h3TrailingNewline)) to closely match 4-line height (\(h4)) without double-counting (TK2=\(useTextKit2))"
            )

            // textContainerInset.height = quoteLg.cjkTopOverflowInset increases height by >= inset * 2 - 1 without mutating inset
            let inset = SageTextStyle.quoteLg.cjkTopOverflowInset
            #expect(inset > 0)
            setStyledText("Line 1\nLine 2\nLine 3", on: textView, style: .quoteLg)
            let hBeforeInset = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)

            textView.textContainerInset = NSSize(width: 0, height: inset)
            let hWithInset = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)
            #expect(
                hWithInset - hBeforeInset >= inset * 2 - 1,
                "Expected inset \(inset) to increase height by >= \(inset * 2 - 1)pt (before=\(hBeforeInset), after=\(hWithInset), TK2=\(useTextKit2))"
            )
            #expect(
                textView.textContainerInset.height == inset,
                "measureContentHeight must not mutate textContainerInset (TK2=\(useTextKit2))"
            )

            // Wrapped CJK text exceeds 1-line CJK height
            textView.textContainerInset = .zero
            setStyledText("中文单行测试", on: textView, style: .quoteLg)
            let hSingleLineCJK = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)

            let wrappedCJK = String(
                repeating: "量留好回溯次数应对暴击或意外情况，确保多行中文在容器宽度内自动换行并被准确测量。",
                count: 3
            )
            setStyledText(wrappedCJK, on: textView, style: .quoteLg)
            let hWrappedCJK = SageTextEditorContentHeightHelper.measureContentHeight(of: textView)
            #expect(
                hWrappedCJK > hSingleLineCJK + 10,
                "Expected wrapped CJK height (\(hWrappedCJK)) > 1-line CJK height (\(hSingleLineCJK)) + 10pt (TK2=\(useTextKit2))"
            )
        }
    }

    @Test("observer isolates sibling TextEditors, leaves insets untouched, and tracks text and width changes")
    func observerIsolatesSiblingTextEditorsLeavesInsetsUntouchedAndTracksTextAndWidthChanges() async throws {
        let inset = SageTextStyle.quoteLg.cjkTopOverflowInset
        let model = SiblingEditorsModel(
            quoteText: "Single line quote A",
            noteText: "Single line note B"
        )

        let window = await makeHostedWindow(
            rootView: SiblingEditorsHostView(model: model, quoteVerticalInset: inset),
            size: NSSize(width: 640, height: 520)
        )
        defer { window.close() }

        let rootView = try #require(window.contentView)
        let textViews = descendants(of: rootView, matching: NSTextView.self)

        let quoteTextView = try #require(
            textViews.first(where: { $0.string.contains("Single line quote A") }),
            "Expected to locate quote NSTextView (found \(textViews.count) NSTextViews)"
        )
        let noteTextView = try #require(
            textViews.first(where: { $0.string.contains("Single line note B") }),
            "Expected to locate sibling note NSTextView"
        )
        #expect(quoteTextView !== noteTextView)

        let initialQuoteHeight = try #require(
            model.quoteHeight,
            "Expected observer to report initial quote height"
        )
        let initialNoteHeight = try #require(
            model.noteHeight,
            "Expected observer to report initial note height"
        )
        #expect(initialQuoteHeight > 0)
        #expect(initialNoteHeight > 0)

        // Verify inset isolation
        #expect(quoteTextView.textContainerInset.height == inset)
        #expect(noteTextView.textContainerInset.height == 0)

        // Grow Editor A from 1 line -> 10 lines; only A should grow, B unchanged within 0.5pt
        model.quoteText = (1...10).map { "Expanded quote line \($0)" }.joined(separator: "\n")
        await renderWindow(window, duration: 0.12)

        let grownQuoteHeight = try #require(model.quoteHeight)
        let noteHeightAfterGrow = try #require(model.noteHeight)
        #expect(
            grownQuoteHeight > initialQuoteHeight + 100,
            "Expected 10-line quote height (\(grownQuoteHeight)) to grow substantially over 1-line (\(initialQuoteHeight))"
        )
        #expect(
            abs(noteHeightAfterGrow - initialNoteHeight) <= 0.5,
            "Sibling Note height must remain unchanged (initial=\(initialNoteHeight), after=\(noteHeightAfterGrow))"
        )
        #expect(quoteTextView.textContainerInset.height == inset)
        #expect(noteTextView.textContainerInset.height == 0)

        // Shrink Editor A from 10 lines -> 1 line; should return within 2pt of initial 1-line height
        model.quoteText = "Single line quote A"
        await renderWindow(window, duration: 0.12)

        let shrunkQuoteHeight = try #require(model.quoteHeight)
        let noteHeightAfterShrink = try #require(model.noteHeight)
        #expect(
            abs(shrunkQuoteHeight - initialQuoteHeight) <= 2.0,
            "Expected shrunk quote height (\(shrunkQuoteHeight)) within 2pt of initial (\(initialQuoteHeight))"
        )
        #expect(
            abs(noteHeightAfterShrink - initialNoteHeight) <= 0.5,
            "Sibling Note height must remain unchanged after shrink (initial=\(initialNoteHeight), after=\(noteHeightAfterShrink))"
        )

        // Narrow window width (640pt -> 280pt) with a multi-word paragraph; A's height must increase by > 20pt
        model.quoteText = "A thoughtfully composed multi-word paragraph that fits comfortably across a wide inspector window but wraps into additional lines once the inspector narrows."
        await renderWindow(window, duration: 0.12)
        let heightAt640 = try #require(model.quoteHeight)

        window.setContentSize(NSSize(width: 280, height: 520))
        await renderWindow(window, duration: 0.14)
        let heightAt280 = try #require(model.quoteHeight)

        #expect(
            heightAt280 - heightAt640 > 20,
            "Expected narrowing width 640pt -> 280pt to increase wrapped height by > 20pt (at640=\(heightAt640), at280=\(heightAt280))"
        )
        #expect(quoteTextView.textContainerInset.height == inset)
        #expect(noteTextView.textContainerInset.height == 0)
    }

    @Test("observer re-reports identical height when resetID changes")
    func observerReReportsIdenticalHeightWhenResetIDChanges() async throws {
        let model = SingleEditorResetModel(
            resetID: UUID(),
            text: "Identical single-line highlight text"
        )

        let window = await makeHostedWindow(
            rootView: SingleEditorResetHostView(model: model),
            size: NSSize(width: 500, height: 320)
        )
        defer { window.close() }

        let initialHeight = try #require(
            model.lastReportedHeight,
            "Expected observer to report initial height"
        )
        let initialCallCount = model.callCount
        #expect(initialHeight > 0)
        #expect(initialCallCount >= 1)

        // Switch resetID while keeping text completely identical
        model.resetID = UUID()
        await renderWindow(window, duration: 0.12)

        let updatedHeight = try #require(model.lastReportedHeight)
        #expect(
            model.callCount > initialCallCount,
            "Expected resetID change to re-report height even when text is identical (before=\(initialCallCount), after=\(model.callCount))"
        )
        #expect(
            abs(updatedHeight - initialHeight) <= 0.5,
            "Expected re-reported height (\(updatedHeight)) to stay within 0.5pt of initial (\(initialHeight))"
        )
    }

    // MARK: - Test Helpers

    private func makeHostedTextView(
        width: CGFloat,
        height: CGFloat,
        style: SageTextStyle,
        usingTextLayoutManager: Bool
    ) -> (NSWindow, NSTextView) {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: width, height: height),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        scrollView.hasVerticalScroller = true

        let textView = NSTextView(usingTextLayoutManager: usingTextLayoutManager)
        textView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainerInset = .zero
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        textView.font = SageTypography.nsFont(for: style)

        scrollView.documentView = textView
        window.contentView = scrollView
        window.orderBack(nil)
        window.layoutIfNeeded()
        return (window, textView)
    }

    private func setStyledText(_ text: String, on textView: NSTextView, style: SageTextStyle) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = style.lineSpacing
        let attributes: [NSAttributedString.Key: Any] = [
            .font: SageTypography.nsFont(for: style),
            .paragraphStyle: paragraphStyle
        ]
        textView.defaultParagraphStyle = paragraphStyle
        textView.typingAttributes = attributes
        textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
        textView.layoutSubtreeIfNeeded()
    }

    private func makeHostedWindow<Content: View>(
        rootView: Content,
        size: NSSize
    ) async -> NSWindow {
        _ = NSApplication.shared
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sceneBridgingOptions = .all
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -20_000, y: -20_000), size: size),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = hostingController
        window.setContentSize(size)
        window.orderBack(nil)
        await renderWindow(window)
        return window
    }

    private func renderWindow(_ window: NSWindow, duration: TimeInterval = 0.08) async {
        let nanoseconds = UInt64(max(0.02, duration) * 1_000_000_000)
        window.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: nanoseconds)
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: nanoseconds)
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
}

@MainActor
private final class SiblingEditorsModel: ObservableObject {
    @Published var resetID = UUID()
    @Published var quoteText: String
    @Published var noteText: String
    var quoteHeight: CGFloat?
    var noteHeight: CGFloat?

    init(quoteText: String, noteText: String) {
        self.quoteText = quoteText
        self.noteText = noteText
    }
}

private struct SiblingEditorsHostView: View {
    @ObservedObject var model: SiblingEditorsModel
    let quoteVerticalInset: CGFloat

    var body: some View {
        VStack(spacing: 24) {
            TextEditor(text: $model.quoteText)
                .font(SageTypography.font(for: .quoteLg))
                .lineSpacing(SageTextStyle.quoteLg.lineSpacing)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity)
                .frame(height: 160)
                .sageTextEditorVerticalInset(quoteVerticalInset)
                .sageTextEditorContentHeightObserver(
                    resetID: model.resetID,
                    text: model.quoteText
                ) { height in
                    model.quoteHeight = height
                }

            TextEditor(text: $model.noteText)
                .font(SageTypography.font(for: .bodyMd))
                .lineSpacing(SageTextStyle.bodyMd.lineSpacing)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity)
                .frame(height: 160)
                .sageTextEditorContentHeightObserver(
                    resetID: model.resetID,
                    text: model.noteText
                ) { height in
                    model.noteHeight = height
                }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

@MainActor
private final class SingleEditorResetModel: ObservableObject {
    @Published var resetID: UUID
    @Published var text: String
    var lastReportedHeight: CGFloat?
    var callCount: Int = 0

    init(resetID: UUID, text: String) {
        self.resetID = resetID
        self.text = text
    }
}

private struct SingleEditorResetHostView: View {
    @ObservedObject var model: SingleEditorResetModel

    var body: some View {
        TextEditor(text: $model.text)
            .font(SageTypography.font(for: .quoteLg))
            .lineSpacing(SageTextStyle.quoteLg.lineSpacing)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity)
            .frame(height: 160)
            .sageTextEditorContentHeightObserver(
                resetID: model.resetID,
                text: model.text
            ) { height in
                model.lastReportedHeight = height
                model.callCount += 1
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
