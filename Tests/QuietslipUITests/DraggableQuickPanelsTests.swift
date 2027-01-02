import AppKit
import AppLocalization
import CaptureCoordinator
import Carbon.HIToolbox
import CoreModel
import Foundation
import Storage
import SwiftUI
import Testing
@testable import QuietslipUI

@Suite("Draggable QuickNote & QuickEdit Panels", .serialized)
@MainActor
struct DraggableQuickPanelsTests {
    // MARK: - 1. WindowTitlebarInteractionView allowsDoubleClickAction

    @Test("WindowTitlebarInteractionNSView with allowsDoubleClickAction == false drags past hysteresis but never arms or executes double-click zoom/minimize")
    func titlebarInteractionDisablesDoubleClickWhilePreservingDrag() throws {
        _ = NSApplication.shared
        let window = SpyDragTitlebarWindow(
            contentRect: NSRect(x: 120, y: 120, width: 512, height: 448),
            styleMask: [.titled, .closable, .miniaturizable, .resizable]
        )
        defer { window.close() }

        let interactionView = WindowTitlebarInteractionNSView(
            frame: NSRect(x: 0, y: 392, width: 512, height: 56)
        )
        #expect(interactionView.allowsDoubleClickAction == true)
        interactionView.allowsDoubleClickAction = false

        var draggedEvents: [(NSWindow, NSEvent)] = []
        interactionView.performDragHandler = { targetWindow, event in
            draggedEvents.append((targetWindow, event))
        }
        window.contentView?.addSubview(interactionView)

        let point = NSPoint(x: 180, y: 420)

        // Double-click with Maximize and Minimize preferences must NOT zoom or minimize
        interactionView.doubleClickPreferenceProvider = { "Maximize" }
        try performDoubleClick(on: interactionView, at: point, in: window, baseTimestamp: 100.0)
        #expect(window.zoomCallCount == 0)
        #expect(window.miniaturizeCallCount == 0)

        interactionView.doubleClickPreferenceProvider = { "Minimize" }
        try performDoubleClick(on: interactionView, at: point, in: window, baseTimestamp: 110.0)
        #expect(window.zoomCallCount == 0)
        #expect(window.miniaturizeCallCount == 0)

        // Sub-2.5pt micro-jitter does NOT start drag
        let jitterDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 120.0,
            window: window
        )
        interactionView.mouseDown(with: jitterDown)
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: point.x + 1.5, y: point.y + 1.0),
            clickCount: 1,
            timestamp: 120.02,
            window: window
        ))
        #expect(draggedEvents.isEmpty)
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: NSPoint(x: point.x + 1.5, y: point.y + 1.0),
            clickCount: 1,
            timestamp: 120.04,
            window: window
        ))

        // Drag >= 2.5pt invokes performDragHandler once with original mouseDown event
        let dragDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 130.0,
            window: window
        )
        interactionView.mouseDown(with: dragDown)
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: point.x + 12, y: point.y - 6),
            clickCount: 1,
            timestamp: 130.03,
            window: window
        ))
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: point.x + 28, y: point.y - 12),
            clickCount: 1,
            timestamp: 130.06,
            window: window
        ))
        #expect(draggedEvents.count == 1)
        #expect(draggedEvents[0].0 === window)
        #expect(draggedEvents[0].1 === dragDown)

        // Rapid click-then-drag (clickCount == 2 within doubleClickInterval) still initiates drag when allowsDoubleClickAction == false
        interactionView.mouseDown(with: try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 140.0,
            window: window
        ))
        interactionView.mouseUp(with: try makeMouseEvent(
            type: .leftMouseUp,
            locationInWindow: point,
            clickCount: 1,
            timestamp: 140.03,
            window: window
        ))
        let rapidSecondDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: point,
            clickCount: 2,
            timestamp: 140.09,
            window: window
        )
        interactionView.mouseDown(with: rapidSecondDown)
        interactionView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: point.x + 14, y: point.y - 4),
            clickCount: 2,
            timestamp: 140.12,
            window: window
        ))
        try #require(draggedEvents.count == 2)
        #expect(draggedEvents[1].0 === window)
        #expect(draggedEvents[1].1 === rapidSecondDown)
        #expect(window.zoomCallCount == 0)
        #expect(window.miniaturizeCallCount == 0)

        // Default WindowTitlebarInteractionView() keeps allowsDoubleClickAction == true;
        // explicit false propagates to NSView.
        let defaultHost = NSHostingView(rootView: WindowTitlebarInteractionView())
        defaultHost.frame = NSRect(x: 0, y: 0, width: 100, height: 40)
        defaultHost.layoutSubtreeIfNeeded()
        let defaultNSView = try #require(
            descendants(of: defaultHost, matching: WindowTitlebarInteractionNSView.self).first
        )
        #expect(defaultNSView.allowsDoubleClickAction == true)

        let noDoubleClickHost = NSHostingView(
            rootView: WindowTitlebarInteractionView(allowsDoubleClickAction: false)
        )
        noDoubleClickHost.frame = NSRect(x: 0, y: 0, width: 100, height: 40)
        noDoubleClickHost.layoutSubtreeIfNeeded()
        let noDoubleClickNSView = try #require(
            descendants(of: noDoubleClickHost, matching: WindowTitlebarInteractionNSView.self).first
        )
        #expect(noDoubleClickNSView.allowsDoubleClickAction == false)
    }

    // MARK: - 2. QuickNotePanel Draggable Header & Footer

    @Test("Live QuickNotePanel exposes draggable header and footer surfaces without blocking footer buttons or header invariants")
    func liveQuickNotePanelHeaderAndFooterAreDraggableAndPreserveInteractiveControls() throws {
        _ = NSApplication.shared
        let controller = QuickNotePanelController()
        defer { controller.dismiss() }

        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)
        let standardFrame = NSRect(origin: baseOrigin, size: NSSize(width: 1440, height: 900))
        controller.visibleFrameProvider = { _ in standardFrame }

        var savedModes: [QuickNoteSaveMode] = []
        let (detail, tags) = makeSampleDetailAndTags()
        controller.present(for: detail, availableTags: tags) { _, _, mode in
            savedModes.append(mode)
        }

        let panel = try #require(controller.currentPanel)
        let contentView = try #require(panel.contentView)
        renderWindow(panel)

        #expect(panel.styleMask == .borderless)
        #expect(panel.isMovableByWindowBackground == true)
        #expect(contentView.safeAreaInsets.top == 0)
        #expect(hostedHeaderActionProxies(in: panel).isEmpty)

        let dragViews = descendants(of: contentView, matching: WindowTitlebarInteractionNSView.self)
        #expect(
            dragViews.count == 2,
            "Expected 2 WindowTitlebarInteractionNSView instances (header + footer) in QuickNotePanel, found \(dragViews.count)"
        )
        #expect(dragViews.allSatisfy { $0.allowsDoubleClickAction == false })

        var dragCalls: [(NSWindow, NSEvent)] = []
        for view in dragViews {
            view.performDragHandler = { targetWindow, event in
                dragCalls.append((targetWindow, event))
            }
        }

        // Header hit-test: icon (left), title text, and trailing empty space must all hit WindowTitlebarInteractionNSView
        let headerY = contentView.bounds.maxY - 26
        for headerX in [34.0, 96.0, contentView.bounds.width - 60] {
            let hit = contentView.hitTest(NSPoint(x: headerX, y: headerY))
            #expect(
                hit is WindowTitlebarInteractionNSView,
                "Expected QuickNote header at x=\(headerX) to hit WindowTitlebarInteractionNSView, got \(String(describing: hit.map { type(of: $0) }))"
            )
        }

        // Dragging on header initiates performDrag with panel
        let headerHit = try #require(contentView.hitTest(NSPoint(x: 96, y: headerY)) as? WindowTitlebarInteractionNSView)
        let headerDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 96, y: headerY),
            clickCount: 1,
            timestamp: 200.0,
            window: panel
        )
        headerHit.mouseDown(with: headerDown)
        headerHit.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: 112, y: headerY - 8),
            clickCount: 1,
            timestamp: 200.04,
            window: panel
        ))
        #expect(dragCalls.count == 1)
        #expect(dragCalls.last?.0 === panel)
        #expect(dragCalls.last?.1 === headerDown)

        // Footer hit-test: empty space between Cancel and Save & View hits WindowTitlebarInteractionNSView
        let footerProxies = hostedActionProxies(in: panel)
            .filter { $0.convert($0.bounds, to: nil).minY < 64 }
            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        #expect(footerProxies.count == 3, "Expected Cancel, Save & View, and Save buttons in QuickNote footer")

        let cancelFrame = footerProxies[0].convert(footerProxies[0].bounds, to: nil)
        let saveAndViewFrame = footerProxies[1].convert(footerProxies[1].bounds, to: nil)
        let saveFrame = footerProxies[2].convert(footerProxies[2].bounds, to: nil)

        let footerGapPoint = NSPoint(
            x: (cancelFrame.maxX + saveAndViewFrame.minX) / 2,
            y: cancelFrame.midY
        )
        let footerGapHit = contentView.hitTest(footerGapPoint)
        #expect(
            footerGapHit is WindowTitlebarInteractionNSView,
            "Expected empty space between QuickNote footer buttons to hit WindowTitlebarInteractionNSView, got \(String(describing: footerGapHit.map { type(of: $0) }))"
        )

        // Dragging on footer empty space initiates performDrag
        let footerDragView = try #require(footerGapHit as? WindowTitlebarInteractionNSView)
        let footerDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: footerGapPoint,
            clickCount: 1,
            timestamp: 210.0,
            window: panel
        )
        footerDragView.mouseDown(with: footerDown)
        footerDragView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: footerGapPoint.x + 10, y: footerGapPoint.y + 6),
            clickCount: 1,
            timestamp: 210.04,
            window: panel
        ))
        #expect(dragCalls.count == 2)
        #expect(dragCalls.last?.0 === panel)
        #expect(dragCalls.last?.1 === footerDown)

        // Footer buttons must NOT hit WindowTitlebarInteractionNSView and clicking Save must still save
        for (name, frame) in [("Cancel", cancelFrame), ("Save & View", saveAndViewFrame), ("Save", saveFrame)] {
            let buttonHit = contentView.hitTest(NSPoint(x: frame.midX, y: frame.midY))
            #expect(
                !(buttonHit is WindowTitlebarInteractionNSView),
                "QuickNote footer \(name) button must not be intercepted by WindowTitlebarInteractionNSView"
            )
        }

        clickViewCenter(footerProxies[2], in: panel)
        renderWindow(panel)
        #expect(savedModes == [.saveOnly])
        #expect(controller.isPresented == false)
    }

    // MARK: - 3. QuickEditPanelController Clamping & Positioning

    @Test("QuickEditPanelController.clampedPanelFrame centers over parent, preserves dragged top-center anchor, and clamps inside visibleFrame")
    func quickEditClampedPanelFrameInvariants() {
        #expect(QuickEditPanelController.panelWidth == 560)

        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let desired = NSSize(width: 560, height: 600)

        // 1. Centers over parentWindow when existingFrame is nil
        let parentFrame = NSRect(x: 100, y: 120, width: 1000, height: 700)
        let centeredOverParent = QuickEditPanelController.clampedPanelFrame(
            for: desired,
            in: screen,
            parentFrame: parentFrame
        )
        #expect(centeredOverParent.width == 560)
        #expect(centeredOverParent.height == 600)
        #expect(abs(centeredOverParent.midX - parentFrame.midX) <= 1)
        #expect(abs(centeredOverParent.midY - parentFrame.midY) <= 1)
        #expect(screen.contains(centeredOverParent))

        // 2. Centers in visibleFrame when both parentFrame and existingFrame are nil
        let centeredInScreen = QuickEditPanelController.clampedPanelFrame(
            for: desired,
            in: screen
        )
        #expect(abs(centeredInScreen.midX - screen.midX) <= 1)
        #expect(abs(centeredInScreen.midY - screen.midY) <= 1)
        #expect(screen.contains(centeredInScreen))

        // 3. Preserves dragged top-center anchor (midX, maxY) when existingFrame is provided
        let draggedFrame = NSRect(x: 180, y: 200, width: 560, height: 580)
        let grownFrame = QuickEditPanelController.clampedPanelFrame(
            for: NSSize(width: 560, height: 640),
            in: screen,
            parentFrame: parentFrame,
            existingFrame: draggedFrame
        )
        #expect(grownFrame.height == 640)
        #expect(abs(grownFrame.midX - draggedFrame.midX) <= 1)
        #expect(abs(grownFrame.maxY - draggedFrame.maxY) <= 1)
        #expect(screen.contains(grownFrame))

        // 4. Parent off-edge still clamps strictly inside visibleFrame
        let offEdgeParent = NSRect(x: -200, y: -100, width: 600, height: 400)
        let edgeClamped = QuickEditPanelController.clampedPanelFrame(
            for: desired,
            in: screen,
            parentFrame: offEdgeParent
        )
        #expect(screen.contains(edgeClamped))

        // 5. Compact display clamps width and height strictly inside visibleFrame
        let compactScreen = NSRect(x: 50, y: 40, width: 480, height: 380)
        let compactClamped = QuickEditPanelController.clampedPanelFrame(
            for: desired,
            in: compactScreen
        )
        #expect(compactClamped.width <= compactScreen.width)
        #expect(compactClamped.height <= compactScreen.height)
        #expect(compactScreen.contains(compactClamped))
    }

    // MARK: - 4. Live QuickEditPanel Chrome, Child Window, Drag, Save & Stability

    @Test("Live QuickEditPanel attaches as borderless normal-level child window, drags via header/footer, stays height-stable, and saves cleanly")
    func liveQuickEditPanelChromeChildAttachmentDragAndSave() throws {
        _ = NSApplication.shared
        let parentWindow = makeParentWindow()
        defer { parentWindow.close() }

        let controller = QuickEditPanelController()
        defer { controller.dismiss() }

        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)
        let standardFrame = NSRect(origin: baseOrigin, size: NSSize(width: 1440, height: 900))
        controller.visibleFrameProvider = { _ in standardFrame }

        let (detail, tags) = makeSampleDetailAndTags()
        var savedPayloads: [(quote: String, note: String, tags: [String])] = []
        var dismissCount = 0

        controller.present(
            for: detail,
            availableTags: tags,
            shortcutStore: AppShortcutStore.makeEphemeralDefault(),
            language: .en,
            parentWindow: parentWindow,
            onSave: { quote, note, tagNames in
                savedPayloads.append((quote, note, tagNames))
            },
            onDismiss: {
                dismissCount += 1
            }
        )

        #expect(controller.isPresented == true)
        let panel = try #require(controller.currentPanel)
        let contentView = try #require(panel.contentView)
        renderWindow(panel)

        // Panel configuration invariants
        #expect(panel.styleMask == .borderless)
        #expect(panel.level == .normal)
        #expect(panel.hidesOnDeactivate == false)
        #expect(panel.isOpaque == false)
        #expect(panel.hasShadow == true)
        #expect(panel.isMovableByWindowBackground == true)
        #expect(panel.canBecomeKey == true)
        #expect(panel.canBecomeMain == false)
        #expect(contentView.safeAreaInsets.top == 0)
        #expect(contentView.safeAreaInsets.bottom == 0)
        #expect(contentView.safeAreaInsets.left == 0)
        #expect(contentView.safeAreaInsets.right == 0)
        #expect(abs(panel.frame.width - QuickEditPanelController.panelWidth) <= 1)

        // Attached as child window, NEVER as document-modal sheet
        #expect(parentWindow.attachedSheet == nil)
        #expect(parentWindow.childWindows?.contains(panel) == true)

        // Height stays stable across repeated layout/display cycles
        let baselineHeight = panel.frame.height
        for _ in 0..<6 {
            contentView.needsLayout = true
            contentView.needsUpdateConstraints = true
            panel.layoutIfNeeded()
            panel.displayIfNeeded()
            renderWindow(panel)
            #expect(abs(panel.frame.height - baselineHeight) <= 0.5)
        }

        // Header has zero buttons; header & footer both have WindowTitlebarInteractionNSView(allowsDoubleClickAction: false)
        #expect(hostedHeaderActionProxies(in: panel).isEmpty)
        let dragViews = descendants(of: contentView, matching: WindowTitlebarInteractionNSView.self)
        #expect(dragViews.count == 2)
        #expect(dragViews.allSatisfy { $0.allowsDoubleClickAction == false })

        var dragCalls: [(NSWindow, NSEvent)] = []
        for view in dragViews {
            view.performDragHandler = { targetWindow, event in
                dragCalls.append((targetWindow, event))
            }
        }

        // Header hit-testing across icon, title, and trailing empty space
        let headerY = contentView.bounds.maxY - 26
        for headerX in [36.0, 120.0, contentView.bounds.width - 50] {
            let hit = contentView.hitTest(NSPoint(x: headerX, y: headerY))
            #expect(
                hit is WindowTitlebarInteractionNSView,
                "Expected QuickEdit header at x=\(headerX) to hit WindowTitlebarInteractionNSView, got \(String(describing: hit.map { type(of: $0) }))"
            )
        }

        let headerDragView = try #require(
            contentView.hitTest(NSPoint(x: 120, y: headerY)) as? WindowTitlebarInteractionNSView
        )
        let headerDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: NSPoint(x: 120, y: headerY),
            clickCount: 1,
            timestamp: 300.0,
            window: panel
        )
        headerDragView.mouseDown(with: headerDown)
        headerDragView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: 138, y: headerY - 10),
            clickCount: 1,
            timestamp: 300.04,
            window: panel
        ))
        #expect(dragCalls.count == 1)
        #expect(dragCalls.last?.0 === panel)
        #expect(dragCalls.last?.1 === headerDown)

        // Footer hit-testing: open spacer gap between left Cancel and right Save Changes hits WindowTitlebarInteractionNSView; buttons do not
        let footerProxies = hostedActionProxies(in: panel)
            .filter { $0.convert($0.bounds, to: nil).minY < 64 }
            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        #expect(footerProxies.count == 2)
        let cancelFrame = footerProxies[0].convert(footerProxies[0].bounds, to: nil)
        let saveFrame = footerProxies[1].convert(footerProxies[1].bounds, to: nil)

        let footerEmptyPoint = NSPoint(
            x: (cancelFrame.maxX + saveFrame.minX) / 2,
            y: cancelFrame.midY
        )
        let footerEmptyHit = contentView.hitTest(footerEmptyPoint)
        #expect(footerEmptyHit is WindowTitlebarInteractionNSView)

        let footerDragView = try #require(footerEmptyHit as? WindowTitlebarInteractionNSView)
        let footerDown = try makeMouseEvent(
            type: .leftMouseDown,
            locationInWindow: footerEmptyPoint,
            clickCount: 1,
            timestamp: 310.0,
            window: panel
        )
        footerDragView.mouseDown(with: footerDown)
        footerDragView.mouseDragged(with: try makeMouseEvent(
            type: .leftMouseDragged,
            locationInWindow: NSPoint(x: footerEmptyPoint.x + 14, y: footerEmptyPoint.y + 4),
            clickCount: 1,
            timestamp: 310.04,
            window: panel
        ))
        #expect(dragCalls.count == 2)
        #expect(dragCalls.last?.0 === panel)

        for (name, frame) in [("Cancel", cancelFrame), ("Save Changes", saveFrame)] {
            let hit = contentView.hitTest(NSPoint(x: frame.midX, y: frame.midY))
            #expect(!(hit is WindowTitlebarInteractionNSView), "QuickEdit \(name) button must not be intercepted")
        }

        // Clicking Save Changes saves, dismisses once, and detaches from parentWindow
        clickViewCenter(footerProxies[1], in: panel)
        renderWindow(panel)
        #expect(savedPayloads.count == 1)
        #expect(dismissCount == 1)
        #expect(controller.isPresented == false)
        #expect(parentWindow.childWindows?.contains(panel) != true)

        // Calling dismiss again is idempotent
        controller.dismiss()
        #expect(dismissCount == 1)
    }

    // MARK: - 5. QuickEditPanel IME Esc Guard & Cancel

    @Test("QuickEditPanel preserves IME marked-text Esc guard and cancels cleanly once unmarked")
    func quickEditPanelPreservesIMEEscGuardAndCancelsWhenUnmarked() throws {
        _ = NSApplication.shared
        let parentWindow = makeParentWindow()
        defer { parentWindow.close() }

        let controller = QuickEditPanelController()
        defer { controller.dismiss() }

        let (detail, tags) = makeSampleDetailAndTags()
        var dismissCount = 0
        controller.present(
            for: detail,
            availableTags: tags,
            shortcutStore: AppShortcutStore.makeEphemeralDefault(),
            language: .en,
            parentWindow: parentWindow,
            onSave: { _, _, _ in },
            onDismiss: { dismissCount += 1 }
        )

        let panel = try #require(controller.currentPanel)
        let contentView = try #require(panel.contentView)
        renderWindow(panel)

        let noteTextView = try #require(
            descendants(of: contentView, matching: NSTextView.self)
                .first(where: { $0.isEditable && $0.string == detail.highlight.note })
        )
        #expect(panel.makeFirstResponder(noteTextView) == true)

        // With active IME marked text on Note TextView, Esc via performKeyEquivalent, sendEvent, cancelOperation,
        // and responder-chain tryToPerform(#selector(NSResponder.cancelOperation(_:))) must NOT dismiss
        noteTextView.setMarkedText(
            "zhong",
            selectedRange: NSRange(location: 5, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(noteTextView.hasMarkedText() == true)

        let escEvent = try makeKeyDownEvent(
            keyCode: UInt16(kVK_Escape),
            modifiers: [],
            characters: "\u{1B}",
            windowNumber: panel.windowNumber
        )
        #expect(panel.performKeyEquivalent(with: escEvent) == false)
        panel.sendEvent(escEvent)
        panel.cancelOperation(nil)
        _ = noteTextView.tryToPerform(#selector(NSResponder.cancelOperation(_:)), with: nil)
        #expect(controller.isPresented == true)
        #expect(dismissCount == 0)

        // With active IME marked text on tag NSTextField field editor, Esc must also NOT dismiss
        noteTextView.unmarkText()
        let tagField = try #require(
            descendants(of: contentView, matching: NSTextField.self).first(where: { $0.isEditable })
        )
        #expect(panel.makeFirstResponder(tagField) == true)
        let fieldEditor = try #require(panel.firstResponder as? NSTextView)
        fieldEditor.setMarkedText(
            "biaoqian",
            selectedRange: NSRange(location: 8, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(fieldEditor.hasMarkedText() == true)
        #expect(panel.performKeyEquivalent(with: escEvent) == false)
        panel.sendEvent(escEvent)
        panel.cancelOperation(nil)
        _ = fieldEditor.tryToPerform(#selector(NSResponder.cancelOperation(_:)), with: nil)
        #expect(controller.isPresented == true)
        #expect(dismissCount == 0)

        // Once IME text is unmarked, responder-chain cancelOperation cancels cleanly and detaches child window
        fieldEditor.unmarkText()
        #expect(fieldEditor.hasMarkedText() == false)
        _ = fieldEditor.tryToPerform(#selector(NSResponder.cancelOperation(_:)), with: nil)
        #expect(controller.isPresented == false)
        #expect(dismissCount == 1)
        #expect(parentWindow.childWindows?.contains(panel) != true)
    }

    // MARK: - 6. QuickEditPanel Compact Clamping & Stable Height on Tag Overflow

    @Test("QuickEditPanel clamps strictly inside compact visibleFrame without clipping footer buttons and keeps stable height on tag overflow")
    func quickEditPanelCompactClampingAndStableHeightOnTagOverflow() throws {
        _ = NSApplication.shared
        let baseOrigin = NSScreen.main?.visibleFrame.origin ?? NSPoint(x: 100, y: 100)

        // Part 1: Compact 460pt visibleFrame clamps panel height and keeps footer Cancel/Save strictly inside bounds
        do {
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }
            let compactFrame = NSRect(x: baseOrigin.x + 20, y: baseOrigin.y + 20, width: 800, height: 460)
            controller.visibleFrameProvider = { _ in compactFrame }

            let (detail, tags) = makeSampleDetailAndTags()
            var saveCount = 0
            controller.present(
                for: detail,
                availableTags: tags,
                shortcutStore: AppShortcutStore.makeEphemeralDefault(),
                language: .en,
                parentWindow: nil,
                onSave: { _, _, _ in saveCount += 1 },
                onDismiss: {}
            )

            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            #expect(panel.frame.height <= compactFrame.height)
            #expect(compactFrame.contains(panel.frame))
            #expect(!descendants(of: contentView, matching: NSScrollView.self).isEmpty)

            let footerProxies = hostedFooterActionProxies(in: panel)
            #expect(footerProxies.count == 2)
            for proxy in footerProxies {
                let frame = proxy.convert(proxy.bounds, to: nil)
                #expect(contentView.bounds.contains(frame), "Footer button clipped in compact QuickEditPanel: \(frame) vs \(contentView.bounds)")
            }

            clickViewCenter(footerProxies[1], in: panel)
            renderWindow(panel)
            #expect(saveCount == 1)
        }

        // Part 2: Repositioning panel (simulated drag) and adding wrapping tags keeps height and dragged anchor stable
        do {
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }
            let largeFrame = NSRect(x: baseOrigin.x, y: baseOrigin.y, width: 1440, height: 900)
            controller.visibleFrameProvider = { _ in largeFrame }

            let (detail, tags) = makeSampleDetailAndTags(initialTags: [])
            controller.present(
                for: detail,
                availableTags: tags,
                shortcutStore: AppShortcutStore.makeEphemeralDefault(),
                language: .en,
                parentWindow: nil,
                onSave: { _, _, _ in },
                onDismiss: {}
            )

            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            // Simulate user dragging the panel to a custom spot
            let draggedOrigin = NSPoint(x: largeFrame.minX + 120, y: largeFrame.minY + 180)
            panel.setFrameOrigin(draggedOrigin)
            let draggedFrame = panel.frame

            // Enter multiple long tags via tag NSTextField; Tags ScrollView absorbs overflow without resizing the panel
            let tagField = try #require(
                descendants(of: contentView, matching: NSTextField.self).first(where: { $0.isEditable })
            )
            tagField.stringValue = "architecture-deep-dive, distributed-systems-notes, typography-research, calm-software-design, personal-knowledge-graph,"
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: tagField)
            renderWindow(panel)
            renderWindow(panel)

            #expect(abs(panel.frame.height - draggedFrame.height) <= 0.5)
            #expect(abs(panel.frame.minX - draggedFrame.minX) <= 0.5)
            #expect(abs(panel.frame.maxY - draggedFrame.maxY) <= 0.5)
            #expect(largeFrame.contains(panel.frame))

            let footerProxies = hostedFooterActionProxies(in: panel)
            #expect(footerProxies.count == 2)
            for proxy in footerProxies {
                let frame = proxy.convert(proxy.bounds, to: nil)
                #expect(contentView.bounds.contains(frame), "Footer button clipped after tag overflow: \(frame) vs \(contentView.bounds)")
            }
        }
    }

    // MARK: - 7. BoardGridView Child Panel Integration

    @Test("BoardGridView presents QuickEditPanel as independent child window (attachedSheet == nil), supports reopen, auto-dismisses on delete and disappear")
    func boardGridViewPresentsChildQuickEditPanelAndHandlesLifecycle() throws {
        _ = NSApplication.shared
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
        let saved = try repo.saveCaptured(
            CapturedPayload(
                quote: "Good tools disappear into the rhythm of thought.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "Initial note",
            tagNames: ["workflow"]
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()

        let hostingController = NSHostingController(
            rootView: BoardGridView(vm: vm)
                .frame(width: 900, height: 640)
                .environment(\.appLanguage, .en)
        )
        hostingController.sceneBridgingOptions = .all
        let parentWindow = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 900, height: 640),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        parentWindow.isReleasedWhenClosed = false
        parentWindow.contentViewController = hostingController
        parentWindow.orderBack(nil)
        renderWindow(parentWindow)
        defer { parentWindow.close() }

        let cardPoint = NSPoint(x: 180, y: 460)

        // 1. Double-clicking card opens child NSPanel (NOT attachedSheet)
        try doubleClickWindowPoint(cardPoint, in: parentWindow)
        renderWindow(parentWindow)

        #expect(parentWindow.attachedSheet == nil)
        let firstPanel = try #require(
            parentWindow.childWindows?.compactMap { $0 as? NSPanel }.first,
            "Expected BoardGridView double-click to attach a QuickEdit NSPanel child window"
        )
        #expect(firstPanel.styleMask == .borderless)
        #expect(firstPanel.level == .normal)
        renderWindow(firstPanel)

        // 2. Dismiss via Cancel and re-open the exact same card reliably
        let cancelProxy = try #require(
            hostedActionProxies(in: firstPanel)
                .filter { $0.convert($0.bounds, to: nil).minY < 64 }
                .min { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
        )
        clickViewCenter(cancelProxy, in: firstPanel)
        renderWindow(firstPanel)
        renderWindow(parentWindow)
        #expect(parentWindow.childWindows?.contains(firstPanel) != true)

        try doubleClickWindowPoint(cardPoint, in: parentWindow)
        renderWindow(parentWindow)
        let reopenedPanel = try #require(
            parentWindow.childWindows?.compactMap { $0 as? NSPanel }.first,
            "Expected double-clicking the same card after Cancel to reopen QuickEdit NSPanel"
        )
        #expect(parentWindow.attachedSheet == nil)

        // 3. Deleting the edited highlight auto-dismisses the open QuickEditPanel
        vm.deleteHighlight(id: saved.id)
        renderWindow(parentWindow)
        #expect(parentWindow.childWindows?.contains(reopenedPanel) != true)

        // 4. Re-add a highlight, open QuickEditPanel, then trigger BoardGridView.onDisappear -> auto-dismisses
        _ = try repo.saveCaptured(
            CapturedPayload(
                quote: "Second highlight for disappear test.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_200)
            ),
            note: "",
            tagNames: []
        )
        vm.reload()
        renderWindow(parentWindow)

        try doubleClickWindowPoint(cardPoint, in: parentWindow)
        renderWindow(parentWindow)
        let disappearPanel = try #require(
            parentWindow.childWindows?.compactMap { $0 as? NSPanel }.first
        )

        parentWindow.contentViewController = NSHostingController(rootView: EmptyView())
        renderWindow(parentWindow)
        #expect(parentWindow.childWindows?.contains(disappearPanel) != true)
    }

    // MARK: - 8. QuickEditPanel Live .quickSave Shortcut & Monitor Teardown

    @Test("Live QuickEditPanel handles default and custom non-Command .quickSave shortcuts while TextEditor is focused and uninstalls monitor on dismiss")
    func quickEditPanelHandlesQuickSaveShortcutsWhileTextEditorFocused() throws {
        _ = NSApplication.shared
        let (detail, tags) = makeSampleDetailAndTags()

        // 1. Default ⌘↩ saves once without inserting newline, dismisses panel, and uninstalls shortcut monitor
        do {
            let store = AppShortcutStore.makeEphemeralDefault()
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }

            var savedNotes: [String] = []
            var dismissCount = 0
            controller.present(
                for: detail,
                availableTags: tags,
                shortcutStore: store,
                language: .en,
                parentWindow: nil,
                onSave: { _, note, _ in savedNotes.append(note) },
                onDismiss: { dismissCount += 1 }
            )

            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            let monitor = try #require(
                descendants(of: contentView, matching: QuickEditSaveShortcutMonitorNSView.self).first
            )
            #expect(monitor.isMonitorInstalled == true)

            let noteTextView = try #require(
                descendants(of: contentView, matching: NSTextView.self)
                    .first(where: { $0.isEditable && $0.string == detail.highlight.note })
            )
            #expect(panel.makeFirstResponder(noteTextView) == true)
            noteTextView.setSelectedRange(NSRange(location: noteTextView.string.utf16.count, length: 0))

            let cmdReturn = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.command],
                characters: "\r",
                windowNumber: panel.windowNumber
            )
            #expect(monitor.handleKeyEvent(cmdReturn) == nil)
            renderWindow(panel)

            #expect(savedNotes == [detail.highlight.note])
            #expect(noteTextView.string == detail.highlight.note)
            #expect(dismissCount == 1)
            #expect(controller.isPresented == false)
            #expect(monitor.isMonitorInstalled == false)
        }

        // 2. Custom non-Command binding (⌥↩) saves once while TextEditor is focused
        do {
            let store = AppShortcutStore.makeEphemeralDefault()
            store.set(ShortcutKeyCombo(key: .return, modifiers: [.option]), for: .quickSave)

            let controller = QuickEditPanelController()
            defer { controller.dismiss() }

            var savedNotes: [String] = []
            var dismissCount = 0
            controller.present(
                for: detail,
                availableTags: tags,
                shortcutStore: store,
                language: .en,
                parentWindow: nil,
                onSave: { _, note, _ in savedNotes.append(note) },
                onDismiss: { dismissCount += 1 }
            )

            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            let monitor = try #require(
                descendants(of: contentView, matching: QuickEditSaveShortcutMonitorNSView.self).first
            )
            #expect(monitor.isMonitorInstalled == true)

            let noteTextView = try #require(
                descendants(of: contentView, matching: NSTextView.self)
                    .first(where: { $0.isEditable && $0.string == detail.highlight.note })
            )
            #expect(panel.makeFirstResponder(noteTextView) == true)

            let optionReturn = try makeKeyDownEvent(
                keyCode: UInt16(kVK_Return),
                modifiers: [.option],
                characters: "\r",
                windowNumber: panel.windowNumber
            )
            #expect(monitor.handleKeyEvent(optionReturn) == nil)
            renderWindow(panel)

            #expect(savedNotes == [detail.highlight.note])
            #expect(noteTextView.string == detail.highlight.note)
            #expect(dismissCount == 1)
            #expect(controller.isPresented == false)
            #expect(monitor.isMonitorInstalled == false)
        }
    }

    // MARK: - 9. Parent Window Close Teardown (Controller + BoardGridView)

    @Test("Closing parentWindow dismisses QuickEditPanel, detaches child window, tears down shortcut monitor, and allows BoardGridView reopen")
    func closingParentWindowDismissesQuickEditPanelAndCleansUpState() throws {
        _ = NSApplication.shared

        // Part 1: Standalone QuickEditPanelController
        do {
            let parentWindow = makeParentWindow()
            let controller = QuickEditPanelController()
            defer { controller.dismiss() }

            let (detail, tags) = makeSampleDetailAndTags()
            var dismissCount = 0
            controller.present(
                for: detail,
                availableTags: tags,
                shortcutStore: AppShortcutStore.makeEphemeralDefault(),
                language: .en,
                parentWindow: parentWindow,
                onSave: { _, _, _ in },
                onDismiss: { dismissCount += 1 }
            )

            let panel = try #require(controller.currentPanel)
            let contentView = try #require(panel.contentView)
            renderWindow(panel)

            let monitor = try #require(
                descendants(of: contentView, matching: QuickEditSaveShortcutMonitorNSView.self).first
            )
            #expect(monitor.isMonitorInstalled == true)
            #expect(parentWindow.childWindows?.contains(panel) == true)

            parentWindow.close()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.06))

            #expect(controller.isPresented == false)
            #expect(dismissCount == 1)
            #expect(parentWindow.childWindows?.contains(panel) != true)
            #expect(panel.contentView == nil)
            #expect(monitor.isMonitorInstalled == false)
        }

        // Part 2: BoardGridView hosted in parentWindow
        do {
            let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
            let source = CapturedSource(
                kind: .web,
                title: "Parent Close Source",
                url: "https://example.com/parent-close",
                filePath: nil,
                appName: "Safari",
                appBundleID: "com.apple.Safari",
                canonicalKey: "web:https://example.com/parent-close"
            )
            _ = try repo.saveCaptured(
                CapturedPayload(
                    quote: "Closing parent window tears down child panel cleanly.",
                    source: source,
                    capturedAt: Date(timeIntervalSince1970: 1_700_000_300)
                ),
                note: "Parent close test",
                tagNames: []
            )

            let vm = LibraryViewModel(repository: repo)
            vm.reload()

            let hostingController = NSHostingController(
                rootView: BoardGridView(vm: vm)
                    .frame(width: 900, height: 640)
                    .environment(\.appLanguage, .en)
            )
            hostingController.sceneBridgingOptions = .all
            let parentWindow = NSWindow(
                contentRect: NSRect(x: 100, y: 100, width: 900, height: 640),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            parentWindow.isReleasedWhenClosed = false
            parentWindow.contentViewController = hostingController
            parentWindow.orderBack(nil)
            renderWindow(parentWindow)
            defer { parentWindow.close() }

            let cardPoint = NSPoint(x: 180, y: 460)
            try doubleClickWindowPoint(cardPoint, in: parentWindow)
            renderWindow(parentWindow)

            let panel = try #require(parentWindow.childWindows?.compactMap { $0 as? NSPanel }.first)
            renderWindow(panel)
            let contentView = try #require(panel.contentView)
            let monitor = try #require(
                descendants(of: contentView, matching: QuickEditSaveShortcutMonitorNSView.self).first
            )
            #expect(monitor.isMonitorInstalled == true)

            // Close parent window -> child panel dismissed, detached, monitor removed, editingHighlight cleared
            parentWindow.close()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))

            #expect(parentWindow.childWindows?.contains(panel) != true)
            #expect(panel.contentView == nil)
            #expect(monitor.isMonitorInstalled == false)

            // Re-show parent window and double-click the exact same card -> reopens cleanly
            parentWindow.orderBack(nil)
            renderWindow(parentWindow)
            try doubleClickWindowPoint(cardPoint, in: parentWindow)
            renderWindow(parentWindow)

            let reopenedPanel = try #require(
                parentWindow.childWindows?.compactMap { $0 as? NSPanel }.first,
                "Expected reopening QuickEditPanel after parentWindow close to work cleanly"
            )
            #expect(reopenedPanel.contentView != nil)
        }
    }

    // MARK: - 10. Switching Card A -> Card B While QuickEditPanel Is Open

    @Test("BoardGridView switches QuickEditPanel cleanly from Card A to Card B without stale dismissal clobbering, and focuses already-open card")
    func boardGridViewSwitchesQuickEditPanelBetweenCardsCleanly() throws {
        _ = NSApplication.shared
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "Card Switching Source",
            url: "https://example.com/cards",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/cards"
        )
        _ = try repo.saveCaptured(
            CapturedPayload(
                quote: "Card B unique quote content",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_100)
            ),
            note: "Note B",
            tagNames: []
        )
        _ = try repo.saveCaptured(
            CapturedPayload(
                quote: "Card A unique quote content",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_200)
            ),
            note: "Note A",
            tagNames: []
        )

        let vm = LibraryViewModel(repository: repo)
        vm.reload()
        #expect(vm.highlights.count == 2)

        let hostingController = NSHostingController(
            rootView: BoardGridView(vm: vm)
                .frame(width: 900, height: 640)
                .environment(\.appLanguage, .en)
        )
        hostingController.sceneBridgingOptions = .all
        let parentWindow = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 900, height: 640),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        parentWindow.isReleasedWhenClosed = false
        parentWindow.contentViewController = hostingController
        parentWindow.orderBack(nil)
        renderWindow(parentWindow)
        defer { parentWindow.close() }

        // In 900pt wide BoardGridView (2 columns of ~420pt), Card A (left) is around x=200, Card B (right) around x=640
        let cardAPoint = NSPoint(x: 200, y: 460)
        let cardBPoint = NSPoint(x: 640, y: 460)

        // 1. Open Card A
        try doubleClickWindowPoint(cardAPoint, in: parentWindow)
        renderWindow(parentWindow)

        let panelA = try #require(parentWindow.childWindows?.compactMap { $0 as? NSPanel }.first)
        renderWindow(panelA)
        let textViewsA = descendants(of: try #require(panelA.contentView), matching: NSTextView.self)
        #expect(textViewsA.contains(where: { $0.string == "Card A unique quote content" }))

        // 2. Re-double-clicking already-open Card A keeps panel open and does not spawn duplicates
        try doubleClickWindowPoint(cardAPoint, in: parentWindow)
        renderWindow(parentWindow)
        let childPanelsAfterRefocus = parentWindow.childWindows?.compactMap { $0 as? NSPanel } ?? []
        #expect(childPanelsAfterRefocus.count == 1)
        #expect(childPanelsAfterRefocus.first === panelA)

        // 3. Double-click Card B while Card A is open -> updates to Card B without Card A's onDismiss clobbering it
        try doubleClickWindowPoint(cardBPoint, in: parentWindow)
        renderWindow(parentWindow)

        let childPanelsAfterSwitch = parentWindow.childWindows?.compactMap { $0 as? NSPanel } ?? []
        #expect(childPanelsAfterSwitch.count == 1)
        let panelB = try #require(childPanelsAfterSwitch.first)
        renderWindow(panelB)
        let textViewsB = descendants(of: try #require(panelB.contentView), matching: NSTextView.self)
        #expect(textViewsB.contains(where: { $0.string == "Card B unique quote content" }))
        #expect(!textViewsB.contains(where: { $0.string == "Card A unique quote content" }))

        // 4. Subsequent Save Changes on Card B persists and dismisses cleanly
        let saveProxy = try #require(hostedFooterActionProxies(in: panelB).last)
        clickViewCenter(saveProxy, in: panelB)
        renderWindow(panelB)
        renderWindow(parentWindow)
        #expect(parentWindow.childWindows?.contains(panelB) != true)
    }

    // MARK: - Helpers

    private func makeParentWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 160, y: 140, width: 1000, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.orderBack(nil)
        renderWindow(window)
        return window
    }

    private func makeSampleDetailAndTags(
        initialTags: [String]? = ["workflow"]
    ) -> (HighlightDetail, [CoreModel.Tag]) {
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
        let appliedTags = (initialTags ?? []).map {
            CoreModel.Tag(id: UUID(), name: $0, normalizedName: $0.lowercased())
        }
        return (
            HighlightDetail(highlight: highlight, source: source, tags: appliedTags),
            [workflowTag, typographyTag]
        )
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

    private func hostedHeaderActionProxies(in window: NSWindow) -> [NSView] {
        guard let contentView = window.contentView else { return [] }
        return hostedActionProxies(in: window).filter { view in
            !isInsideScrollView(view) && view.convert(view.bounds, to: nil).maxY > contentView.bounds.maxY - 64
        }
    }

    private func hostedFooterActionProxies(in window: NSWindow) -> [NSView] {
        hostedActionProxies(in: window)
            .filter { !isInsideScrollView($0) && $0.convert($0.bounds, to: nil).minY < 64 }
            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }

    private func isInsideScrollView(_ view: NSView) -> Bool {
        var current = view.superview
        while let parent = current {
            if parent is NSScrollView {
                return true
            }
            current = parent.superview
        }
        return false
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

    private func doubleClickWindowPoint(_ pointInWindow: NSPoint, in window: NSWindow) throws {
        let base = ProcessInfo.processInfo.systemUptime
        let down1 = try makeMouseEvent(type: .leftMouseDown, locationInWindow: pointInWindow, clickCount: 1, timestamp: base, window: window)
        let up1 = try makeMouseEvent(type: .leftMouseUp, locationInWindow: pointInWindow, clickCount: 1, timestamp: base + 0.02, window: window)
        let down2 = try makeMouseEvent(type: .leftMouseDown, locationInWindow: pointInWindow, clickCount: 2, timestamp: base + 0.08, window: window)
        let up2 = try makeMouseEvent(type: .leftMouseUp, locationInWindow: pointInWindow, clickCount: 2, timestamp: base + 0.10, window: window)
        window.sendEvent(down1)
        window.sendEvent(up1)
        window.sendEvent(down2)
        window.sendEvent(up2)
    }

    private func performDoubleClick(
        on view: WindowTitlebarInteractionNSView,
        at point: NSPoint,
        in window: NSWindow,
        baseTimestamp: TimeInterval
    ) throws {
        view.mouseDown(with: try makeMouseEvent(type: .leftMouseDown, locationInWindow: point, clickCount: 1, timestamp: baseTimestamp, window: window))
        view.mouseUp(with: try makeMouseEvent(type: .leftMouseUp, locationInWindow: point, clickCount: 1, timestamp: baseTimestamp + 0.03, window: window))
        view.mouseDown(with: try makeMouseEvent(type: .leftMouseDown, locationInWindow: point, clickCount: 2, timestamp: baseTimestamp + 0.09, window: window))
        view.mouseUp(with: try makeMouseEvent(type: .leftMouseUp, locationInWindow: point, clickCount: 2, timestamp: baseTimestamp + 0.12, window: window))
    }

    private func makeMouseEvent(
        type: NSEvent.EventType,
        locationInWindow: NSPoint,
        clickCount: Int,
        modifierFlags: NSEvent.ModifierFlags = [],
        timestamp: TimeInterval,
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
                eventNumber: 1,
                clickCount: clickCount,
                pressure: type == .leftMouseUp ? 0.0 : 1.0
            )
        )
    }

    private func makeKeyDownEvent(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags,
        characters: String,
        windowNumber: Int
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: windowNumber,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: keyCode
            )
        )
    }
}

private final class SpyDragTitlebarWindow: NSWindow {
    var zoomCallCount = 0
    var miniaturizeCallCount = 0

    init(contentRect: NSRect, styleMask: NSWindow.StyleMask) {
        super.init(contentRect: contentRect, styleMask: styleMask, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
    }

    override func performZoom(_ sender: Any?) {
        zoomCallCount += 1
    }

    override func performMiniaturize(_ sender: Any?) {
        miniaturizeCallCount += 1
    }
}
