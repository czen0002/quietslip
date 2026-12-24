import AppKit
import AppLocalization
import Foundation
import SwiftUI
import Testing
@testable import CaptureCoordinator
@testable import CaptureEngine
@testable import CoreModel
@testable import JustHighlightsUI
@testable import Storage

@Suite("MainWindow Titlebar Drag & Double-Click Zoom", .serialized)
@MainActor
struct MainWindowTitlebarInteractionTests {
    // MARK: - WindowTitlebarActionResolver

    @Test("WindowTitlebarActionResolver maps AppleActionOnDoubleClick preferences case- and whitespace-insensitively")
    func actionResolverMapsSystemPreferences() {
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "Maximize") == .zoom)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "Fill") == .zoom)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "Minimize") == .minimize)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "None") == .none)

        // Case and whitespace variants
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "  maximize \n") == .zoom)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "\tFILL ") == .zoom)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "  minimize\t") == .minimize)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "MINIMIZE") == .minimize)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: " none ") == .none)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "NoNe") == .none)

        // Nil, empty, or unrecognized values default to .zoom
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: nil) == .zoom)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "") == .zoom)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "   ") == .zoom)
        #expect(WindowTitlebarActionResolver.resolveDoubleClickAction(preference: "UnknownAction") == .zoom)
    }

    // MARK: - WindowTitlebarInteractionNSView Unit Behavior

    @Test("WindowTitlebarInteractionNSView disables mouseDownCanMoveWindow and accepts first mouse")
    func interactionViewConfiguration() {
        let view = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 0, width: 400, height: 56))
        #expect(view.mouseDownCanMoveWindow == false)
        #expect(view.acceptsFirstMouse(for: nil) == true)
    }

    @Test("Single click plus drag initiates native window drag with original mouseDown event once")
    func singleClickPlusDragInitiatesDragWithOriginalMouseDownEvent() throws {
        let window = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable]
        )
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var draggedEvents: [(NSWindow, NSEvent)] = []
        interactionView.performDragHandler = { targetWindow, event in
            draggedEvents.append((targetWindow, event))
        }
        window.contentView?.addSubview(interactionView)

        let downEvent = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 1,
            window: window
        )
        let dragEvent1 = try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: 214, y: 374),
            clickCount: 1,
            window: window
        )
        let dragEvent2 = try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: 230, y: 376),
            clickCount: 1,
            window: window
        )
        let upEvent = try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: 230, y: 376),
            clickCount: 1,
            window: window
        )

        interactionView.mouseDown(with: downEvent)
        #expect(draggedEvents.isEmpty)

        interactionView.mouseDragged(with: dragEvent1)
        #expect(draggedEvents.count == 1)
        #expect(draggedEvents[0].0 === window)
        #expect(draggedEvents[0].1 === downEvent)

        // Subsequent drag events without a new mouseDown must not re-initiate drag
        interactionView.mouseDragged(with: dragEvent2)
        #expect(draggedEvents.count == 1)

        interactionView.mouseUp(with: upEvent)
        #expect(window.zoomCallCount == 0)
        #expect(window.miniaturizeCallCount == 0)
    }

    @Test("Single click without drag does not initiate drag, zoom, or minimize")
    func singleClickWithoutDragIsNoOp() throws {
        let window = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable]
        )
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var dragCount = 0
        interactionView.performDragHandler = { _, _ in dragCount += 1 }
        window.contentView?.addSubview(interactionView)

        let downEvent = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 1,
            window: window
        )
        let upEvent = try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 1,
            window: window
        )

        interactionView.mouseDown(with: downEvent)
        interactionView.mouseUp(with: upEvent)

        #expect(dragCount == 0)
        #expect(window.zoomCallCount == 0)
        #expect(window.miniaturizeCallCount == 0)
    }

    @Test("Control-modified clicks and fullscreen windows never drag or zoom")
    func controlClickAndFullscreenAreIgnored() throws {
        let window = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable]
        )
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var dragCount = 0
        interactionView.performDragHandler = { _, _ in dragCount += 1 }
        interactionView.doubleClickPreferenceProvider = { "Maximize" }
        window.contentView?.addSubview(interactionView)

        // Control + drag
        let ctrlDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 1,
            modifierFlags: .control,
            window: window
        )
        let ctrlDrag = try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: 220, y: 372),
            clickCount: 1,
            modifierFlags: .control,
            window: window
        )
        interactionView.mouseDown(with: ctrlDown)
        interactionView.mouseDragged(with: ctrlDrag)
        #expect(dragCount == 0)

        // Control + double-click
        let ctrlDoubleUp = try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 2,
            modifierFlags: .control,
            window: window
        )
        interactionView.mouseUp(with: ctrlDoubleUp)
        #expect(window.zoomCallCount == 0)

        // Fullscreen window ignores both drag and double-click
        let fullScreenWindow = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            overrideStyleMask: [.titled, .closable, .miniaturizable, .resizable, .fullScreen]
        )
        defer { fullScreenWindow.close() }

        let fsView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var fsDragCount = 0
        fsView.performDragHandler = { _, _ in fsDragCount += 1 }
        fsView.doubleClickPreferenceProvider = { "Maximize" }
        fullScreenWindow.contentView?.addSubview(fsView)

        let fsDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 1,
            window: fullScreenWindow
        )
        let fsDrag = try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: 220, y: 372),
            clickCount: 1,
            window: fullScreenWindow
        )
        let fsDoubleUp = try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 2,
            window: fullScreenWindow
        )

        fsView.mouseDown(with: fsDown)
        fsView.mouseDragged(with: fsDrag)
        fsView.mouseUp(with: fsDoubleUp)

        #expect(fsDragCount == 0)
        #expect(fullScreenWindow.zoomCallCount == 0)
        #expect(fullScreenWindow.miniaturizeCallCount == 0)
    }

    @Test("Double-click respects Maximize, Minimize, None, style masks, and ignores mouseUp outside bounds")
    func doubleClickRespectsPreferencesStyleMasksAndBounds() throws {
        let window = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable]
        )
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var dragCount = 0
        interactionView.performDragHandler = { _, _ in dragCount += 1 }
        window.contentView?.addSubview(interactionView)

        // 1. clickCount == 2 mouseDown clears pendingDragEvent so dragging does not start drag
        interactionView.doubleClickPreferenceProvider = { "Maximize" }
        let down1 = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 1,
            timestamp: 100.0,
            window: window
        )
        let up1 = try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 1,
            timestamp: 100.04,
            window: window
        )
        let down2 = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 200, y: 372),
            clickCount: 2,
            timestamp: 100.12,
            window: window
        )
        let dragAfter2 = try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: 215, y: 372),
            clickCount: 2,
            timestamp: 100.15,
            window: window
        )
        interactionView.mouseDown(with: down1)
        interactionView.mouseUp(with: up1)
        interactionView.mouseDown(with: down2)
        interactionView.mouseDragged(with: dragAfter2)
        #expect(dragCount == 0)

        // 2. mouseUp outside bounds does NOT trigger zoom
        let outsideUp = try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: 200, y: 100),
            clickCount: 2,
            timestamp: 100.18,
            window: window
        )
        interactionView.mouseUp(with: outsideUp)
        #expect(window.zoomCallCount == 0)

        // 3. Maximize triggers performZoom on full down(1)->up(1)->down(2)->up(2) sequence
        try performDoubleClick(
            on: interactionView,
            at: NSPoint(x: 200, y: 372),
            in: window,
            baseTimestamp: 110.0
        )
        #expect(window.zoomCallCount == 1)
        #expect(window.miniaturizeCallCount == 0)

        // 4. Minimize triggers performMiniaturize
        interactionView.doubleClickPreferenceProvider = { "Minimize" }
        try performDoubleClick(
            on: interactionView,
            at: NSPoint(x: 200, y: 372),
            in: window,
            baseTimestamp: 120.0
        )
        #expect(window.zoomCallCount == 1)
        #expect(window.miniaturizeCallCount == 1)

        // 5. None is a no-op
        interactionView.doubleClickPreferenceProvider = { "None" }
        try performDoubleClick(
            on: interactionView,
            at: NSPoint(x: 200, y: 372),
            in: window,
            baseTimestamp: 130.0
        )
        #expect(window.zoomCallCount == 1)
        #expect(window.miniaturizeCallCount == 1)

        // 6. Non-resizable window does not call performZoom; non-miniaturizable window does not call performMiniaturize
        let fixedWindow = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable]
        )
        defer { fixedWindow.close() }
        let fixedView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        fixedWindow.contentView?.addSubview(fixedView)

        fixedView.doubleClickPreferenceProvider = { "Maximize" }
        try performDoubleClick(
            on: fixedView,
            at: NSPoint(x: 200, y: 372),
            in: fixedWindow,
            baseTimestamp: 140.0
        )
        fixedView.doubleClickPreferenceProvider = { "Minimize" }
        try performDoubleClick(
            on: fixedView,
            at: NSPoint(x: 200, y: 372),
            in: fixedWindow,
            baseTimestamp: 150.0
        )
        #expect(fixedWindow.zoomCallCount == 0)
        #expect(fixedWindow.miniaturizeCallCount == 0)
    }

    @Test("Double-click requires same-view click-1 to click-2 within interval, unarmed by Control, drag, or window detachment")
    func doubleClickRequiresSameViewClick1ToClick2Sequence() throws {
        let window = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable]
        )
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var dragCount = 0
        interactionView.performDragHandler = { _, _ in dragCount += 1 }
        interactionView.doubleClickPreferenceProvider = { "Maximize" }
        window.contentView?.addSubview(interactionView)

        let point = NSPoint(x: 200, y: 372)

        // 1. Stray clickCount == 2 without prior click-1 on same view (disappearing control) must NOT zoom
        let strayDown2 = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 200.10,
            window: window
        )
        let strayUp2 = try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 200.14,
            window: window
        )
        interactionView.mouseDown(with: strayDown2)
        interactionView.mouseUp(with: strayUp2)
        #expect(window.zoomCallCount == 0)

        // 2. click-1 followed by click-2 after doubleClickInterval expires must NOT zoom
        let expiredOffset = interactionView.doubleClickIntervalProvider() + 0.25
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 210.0,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 210.04,
            window: window
        ))
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 210.0 + expiredOffset,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 210.0 + expiredOffset + 0.04,
            window: window
        ))
        #expect(window.zoomCallCount == 0)

        // 3. Control held on mouseDown(2) and released before mouseUp(2) must NOT zoom
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 220.0,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 220.04,
            window: window
        ))
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 2,
            modifierFlags: .control,
            timestamp: 220.10,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 2,
            modifierFlags: [],
            timestamp: 220.14,
            window: window
        ))
        #expect(window.zoomCallCount == 0)

        // 4. Dragging (>= 2.5pt) on click-1 disarms click-2 from zooming
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 230.0,
            window: window
        ))
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: point.x + 12, y: point.y),
            clickCount: 1,
            timestamp: 230.03,
            window: window
        ))
        #expect(dragCount == 1)
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: point.x + 12, y: point.y),
            clickCount: 1,
            timestamp: 230.06,
            window: window
        ))
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 230.12,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 230.16,
            window: window
        ))
        #expect(window.zoomCallCount == 0)

        // 5. viewWillMove(toWindow: nil) clears both armed double-click and pending drag state
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 240.0,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 240.04,
            window: window
        ))
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 240.10,
            window: window
        ))
        // Detach and reattach before mouseUp(2)
        interactionView.removeFromSuperview()
        window.contentView?.addSubview(interactionView)
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 240.14,
            window: window
        ))
        #expect(window.zoomCallCount == 0)

        // Detach clears pending drag state as well
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 250.0,
            window: window
        ))
        interactionView.removeFromSuperview()
        window.contentView?.addSubview(interactionView)
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: point.x + 15, y: point.y),
            clickCount: 1,
            timestamp: 250.05,
            window: window
        ))
        #expect(dragCount == 1)
    }

    @Test("Attached modal sheet blocks double-click zoom and minimize while still allowing movable window drag")
    func attachedModalSheetBlocksDoubleClickButAllowsDrag() throws {
        let modalSheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        modalSheet.isReleasedWhenClosed = false
        defer { modalSheet.close() }

        let window = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            stubbedAttachedSheet: modalSheet
        )
        defer {
            window.stubbedAttachedSheet = nil
            window.close()
        }

        let interactionView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var dragCount = 0
        interactionView.performDragHandler = { _, _ in dragCount += 1 }
        window.contentView?.addSubview(interactionView)

        let point = NSPoint(x: 200, y: 372)
        interactionView.doubleClickPreferenceProvider = { "Maximize" }
        try performDoubleClick(on: interactionView, at: point, in: window, baseTimestamp: 300.0)
        interactionView.doubleClickPreferenceProvider = { "Minimize" }
        try performDoubleClick(on: interactionView, at: point, in: window, baseTimestamp: 310.0)
        #expect(window.zoomCallCount == 0)
        #expect(window.miniaturizeCallCount == 0)

        // Dragging remains permitted while a sheet is attached
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 320.0,
            window: window
        ))
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: point.x + 10, y: point.y),
            clickCount: 1,
            timestamp: 320.05,
            window: window
        ))
        #expect(dragCount == 1)
    }

    @Test("Drag hysteresis ignores sub-2.5pt micro-jitter while preserving double-click and drags at >= 2.5pt")
    func dragHysteresisAndNonMovableWindowGuard() throws {
        let window = SpyTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 640, height: 400),
            styleMask: [.titled, .closable, .miniaturizable, .resizable]
        )
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(frame: NSRect(x: 0, y: 344, width: 640, height: 56))
        var draggedEvents: [NSEvent] = []
        interactionView.performDragHandler = { _, event in draggedEvents.append(event) }
        interactionView.doubleClickPreferenceProvider = { "Maximize" }
        window.contentView?.addSubview(interactionView)

        let start = NSPoint(x: 200, y: 372)

        // 1. Sub-2.5pt micro-jitter (hypot(1.5, 1.5) ≈ 2.12pt) does NOT trigger drag and still allows click-2 zoom
        let jitterDown1 = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: start,
            clickCount: 1,
            timestamp: 400.0,
            window: window
        )
        interactionView.mouseDown(with: jitterDown1)
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: start.x + 1.5, y: start.y + 1.5),
            clickCount: 1,
            timestamp: 400.02,
            window: window
        ))
        #expect(draggedEvents.isEmpty)
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: start.x + 1.5, y: start.y + 1.5),
            clickCount: 1,
            timestamp: 400.04,
            window: window
        ))
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: start,
            clickCount: 2,
            timestamp: 400.12,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: start,
            clickCount: 2,
            timestamp: 400.16,
            window: window
        ))
        #expect(draggedEvents.isEmpty)
        #expect(window.zoomCallCount == 1)

        // 2. Movement below 2.5pt followed by movement >= 2.5pt (hypot(2.0, 2.0) ≈ 2.83pt) starts drag with original mouseDown
        let dragDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: start,
            clickCount: 1,
            timestamp: 410.0,
            window: window
        )
        interactionView.mouseDown(with: dragDown)
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: start.x + 1.0, y: start.y + 1.0),
            clickCount: 1,
            timestamp: 410.02,
            window: window
        ))
        #expect(draggedEvents.isEmpty)
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: start.x + 2.0, y: start.y + 2.0),
            clickCount: 1,
            timestamp: 410.04,
            window: window
        ))
        #expect(draggedEvents.count == 1)
        #expect(draggedEvents[0] === dragDown)

        // 3. Non-movable window (isMovable == false) must not start drag even past threshold
        window.isMovable = false
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: start,
            clickCount: 1,
            timestamp: 420.0,
            window: window
        ))
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: start.x + 20, y: start.y),
            clickCount: 1,
            timestamp: 420.04,
            window: window
        ))
        #expect(draggedEvents.count == 1)
    }

    @Test("Double-clicking WindowTitlebarInteractionNSView toggles real hosted NSWindow zoom state and frame")
    func doubleClickTogglesRealHostedWindowZoom() throws {
        _ = NSApplication.shared

        let initialRect = NSRect(x: 120, y: 140, width: 720, height: 480)
        let window = NSWindow(
            contentRect: initialRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(
            frame: NSRect(x: 0, y: initialRect.height - 56, width: initialRect.width, height: 56)
        )
        interactionView.autoresizingMask = [.width, .minYMargin]
        interactionView.doubleClickPreferenceProvider = { "Maximize" }
        window.contentView?.addSubview(interactionView)
        window.orderBack(nil)
        relayout(window)

        let originalFrame = window.frame
        #expect(window.isZoomed == false)

        let doubleClickPoint = NSPoint(x: interactionView.frame.midX, y: interactionView.frame.midY)
        try performDoubleClick(on: interactionView, at: doubleClickPoint, in: window, baseTimestamp: 500.0)
        relayout(window)

        let zoomedFrame = window.frame
        #expect(window.isZoomed == true)
        #expect(zoomedFrame != originalFrame)

        // Second double-click restores original frame and isZoomed == false
        let restoredClickPoint = NSPoint(x: interactionView.frame.midX, y: interactionView.frame.midY)
        try performDoubleClick(on: interactionView, at: restoredClickPoint, in: window, baseTimestamp: 510.0)
        relayout(window)

        #expect(window.isZoomed == false)
        #expect(abs(window.frame.width - originalFrame.width) <= 2)
        #expect(abs(window.frame.height - originalFrame.height) <= 2)
    }

    // MARK: - Hosted MainWindowContentView AppKit Hit-Testing

    @Test("Hosted MainWindowContentView hit-tests topbar drag/zoom surface across expanded, filtered, collapsed, and sidebar chrome states without stealing interactive controls")
    func hostedMainWindowHitTestingCoversAllTopbarStatesAndPreservesControls() throws {
        let (appState, sourceA, tagA, cleanup) = try makeFixture()
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.isSidebarCollapsed = false
        session.vm.filter = .all

        let frameBox = TopbarChipFrameBox()
        let windowSize = NSSize(width: 1240, height: 780)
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
            size: windowSize
        )
        defer { window.close() }

        let contentView = try #require(window.contentView)
        let themeFrame = try #require(contentView.superview)

        // Helper: hit-test via NSThemeFrame (window.contentView.superview) end-to-end through NSTitlebarContainerView
        func hitWindowTopDown(x: CGFloat, yFromTop: CGFloat) -> NSView? {
            let windowPoint = NSPoint(x: x, y: window.frame.height - yFromTop)
            return themeFrame.hitTest(windowPoint)
        }

        func assertTitlebarHit(x: CGFloat, yFromTop: CGFloat, _ message: String) {
            let hit = hitWindowTopDown(x: x, yFromTop: yFromTop)
            let isTitlebarHit = hit is WindowTitlebarInteractionNSView
            let hitType = hit.map { String(describing: type(of: $0)) } ?? "nil"
            #expect(isTitlebarHit, "\(message) (got \(hitType))")
        }

        func assertControlNotStolen(x: CGFloat, yFromTop: CGFloat, _ message: String) {
            let hit = hitWindowTopDown(x: x, yFromTop: yFromTop)
            let isTitlebarHit = hit is WindowTitlebarInteractionNSView
            #expect(!isTitlebarHit, "\(message)")
        }

        // --- State 1: Expanded sidebar + .all ---
        relayout(window)

        // Topbar empty space at both y = top+14 (native strip) and y = top+44 (formerly dead lower strip)
        assertTitlebarHit(x: 620, yFromTop: 14, "Expanded .all topbar empty space at top+14 must hit WindowTitlebarInteractionNSView")
        assertTitlebarHit(x: 620, yFromTop: 44, "Expanded .all topbar empty space at top+44 must hit WindowTitlebarInteractionNSView")

        // Non-interactive activeFilterStatusPill (starts around x = 256 + 1 + 20 = 277) must pass through
        assertTitlebarHit(x: 315, yFromTop: 28, "Non-interactive activeFilterStatusPill must pass hits through to WindowTitlebarInteractionNSView")

        // Sidebar top header: topWindowChromeRow empty space (x = 150) and brandIdentityRow (x = 80..150)
        assertTitlebarHit(x: 150, yFromTop: 14, "Sidebar topWindowChromeRow at top+14 must hit WindowTitlebarInteractionNSView")
        assertTitlebarHit(x: 150, yFromTop: 44, "Sidebar header at top+44 must hit WindowTitlebarInteractionNSView")
        assertTitlebarHit(x: 90, yFromTop: 62, "Sidebar brandIdentityRow must pass hits through to WindowTitlebarInteractionNSView")

        // Interactive controls MUST NOT be stolen by WindowTitlebarInteractionNSView:
        // 1. Traffic lights
        let closeButton = try #require(window.standardWindowButton(.closeButton))
        let closeCenterInWindow = closeButton.convert(
            NSPoint(x: closeButton.bounds.midX, y: closeButton.bounds.midY),
            to: nil
        )
        let closeHit = themeFrame.hitTest(closeCenterInWindow)
        let closeIsSafe = closeHit === closeButton || !(closeHit is WindowTitlebarInteractionNSView)
        #expect(closeIsSafe, "Close traffic light button must not be stolen by WindowTitlebarInteractionNSView")

        // 2. Topbar Search field NSTextField
        let topbarSearchField = try #require(
            locateTopbarSearchField(in: window),
            "Expected topbar Search NSTextField in MainWindowContentView"
        )
        let searchRectInWindow = topbarSearchField.convert(topbarSearchField.bounds, to: nil)
        let searchCenterHit = contentView.hitTest(
            themeFrame.convert(NSPoint(x: searchRectInWindow.midX, y: searchRectInWindow.midY), from: nil)
        )
        let searchIsTitlebar = searchCenterHit is WindowTitlebarInteractionNSView
        #expect(!searchIsTitlebar, "Topbar Search NSTextField must not be stolen by WindowTitlebarInteractionNSView")

        // 3. Expanded sidebar toggle button (center at x = 256 - 16 - 16 = 224, yFromTop = 12 + 16 = 28)
        assertControlNotStolen(x: 224, yFromTop: 28, "Expanded sidebar toggle button must not be stolen by WindowTitlebarInteractionNSView")

        // 4. Trailing Board & Export buttons (to the right of topbarSearchField)
        assertControlNotStolen(x: windowSize.width - 52, yFromTop: 28, "Export button must not be stolen by WindowTitlebarInteractionNSView")
        let boardCenterX = searchRectInWindow.maxX + 52
        assertControlNotStolen(x: boardCenterX, yFromTop: 28, "Board button must not be stolen by WindowTitlebarInteractionNSView")

        // --- State 2: Expanded sidebar + active filter (1 source chip) ---
        session.vm.filter = .source(sourceA)
        session.vm.reload()
        relayout(window)

        assertTitlebarHit(x: 620, yFromTop: 14, "Expanded active-filter empty space right of chip at top+14 must hit WindowTitlebarInteractionNSView")
        assertTitlebarHit(x: 620, yFromTop: 44, "Expanded active-filter empty space right of chip at top+44 must hit WindowTitlebarInteractionNSView")

        // Active filter chip itself (starts at x = 256 + 1 + 20 = 277) must remain interactive
        assertControlNotStolen(x: 315, yFromTop: 28, "Expanded active filter chip must remain interactive")

        // Expand to 3 chips, then shrink back to 1 tag chip -> empty space must re-open cleanly
        session.vm.filter = HighlightFilter(annotationScope: .annotated, sourceIDs: [sourceA], tagIDs: [tagA])
        session.vm.reload()
        relayout(window)

        session.vm.filter = .tag(tagA)
        session.vm.reload()
        relayout(window)
        assertTitlebarHit(x: 620, yFromTop: 14, "Expanded active-tag empty space right of chip at top+14 must hit WindowTitlebarInteractionNSView after shrinking from 3 chips")
        assertTitlebarHit(x: 620, yFromTop: 44, "Expanded active-tag empty space right of chip at top+44 must hit WindowTitlebarInteractionNSView after shrinking from 3 chips")

        // --- State 3: Collapsed sidebar at 1240pt ---
        session.vm.filter = .all
        session.vm.isSidebarCollapsed = true
        session.vm.reload()
        relayout(window)

        let tagsChipFrame = try #require(
            frameBox.frames[.tags],
            "Expected .tags chip frame via CollapsedTopbarChipFramesKey"
        )
        let collapsedSearchField = try #require(
            locateTopbarSearchField(in: window),
            "Expected topbar Search NSTextField in collapsed mode"
        )
        let collapsedSearchMinX = collapsedSearchField.convert(collapsedSearchField.bounds, to: nil).minX
        #expect(
            collapsedSearchMinX - tagsChipFrame.maxX > 60,
            "Expected > 60pt empty topbar gap between Tags chip (maxX=\(tagsChipFrame.maxX)) and Search (minX=\(collapsedSearchMinX))"
        )

        let collapsedEmptyX = (tagsChipFrame.maxX + collapsedSearchMinX) / 2
        assertTitlebarHit(x: collapsedEmptyX, yFromTop: 14, "Collapsed topbar empty space right of Tags chip at top+14 must hit WindowTitlebarInteractionNSView")
        assertTitlebarHit(x: collapsedEmptyX, yFromTop: 44, "Collapsed topbar empty space right of Tags chip at top+44 must hit WindowTitlebarInteractionNSView")

        // Collapsed sidebar toggle button (leading 76pt, 32pt circle -> center x = 92, yFromTop = 28) must remain interactive
        assertControlNotStolen(x: 92, yFromTop: 28, "Collapsed sidebar toggle button must not be stolen by WindowTitlebarInteractionNSView")

        // Collapsed Tags chip itself must remain interactive (not stolen by WindowTitlebarInteractionNSView)
        assertControlNotStolen(x: tagsChipFrame.midX, yFromTop: 28, "Collapsed Tags chip must remain interactive and not be stolen by WindowTitlebarInteractionNSView")

        // End-to-end: double-clicking the hit-tested titlebar view in MainWindowContentView zooms and restores the window
        let hitTitlebar = try #require(
            hitWindowTopDown(x: collapsedEmptyX, yFromTop: 44) as? WindowTitlebarInteractionNSView
        )
        hitTitlebar.doubleClickPreferenceProvider = { "Maximize" }
        let unzoomedFrame = window.frame
        #expect(window.isZoomed == false)

        let zoomPoint = NSPoint(x: collapsedEmptyX, y: window.frame.height - 44)
        try performDoubleClick(on: hitTitlebar, at: zoomPoint, in: window, baseTimestamp: 600.0)
        relayout(window)
        #expect(window.isZoomed == true)
        #expect(window.frame != unzoomedFrame)

        let restorePoint = NSPoint(x: collapsedEmptyX, y: window.frame.height - 44)
        try performDoubleClick(on: hitTitlebar, at: restorePoint, in: window, baseTimestamp: 610.0)
        relayout(window)
        #expect(window.isZoomed == false)
    }

    @Test("Collapsed topbar chips scroll cleanly on overflow at minimum width without widening window and shrink back when unselected")
    func collapsedTopbarScrollsOnOverflowAndShrinksBackWhenUnselected() throws {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let longSource = CapturedSource(
            kind: .pdf,
            title: "An Exceptionally Long Archival Monograph Title That Forces Topbar Overflow At Minimum Width",
            url: nil,
            filePath: "/books/long-overflow.pdf",
            appName: "Preview",
            appBundleID: "com.apple.Preview",
            canonicalKey: "file:/books/long-overflow.pdf"
        )
        let saved = try repo.saveCaptured(
            CapturedPayload(
                quote: "Overflowing filter chips should scroll horizontally without crushing or widening the window.",
                source: longSource,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "Note",
            tagNames: ["extraordinarily-long-archival-taxonomy-tag-name"]
        )
        let longTagID = try #require(saved.tags.first?.id)

        let suiteName = "justhighlights.tests.titlebar.overflow.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        let stubAX = TitlebarStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: TitlebarStubFrontmostAppProvider(),
            textExtractor: TitlebarStubTextExtractor(),
            sourceResolver: TitlebarStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/titlebar-overflow-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: TitlebarStubHotkeyService()
        )

        let session = MainWindowSession(appState: appState)
        session.vm.reload()
        session.vm.isSidebarCollapsed = true
        session.vm.filter = HighlightFilter(sourceIDs: [saved.source.id], tagIDs: [longTagID])
        session.vm.reload()

        let frameBox = TopbarChipFrameBox()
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
            .environment(\.appLanguage, .en)
            .onPreferenceChange(CollapsedTopbarChipFramesKey.self) { frames in
                frameBox.frames = frames
            },
            size: minSize
        )
        defer { window.close() }

        window.setContentSize(minSize)
        relayout(window)

        // Window must not snap wider than minimumWindowWidth
        #expect(window.contentLayoutRect.width <= MainWindowView.minimumWindowWidth + 1)

        // All 5 chips must report strictly ordered frames via CollapsedTopbarChipFramesKey
        let allChip = try #require(frameBox.frames[.all])
        let annotatedChip = try #require(frameBox.frames[.annotated])
        let unannotatedChip = try #require(frameBox.frames[.unannotated])
        let sourcesChip = try #require(frameBox.frames[.sources])
        let tagsChip = try #require(frameBox.frames[.tags])
        #expect(allChip.maxX < annotatedChip.minX)
        #expect(annotatedChip.maxX < unannotatedChip.minX)
        #expect(unannotatedChip.maxX < sourcesChip.minX)
        #expect(sourcesChip.maxX < tagsChip.minX)

        // Topbar scroll view must actively allow horizontal scrolling (document wider than viewport)
        let contentView = try #require(window.contentView)
        let topbarScrollView = try #require(
            descendants(of: contentView, matching: NSScrollView.self).first { scrollView in
                let rectInWindow = scrollView.convert(scrollView.bounds, to: nil)
                let topOffset = window.frame.height - rectInWindow.midY
                return topOffset > 0 && topOffset < MainWindowLayout.paneHeaderHeight
            },
            "Expected horizontal NSScrollView inside collapsedFilterBar"
        )
        let docWidth = try #require(topbarScrollView.documentView?.bounds.width)
        let clipWidth = topbarScrollView.contentView.bounds.width
        #expect(
            docWidth > clipWidth + 20,
            "Expected collapsedFilterBar horizontal scrolling on overflow (docWidth=\(docWidth)pt vs clipWidth=\(clipWidth)pt)"
        )

        // Resize to 1240pt and reset filter to .all -> scroll view shrinks back and exposes trailing titlebar space
        session.vm.filter = .all
        session.vm.reload()
        window.setContentSize(NSSize(width: 1240, height: 780))
        relayout(window)

        let shrunkTagsChip = try #require(frameBox.frames[.tags])
        let themeFrame = try #require(contentView.superview)
        let emptyX = shrunkTagsChip.maxX + 60
        let hit = themeFrame.hitTest(NSPoint(x: emptyX, y: window.frame.height - 44))
        let isTitlebarHit = hit is WindowTitlebarInteractionNSView
        #expect(
            isTitlebarHit,
            "After shrinking from overflowing filters back to .all, empty space right of Tags chip must hit WindowTitlebarInteractionNSView"
        )
    }

    // MARK: - Helpers

    private func performDoubleClick(
        on view: WindowTitlebarInteractionNSView,
        at locationInWindow: NSPoint,
        in window: NSWindow,
        baseTimestamp: TimeInterval
    ) throws {
        view.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: locationInWindow,
            clickCount: 1,
            timestamp: baseTimestamp,
            window: window
        ))
        view.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: locationInWindow,
            clickCount: 1,
            timestamp: baseTimestamp + 0.04,
            window: window
        ))
        view.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: locationInWindow,
            clickCount: 2,
            timestamp: baseTimestamp + 0.12,
            window: window
        ))
        view.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: locationInWindow,
            clickCount: 2,
            timestamp: baseTimestamp + 0.16,
            window: window
        ))
    }

    private func makeMouseEvent(
        type: NSEvent.EventType,
        locationInWindow: NSPoint,
        clickCount: Int,
        modifierFlags: NSEvent.ModifierFlags = [],
        timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime,
        window: NSWindow
    ) throws -> NSEvent {
        try #require(
            NSEvent.mouseEvent(
                with: type,
                location: locationInWindow,
                modifierFlags: modifierFlags,
                timestamp: timestamp,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: clickCount,
                pressure: type == .leftMouseUp ? 0 : 1
            )
        )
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
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.contentViewController = hostingController
        window.setContentSize(size)
        window.orderBack(nil)
        relayout(window)
        return window
    }

    private func relayout(_ window: NSWindow) {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        if let contentView = window.contentView,
           let rep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: rep)
        }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
    }

    private func locateTopbarSearchField(in window: NSWindow) -> NSTextField? {
        guard let contentView = window.contentView else { return nil }
        let fields = descendants(of: contentView, matching: NSTextField.self)
        return fields.first { field in
            guard field.isEditable else { return false }
            let rectInWindow = field.convert(field.bounds, to: nil)
            let topOffset = window.frame.height - rectInWindow.midY
            return topOffset > 0 && topOffset < MainWindowLayout.paneHeaderHeight && rectInWindow.minX > 400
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

    private func makeFixture() throws -> (AppState, UUID, UUID, () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "Design Notes",
            url: "https://example.com/design",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/design"
        )
        let saved = try repo.saveCaptured(
            CapturedPayload(
                quote: "Window chrome should respond reliably across its full visual height.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            note: "Titlebar test note",
            tagNames: ["ui"]
        )
        let tagID = try #require(saved.tags.first?.id)

        let suiteName = "justhighlights.tests.titlebar.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        let stubAX = TitlebarStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: TitlebarStubFrontmostAppProvider(),
            textExtractor: TitlebarStubTextExtractor(),
            sourceResolver: TitlebarStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/titlebar-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: TitlebarStubHotkeyService()
        )
        return (appState, saved.source.id, tagID, { defaults.removePersistentDomain(forName: suiteName) })
    }
}

