import AppKit
import Foundation
import SwiftUI
import Testing
@testable import CaptureCoordinator
@testable import CaptureEngine
@testable import CoreModel
@testable import QuietslipUI
@testable import Storage

@Suite("HighlightList Row Height Updates", .serialized)
@MainActor
struct HighlightListRowHeightTests {
    @Test("Prepending a captured highlight renders full card height and prevents vertical overlap")
    func prependingCapturedHighlightUpdatesCardHeightWithoutOverlap() async throws {
        let (appState, source, initialHighlightID, cleanup) = try makeAppStateWithInitialHighlight()
        defer { cleanup() }

        let cardFramesBox = CardFramesBox()
        let window = await makeOffscreenWindow(
            rootView: MainWindowView(appState: appState)
                .environment(\.reportHighlightListCardFrames, true)
                .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                    cardFramesBox.frames = frames
                },
            size: NSSize(width: 1080, height: 700)
        )
        defer { window.close() }

        let middlePane = try #require(locateMiddlePaneView(in: window))
        #expect(descendants(of: middlePane, matching: NSTableView.self).isEmpty)
        let initialFrame = try #require(
            cardFramesBox.frames[initialHighlightID],
            "Expected initial highlight card frame to be reported"
        )
        #expect(initialFrame.height > 60)

        let prepended = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: "Newly captured highlight should receive its full measured card height.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "",
            tagNames: []
        )
        appState.refreshLibraryState()
        await settleLayout(in: window)

        let card0Frame = try #require(
            cardFramesBox.frames[prepended.id],
            "Expected newly prepended card 0 frame to be reported"
        )
        let card1Frame = try #require(
            cardFramesBox.frames[initialHighlightID],
            "Expected shifted card 1 frame to be reported"
        )

        #expect(
            card0Frame.height > 60,
            "Card 0 height (\(card0Frame.height)pt) should render full card content"
        )
        #expect(
            card1Frame.height > 60,
            "Card 1 height (\(card1Frame.height)pt) should render full card content"
        )
        #expect(
            card1Frame.minY >= card0Frame.maxY + 11.5,
            "Card 1 minY (\(card1Frame.minY)pt) must sit cleanly below card 0 maxY (\(card0Frame.maxY)pt) with 12pt spacing"
        )
    }

    @Test("Subsequent multi-line highlight prepend measures all 3 cards without overlap and preserves selection")
    func subsequentMultilinePrependMeasuresAllCardsAndPreservesSelection() async throws {
        let (appState, source, initialHighlightID, cleanup) = try makeAppStateWithInitialHighlight()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        let cardFramesBox = CardFramesBox()
        let window = await makeOffscreenWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.reportHighlightListCardFrames, true)
            .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                cardFramesBox.frames = frames
            },
            size: NSSize(width: 1080, height: 700)
        )
        defer { window.close() }

        session.vm.selectedHighlightIDs = [initialHighlightID]
        await settleLayout(in: window)

        let middlePane = try #require(locateMiddlePaneView(in: window))
        #expect(descendants(of: middlePane, matching: NSTableView.self).isEmpty)
        #expect(session.vm.highlights.count == 1)

        // First prepend: concise single-line quote.
        let secondSaved = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: "Second highlight captured cleanly.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "",
            tagNames: []
        )
        appState.refreshLibraryState()
        await settleLayout(in: window)

        // Second prepend: taller multi-line quote with note and tags.
        let thirdSaved = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: """
                Third highlight spans multiple lines to verify that dynamic SwiftUI card sizing lays out \
                every card with its full intrinsic height even when prepended on top of existing cards \
                with varying heights inside HSplitView.
                """,
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_200)
            ),
            note: "Multi-line regression check with annotation",
            tagNames: ["regression", "layout"]
        )
        appState.refreshLibraryState()
        await settleLayout(in: window)

        #expect(session.vm.highlights.count == 3)
        #expect(
            session.vm.selectedHighlightIDs == [initialHighlightID],
            "Prepending captured highlights must preserve the user's existing selection"
        )

        let card0 = try #require(cardFramesBox.frames[thirdSaved.id], "Expected multi-line card 0 frame")
        let card1 = try #require(cardFramesBox.frames[secondSaved.id], "Expected single-line card 1 frame")
        let card2 = try #require(cardFramesBox.frames[initialHighlightID], "Expected initial card 2 frame")

        #expect(
            card0.height > card1.height,
            "Multi-line card 0 (\(card0.height)pt) should be taller than single-line card 1 (\(card1.height)pt)"
        )
        #expect(
            card1.minY >= card0.maxY + 11.5,
            "Card 1 minY (\(card1.minY)pt) must not overlap card 0 maxY (\(card0.maxY)pt)"
        )
        #expect(
            card2.minY >= card1.maxY + 11.5,
            "Card 2 minY (\(card2.minY)pt) must not overlap card 1 maxY (\(card1.maxY)pt)"
        )
    }

    @Test("Empty-to-non-empty transition lays out inserted card with full height and no NSTableView")
    func emptyToNonEmptyTransitionLaysOutInsertedCardCleanly() async throws {
        let (appState, source, cleanup) = try makeEmptyAppState()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        let cardFramesBox = CardFramesBox()
        let window = await makeOffscreenWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.reportHighlightListCardFrames, true)
            .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                cardFramesBox.frames = frames
            },
            size: NSSize(width: 1080, height: 700)
        )
        defer { window.close() }

        #expect(session.vm.highlights.isEmpty)
        #expect(cardFramesBox.frames.isEmpty)

        let saved = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: "First highlight transitioning the middle pane from empty state to ScrollView.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_500)
            ),
            note: "Inserted into empty library",
            tagNames: ["first"]
        )
        appState.refreshLibraryState()
        await settleLayout(in: window)

        let middlePane = try #require(locateMiddlePaneView(in: window))
        #expect(descendants(of: middlePane, matching: NSTableView.self).isEmpty)

        let cardFrame = try #require(
            cardFramesBox.frames[saved.id],
            "Expected card frame after empty-to-non-empty transition"
        )
        #expect(cardFrame.width > 120)
        #expect(cardFrame.height > 80)
    }

    @Test("Default production environment emits zero HighlightListCardFramesKey updates")
    func defaultEnvironmentSkipsCardFramePreferenceReporting() async throws {
        let (appState, _, _, cleanup) = try makeAppStateWithInitialHighlight()
        defer { cleanup() }

        let cardFramesBox = CardFramesBox()
        let window = await makeOffscreenWindow(
            rootView: MainWindowView(appState: appState)
                .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                    cardFramesBox.frames = frames
                },
            size: NSSize(width: 1080, height: 700)
        )
        defer { window.close() }

        #expect(
            cardFramesBox.frames.isEmpty,
            "Production default environment (reportHighlightListCardFrames == false) must not emit card frame preference updates"
        )
    }

    // MARK: - Window & View Hierarchy Helpers

    @MainActor
    private final class CardFramesBox {
        var frames: [UUID: CGRect] = [:]
    }

    private func makeOffscreenWindow<Content: View>(
        rootView: Content,
        size: NSSize
    ) async -> NSWindow {
        _ = NSApplication.shared
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sceneBridgingOptions = .all
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = hostingController
        window.setContentSize(size)
        window.orderBack(nil)
        await settleLayout(in: window)
        return window
    }

    private func settleLayout(in window: NSWindow) async {
        for _ in 0..<3 {
            window.layoutIfNeeded()
            try? await Task.sleep(for: .milliseconds(80))
        }
        window.layoutIfNeeded()
    }

    private func locateMiddlePaneView(in window: NSWindow) -> NSView? {
        guard let rootView = window.contentView else { return nil }
        let splitViews = descendants(of: rootView, matching: NSSplitView.self)
        guard let masterDetailSplitView = splitViews.last(where: { $0.arrangedSubviews.count >= 2 }) else {
            return nil
        }
        return masterDetailSplitView.arrangedSubviews[0]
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

    private func makeEmptyAppState() throws -> (AppState, CapturedSource, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "SwiftUI List Row Height Test",
            url: "https://example.com/list-row-height",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/list-row-height"
        )

        let suiteName = "quietslip.tests.rowheight.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        let stubAX = RowHeightStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: RowHeightStubFrontmostAppProvider(),
            textExtractor: RowHeightStubTextExtractor(),
            sourceResolver: RowHeightStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/row-height-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: RowHeightStubHotkeyService()
        )
        return (appState, source, { defaults.removePersistentDomain(forName: suiteName) })
    }

    private func makeAppStateWithInitialHighlight() throws -> (AppState, CapturedSource, UUID, () -> Void) {
        let (appState, source, cleanup) = try makeEmptyAppState()
        let saved = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: "Initial highlight already displayed in the middle column.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "",
            tagNames: []
        )
        appState.refreshLibraryState()
        return (appState, source, saved.id, cleanup)
    }
}

private struct RowHeightStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct RowHeightStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct RowHeightStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct RowHeightStubSourceResolver: SourceResolving, Sendable {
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

private struct RowHeightStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
