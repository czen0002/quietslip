import AppKit
import AppLocalization
import CaptureCoordinator
import CoreModel
import Storage
import SwiftUI

internal enum LibraryEmptyStateKind: Equatable, Sendable {
    case emptyLibrary
    case emptyFiltered
    case emptySearch(hasActiveFilters: Bool)

    static func resolve(searchQuery: String, filter: HighlightFilter) -> LibraryEmptyStateKind {
        let hasQuery = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasQuery {
            return .emptySearch(hasActiveFilters: filter.hasActiveFilters)
        }
        return filter.hasActiveFilters ? .emptyFiltered : .emptyLibrary
    }
}

enum WorkspacePaneHeaderID: Hashable, Sendable {
    case highlightListSubheader
    case highlightListDivider
    case inspectorToolbar
    case inspectorDivider
    case boardSubheader
    case boardSubheaderDivider
    case boardFooterDivider
    case boardFooterBar
    case sidebarFooterDivider
    case sidebarFooterBar
}

struct WorkspacePaneHeaderFramesKey: PreferenceKey {
    static let defaultValue: [WorkspacePaneHeaderID: CGRect] = [:]

    static func reduce(
        value: inout [WorkspacePaneHeaderID: CGRect],
        nextValue: () -> [WorkspacePaneHeaderID: CGRect]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

internal struct HighlightListCardFramesKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]

    static func reduce(
        value: inout [UUID: CGRect],
        nextValue: () -> [UUID: CGRect]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct ReportHighlightListCardFramesKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

internal extension EnvironmentValues {
    var reportHighlightListCardFrames: Bool {
        get { self[ReportHighlightListCardFramesKey.self] }
        set { self[ReportHighlightListCardFramesKey.self] = newValue }
    }
}

extension View {
    func reportWorkspacePaneHeaderFrame(_ id: WorkspacePaneHeaderID) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: WorkspacePaneHeaderFramesKey.self,
                    value: [id: proxy.frame(in: .global)]
                )
            }
        )
    }

    @ViewBuilder
    func reportHighlightListCardFrame(_ id: UUID, enabled: Bool) -> some View {
        if enabled {
            background(
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: HighlightListCardFramesKey.self,
                        value: [id: proxy.frame(in: .global)]
                    )
                }
            )
        } else {
            self
        }
    }
}

// MARK: - Highlight List Interaction Resolution

internal struct HighlightListSelectionResult: Equatable, Sendable {
    let selectedIDs: Set<UUID>
    let anchorID: UUID?
    let focusID: UUID?
}

internal enum HighlightListNavigationDirection: Equatable, Sendable {
    case up
    case down
}

internal enum HighlightListKeyAction: Equatable, Sendable {
    case navigate(direction: HighlightListNavigationDirection, isShiftPressed: Bool)
    case selectAll
    case clearSelection
}

internal enum HighlightListInteractionResolver {
    static func resolveKeyPress(
        key: KeyEquivalent,
        characters: String,
        modifiers: EventModifiers,
        phase: KeyPress.Phases
    ) -> HighlightListKeyAction? {
        let disallowedArrowModifiers: EventModifiers = [.command, .option, .control]

        if key == .upArrow || key == .downArrow {
            guard phase == .down || phase == .repeat,
                  modifiers.intersection(disallowedArrowModifiers).isEmpty else {
                return nil
            }
            let direction: HighlightListNavigationDirection = (key == .upArrow) ? .up : .down
            return .navigate(direction: direction, isShiftPressed: modifiers.contains(.shift))
        }

        if key == .escape {
            let disallowedEscapeModifiers: EventModifiers = [.command, .option, .control, .shift]
            guard phase == .down,
                  modifiers.intersection(disallowedEscapeModifiers).isEmpty else {
                return nil
            }
            return .clearSelection
        }

        if phase == .down,
           modifiers == .command,
           characters.lowercased() == "a" {
            return .selectAll
        }

        return nil
    }
    static func nextSelection(
        current: Set<UUID>,
        clickedID: UUID,
        orderedIDs: [UUID],
        modifiers: NSEvent.ModifierFlags,
        anchorID: UUID?
    ) -> HighlightListSelectionResult {
        let isShift = modifiers.contains(.shift)
        let isCommand = modifiers.contains(.command)

        if isShift {
            let effectiveAnchorID: UUID
            if let anchorID, orderedIDs.contains(anchorID) {
                effectiveAnchorID = anchorID
            } else if let firstSelected = orderedIDs.first(where: { current.contains($0) }) {
                effectiveAnchorID = firstSelected
            } else {
                effectiveAnchorID = clickedID
            }

            if let anchorIndex = orderedIDs.firstIndex(of: effectiveAnchorID),
               let clickedIndex = orderedIDs.firstIndex(of: clickedID) {
                let lower = min(anchorIndex, clickedIndex)
                let upper = max(anchorIndex, clickedIndex)
                let rangeIDs = Set(orderedIDs[lower...upper])
                let targetIDs = isCommand ? current.union(rangeIDs) : rangeIDs
                return HighlightListSelectionResult(
                    selectedIDs: targetIDs,
                    anchorID: effectiveAnchorID,
                    focusID: clickedID
                )
            }

            let targetIDs = isCommand ? current.union([clickedID]) : [clickedID]
            return HighlightListSelectionResult(
                selectedIDs: targetIDs,
                anchorID: clickedID,
                focusID: clickedID
            )
        }

        if isCommand {
            var nextSelectedIDs = current
            let wasPresent = nextSelectedIDs.contains(clickedID)
            if wasPresent {
                nextSelectedIDs.remove(clickedID)
            } else {
                nextSelectedIDs.insert(clickedID)
            }

            let nextAnchor: UUID?
            let nextFocus: UUID?
            if !wasPresent {
                nextAnchor = clickedID
                nextFocus = clickedID
            } else if nextSelectedIDs.isEmpty {
                nextAnchor = nil
                nextFocus = nil
            } else if let anchorID, nextSelectedIDs.contains(anchorID) {
                nextAnchor = anchorID
                nextFocus = anchorID
            } else {
                let fallback = orderedIDs.first(where: { nextSelectedIDs.contains($0) })
                    ?? nextSelectedIDs.first
                nextAnchor = fallback
                nextFocus = fallback
            }

            return HighlightListSelectionResult(
                selectedIDs: nextSelectedIDs,
                anchorID: nextAnchor,
                focusID: nextFocus
            )
        }

        return HighlightListSelectionResult(
            selectedIDs: [clickedID],
            anchorID: clickedID,
            focusID: clickedID
        )
    }