@MainActor
private final class TopbarChipFrameBox {
    var frames: [CollapsedTopbarChipID: CGRect] = [:]
}

@MainActor
private final class SpyTitlebarWindow: NSWindow {
    private let overriddenStyleMask: NSWindow.StyleMask?
    var stubbedAttachedSheet: NSWindow?
    private(set) var zoomCallCount: Int = 0
    private(set) var miniaturizeCallCount: Int = 0

    init(
        contentRect: NSRect,
        styleMask: NSWindow.StyleMask,
        overrideStyleMask: NSWindow.StyleMask? = nil,
        stubbedAttachedSheet: NSWindow? = nil
    ) {
        self.overriddenStyleMask = overrideStyleMask
        self.stubbedAttachedSheet = stubbedAttachedSheet
        super.init(
            contentRect: contentRect,
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        self.isReleasedWhenClosed = false
    }

    override var styleMask: NSWindow.StyleMask {
        get { overriddenStyleMask ?? super.styleMask }
        set { super.styleMask = newValue }
    }

    override var attachedSheet: NSWindow? {
        stubbedAttachedSheet ?? super.attachedSheet
    }

    override func performZoom(_ sender: Any?) {
        zoomCallCount += 1
    }

    override func performMiniaturize(_ sender: Any?) {
        miniaturizeCallCount += 1
    }
}

private struct TitlebarStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct TitlebarStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct TitlebarStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct TitlebarStubSourceResolver: SourceResolving, Sendable {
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

private struct TitlebarStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
