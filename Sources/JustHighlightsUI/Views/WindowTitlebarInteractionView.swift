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
    var doubleClickPreferenceProvider: () -> String? = {
        UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
    }

    var performDragHandler: (NSWindow, NSEvent) -> Void = { window, event in
        window.performDrag(with: event)
    }

    private var pendingDragEvent: NSEvent?

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        guard !event.modifierFlags.contains(.control) else {
            pendingDragEvent = nil
            super.mouseDown(with: event)
            return
        }

        if event.clickCount == 1 {
            pendingDragEvent = event
        } else {
            pendingDragEvent = nil
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if let downEvent = pendingDragEvent,
           let window,
           !window.styleMask.contains(.fullScreen),
           window.isMovable {
            pendingDragEvent = nil
            performDragHandler(window, downEvent)
            return
        }

        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        pendingDragEvent = nil

        guard event.clickCount == 2,
              !event.modifierFlags.contains(.control),
              let window,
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
}

internal struct WindowTitlebarInteractionView: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowTitlebarInteractionNSView {
        WindowTitlebarInteractionNSView(frame: .zero)
    }

    func updateNSView(_ nsView: WindowTitlebarInteractionNSView, context: Context) {}
}