    static func contextMenuTargetIDs(
        forClickedID clickedID: UUID,
        selectedIDs: Set<UUID>,
        orderedIDs: [UUID]
    ) -> Set<UUID> {
        if selectedIDs.count > 1 && selectedIDs.contains(clickedID) {
            let validSelected = selectedIDs.intersection(orderedIDs)
            if validSelected.count > 1 {
                return validSelected
            }
        }
        return [clickedID]
    }

    static func nextSelectionForArrowKey(
        direction: HighlightListNavigationDirection,
        current: Set<UUID>,
        orderedIDs: [UUID],
        isShiftPressed: Bool,
        anchorID: UUID?,
        focusID: UUID?
    ) -> HighlightListSelectionResult {
        guard !orderedIDs.isEmpty else {
            return HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil)
        }

        let currentFocusIndex: Int?
        if let focusID, current.contains(focusID), let idx = orderedIDs.firstIndex(of: focusID) {
            currentFocusIndex = idx
        } else if let anchorID, current.contains(anchorID), let idx = orderedIDs.firstIndex(of: anchorID) {
            currentFocusIndex = idx
        } else if !current.isEmpty {
            switch direction {
            case .down:
                currentFocusIndex = orderedIDs.lastIndex(where: { current.contains($0) })
            case .up:
                currentFocusIndex = orderedIDs.firstIndex(where: { current.contains($0) })
            }
        } else {
            currentFocusIndex = nil
        }

        guard let startIndex = currentFocusIndex else {
            let initialID: UUID = switch direction {
            case .down: orderedIDs[0]
            case .up: orderedIDs[orderedIDs.count - 1]
            }
            return HighlightListSelectionResult(
                selectedIDs: [initialID],
                anchorID: initialID,
                focusID: initialID
            )
        }

        let targetIndex: Int = switch direction {
        case .up: max(0, startIndex - 1)
        case .down: min(orderedIDs.count - 1, startIndex + 1)
        }
        let targetID = orderedIDs[targetIndex]

        if isShiftPressed {
            let effectiveAnchorID: UUID
            if let anchorID, current.contains(anchorID), orderedIDs.contains(anchorID) {
                effectiveAnchorID = anchorID
            } else {
                effectiveAnchorID = orderedIDs[startIndex]
            }
            let anchorIndex = orderedIDs.firstIndex(of: effectiveAnchorID) ?? startIndex
            let lower = min(anchorIndex, targetIndex)
            let upper = max(anchorIndex, targetIndex)
            let rangeIDs = Set(orderedIDs[lower...upper])
            return HighlightListSelectionResult(
                selectedIDs: rangeIDs,
                anchorID: effectiveAnchorID,
                focusID: targetID
            )
        }

