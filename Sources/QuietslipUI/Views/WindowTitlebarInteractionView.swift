import AppKit
import SwiftUI

internal enum WindowTitlebarDoubleClickAction: Equatable, Sendable {
    case zoom
    case minimize
    case none
}

internal enum WindowTitlebarActionResolver {
    static func resolveDoubleClickAction(preference: String?) -> WindowTitlebarDoubleClickAction {
        guard let normalized = preference?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        else {
            return .zoom
        }

        switch normalized {
        case "none":
            return .none
        case "minimize":
            return .minimize
        case "maximize", "fill":
            return .zoom
        default:
            return .zoom
        }
    }
}

internal final class WindowTitlebarInteractionNSView: NSView {
    private static let dragHysteresisThreshold: CGFloat = 2.5
    private static let fallbackDoubleClickInterval: TimeInterval = 0.5

    var allowsDoubleClickAction: Bool = true {
        didSet {
            if !allowsDoubleClickAction {
                lastSingleClickDownTimestamp = nil
                isDoubleClickArmed = false
            }
        }
    }

    var doubleClickPreferenceProvider: () -> String? = {
        UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
    }

    var doubleClickIntervalProvider: () -> TimeInterval = {
        let interval = NSEvent.doubleClickInterval
        return interval > 0 ? interval : WindowTitlebarInteractionNSView.fallbackDoubleClickInterval
    }

    var performDragHandler: (NSWindow, NSEvent) -> Void = { window, event in
        window.performDrag(with: event)
    }

    private var pendingDragEvent: NSEvent?
    private var lastSingleClickDownTimestamp: TimeInterval?
    private var isDoubleClickArmed: Bool = false

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        resetInteractionState()
        super.viewWillMove(toWindow: newWindow)
    }

    override func mouseDown(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        guard event.type == .leftMouseDown,
              !event.modifierFlags.contains(.control),
              bounds.contains(localPoint)
        else {
            resetInteractionState()
            super.mouseDown(with: event)
            return
        }

        switch event.clickCount {
        case 1:
            pendingDragEvent = event
            lastSingleClickDownTimestamp = allowsDoubleClickAction ? event.timestamp : nil
            isDoubleClickArmed = false
        case 2:
            if allowsDoubleClickAction {
                pendingDragEvent = nil
                if let previousTimestamp = lastSingleClickDownTimestamp {
                    let elapsed = event.timestamp - previousTimestamp
                    let interval = doubleClickIntervalProvider()
                    isDoubleClickArmed = elapsed >= 0 && elapsed <= interval
                } else {
                    isDoubleClickArmed = false
                }
            } else {
                pendingDragEvent = event
                isDoubleClickArmed = false
            }
            lastSingleClickDownTimestamp = nil
        default:
            resetInteractionState()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if let downEvent = pendingDragEvent,
           let window,
           !window.styleMask.contains(.fullScreen),
           window.isMovable {
            let distance = hypot(
                event.locationInWindow.x - downEvent.locationInWindow.x,
                event.locationInWindow.y - downEvent.locationInWindow.y
            )
            guard distance >= Self.dragHysteresisThreshold else {
                return
            }

            resetInteractionState()
            performDragHandler(window, downEvent)
            return
        }

        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        pendingDragEvent = nil
        let shouldHandleDoubleClick = isDoubleClickArmed
        isDoubleClickArmed = false

        guard allowsDoubleClickAction,
              shouldHandleDoubleClick,
              event.clickCount == 2,
              !event.modifierFlags.contains(.control),
              let window,
              window.attachedSheet == nil,
              !window.styleMask.contains(.fullScreen)
        else {
            super.mouseUp(with: event)
            return
        }

        let localPoint = convert(event.locationInWindow, from: nil)
        guard bounds.contains(localPoint) else {
            super.mouseUp(with: event)
            return
        }

        switch WindowTitlebarActionResolver.resolveDoubleClickAction(
            preference: doubleClickPreferenceProvider()
        ) {
        case .zoom:
            if window.styleMask.contains(.resizable) {
                window.performZoom(nil)
            }
        case .minimize:
            if window.styleMask.contains(.miniaturizable) {
                window.performMiniaturize(nil)
            }
        case .none:
            break
        }
    }

    private func resetInteractionState() {
        pendingDragEvent = nil
        lastSingleClickDownTimestamp = nil
        isDoubleClickArmed = false
    }
}

internal struct WindowTitlebarInteractionView: NSViewRepresentable {
    let allowsDoubleClickAction: Bool

    init(allowsDoubleClickAction: Bool = true) {
        self.allowsDoubleClickAction = allowsDoubleClickAction
    }

    func makeNSView(context: Context) -> WindowTitlebarInteractionNSView {
        let view = WindowTitlebarInteractionNSView(frame: .zero)
        view.allowsDoubleClickAction = allowsDoubleClickAction
        return view
    }

    func updateNSView(_ nsView: WindowTitlebarInteractionNSView, context: Context) {
        nsView.allowsDoubleClickAction = allowsDoubleClickAction
    }
}
