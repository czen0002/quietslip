import AppKit
import AppLocalization
import SwiftUI

internal struct SingleSourceHeaderTooltipContext: Equatable, Sendable {
    let fullSourceTitle: String
    let displayedHeaderTitle: String
    let sourcePrefixTitle: String
    let hasTrailingSegments: Bool
}

internal struct LibraryHeaderTitleView: View {
    @ObservedObject private var vm: LibraryViewModel
    private let tooltipTargetID: String
    private let onTruncationStateChanged: ((Bool) -> Void)?

    @Environment(\.appLanguage) private var language
    @Environment(\.floatingTooltipControllerOverride) private var tooltipControllerOverride

    @StateObject private var headerAnchorBox = TooltipAnchorBox()
    @State private var isHeaderSourceTruncated: Bool = false
    @State private var isHeaderHovered: Bool = false

    private var tooltipController: FloatingTooltipPanelController {
        tooltipControllerOverride ?? .shared
    }

    @MainActor
    init(
        vm: LibraryViewModel,
        tooltipTargetID: String,
        onTruncationStateChanged: ((Bool) -> Void)? = nil
    ) {
        self.vm = vm
        self.tooltipTargetID = tooltipTargetID
        self.onTruncationStateChanged = onTruncationStateChanged
    }

    @MainActor
    static func singleSourceHeaderTooltipContext(
        for vm: LibraryViewModel,
        language: ResolvedLanguage?
    ) -> SingleSourceHeaderTooltipContext? {
        guard let activeSource = vm.activeSourceSummary else {
            return nil
        }
        let fullSourceTitle = activeSource.source.title
        guard !fullSourceTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        var prefixSegments: [String] = []
        switch vm.filter.annotationScope {
        case .all:
            break
        case .annotated:
            prefixSegments.append(L10n.Sidebar.annotated(language: language))
        case .unannotated:
            prefixSegments.append(L10n.Sidebar.unannotated(language: language))
        }
        prefixSegments.append(fullSourceTitle)

        return SingleSourceHeaderTooltipContext(
            fullSourceTitle: fullSourceTitle,
            displayedHeaderTitle: vm.headerTitle(language: language),
            sourcePrefixTitle: prefixSegments.joined(separator: " · "),
            hasTrailingSegments: !vm.filter.tagIDs.isEmpty
        )
    }

    @MainActor
    static func syncHeaderTooltip(
        targetID: String,
        isHovered: Bool,
        isTruncated: Bool,
        context: SingleSourceHeaderTooltipContext?,
        anchorView: NSView?,
        controller: FloatingTooltipPanelController
    ) {
        guard isHovered, isTruncated, let context else {
            if !isHovered {
                controller.hoverExited(targetID: targetID)
            } else {
                controller.dismiss(targetID: targetID)
            }
            return
        }

        if controller.activeTargetID == targetID || controller.pendingTargetID == targetID {
            controller.updateTargetIfActive(
                targetID: targetID,
                text: context.fullSourceTitle,
                isTruncated: true,
                placement: .below,
                anchorView: anchorView
            )
        } else {
            controller.hoverEntered(
                targetID: targetID,
                text: context.fullSourceTitle,
                placement: .below,
                anchorView: anchorView
            )
        }
    }

    var body: some View {
        let headerTitle = vm.headerTitle(language: language)
        let tooltipContext = Self.singleSourceHeaderTooltipContext(for: vm, language: language)

        Text(headerTitle)
            .sageText(.titleLg, color: SageColors.onSurface)
            .lineLimit(1)
            .truncationMode(.tail)
            .observeSingleLineTruncation(
                text: tooltipContext?.displayedHeaderTitle ?? headerTitle,
                style: .titleLg,
                prefixText: tooltipContext?.sourcePrefixTitle,
                hasTrailingSegments: tooltipContext?.hasTrailingSegments ?? false
            ) { truncated in
                isHeaderSourceTruncated = truncated
                onTruncationStateChanged?(truncated)
            }
            .contentShape(Rectangle())
            .onHover { hovering in
                isHeaderHovered = hovering
                Self.syncHeaderTooltip(
                    targetID: tooltipTargetID,
                    isHovered: hovering,
                    isTruncated: isHeaderSourceTruncated,
                    context: tooltipContext,
                    anchorView: headerAnchorBox.view,
                    controller: tooltipController
                )
            }
            .background(TooltipAnchorView(anchorBox: headerAnchorBox))
            .onChange(of: isHeaderSourceTruncated) { _, newValue in
                Self.syncHeaderTooltip(
                    targetID: tooltipTargetID,
                    isHovered: isHeaderHovered,
                    isTruncated: newValue,
                    context: tooltipContext,
                    anchorView: headerAnchorBox.view,
                    controller: tooltipController
                )
            }
            .onChange(of: tooltipContext) { _, newContext in
                Self.syncHeaderTooltip(
                    targetID: tooltipTargetID,
                    isHovered: isHeaderHovered,
                    isTruncated: isHeaderSourceTruncated,
                    context: newContext,
                    anchorView: headerAnchorBox.view,
                    controller: tooltipController
                )
            }
            .onChange(of: vm.isSidebarCollapsed) { _, _ in
                tooltipController.dismiss(targetID: tooltipTargetID)
            }
            .onDisappear {
                isHeaderHovered = false
                tooltipController.dismiss(targetID: tooltipTargetID)
            }
    }
}