        return HighlightListSelectionResult(
            selectedIDs: [targetID],
            anchorID: targetID,
            focusID: targetID
        )
    }

    static func selectAll(orderedIDs: [UUID]) -> HighlightListSelectionResult {
        guard let firstID = orderedIDs.first, let lastID = orderedIDs.last else {
            return HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil)
        }
        return HighlightListSelectionResult(
            selectedIDs: Set(orderedIDs),
            anchorID: firstID,
            focusID: lastID
        )
    }

    static func clearSelection() -> HighlightListSelectionResult {
        HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil)
    }

    static func nextSelectionForEmptyAreaClick(
        current: Set<UUID>,
        modifiers: NSEvent.ModifierFlags,
        anchorID: UUID?,
        focusID: UUID?
    ) -> HighlightListSelectionResult {
        if modifiers.intersection([.command, .shift]).isEmpty {
            return clearSelection()
        }
        return HighlightListSelectionResult(
            selectedIDs: current,
            anchorID: anchorID,
            focusID: focusID
        )
    }

    static func syncedAnchorAndFocus(
        currentAnchor: UUID?,
        currentFocus: UUID?,
        selectedIDs: Set<UUID>,
        orderedIDs: [UUID]
    ) -> (anchorID: UUID?, focusID: UUID?) {
        let validOrderedSelected = orderedIDs.filter { selectedIDs.contains($0) }
        guard !validOrderedSelected.isEmpty else {
            return (nil, nil)
        }
        if validOrderedSelected.count == 1, let onlyID = validOrderedSelected.first {
            return (onlyID, onlyID)
        }
        let validSet = Set(validOrderedSelected)
        let resolvedAnchor: UUID
        if let currentAnchor, validSet.contains(currentAnchor) {
            resolvedAnchor = currentAnchor
        } else {
            resolvedAnchor = validOrderedSelected[0]
        }
        let resolvedFocus: UUID
        if let currentFocus, validSet.contains(currentFocus) {
            resolvedFocus = currentFocus
        } else {
            resolvedFocus = resolvedAnchor
        }
        return (resolvedAnchor, resolvedFocus)
    }
}

public struct HighlightListView: View {
    internal static let headerSourceTooltipTargetID = "highlightList.header.source"

    @ObservedObject private var vm: LibraryViewModel
    @ObservedObject private var shortcutStore: AppShortcutStore
    @Environment(\.undoManager) private var undoManager
    @Environment(\.appLanguage) private var language
    @Environment(\.reportHighlightListCardFrames) private var reportCardFrames

    @State private var pendingDeleteIDs: Set<UUID> = []
    @State private var isConfirmingDelete: Bool = false
    @State private var anchorHighlightID: UUID?
    @State private var focusHighlightID: UUID?
    @FocusState private var isListFocused: Bool

    @MainActor
    public init(
        vm: LibraryViewModel,
        shortcutStore: AppShortcutStore? = nil
    ) {
        self.vm = vm
        self.shortcutStore = shortcutStore ?? .makeEphemeralDefault()
    }

    @MainActor
    internal static func singleSourceHeaderTooltipContext(
        for vm: LibraryViewModel,
        language: ResolvedLanguage?
    ) -> SingleSourceHeaderTooltipContext? {
        LibraryHeaderTitleView.singleSourceHeaderTooltipContext(for: vm, language: language)
    }

