import AppKit
import SwiftUI

// MARK: - Tooltip Controller Environment Override

private struct FloatingTooltipControllerOverrideKey: EnvironmentKey {
    static let defaultValue: FloatingTooltipPanelController? = nil
}

extension EnvironmentValues {
    internal var floatingTooltipControllerOverride: FloatingTooltipPanelController? {
        get { self[FloatingTooltipControllerOverrideKey.self] }
        set { self[FloatingTooltipControllerOverrideKey.self] = newValue }
    }
}

// MARK: - Non-Intercepting Anchor Bridge

@MainActor
internal final class TooltipAnchorBox: ObservableObject {
    weak var view: NSView?

    init() {}
}

private final class PassThroughAnchorNSView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

internal struct TooltipAnchorView: NSViewRepresentable {
    let anchorBox: TooltipAnchorBox

    init(anchorBox: TooltipAnchorBox) {
        self.anchorBox = anchorBox
    }

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughAnchorNSView(frame: .zero)
        anchorBox.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if anchorBox.view !== nsView {
            anchorBox.view = nsView
        }
    }
}

// MARK: - Single-Line Truncation Observer

private struct RenderedTextWidthPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct IntrinsicTextWidthPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct PrefixTextWidthPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

internal struct SingleLineTruncationObserver: ViewModifier {
    let measuredText: String
    let style: SageTextStyle
    let prefixText: String?
    let hasTrailingSegments: Bool
    let onTruncationChanged: (Bool) -> Void

    @State private var renderedWidth: CGFloat = 0
    @State private var intrinsicWidth: CGFloat = 0
    @State private var prefixWidth: CGFloat = 0
    @State private var lastEmittedTruncation: Bool?

    init(
        measuredText: String,
        style: SageTextStyle,
        prefixText: String? = nil,
        hasTrailingSegments: Bool = false,
        onTruncationChanged: @escaping (Bool) -> Void
    ) {
        self.measuredText = measuredText
        self.style = style
        self.prefixText = prefixText
        self.hasTrailingSegments = hasTrailingSegments
        self.onTruncationChanged = onTruncationChanged
    }

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .preference(
                            key: RenderedTextWidthPreferenceKey.self,
                            value: proxy.size.width
                        )
                }
            )
            .background(
                ZStack(alignment: .leading) {
                    Text(measuredText)
                        .sageText(style)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .background(
                            GeometryReader { proxy in
                                Color.clear
                                    .preference(
                                        key: IntrinsicTextWidthPreferenceKey.self,
                                        value: proxy.size.width
                                    )
                            }
                        )

                    if let prefixText {
                        Text(prefixText)
                            .sageText(style)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .background(
                                GeometryReader { proxy in
                                    Color.clear
                                        .preference(
                                            key: PrefixTextWidthPreferenceKey.self,
                                            value: proxy.size.width
                                        )
                                }
                            )
                    }
                }
                .hidden()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            )
            .onPreferenceChange(RenderedTextWidthPreferenceKey.self) { newWidth in
                renderedWidth = newWidth
                emitTruncationIfNeeded(rendered: newWidth)
            }
            .onPreferenceChange(IntrinsicTextWidthPreferenceKey.self) { newWidth in
                intrinsicWidth = newWidth
                emitTruncationIfNeeded(intrinsic: newWidth)
            }
            .onPreferenceChange(PrefixTextWidthPreferenceKey.self) { newWidth in
                prefixWidth = newWidth
                emitTruncationIfNeeded(prefix: newWidth)
            }
            .onAppear {
                emitTruncationIfNeeded()
            }
            .onChange(of: measuredText) { _, _ in
                emitTruncationIfNeeded()
            }
            .onChange(of: style) { _, _ in
                emitTruncationIfNeeded()
            }
            .onChange(of: prefixText) { _, newPrefix in
                if newPrefix == nil {
                    prefixWidth = 0
                    emitTruncationIfNeeded(prefix: 0)
                } else {
                    emitTruncationIfNeeded()
                }
            }
            .onChange(of: hasTrailingSegments) { _, _ in
                emitTruncationIfNeeded()
            }
    }

    private func emitTruncationIfNeeded(
        rendered: CGFloat? = nil,
        intrinsic: CGFloat? = nil,
        prefix: CGFloat? = nil
    ) {
        let resolvedRendered = rendered ?? renderedWidth
        let resolvedIntrinsic = intrinsic ?? intrinsicWidth
        let resolvedPrefix = prefix ?? prefixWidth

        let isTruncated: Bool
        if prefixText != nil {
            isTruncated = TextTruncationEvaluator.isSingleSourceHeaderTruncated(
                fullHeaderIntrinsicWidth: resolvedIntrinsic,
                sourcePrefixIntrinsicWidth: resolvedPrefix,
                renderedWidth: resolvedRendered,
                hasTrailingSegments: hasTrailingSegments
            )
        } else {
            isTruncated = TextTruncationEvaluator.isTruncated(
                intrinsicWidth: resolvedIntrinsic,
                renderedWidth: resolvedRendered
            )
        }

        if lastEmittedTruncation != isTruncated {
            lastEmittedTruncation = isTruncated
            onTruncationChanged(isTruncated)
        }
    }
}

internal extension View {
    func observeSingleLineTruncation(
        text: String,
        style: SageTextStyle,
        prefixText: String? = nil,
        hasTrailingSegments: Bool = false,
        onChange: @escaping (Bool) -> Void
    ) -> some View {
        modifier(
            SingleLineTruncationObserver(
                measuredText: text,
                style: style,
                prefixText: prefixText,
                hasTrailingSegments: hasTrailingSegments,
                onTruncationChanged: onChange
            )
        )
    }
}