    @MainActor
    internal static func syncHeaderTooltip(
        isHovered: Bool,
        isTruncated: Bool,
        context: SingleSourceHeaderTooltipContext?,
        anchorView: NSView?,
        controller: FloatingTooltipPanelController
    ) {
        LibraryHeaderTitleView.syncHeaderTooltip(
            targetID: headerSourceTooltipTargetID,
            isHovered: isHovered,
            isTruncated: isTruncated,
            context: context,
            anchorView: anchorView,
            controller: controller
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            streamSubheader
                .reportWorkspacePaneHeaderFrame(.highlightListSubheader)

            Rectangle()
                .fill(SageColors.outlineVariant)
                .frame(height: SageBorder.hairline)
                .reportWorkspacePaneHeaderFrame(.highlightListDivider)

            Group {
                if vm.highlights.isEmpty {
                    emptyStateView
                } else {
                    streamListView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SageColors.surfaceContainerLow)
        .alert(
            pendingDeleteIDs.count > 1
                ? L10n.HighlightList.deleteSelectedHighlights(language: language)
                : L10n.HighlightList.deleteHighlight(language: language),
            isPresented: $isConfirmingDelete
        ) {
            Button(L10n.App.cancel(language: language), role: .cancel) {}
            Button(L10n.App.delete(language: language), role: .destructive) {
                let ids = pendingDeleteIDs
                vm.deleteHighlights(ids: ids)
            }
        } message: {
            if pendingDeleteIDs.count > 1 {
                Text(L10n.HighlightList.deleteMultipleMessage(pendingDeleteIDs.count, language: language))
            } else {
                Text(L10n.HighlightList.deleteSingleMessage(language: language))
            }
        }
    }

    private var streamSubheader: some View {
        HStack(spacing: SageSpacing.gutterSM) {
            HStack(alignment: .firstTextBaseline, spacing: SageSpacing.gutterSM) {
                LibraryHeaderTitleView(
                    vm: vm,
                    tooltipTargetID: Self.headerSourceTooltipTargetID
                )

                Text(L10n.MainWindow.highlightCount(vm.highlights.count, language: language))
                    .sageText(.monoSm, color: SageColors.onSurfaceVariant, tabularNums: true)
                    .lineLimit(1)
                    .fixedSize()
            }

            Spacer(minLength: SageSpacing.gutterSM)
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .frame(height: MainWindowLayout.paneHeaderHeight)
        .background(SageColors.surfaceContainerLow)
    }

    private var streamListView: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(vm.highlights) { detail in
                        let isSelected = vm.selectedHighlightIDs.contains(detail.id)
                        HighlightListCardView(
                            detail: detail,
                            isSelected: isSelected
                        )
                        .id(detail.id)
                        .background(HighlightListCardClickTargetView(highlightID: detail.id))
                        .reportHighlightListCardFrame(detail.id, enabled: reportCardFrames)
                        .accessibilityAction {
                            isListFocused = true
                            handleCardClick(detail.id, modifiers: currentClickModifiers)
                        }
                        .contextMenu {
                            let targetIDs = HighlightListInteractionResolver.contextMenuTargetIDs(
                                forClickedID: detail.id,
                                selectedIDs: vm.selectedHighlightIDs,
                                orderedIDs: vm.highlights.map(\.id)
                            )
                            highlightContextMenu(for: targetIDs)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SageColors.surfaceContainerLow)
            .background(
                HighlightListClickCoordinatorView(
                    onCardClick: { highlightID, modifiers in
                        isListFocused = true
                        handleCardClick(highlightID, modifiers: modifiers)
                    },
                    onEmptyAreaClick: { modifiers in
                        isListFocused = true
                        handleEmptyAreaClick(modifiers: modifiers)
                    }
                )
            )
            .focusable()
            .focused($isListFocused)
            .focusEffectDisabled()
            .onKeyPress(phases: [.down, .repeat]) { keyPress in
                handleKeyPress(keyPress, scrollProxy: scrollProxy)
            }
            .background {
                if isListFocused && !vm.highlights.isEmpty {
                    Button(action: handleSelectAll) {
                        EmptyView()
                    }
                    .keyboardShortcut("a", modifiers: .command)
                    .opacity(0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onAppear {
                syncAnchorAndFocus(orderedHighlightIDs: vm.highlights.map(\.id))
                handlePendingScrollIfNeeded(using: scrollProxy)
            }
            .onChange(of: vm.scrollRequest) { _, _ in
                handlePendingScrollIfNeeded(using: scrollProxy)
            }
            .onChange(of: vm.selectedHighlightIDs) { _, _ in
                syncAnchorAndFocus(orderedHighlightIDs: vm.highlights.map(\.id))
            }
            .onChange(of: vm.highlights.map(\.id)) { _, newIDs in
                syncAnchorAndFocus(orderedHighlightIDs: newIDs)
            }
        }
    }

    @ViewBuilder
    private func highlightContextMenu(for targetIDs: Set<UUID>) -> some View {
        Button(L10n.HighlightList.mergeSelected(language: language)) {
            vm.selectedHighlightIDs = targetIDs
            vm.mergeSelected(undoManager: undoManager)
        }
        .disabled(!vm.canMerge(ids: targetIDs))

        if targetIDs.count == 1, let id = targetIDs.first {
            Divider()

            Button(L10n.HighlightList.copyText(language: language)) {
                _ = vm.copyHighlightText(id: id)
            }

            Button(L10n.HighlightList.deleteHighlight(language: language), role: .destructive) {
                pendingDeleteIDs = [id]
                isConfirmingDelete = true
            }
        } else if targetIDs.count > 1 {
            Divider()

            Button(L10n.HighlightList.deleteSelectedHighlights(language: language), role: .destructive) {
                pendingDeleteIDs = targetIDs
                isConfirmingDelete = true
            }
        }
    }

    private func handleCardClick(
        _ highlightID: UUID,
        modifiers: NSEvent.ModifierFlags
    ) {
        let result = HighlightListInteractionResolver.nextSelection(
            current: vm.selectedHighlightIDs,
            clickedID: highlightID,
            orderedIDs: vm.highlights.map(\.id),
            modifiers: modifiers,
            anchorID: anchorHighlightID
        )
        applySelectionResult(result)
    }

    private func handleEmptyAreaClick(modifiers: NSEvent.ModifierFlags) {
        let result = HighlightListInteractionResolver.nextSelectionForEmptyAreaClick(
            current: vm.selectedHighlightIDs,
            modifiers: modifiers,
            anchorID: anchorHighlightID,
            focusID: focusHighlightID
        )
        applySelectionResult(result)
    }

    private var currentClickModifiers: NSEvent.ModifierFlags {
        NSApp?.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
    }

    private func handleKeyPress(
        _ keyPress: KeyPress,
        scrollProxy: ScrollViewProxy
    ) -> KeyPress.Result {
        guard isListFocused, !isTextInputFirstResponder else {
            return .ignored
        }

        guard let action = HighlightListInteractionResolver.resolveKeyPress(
            key: keyPress.key,
            characters: keyPress.characters,
            modifiers: keyPress.modifiers,
            phase: keyPress.phase
        ) else {
            return .ignored
        }

        switch action {
        case .navigate(let direction, let isShiftPressed):
            let result = HighlightListInteractionResolver.nextSelectionForArrowKey(
                direction: direction,
                current: vm.selectedHighlightIDs,
                orderedIDs: vm.highlights.map(\.id),
                isShiftPressed: isShiftPressed,
                anchorID: anchorHighlightID,
                focusID: focusHighlightID
            )
            applySelectionResult(result)
            if let focusID = result.focusID {
                scrollProxy.scrollTo(focusID)
            }
            return .handled

        case .selectAll:
            handleSelectAll()
            return .handled

        case .clearSelection:
            guard !vm.selectedHighlightIDs.isEmpty else {
                return .ignored
            }
            applySelectionResult(HighlightListInteractionResolver.clearSelection())
            return .handled
        }
    }

    private func handleSelectAll() {
        guard isListFocused, !isTextInputFirstResponder else { return }
        let result = HighlightListInteractionResolver.selectAll(orderedIDs: vm.highlights.map(\.id))
        applySelectionResult(result)
    }

    private var isTextInputFirstResponder: Bool {
        NSApp?.keyWindow?.firstResponder is NSTextView
    }

    private func applySelectionResult(_ result: HighlightListSelectionResult) {
        anchorHighlightID = result.anchorID
        focusHighlightID = result.focusID
        if vm.selectedHighlightIDs != result.selectedIDs {
            vm.selectedHighlightIDs = result.selectedIDs
        }
    }

    private func syncAnchorAndFocus(orderedHighlightIDs: [UUID]) {
        let synced = HighlightListInteractionResolver.syncedAnchorAndFocus(
            currentAnchor: anchorHighlightID,
            currentFocus: focusHighlightID,
            selectedIDs: vm.selectedHighlightIDs,
            orderedIDs: orderedHighlightIDs
        )
        anchorHighlightID = synced.anchorID
        focusHighlightID = synced.focusID
    }

    private func handlePendingScrollIfNeeded(using scrollProxy: ScrollViewProxy) {
        guard let request = vm.scrollRequest else { return }
        vm.consumeScrollRequest(id: request.id)
        guard vm.highlights.contains(where: { $0.id == request.highlightID }) else { return }
        DispatchQueue.main.async {
            scrollProxy.scrollTo(request.highlightID, anchor: .center)
        }
    }

    private var emptyStateView: some View {
        let emptyState = LibraryEmptyStateKind.resolve(
            searchQuery: vm.searchQuery,
            filter: vm.filter
        )
        let quickSaveShortcut = shortcutStore.displayString(for: .captureSilent)
            .flatMap { $0.isEmpty ? nil : $0 }
        let captureWithNoteShortcut = shortcutStore.displayString(for: .captureWithNote)
            .flatMap { $0.isEmpty ? nil : $0 }

        let iconName: String
        let iconColor: Color
        let title: String
        let description: String

        switch emptyState {
        case .emptySearch:
            iconName = "magnifyingglass"
            iconColor = SageColors.onSurfaceVariant
            title = L10n.HighlightList.emptySearchTitle(language: language)
            description = L10n.HighlightList.emptySearchDescription(language: language)
        case .emptyFiltered:
            iconName = "line.3.horizontal.decrease.circle"
            iconColor = SageColors.onSurfaceVariant
            title = L10n.HighlightList.emptyFilteredTitle(language: language)
            description = L10n.HighlightList.emptyFilteredDescription(language: language)
        case .emptyLibrary:
            iconName = "highlighter"
            iconColor = SageColors.primary
            title = L10n.HighlightList.emptyTitle(language: language)
            description = L10n.HighlightList.emptyDescription(
                quickSaveShortcut: quickSaveShortcut,
                captureWithNoteShortcut: captureWithNoteShortcut,
                language: language
            )
        }

        return VStack(spacing: SageSpacing.gutterMD) {
            Circle()
                .fill(SageColors.surfaceContainerLowest)
                .overlay(
                    Circle().strokeBorder(SageColors.outlineVariant, lineWidth: SageBorder.hairline)
                )
                .frame(width: 48, height: 48)
                .overlay {
                    Image(systemName: iconName)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(iconColor)
                }

            VStack(spacing: SageSpacing.gutterXS) {
                Text(title)
                    .sageText(.titleMd, color: SageColors.onSurface)

                Text(description)
                    .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            switch emptyState {
            case .emptySearch(let hasActiveFilters):
                HStack(spacing: SageSpacing.gutterSM) {
                    Button {
                        vm.searchQuery = ""
                    } label: {
                        Label(
                            L10n.HighlightList.clearSearchButton(language: language),
                            systemImage: "xmark"
                        )
                    }
                    .buttonStyle(SageSecondaryButtonStyle(compact: true))

                    if hasActiveFilters {
                        Button {
                            vm.filter = .all
                        } label: {
                            Label(
                                L10n.HighlightList.clearFiltersButton(language: language),
                                systemImage: "line.3.horizontal.decrease.circle"
                            )
                        }
                        .buttonStyle(SageSecondaryButtonStyle(compact: true))
                    }
                }
            case .emptyFiltered:
                Button {
                    vm.filter = .all
                } label: {
                    Label(
                        L10n.HighlightList.clearFiltersButton(language: language),
                        systemImage: "xmark"
                    )
                }
                .buttonStyle(SageSecondaryButtonStyle(compact: true))
            case .emptyLibrary:
                if quickSaveShortcut != nil || captureWithNoteShortcut != nil {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: SageSpacing.gutterSM) {
                            if let quickSaveShortcut {
                                emptyShortcutPill(
                                    shortcut: quickSaveShortcut,
                                    label: L10n.Settings.quickSaveLabel(language: language)
                                )
                            }
                            if let captureWithNoteShortcut {
                                emptyShortcutPill(
                                    shortcut: captureWithNoteShortcut,
                                    label: L10n.Settings.captureWithNoteLabel(language: language)
                                )
                            }
                        }

                        VStack(spacing: SageSpacing.gutterSM) {
                            if let quickSaveShortcut {
                                emptyShortcutPill(
                                    shortcut: quickSaveShortcut,
                                    label: L10n.Settings.quickSaveLabel(language: language)
                                )
                            }
                            if let captureWithNoteShortcut {
                                emptyShortcutPill(
                                    shortcut: captureWithNoteShortcut,
                                    label: L10n.Settings.captureWithNoteLabel(language: language)
                                )
                            }
                        }
                    }
                    .padding(.top, SageSpacing.gutterXS)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(SageSpacing.section)
    }

    private func emptyShortcutPill(shortcut: String, label: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
        return Text(verbatim: "\(shortcut) \(label)")
            .sageText(.monoSm, color: SageColors.onSurface, tabularNums: true)
            .lineLimit(1)
            .padding(.horizontal, SageSpacing.gutterMD)
            .padding(.vertical, SageSpacing.gutterXS)
            .background(shape.fill(SageColors.surfaceContainerLowest))
            .overlay(shape.strokeBorder(SageColors.outlineVariant, lineWidth: SageBorder.hairline))
    }
}

internal struct HighlightListCardView: View {
    let detail: HighlightDetail
    let isSelected: Bool

    @State private var isHovered: Bool = false

    private var trimmedNote: String {
        detail.highlight.note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    internal static func resolvedBorderColor(isSelected: Bool, isHovered: Bool) -> Color {
        if isSelected || isHovered {
            return SageColors.primary
        }
        return SageColors.outlineVariant
    }

    internal static func resolvedBorderWidth(isSelected: Bool) -> CGFloat {
        isSelected ? SageBorder.selectedCard : SageBorder.hairline
    }

    internal static func resolvedSourceAccentColor(isSelected: Bool) -> Color {
        isSelected ? SageColors.primary : SageColors.onSurfaceVariant
    }

    internal static func resolvedCardBackgroundColor(isSelected: Bool) -> Color {
        _ = isSelected
        return SageColors.surfaceContainerLowest
    }

    private var borderColor: Color {
        Self.resolvedBorderColor(isSelected: isSelected, isHovered: isHovered)
    }

    private var borderWidth: CGFloat {
        Self.resolvedBorderWidth(isSelected: isSelected)
    }

    private var sourceAccentColor: Color {
        Self.resolvedSourceAccentColor(isSelected: isSelected)
    }

    private var cardBackgroundColor: Color {
        Self.resolvedCardBackgroundColor(isSelected: isSelected)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)

        VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            HStack(spacing: SageSpacing.gutterSM) {
                HStack(spacing: SageSpacing.gutterXS) {
                    Image(systemName: detail.source.displaySymbolName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(sourceAccentColor)
                        .fixedSize()

                    Text(detail.source.title)
                        .sageText(
                            .labelMd,
                            color: sourceAccentColor
                        )
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer(minLength: SageSpacing.gutterSM)

                Text(Self.formatTimestamp(detail.highlight.createdAt))
                    .sageText(.monoSm, color: SageColors.onSurfaceVariant, tabularNums: true)
                    .lineLimit(1)
                    .fixedSize()
            }

            Text(detail.highlight.quote)
                .sageText(.quoteMd, color: SageColors.onSurface)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            if !trimmedNote.isEmpty {
                Text(trimmedNote)
                    .sageText(.bodySm, color: SageColors.onSurfaceVariant, italic: true)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
            }

            if !detail.tags.isEmpty {
                SageFlowLayout(
                    horizontalSpacing: SageSpacing.gutterXS,
                    verticalSpacing: SageSpacing.gutterXS
                ) {
                    ForEach(detail.tags) { tag in
                        SageTagChip(name: tag.name)
                    }
                }
                .padding(.top, SageSpacing.gutterXS)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SageSpacing.gutterLG)
        .background(shape.fill(cardBackgroundColor))
        .overlay(shape.strokeBorder(borderColor, lineWidth: borderWidth))
        .contentShape(shape)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { hovering in
            withAnimation(SageMotion.stateChange) {
                isHovered = hovering
            }
        }
        .animation(SageMotion.stateChange, value: isSelected)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private static func formatTimestamp(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }
}

// MARK: - ScrollView Card & Empty-Area Click Handling

/// Passive marker view attached behind each visible card so `HighlightListClickCoordinatorView`
/// can hit-test card bounds vs empty padding/gap/viewport space on click without any
/// `GeometryReader` or per-scroll preference overhead.
private struct HighlightListCardClickTargetView: NSViewRepresentable {
    let highlightID: UUID

    final class MarkerNSView: NSView {
        var highlightID: UUID

        init(highlightID: UUID) {
            self.highlightID = highlightID
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }
    }

    func makeNSView(context: Context) -> MarkerNSView {
        MarkerNSView(highlightID: highlightID)
    }

    func updateNSView(_ nsView: MarkerNSView, context: Context) {
        nsView.highlightID = highlightID
    }
}

internal final class HighlightListClickGestureRecognizer: NSGestureRecognizer {
    var onClick: (@MainActor (NSPoint, NSEvent.ModifierFlags) -> Void)?
    internal private(set) var lastCompletedState: NSGestureRecognizer.State?
    private var mouseDownLocationInWindow: NSPoint?

    override func reset() {
        super.reset()
        mouseDownLocationInWindow = nil
    }

    override func mouseDown(with event: NSEvent) {
        guard event.type == .leftMouseDown,
              !event.modifierFlags.contains(.control) else {
            mouseDownLocationInWindow = nil
            lastCompletedState = .failed
            state = .failed
            return
        }
        lastCompletedState = nil
        mouseDownLocationInWindow = event.locationInWindow
    }

    override func rightMouseDown(with event: NSEvent) {
        mouseDownLocationInWindow = nil
        lastCompletedState = .failed
        state = .failed
    }

    override func otherMouseDown(with event: NSEvent) {
        mouseDownLocationInWindow = nil
        lastCompletedState = .failed
        state = .failed
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownLocationInWindow else { return }
        let dx = event.locationInWindow.x - start.x
        let dy = event.locationInWindow.y - start.y
        if hypot(dx, dy) > 6 {
            mouseDownLocationInWindow = nil
            lastCompletedState = .failed
            state = .failed
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = mouseDownLocationInWindow,
              !event.modifierFlags.contains(.control) else {
            mouseDownLocationInWindow = nil
            lastCompletedState = .failed
            state = .failed
            return
        }
        let dx = event.locationInWindow.x - start.x
        let dy = event.locationInWindow.y - start.y
        mouseDownLocationInWindow = nil
        if hypot(dx, dy) <= 6 {
            lastCompletedState = .recognized
            state = .recognized
            onClick?(event.locationInWindow, event.modifierFlags)
        } else {
            lastCompletedState = .failed
            state = .failed
        }
    }
}

/// Attaches a single primary-button click recognizer to the enclosing `ScrollView`'s `NSClipView`
/// (excluding `NSScroller` scrollbars and right-click context menus) so clicking a card selects it
/// and clicking any empty area (below cards, outer padding, or inter-card gaps) clears selection
/// when neither Command nor Shift is held.
private struct HighlightListClickCoordinatorView: NSViewRepresentable {
    let onCardClick: @MainActor (UUID, NSEvent.ModifierFlags) -> Void
    let onEmptyAreaClick: @MainActor (NSEvent.ModifierFlags) -> Void

    final class AnchorView: NSView {
        var onWindowAttached: ((NSView) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            onWindowAttached?(self)
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCardClick: onCardClick, onEmptyAreaClick: onEmptyAreaClick)
    }

    func makeNSView(context: Context) -> AnchorView {
        let view = AnchorView(frame: .zero)
        view.isHidden = true
        let coordinator = context.coordinator
        view.onWindowAttached = { [weak coordinator] anchorView in
            coordinator?.installIfNeeded(from: anchorView, scheduleFollowUp: true)
        }
        return view
    }

    func updateNSView(_ nsView: AnchorView, context: Context) {
        context.coordinator.onCardClick = onCardClick
        context.coordinator.onEmptyAreaClick = onEmptyAreaClick
        context.coordinator.installIfNeeded(from: nsView, scheduleFollowUp: false)
    }

    static func dismantleNSView(_ nsView: AnchorView, coordinator: Coordinator) {
        nsView.onWindowAttached = nil
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject {
        var onCardClick: @MainActor (UUID, NSEvent.ModifierFlags) -> Void
        var onEmptyAreaClick: @MainActor (NSEvent.ModifierFlags) -> Void

        private weak var attachedClipView: NSClipView?
        private var clickRecognizer: HighlightListClickGestureRecognizer?
        private var isFollowUpScheduled = false

        init(
            onCardClick: @escaping @MainActor (UUID, NSEvent.ModifierFlags) -> Void,
            onEmptyAreaClick: @escaping @MainActor (NSEvent.ModifierFlags) -> Void
        ) {
            self.onCardClick = onCardClick
            self.onEmptyAreaClick = onEmptyAreaClick
        }

        func installIfNeeded(from anchorView: NSView, scheduleFollowUp: Bool) {
            let installed = attachIfAvailable(from: anchorView)
            guard (scheduleFollowUp || !installed), !isFollowUpScheduled else { return }
            isFollowUpScheduled = true

            DispatchQueue.main.async { [weak self, weak anchorView] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isFollowUpScheduled = false
                    guard let anchorView else { return }
                    _ = self.attachIfAvailable(from: anchorView)
                }
            }
        }

        func detach() {
            if let clipView = attachedClipView, let recognizer = clickRecognizer {
                clipView.removeGestureRecognizer(recognizer)
            }
            attachedClipView = nil
            clickRecognizer = nil
        }

        @discardableResult
        private func attachIfAvailable(from anchorView: NSView) -> Bool {
            guard anchorView.window != nil,
                  let scrollView = Self.locateEnclosingScrollView(from: anchorView) else {
                return false
            }

            let clipView = scrollView.contentView
            if attachedClipView === clipView, clickRecognizer != nil {
                return true
            }

            detach()

            let recognizer = HighlightListClickGestureRecognizer(target: nil, action: nil)
            recognizer.delaysPrimaryMouseButtonEvents = false
            recognizer.onClick = { [weak self] locationInWindow, modifiers in
                self?.handleClipViewClick(locationInWindow: locationInWindow, modifiers: modifiers)
            }
            clipView.addGestureRecognizer(recognizer)
            attachedClipView = clipView
            clickRecognizer = recognizer
            return true
        }

        private func handleClipViewClick(
            locationInWindow: NSPoint,
            modifiers: NSEvent.ModifierFlags
        ) {
            guard let clipView = attachedClipView else {
                return
            }
            let pointInClipView = clipView.convert(locationInWindow, from: nil)
            guard clipView.bounds.contains(pointInClipView) else { return }

            if let documentView = clipView.documentView,
               let cardID = Self.hitCardID(at: pointInClipView, in: clipView, documentView: documentView) {
                onCardClick(cardID, modifiers)
            } else {
                onEmptyAreaClick(modifiers)
            }
        }

        private static func hitCardID(
            at pointInClipView: NSPoint,
            in clipView: NSClipView,
            documentView: NSView
        ) -> UUID? {
            var stack: [NSView] = [documentView]
            while let view = stack.popLast() {
                if view.isHidden {
                    continue
                }
                if let marker = view as? HighlightListCardClickTargetView.MarkerNSView {
                    let pointInMarker = marker.convert(pointInClipView, from: clipView)
                    if marker.bounds.contains(pointInMarker) {
                        return marker.highlightID
                    }
                    continue
                }
                stack.append(contentsOf: view.subviews)
            }
            return nil
        }

        private static func locateEnclosingScrollView(from anchorView: NSView) -> NSScrollView? {
            var current = anchorView.superview
            while let container = current {
                if container is NSSplitView {
                    return nil
                }
                let scrollViews = descendantScrollViews(in: container)
                if scrollViews.count == 1 {
                    return scrollViews[0]
                }
                if scrollViews.count > 1 {
                    return nil
                }
                current = container.superview
            }
            return nil
        }

        private static func descendantScrollViews(in root: NSView) -> [NSScrollView] {
            var result: [NSScrollView] = []
            var stack: [NSView] = [root]
            while let view = stack.popLast() {
                if view is NSSplitView {
                    continue
                }
                if let scrollView = view as? NSScrollView {
                    result.append(scrollView)
                    continue
                }
                stack.append(contentsOf: view.subviews)
            }
            return result
        }
    }
}
