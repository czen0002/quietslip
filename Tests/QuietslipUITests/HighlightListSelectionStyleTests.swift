import AppKit
import Foundation
import SwiftUI
import Testing
@testable import CaptureCoordinator
@testable import CaptureEngine
@testable import CoreModel
@testable import QuietslipUI
@testable import Storage

@Suite("HighlightList Selection Style", .serialized)
@MainActor
struct HighlightListSelectionStyleTests {
    // MARK: - Live Right-Click & Visual Chrome Verification

    @Test("Light mode: unselected and selected cards have no NSTableView, no NSMenuHighlightView on right-click, and clean outer margins")
    func lightModeCardsAndRightClickHaveNoTableOrMenuHighlightChrome() throws {
        try assertCardsAndLiveRightClickChrome(
            appearanceName: .aqua,
            label: "Light"
        )
    }

    @Test("Dark mode: unselected and selected cards have no NSTableView, no NSMenuHighlightView on right-click, and clean outer margins")
    func darkModeCardsAndRightClickHaveNoTableOrMenuHighlightChrome() throws {
        try assertCardsAndLiveRightClickChrome(
            appearanceName: .darkAqua,
            label: "Dark"
        )
    }

    @Test("Empty to non-empty transition mounts ScrollView without NSTableView and keeps right-click clean")
    func emptyToNonEmptyTransitionMountsCleanScrollView() throws {
        let (appState, source, _, cleanup) = try makeAppState(initialQuoteCount: 0)
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        let cardFramesBox = CardFramesBox()
        let window = makeOffscreenWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.reportHighlightListCardFrames, true)
            .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                cardFramesBox.frames = frames
            },
            size: NSSize(width: 1080, height: 700),
            appearance: NSAppearance(named: .darkAqua)
        )
        defer {
            window.orderOut(nil)
            window.contentViewController = nil
        }

        #expect(session.vm.highlights.isEmpty)
        let middlePaneEmpty = try #require(locateMiddlePaneView(in: window))
        #expect(descendants(of: middlePaneEmpty, matching: NSTableView.self).isEmpty)

        let saved = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: "First highlight inserted after mounting empty state.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_500)
            ),
            note: "",
            tagNames: []
        )
        appState.refreshLibraryState()
        settleLayout(in: window)

        session.vm.selectedHighlightIDs = [saved.id]
        settleLayout(in: window)

        let middlePane = try #require(locateMiddlePaneView(in: window))
        #expect(descendants(of: middlePane, matching: NSTableView.self).isEmpty)
        #expect(!descendants(of: middlePane, matching: NSScrollView.self).isEmpty)

        let cardFrame = try #require(
            cardFramesBox.frames[saved.id],
            "Expected newly inserted highlight card frame to be reported"
        )
        #expect(cardFrame.width > 120 && cardFrame.height > 60)

        let appearance = try #require(NSAppearance(named: .darkAqua))
        let expectedCardFillHex = try resolveHexRGB(SageNSColors.surfaceContainerLowest, in: appearance)

        try assertCleanRightClickMenuResolution(
            onCardFrame: cardFrame,
            in: window,
            middlePane: middlePane,
            expectedCardFillHex: expectedCardFillHex,
            context: "Empty-to-non-empty dark selected card"
        )
    }

    @Test("Prepending a highlight into an already-mounted non-empty list keeps outer margins and right-click clean")
    func prependingIntoAlreadyMountedNonEmptyListKeepsChromeClean() throws {
        let (appState, source, _, cleanup) = try makeAppState(initialQuoteCount: 2)
        defer { cleanup() }

        let session = MainWindowSession(appState: appState)
        let cardFramesBox = CardFramesBox()
        let window = makeOffscreenWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.reportHighlightListCardFrames, true)
            .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                cardFramesBox.frames = frames
            },
            size: NSSize(width: 1080, height: 700),
            appearance: NSAppearance(named: .darkAqua)
        )
        defer {
            window.orderOut(nil)
            window.contentViewController = nil
        }

        let initialFirstID = try #require(session.vm.highlights.first?.id)
        session.vm.selectedHighlightIDs = [initialFirstID]
        settleLayout(in: window)

        let prepended = try appState.repository.saveCaptured(
            CapturedPayload(
                quote: "Newly prepended highlight materialized into an already-mounted ScrollView.",
                source: source,
                capturedAt: Date(timeIntervalSince1970: 1_700_000_900)
            ),
            note: "Post-commit sweep verification note",
            tagNames: ["new"]
        )
        appState.refreshLibraryState()
        settleLayout(in: window)

        #expect(session.vm.highlights.count == 3)
        #expect(session.vm.highlights.first?.id == prepended.id)
        #expect(session.vm.selectedHighlightIDs == [initialFirstID])

        session.vm.selectedHighlightIDs = [prepended.id]
        settleLayout(in: window)

        let middlePane = try #require(locateMiddlePaneView(in: window))
        #expect(descendants(of: middlePane, matching: NSTableView.self).isEmpty)

        let prependedFrame = try #require(
            cardFramesBox.frames[prepended.id],
            "Expected newly prepended card frame to be reported"
        )
        let appearance = try #require(NSAppearance(named: .darkAqua))
        let expectedCardFillHex = try resolveHexRGB(SageNSColors.surfaceContainerLowest, in: appearance)

        try assertCleanRightClickMenuResolution(
            onCardFrame: prependedFrame,
            in: window,
            middlePane: middlePane,
            expectedCardFillHex: expectedCardFillHex,
            context: "Prepended dark selected card"
        )
    }

    @Test("Selected card style contract preserves SageColors.primary border/source accent and constant card fill in Light & Dark")
    func selectedCardStyleContractPreservesThemeTokensInLightAndDark() throws {
        // Selected state
        #expect(HighlightListCardView.resolvedBorderColor(isSelected: true, isHovered: false) == SageColors.primary)
        #expect(HighlightListCardView.resolvedBorderWidth(isSelected: true) == SageBorder.selectedCard)
        #expect(HighlightListCardView.resolvedBorderWidth(isSelected: true) == 1.5)
        #expect(HighlightListCardView.resolvedSourceAccentColor(isSelected: true) == SageColors.primary)
        #expect(HighlightListCardView.resolvedCardBackgroundColor(isSelected: true) == SageColors.surfaceContainerLowest)

        // Unselected & hover states
        #expect(HighlightListCardView.resolvedBorderColor(isSelected: false, isHovered: false) == SageColors.outlineVariant)
        #expect(HighlightListCardView.resolvedBorderColor(isSelected: false, isHovered: true) == SageColors.primary)
        #expect(HighlightListCardView.resolvedBorderWidth(isSelected: false) == SageBorder.hairline)
        #expect(HighlightListCardView.resolvedSourceAccentColor(isSelected: false) == SageColors.onSurfaceVariant)
        #expect(HighlightListCardView.resolvedCardBackgroundColor(isSelected: false) == SageColors.surfaceContainerLowest)

        // Adaptive primary color resolution in Light (.aqua) and Dark (.darkAqua)
        let lightAppearance = try #require(NSAppearance(named: .aqua))
        let darkAppearance = try #require(NSAppearance(named: .darkAqua))

        let lightPrimaryHex = try resolveHexRGB(SageNSColors.primary, in: lightAppearance)
        let darkPrimaryHex = try resolveHexRGB(SageNSColors.primary, in: darkAppearance)
        #expect(lightPrimaryHex == 0x1F6B48)
        #expect(darkPrimaryHex == 0xA1D1B4)

        let lightCardFillHex = try resolveHexRGB(SageNSColors.surfaceContainerLowest, in: lightAppearance)
        let darkCardFillHex = try resolveHexRGB(SageNSColors.surfaceContainerLowest, in: darkAppearance)
        #expect(lightCardFillHex == 0xFFFFFF)
        #expect(darkCardFillHex == 0x0C0F0D)
    }

    // MARK: - HighlightListInteractionResolver Unit Tests

    @Test("Plain click selects clicked card and keeps already-selected card selected")
    func plainClickSelectsAndKeepsSelected() {
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        let ordered = [idA, idB, idC]

        let clickA = HighlightListInteractionResolver.nextSelection(
            current: [],
            clickedID: idA,
            orderedIDs: ordered,
            modifiers: [],
            anchorID: nil
        )
        #expect(clickA == HighlightListSelectionResult(selectedIDs: [idA], anchorID: idA, focusID: idA))

        let clickAAgain = HighlightListInteractionResolver.nextSelection(
            current: [idA],
            clickedID: idA,
            orderedIDs: ordered,
            modifiers: [],
            anchorID: idA
        )
        #expect(clickAAgain == HighlightListSelectionResult(selectedIDs: [idA], anchorID: idA, focusID: idA))

        let collapseMulti = HighlightListInteractionResolver.nextSelection(
            current: [idA, idB, idC],
            clickedID: idB,
            orderedIDs: ordered,
            modifiers: [],
            anchorID: idA
        )
        #expect(collapseMulti == HighlightListSelectionResult(selectedIDs: [idB], anchorID: idB, focusID: idB))
    }

    @Test("Command-click toggles membership and maintains sensible anchor and focus")
    func commandClickTogglesMembership() {
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        let ordered = [idA, idB, idC]

        let addB = HighlightListInteractionResolver.nextSelection(
            current: [idA],
            clickedID: idB,
            orderedIDs: ordered,
            modifiers: .command,
            anchorID: idA
        )
        #expect(addB == HighlightListSelectionResult(selectedIDs: [idA, idB], anchorID: idB, focusID: idB))

        let addC = HighlightListInteractionResolver.nextSelection(
            current: addB.selectedIDs,
            clickedID: idC,
            orderedIDs: ordered,
            modifiers: .command,
            anchorID: addB.anchorID
        )
        #expect(addC == HighlightListSelectionResult(selectedIDs: [idA, idB, idC], anchorID: idC, focusID: idC))

        // Removing non-anchor preserves anchor
        let removeB = HighlightListInteractionResolver.nextSelection(
            current: addC.selectedIDs,
            clickedID: idB,
            orderedIDs: ordered,
            modifiers: .command,
            anchorID: idC
        )
        #expect(removeB == HighlightListSelectionResult(selectedIDs: [idA, idC], anchorID: idC, focusID: idC))

        // Removing current anchor falls back to first selected in orderedIDs
        let removeAnchor = HighlightListInteractionResolver.nextSelection(
            current: removeB.selectedIDs,
            clickedID: idC,
            orderedIDs: ordered,
            modifiers: .command,
            anchorID: idC
        )
        #expect(removeAnchor == HighlightListSelectionResult(selectedIDs: [idA], anchorID: idA, focusID: idA))

        // Removing last item clears selection, anchor, and focus
        let removeLast = HighlightListInteractionResolver.nextSelection(
            current: [idA],
            clickedID: idA,
            orderedIDs: ordered,
            modifiers: .command,
            anchorID: idA
        )
        #expect(removeLast == HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil))
    }

    @Test("Shift-click selects contiguous range and Command+Shift unions range while keeping anchor fixed")
    func shiftAndCommandShiftRangeSelection() {
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        let idD = UUID()
        let ordered = [idA, idB, idC, idD]

        // Forward Shift-click
        let forward = HighlightListInteractionResolver.nextSelection(
            current: [idA],
            clickedID: idC,
            orderedIDs: ordered,
            modifiers: .shift,
            anchorID: idA
        )
        #expect(forward == HighlightListSelectionResult(selectedIDs: [idA, idB, idC], anchorID: idA, focusID: idC))

        // Reverse Shift-click keeps anchor fixed
        let reverse = HighlightListInteractionResolver.nextSelection(
            current: [idC],
            clickedID: idA,
            orderedIDs: ordered,
            modifiers: .shift,
            anchorID: idC
        )
        #expect(reverse == HighlightListSelectionResult(selectedIDs: [idA, idB, idC], anchorID: idC, focusID: idA))

        // Nil anchor falls back to first selected in orderedIDs
        let fallbackToSelected = HighlightListInteractionResolver.nextSelection(
            current: [idB],
            clickedID: idD,
            orderedIDs: ordered,
            modifiers: .shift,
            anchorID: nil
        )
        #expect(fallbackToSelected == HighlightListSelectionResult(selectedIDs: [idB, idC, idD], anchorID: idB, focusID: idD))

        // Nil anchor with empty selection falls back to clickedID
        let fallbackToClicked = HighlightListInteractionResolver.nextSelection(
            current: [],
            clickedID: idC,
            orderedIDs: ordered,
            modifiers: .shift,
            anchorID: nil
        )
        #expect(fallbackToClicked == HighlightListSelectionResult(selectedIDs: [idC], anchorID: idC, focusID: idC))

        // Command+Shift unions range with existing selection
        let unionRange = HighlightListInteractionResolver.nextSelection(
            current: [idA, idC],
            clickedID: idD,
            orderedIDs: ordered,
            modifiers: [.command, .shift],
            anchorID: idC
        )
        #expect(unionRange == HighlightListSelectionResult(selectedIDs: [idA, idC, idD], anchorID: idC, focusID: idD))
    }

    @Test("External selection sync reconciles anchor and focus cleanly")
    func externalSelectionAnchorSync() {
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        let staleID = UUID()
        let ordered = [idA, idB, idC]

        let emptySync = HighlightListInteractionResolver.syncedAnchorAndFocus(
            currentAnchor: idA,
            currentFocus: idB,
            selectedIDs: [],
            orderedIDs: ordered
        )
        #expect(emptySync.anchorID == nil && emptySync.focusID == nil)

        let singleSync = HighlightListInteractionResolver.syncedAnchorAndFocus(
            currentAnchor: idA,
            currentFocus: idA,
            selectedIDs: [idC],
            orderedIDs: ordered
        )
        #expect(singleSync.anchorID == idC && singleSync.focusID == idC)

        let preservedMulti = HighlightListInteractionResolver.syncedAnchorAndFocus(
            currentAnchor: idB,
            currentFocus: idC,
            selectedIDs: [idB, idC],
            orderedIDs: ordered
        )
        #expect(preservedMulti.anchorID == idB && preservedMulti.focusID == idC)

        let staleAnchorReplaced = HighlightListInteractionResolver.syncedAnchorAndFocus(
            currentAnchor: staleID,
            currentFocus: idC,
            selectedIDs: [idB, idC],
            orderedIDs: ordered
        )
        #expect(staleAnchorReplaced.anchorID == idB && staleAnchorReplaced.focusID == idC)

        let staleFocusFallsBackToAnchor = HighlightListInteractionResolver.syncedAnchorAndFocus(
            currentAnchor: idC,
            currentFocus: staleID,
            selectedIDs: [idB, idC],
            orderedIDs: ordered
        )
        #expect(staleFocusFallsBackToAnchor.anchorID == idC && staleFocusFallsBackToAnchor.focusID == idC)
    }

    @Test("Arrow key navigation handles empty list, initial selection, clamping, Shift-extend, and Select All")
    func arrowKeyNavigationAndSelectAll() {
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        let ordered = [idA, idB, idC]

        // Empty list
        let emptyDown = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .down,
            current: [],
            orderedIDs: [],
            isShiftPressed: false,
            anchorID: nil,
            focusID: nil
        )
        #expect(emptyDown == HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil))

        // Initial selection from empty
        let initialDown = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .down,
            current: [],
            orderedIDs: ordered,
            isShiftPressed: false,
            anchorID: nil,
            focusID: nil
        )
        #expect(initialDown == HighlightListSelectionResult(selectedIDs: [idA], anchorID: idA, focusID: idA))

        let initialUp = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .up,
            current: [],
            orderedIDs: ordered,
            isShiftPressed: false,
            anchorID: nil,
            focusID: nil
        )
        #expect(initialUp == HighlightListSelectionResult(selectedIDs: [idC], anchorID: idC, focusID: idC))

        // Step down and clamp at end
        let stepToB = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .down,
            current: [idA],
            orderedIDs: ordered,
            isShiftPressed: false,
            anchorID: idA,
            focusID: idA
        )
        #expect(stepToB == HighlightListSelectionResult(selectedIDs: [idB], anchorID: idB, focusID: idB))

        let clampBottom = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .down,
            current: [idC],
            orderedIDs: ordered,
            isShiftPressed: false,
            anchorID: idC,
            focusID: idC
        )
        #expect(clampBottom == HighlightListSelectionResult(selectedIDs: [idC], anchorID: idC, focusID: idC))

        // Clamp at top
        let clampTop = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .up,
            current: [idA],
            orderedIDs: ordered,
            isShiftPressed: false,
            anchorID: idA,
            focusID: idA
        )
        #expect(clampTop == HighlightListSelectionResult(selectedIDs: [idA], anchorID: idA, focusID: idA))

        // Shift+Down extends, Shift+Up shrinks back toward anchor
        let shiftExtend = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .down,
            current: [idA],
            orderedIDs: ordered,
            isShiftPressed: true,
            anchorID: idA,
            focusID: idA
        )
        #expect(shiftExtend == HighlightListSelectionResult(selectedIDs: [idA, idB], anchorID: idA, focusID: idB))

        let shiftExtendMore = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .down,
            current: shiftExtend.selectedIDs,
            orderedIDs: ordered,
            isShiftPressed: true,
            anchorID: shiftExtend.anchorID,
            focusID: shiftExtend.focusID
        )
        #expect(shiftExtendMore == HighlightListSelectionResult(selectedIDs: [idA, idB, idC], anchorID: idA, focusID: idC))

        let shiftShrink = HighlightListInteractionResolver.nextSelectionForArrowKey(
            direction: .up,
            current: shiftExtendMore.selectedIDs,
            orderedIDs: ordered,
            isShiftPressed: true,
            anchorID: shiftExtendMore.anchorID,
            focusID: shiftExtendMore.focusID
        )
        #expect(shiftShrink == HighlightListSelectionResult(selectedIDs: [idA, idB], anchorID: idA, focusID: idB))

        // Select All
        let allSelected = HighlightListInteractionResolver.selectAll(orderedIDs: ordered)
        #expect(allSelected == HighlightListSelectionResult(selectedIDs: [idA, idB, idC], anchorID: idA, focusID: idC))

        let emptySelectAll = HighlightListInteractionResolver.selectAll(orderedIDs: [])
        #expect(emptySelectAll == HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil))
    }

    @Test("Context menu target resolution handles single, multi-hit, multi-miss, and stale IDs")
    func contextMenuTargetResolution() {
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        let staleID = UUID()
        let ordered = [idA, idB, idC]

        // Single unselected
        #expect(
            HighlightListInteractionResolver.contextMenuTargetIDs(
                forClickedID: idB,
                selectedIDs: [idA],
                orderedIDs: ordered
            ) == [idB]
        )

        // Single selected
        #expect(
            HighlightListInteractionResolver.contextMenuTargetIDs(
                forClickedID: idA,
                selectedIDs: [idA],
                orderedIDs: ordered
            ) == [idA]
        )

        // Multi-selected hit
        #expect(
            HighlightListInteractionResolver.contextMenuTargetIDs(
                forClickedID: idB,
                selectedIDs: [idA, idB],
                orderedIDs: ordered
            ) == [idA, idB]
        )

        // Multi-selected miss
        #expect(
            HighlightListInteractionResolver.contextMenuTargetIDs(
                forClickedID: idC,
                selectedIDs: [idA, idB],
                orderedIDs: ordered
            ) == [idC]
        )

        // Stale IDs filtered down to 1 -> returns [clickedID]
        #expect(
            HighlightListInteractionResolver.contextMenuTargetIDs(
                forClickedID: idA,
                selectedIDs: [idA, staleID],
                orderedIDs: ordered
            ) == [idA]
        )

        // Stale IDs filtered while >= 2 valid remain -> returns valid intersection
        #expect(
            HighlightListInteractionResolver.contextMenuTargetIDs(
                forClickedID: idA,
                selectedIDs: [idA, idB, staleID],
                orderedIDs: ordered
            ) == [idA, idB]
        )
    }

    @Test("Key press resolver supports arrow repeat, ignores modified arrow shortcuts, and gates Cmd+A to key-down")
    func keyPressResolverHandlesRepeatAndModifierGating() {
        // Plain and Shift arrow keys are handled on both .down and .repeat
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .downArrow,
                characters: "",
                modifiers: [],
                phase: .down
            ) == .navigate(direction: .down, isShiftPressed: false)
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .downArrow,
                characters: "",
                modifiers: [],
                phase: .repeat
            ) == .navigate(direction: .down, isShiftPressed: false)
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .upArrow,
                characters: "",
                modifiers: .shift,
                phase: .down
            ) == .navigate(direction: .up, isShiftPressed: true)
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .upArrow,
                characters: "",
                modifiers: .shift,
                phase: .repeat
            ) == .navigate(direction: .up, isShiftPressed: true)
        )

        // Key-up is ignored
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .downArrow,
                characters: "",
                modifiers: [],
                phase: .up
            ) == nil
        )

        // Modified arrow shortcuts (Cmd / Option / Control, with or without Shift) are never swallowed
        let disallowedArrowModifiers: [EventModifiers] = [
            .command,
            .option,
            .control,
            [.command, .shift],
            [.option, .shift],
            [.control, .shift]
        ]
        for mods in disallowedArrowModifiers {
            #expect(
                HighlightListInteractionResolver.resolveKeyPress(
                    key: .upArrow,
                    characters: "",
                    modifiers: mods,
                    phase: .down
                ) == nil
            )
            #expect(
                HighlightListInteractionResolver.resolveKeyPress(
                    key: .downArrow,
                    characters: "",
                    modifiers: mods,
                    phase: .repeat
                ) == nil
            )
        }

        // Cmd+A is gated to .down phase and exact .command modifier
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: KeyEquivalent("a"),
                characters: "a",
                modifiers: .command,
                phase: .down
            ) == .selectAll
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: KeyEquivalent("a"),
                characters: "A",
                modifiers: .command,
                phase: .down
            ) == .selectAll
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: KeyEquivalent("a"),
                characters: "a",
                modifiers: .command,
                phase: .repeat
            ) == nil
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: KeyEquivalent("a"),
                characters: "a",
                modifiers: [.command, .option],
                phase: .down
            ) == nil
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: KeyEquivalent("a"),
                characters: "a",
                modifiers: [.command, .control],
                phase: .down
            ) == nil
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: KeyEquivalent("a"),
                characters: "a",
                modifiers: [],
                phase: .down
            ) == nil
        )
    }

    @Test("Escape key resolves to clearSelection only on unmodified key-down and clearSelection resets selection state")
    func escapeKeyClearsSelectionAndGatesModifiersAndPhase() {
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .escape,
                characters: "\u{1B}",
                modifiers: [],
                phase: .down
            ) == .clearSelection
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .escape,
                characters: "\u{1B}",
                modifiers: [],
                phase: .repeat
            ) == nil
        )
        #expect(
            HighlightListInteractionResolver.resolveKeyPress(
                key: .escape,
                characters: "\u{1B}",
                modifiers: [],
                phase: .up
            ) == nil
        )

        let disallowedEscapeModifiers: [EventModifiers] = [
            .command,
            .option,
            .control,
            .shift,
            [.command, .shift]
        ]
        for mods in disallowedEscapeModifiers {
            #expect(
                HighlightListInteractionResolver.resolveKeyPress(
                    key: .escape,
                    characters: "\u{1B}",
                    modifiers: mods,
                    phase: .down
                ) == nil
            )
        }

        #expect(
            HighlightListInteractionResolver.clearSelection()
                == HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil)
        )
    }

    @Test("Empty area click clears selection unless Command or Shift is held")
    func emptyAreaClickClearsSelectionUnlessCommandOrShiftHeld() {
        let idA = UUID()
        let idB = UUID()
        let current: Set<UUID> = [idA, idB]

        #expect(
            HighlightListInteractionResolver.nextSelectionForEmptyAreaClick(
                current: current,
                modifiers: [],
                anchorID: idA,
                focusID: idB
            ) == HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil)
        )

        #expect(
            HighlightListInteractionResolver.nextSelectionForEmptyAreaClick(
                current: current,
                modifiers: .option,
                anchorID: idA,
                focusID: idB
            ) == HighlightListSelectionResult(selectedIDs: [], anchorID: nil, focusID: nil)
        )

        #expect(
            HighlightListInteractionResolver.nextSelectionForEmptyAreaClick(
                current: current,
                modifiers: .command,
                anchorID: idA,
                focusID: idB
            ) == HighlightListSelectionResult(selectedIDs: current, anchorID: idA, focusID: idB)
        )

        #expect(
            HighlightListInteractionResolver.nextSelectionForEmptyAreaClick(
                current: current,
                modifiers: .shift,
                anchorID: idA,
                focusID: idB
            ) == HighlightListSelectionResult(selectedIDs: current, anchorID: idA, focusID: idB)
        )

        #expect(
            HighlightListInteractionResolver.nextSelectionForEmptyAreaClick(
                current: current,
                modifiers: [.command, .shift],
                anchorID: idA,
                focusID: idB
            ) == HighlightListSelectionResult(selectedIDs: current, anchorID: idA, focusID: idB)
        )
    }

    @Test("Hosted window: clicking cards selects them, while unmodified clicks in empty list areas clear selection and Cmd/Shift preserve it")
    func clickingEmptyListAreasClearsSelectionWhileCardClicksAndModifiedEmptyClicksPreserveExpectedSelection() throws {
        let (appState, _, _, cleanup) = try makeAppState(initialQuoteCount: 2)
        defer { cleanup() }

        let appearance = try #require(NSAppearance(named: .aqua))
        let expectedCardFillHex = try resolveHexRGB(SageNSColors.surfaceContainerLowest, in: appearance)
        let session = MainWindowSession(appState: appState)
        let cardFramesBox = CardFramesBox()
        let window = makeOffscreenWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.reportHighlightListCardFrames, true)
            .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                cardFramesBox.frames = frames
            },
            size: NSSize(width: 1080, height: 700),
            appearance: appearance
        )
        defer {
            window.orderOut(nil)
            window.contentViewController = nil
        }

        let card0ID = session.vm.highlights[0].id
        let card1ID = session.vm.highlights[1].id
        let middlePane = try #require(locateMiddlePaneView(in: window))
        let scrollView = try #require(descendants(of: middlePane, matching: NSScrollView.self).first)
        let recognizerCount = scrollView.contentView.gestureRecognizers.count
        #expect(recognizerCount > 0, "Expected HighlightListClickGestureRecognizer attached to NSClipView, found \(recognizerCount)")
        let card0Frame = try #require(cardFramesBox.frames[card0ID])
        let card1Frame = try #require(cardFramesBox.frames[card1ID])

        // Verify test geometry has real empty areas below cards, in outer margin, and between cards.
        let contentHeight = try #require(window.contentView?.bounds.height)
        let belowCardsPoint = NSPoint(x: card0Frame.midX, y: min(card1Frame.maxY + 80, contentHeight - 30))
        let outerLeadingMarginPoint = NSPoint(x: card0Frame.minX - 8, y: card0Frame.midY)
        let interCardGapPoint = NSPoint(x: card0Frame.midX, y: (card0Frame.maxY + card1Frame.minY) / 2.0)

        // 1. Clicking card 1 selects card 1 and must NOT trigger empty-area clear.
        session.vm.selectedHighlightIDs = [card0ID]
        settleLayout(in: window)
        try dispatchLeftClick(atTopDownPoint: NSPoint(x: card1Frame.midX, y: card1Frame.midY), in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == [card1ID],
            "Clicking card 1 interior must select card 1 without triggering empty-area clear"
        )

        // 1b. Cmd-clicking card 0 adds card 0 to multi-selection.
        try dispatchLeftClick(
            atTopDownPoint: NSPoint(x: card0Frame.midX, y: card0Frame.midY),
            modifiers: .command,
            in: window
        )
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == Set([card0ID, card1ID]),
            "Cmd-clicking card 0 must add card 0 to selection"
        )

        // 2. Multi-select both cards; unmodified click below cards clears selection.
        session.vm.selectedHighlightIDs = [card0ID, card1ID]
        settleLayout(in: window)
        try dispatchLeftClick(atTopDownPoint: belowCardsPoint, in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs.isEmpty,
            "Unmodified click in empty space below cards must clear multi-selection"
        )

        // 3. Multi-select both cards; Cmd-click and Shift-click below cards preserve selection.
        session.vm.selectedHighlightIDs = [card0ID, card1ID]
        settleLayout(in: window)
        try dispatchLeftClick(atTopDownPoint: belowCardsPoint, modifiers: .command, in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == Set([card0ID, card1ID]),
            "Cmd-click in empty space below cards must preserve existing selection"
        )
        try dispatchLeftClick(atTopDownPoint: belowCardsPoint, modifiers: .shift, in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == Set([card0ID, card1ID]),
            "Shift-click in empty space below cards must preserve existing selection"
        )

        // 4. Outer leading horizontal padding: unmodified clears, Cmd-click preserves.
        try dispatchLeftClick(atTopDownPoint: outerLeadingMarginPoint, in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs.isEmpty,
            "Unmodified click in outer horizontal padding must clear selection"
        )
        session.vm.selectedHighlightIDs = [card0ID]
        settleLayout(in: window)
        try dispatchLeftClick(atTopDownPoint: outerLeadingMarginPoint, modifiers: .command, in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "Cmd-click in outer horizontal padding must preserve selection"
        )

        // 5. Inter-card 12pt gap: unmodified clears, Shift-click preserves.
        try dispatchLeftClick(atTopDownPoint: interCardGapPoint, in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs.isEmpty,
            "Unmodified click in inter-card gap must clear selection"
        )
        session.vm.selectedHighlightIDs = [card0ID]
        settleLayout(in: window)
        try dispatchLeftClick(atTopDownPoint: interCardGapPoint, modifiers: .shift, in: window)
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "Shift-click in inter-card gap must preserve selection"
        )

        // 6. Control + Left-Click (macOS secondary click for context menu) fails recognizer cleanly
        // without clearing or mutating selection on either empty space or an unselected card.
        session.vm.selectedHighlightIDs = [card0ID]
        settleLayout(in: window)
        let controlEmptyRecognizers = try dispatchLeftClick(
            atTopDownPoint: belowCardsPoint,
            modifiers: .control,
            in: window
        )
        let controlEmptyClickRecognizer = try #require(
            controlEmptyRecognizers.compactMap { $0 as? HighlightListClickGestureRecognizer }.first
        )
        #expect(
            controlEmptyClickRecognizer.lastCompletedState == .failed,
            "Control+Left-Click on empty space must fail the click recognizer cleanly"
        )
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "Control+Left-Click on empty space must not clear existing selection"
        )

        let controlCardRecognizers = try dispatchLeftClick(
            atTopDownPoint: NSPoint(x: card1Frame.midX, y: card1Frame.midY),
            modifiers: .control,
            in: window
        )
        let controlCardClickRecognizer = try #require(
            controlCardRecognizers.compactMap { $0 as? HighlightListClickGestureRecognizer }.first
        )
        #expect(
            controlCardClickRecognizer.lastCompletedState == .failed,
            "Control+Left-Click on an unselected card must fail the click recognizer cleanly"
        )
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "Control+Left-Click on an unselected card must not mutate selection"
        )

        // 7. Primary-button drag > 6pt transitions cleanly from .possible to .failed without mutating or clearing selection.
        let cardDragRecognizers = try dispatchLeftDrag(
            fromTopDownPoint: NSPoint(x: card1Frame.midX, y: card1Frame.midY),
            toTopDownPoint: NSPoint(x: card1Frame.midX + 16, y: card1Frame.midY + 12),
            in: window
        )
        let cardDragClickRecognizer = try #require(
            cardDragRecognizers.compactMap { $0 as? HighlightListClickGestureRecognizer }.first
        )
        #expect(
            cardDragClickRecognizer.lastCompletedState == .failed,
            "Dragging > 6pt starting on a card must fail the click recognizer cleanly"
        )
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "Dragging > 6pt starting on an unselected card must not mutate selection"
        )

        let emptyDragRecognizers = try dispatchLeftDrag(
            fromTopDownPoint: belowCardsPoint,
            toTopDownPoint: NSPoint(x: belowCardsPoint.x + 14, y: belowCardsPoint.y + 10),
            in: window
        )
        let emptyDragClickRecognizer = try #require(
            emptyDragRecognizers.compactMap { $0 as? HighlightListClickGestureRecognizer }.first
        )
        #expect(
            emptyDragClickRecognizer.lastCompletedState == .failed,
            "Dragging > 6pt starting on empty space must fail the click recognizer cleanly"
        )
        settleLayout(in: window)
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "Dragging > 6pt starting on empty space must not clear selection"
        )

        // 8. Card context menu still resolves cleanly after empty-area click support.
        let cardMenu = try assertCleanRightClickMenuResolution(
            onCardFrame: card0Frame,
            in: window,
            middlePane: middlePane,
            expectedCardFillHex: expectedCardFillHex,
            context: "Card context menu after empty-area click wiring"
        )
        cardMenu.update()
        #expect(cardMenu.items.filter { !$0.isSeparatorItem }.count == 3)
    }

    @discardableResult
    private func dispatchLeftClick(
        atTopDownPoint point: NSPoint,
        modifiers: NSEvent.ModifierFlags = [],
        in window: NSWindow
    ) throws -> [NSGestureRecognizer] {
        let contentView = try #require(window.contentView)
        let appKitPoint = NSPoint(x: point.x, y: contentView.bounds.height - point.y)
        let hitView = try #require(
            contentView.hitTest(appKitPoint),
            "Expected hitTest to resolve a view at \(appKitPoint)"
        )
        let timestamp = ProcessInfo.processInfo.systemUptime
        let mouseDown = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: appKitPoint,
                modifierFlags: modifiers,
                timestamp: timestamp,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 1,
                clickCount: 1,
                pressure: 1.0
            )
        )
        let mouseUp = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseUp,
                location: appKitPoint,
                modifierFlags: modifiers,
                timestamp: timestamp + 0.01,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 2,
                clickCount: 1,
                pressure: 0.0
            )
        )

        // Deliver through the real hitView -> superview gesture recognizer chain
        // (matching active NSWindow event dispatch without activating the test runner process).
        let recognizers = gestureRecognizerChain(from: hitView, upTo: contentView)
        for recognizer in recognizers {
            recognizer.reset()
            recognizer.state = .possible
            recognizer.mouseDown(with: mouseDown)
        }
        for recognizer in recognizers where recognizer.state != .failed {
            recognizer.mouseUp(with: mouseUp)
        }
        return recognizers
    }

    @discardableResult
    private func dispatchLeftDrag(
        fromTopDownPoint startPoint: NSPoint,
        toTopDownPoint endPoint: NSPoint,
        modifiers: NSEvent.ModifierFlags = [],
        in window: NSWindow
    ) throws -> [NSGestureRecognizer] {
        let contentView = try #require(window.contentView)
        let startAppKit = NSPoint(x: startPoint.x, y: contentView.bounds.height - startPoint.y)
        let endAppKit = NSPoint(x: endPoint.x, y: contentView.bounds.height - endPoint.y)
        let hitView = try #require(
            contentView.hitTest(startAppKit),
            "Expected hitTest to resolve a view at \(startAppKit)"
        )
        let timestamp = ProcessInfo.processInfo.systemUptime
        let mouseDown = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: startAppKit,
                modifierFlags: modifiers,
                timestamp: timestamp,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 1,
                clickCount: 1,
                pressure: 1.0
            )
        )
        let mouseDragged = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDragged,
                location: endAppKit,
                modifierFlags: modifiers,
                timestamp: timestamp + 0.01,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 2,
                clickCount: 1,
                pressure: 1.0
            )
        )
        let mouseUp = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseUp,
                location: endAppKit,
                modifierFlags: modifiers,
                timestamp: timestamp + 0.02,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 3,
                clickCount: 1,
                pressure: 0.0
            )
        )

        let recognizers = gestureRecognizerChain(from: hitView, upTo: contentView)
        for recognizer in recognizers {
            recognizer.reset()
            recognizer.state = .possible
            recognizer.mouseDown(with: mouseDown)
            // Discrete recognizer must stay in .possible (never .began) on mouseDown.
            #expect(recognizer.state == .possible)
        }
        for recognizer in recognizers where recognizer.state != .failed {
            recognizer.mouseDragged(with: mouseDragged)
        }
        for recognizer in recognizers where recognizer.state != .failed {
            recognizer.mouseUp(with: mouseUp)
        }
        return recognizers
    }

    private func gestureRecognizerChain(
        from hitView: NSView,
        upTo rootView: NSView
    ) -> [NSGestureRecognizer] {
        var recognizers: [NSGestureRecognizer] = []
        var current: NSView? = hitView
        while let view = current {
            recognizers.append(contentsOf: view.gestureRecognizers)
            if view === rootView { break }
            current = view.superview
        }
        return recognizers
    }

    // MARK: - Window, Rendering & Live Right-Click Helpers

    @MainActor
    private final class CardFramesBox {
        var frames: [UUID: CGRect] = [:]
    }

    private func assertCardsAndLiveRightClickChrome(
        appearanceName: NSAppearance.Name,
        label: String
    ) throws {
        let (appState, _, _, cleanup) = try makeAppState(initialQuoteCount: 2)
        defer { cleanup() }

        let appearance = try #require(NSAppearance(named: appearanceName))
        let expectedCardFillHex = try resolveHexRGB(SageNSColors.surfaceContainerLowest, in: appearance)

        let session = MainWindowSession(appState: appState)
        let cardFramesBox = CardFramesBox()
        let window = makeOffscreenWindow(
            rootView: MainWindowContentView(
                appState: appState,
                vm: session.vm,
                revisionBridge: session.revisionBridge
            )
            .environment(\.reportHighlightListCardFrames, true)
            .onPreferenceChange(HighlightListCardFramesKey.self) { frames in
                cardFramesBox.frames = frames
            },
            size: NSSize(width: 1080, height: 700),
            appearance: appearance
        )
        defer {
            window.orderOut(nil)
            window.contentViewController = nil
        }

        #expect(session.vm.highlights.count == 2)
        let card0ID = session.vm.highlights[0].id
        let card1ID = session.vm.highlights[1].id

        session.vm.selectedHighlightIDs = [card0ID]
        settleLayout(in: window)

        let middlePane = try #require(
            locateMiddlePaneView(in: window),
            "\(label): expected to locate middle pane inside MainWindowContentView"
        )
        #expect(
            descendants(of: middlePane, matching: NSTableView.self).isEmpty,
            "\(label): middle pane must not contain any NSTableView"
        )

        let card0Frame = try #require(cardFramesBox.frames[card0ID], "\(label): expected card 0 frame")
        let card1Frame = try #require(cardFramesBox.frames[card1ID], "\(label): expected card 1 frame")

        // 1. Right-click already-selected card 0: menu resolves cleanly, no NSTableView/NSMenuHighlightView, clean outer margins, selection preserved.
        let selectedMenu = try assertCleanRightClickMenuResolution(
            onCardFrame: card0Frame,
            in: window,
            middlePane: middlePane,
            expectedCardFillHex: expectedCardFillHex,
            context: "\(label) selected card 0"
        )
        selectedMenu.update()
        let selectedActions = selectedMenu.items.filter { !$0.isSeparatorItem }
        let selectedHasDivider = selectedMenu.items.contains(where: { $0.isSeparatorItem })
        #expect(selectedActions.count == 3, "\(label) selected card 0: expected Merge, Copy Quote, and Delete Slip items")
        #expect(selectedHasDivider, "\(label) selected card 0: expected divider separator")
        #expect(selectedActions[0].isEnabled == false, "\(label) selected card 0: Merge Selected must be disabled for single card")
        #expect(selectedActions[1].isEnabled == true, "\(label) selected card 0: Copy Quote must be enabled")
        #expect(selectedActions[2].isEnabled == true, "\(label) selected card 0: Delete Slip must be enabled")
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "\(label): right-clicking already-selected card must preserve selection"
        )

        // 2. Right-click unselected card 1: menu resolves cleanly, no NSMenuHighlightView, clean outer margins, selection NOT mutated.
        let unselectedMenu = try assertCleanRightClickMenuResolution(
            onCardFrame: card1Frame,
            in: window,
            middlePane: middlePane,
            expectedCardFillHex: expectedCardFillHex,
            context: "\(label) unselected card 1"
        )
        unselectedMenu.update()
        let unselectedActions = unselectedMenu.items.filter { !$0.isSeparatorItem }
        #expect(unselectedActions.count == 3, "\(label) unselected card 1: expected Merge, Copy Quote, and Delete Slip items")
        #expect(unselectedActions[0].isEnabled == false, "\(label) unselected card 1: Merge Selected must be disabled for single unselected card")
        #expect(
            session.vm.selectedHighlightIDs == [card0ID],
            "\(label): right-clicking an unselected card must not mutate vm.selectedHighlightIDs"
        )

        // 3. Multi-select both cards and right-click card 0: menu resolves cleanly with multi-selection items and clean margins.
        session.vm.selectedHighlightIDs = [card0ID, card1ID]
        settleLayout(in: window)
        let multiMenu = try assertCleanRightClickMenuResolution(
            onCardFrame: card0Frame,
            in: window,
            middlePane: middlePane,
            expectedCardFillHex: expectedCardFillHex,
            context: "\(label) multi-selected card 0"
        )
        multiMenu.update()
        let multiActions = multiMenu.items.filter { !$0.isSeparatorItem }
        let multiHasDivider = multiMenu.items.contains(where: { $0.isSeparatorItem })
        #expect(multiActions.count == 2, "\(label) multi-selected card 0: expected Merge Selected and Delete Selected Slips items")
        #expect(multiHasDivider, "\(label) multi-selected card 0: expected divider separator")
        #expect(multiActions[0].isEnabled == true, "\(label) multi-selected card 0: Merge Selected must be enabled for same-source multi-selection")
        #expect(multiActions[1].isEnabled == true, "\(label) multi-selected card 0: Delete Selected Slips must be enabled")
        #expect(
            session.vm.selectedHighlightIDs == Set([card0ID, card1ID]),
            "\(label): right-clicking a multi-selected card must preserve multi-selection"
        )
    }

    /// Resolves the live AppKit `NSMenu` for a real `rightMouseDown` event on the card via the
    /// exact view-hierarchy `menu(for:)` chain (without entering `NSMenuTrackingSession`, whose
    /// `HIToolbox` `_DPSNextEvent` bridge installs a `CFRunLoopStop` source that terminates
    /// `swiftpm-testing-helper`'s `CFMainExecutor.run()` on subsequent async tests).
    @discardableResult
    private func assertCleanRightClickMenuResolution(
        onCardFrame cardFrame: CGRect,
        in window: NSWindow,
        middlePane: NSView,
        expectedCardFillHex: UInt32,
        context: String
    ) throws -> NSMenu {
        let contentView = try #require(window.contentView)
        let contentHeight = contentView.bounds.height

        let beforeSamples = try sampleCardAndOuterMarginHexColors(
            cardFrameInGlobal: cardFrame,
            in: window
        )
        #expect(
            beforeSamples.top == beforeSamples.paneBackground,
            "\(context) idle: outer top margin (\(hexString(beforeSamples.top))) must match middle pane background (\(hexString(beforeSamples.paneBackground)))"
        )
        #expect(
            beforeSamples.leading == beforeSamples.paneBackground,
            "\(context) idle: outer leading margin (\(hexString(beforeSamples.leading))) must match middle pane background (\(hexString(beforeSamples.paneBackground)))"
        )
        #expect(
            beforeSamples.trailing == beforeSamples.paneBackground,
            "\(context) idle: outer trailing margin (\(hexString(beforeSamples.trailing))) must match middle pane background (\(hexString(beforeSamples.paneBackground)))"
        )

        // Convert SwiftUI .global top-down coordinates to AppKit window coordinates (bottom-left origin).
        let clickPointInWindow = NSPoint(
            x: cardFrame.midX,
            y: contentHeight - cardFrame.midY
        )
        let rightClick = try #require(
            NSEvent.mouseEvent(
                with: .rightMouseDown,
                location: clickPointInWindow,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1.0
            )
        )

        let hitView = try #require(
            contentView.hitTest(clickPointInWindow),
            "\(context): expected hitTest to resolve a view inside the highlight card"
        )
        let resolvedMenu = try #require(
            resolveContextMenu(from: hitView, event: rightClick),
            "\(context): expected SwiftUI .contextMenu to produce a live NSMenu for rightMouseDown"
        )

        let menuHighlightViews = descendantViewClassNames(in: middlePane)
            .filter { $0.contains("MenuHighlight") }
        let tableViews = descendants(of: middlePane, matching: NSTableView.self)

        #expect(
            menuHighlightViews.isEmpty,
            "\(context): right-clicking must not insert NSMenuHighlightView, found: \(menuHighlightViews)"
        )
        #expect(
            tableViews.isEmpty,
            "\(context): middle pane must not contain NSTableView, found \(tableViews.count)"
        )

        let afterSamples = try sampleCardAndOuterMarginHexColors(
            cardFrameInGlobal: cardFrame,
            in: window
        )
        #expect(
            afterSamples.top == beforeSamples.paneBackground,
            "\(context): outer top margin after right-click menu resolution (\(hexString(afterSamples.top))) must match clean pane background (\(hexString(beforeSamples.paneBackground)))"
        )
        #expect(
            afterSamples.leading == beforeSamples.paneBackground,
            "\(context): outer leading margin after right-click menu resolution (\(hexString(afterSamples.leading))) must match clean pane background (\(hexString(beforeSamples.paneBackground)))"
        )
        #expect(
            afterSamples.trailing == beforeSamples.paneBackground,
            "\(context): outer trailing margin after right-click menu resolution (\(hexString(afterSamples.trailing))) must match clean pane background (\(hexString(beforeSamples.paneBackground)))"
        )
        // Positive control: verify card interior rendered its card fill and is distinct from outer margin.
        #expect(
            colorsAreClose(afterSamples.interior, expectedCardFillHex),
            "\(context): positive control card interior (\(hexString(afterSamples.interior))) must match card fill (\(hexString(expectedCardFillHex)))"
        )
        #expect(
            afterSamples.interior != afterSamples.top,
            "\(context): positive control card interior must differ from outer margin background"
        )

        return resolvedMenu
    }

    private func resolveContextMenu(from view: NSView, event: NSEvent) -> NSMenu? {
        var current: NSView? = view
        while let candidate = current {
            if let menu = candidate.menu(for: event) {
                return menu
            }
            current = candidate.superview
        }
        return nil
    }

    private struct CardMarginHexSample {
        let top: UInt32
        let leading: UInt32
        let trailing: UInt32
        let interior: UInt32
        let paneBackground: UInt32
    }

    private func sampleCardAndOuterMarginHexColors(
        cardFrameInGlobal cardFrame: CGRect,
        in window: NSWindow
    ) throws -> CardMarginHexSample {
        let contentView = try #require(window.contentView)
        let bounds = contentView.bounds
        let rep = try #require(contentView.bitmapImageRepForCachingDisplay(in: bounds))
        contentView.cacheDisplay(in: bounds, to: rep)

        // NSBitmapImageRep colorAt(x:y:) uses y=0 at top of bitmap, matching SwiftUI .global Y.
        let topMarginPoint = NSPoint(x: cardFrame.midX, y: cardFrame.minY - 6)
        let leadingMarginPoint = NSPoint(x: cardFrame.minX - 8, y: cardFrame.midY)
        let trailingMarginPoint = NSPoint(x: cardFrame.maxX + 8, y: cardFrame.midY)
        // Sample inside card bottom-right corner padding area (free of text) for card fill positive control.
        let interiorPoint = NSPoint(x: cardFrame.maxX - 8, y: cardFrame.maxY - 8)
        // Sample empty middle pane background near bottom of window, well below the cards.
        let paneBackgroundPoint = NSPoint(x: cardFrame.midX, y: bounds.height - 24)

        return CardMarginHexSample(
            top: try pixelHexRGB(in: rep, bounds: bounds, atTopDownPoint: topMarginPoint),
            leading: try pixelHexRGB(in: rep, bounds: bounds, atTopDownPoint: leadingMarginPoint),
            trailing: try pixelHexRGB(in: rep, bounds: bounds, atTopDownPoint: trailingMarginPoint),
            interior: try pixelHexRGB(in: rep, bounds: bounds, atTopDownPoint: interiorPoint),
            paneBackground: try pixelHexRGB(in: rep, bounds: bounds, atTopDownPoint: paneBackgroundPoint)
        )
    }

    private func pixelHexRGB(
        in rep: NSBitmapImageRep,
        bounds: NSRect,
        atTopDownPoint point: NSPoint
    ) throws -> UInt32 {
        let scaleX = CGFloat(rep.pixelsWide) / max(bounds.width, 1)
        let scaleY = CGFloat(rep.pixelsHigh) / max(bounds.height, 1)
        let pixelX = min(max(Int((point.x * scaleX).rounded(.down)), 0), rep.pixelsWide - 1)
        let pixelY = min(max(Int((point.y * scaleY).rounded(.down)), 0), rep.pixelsHigh - 1)
        let rawColor = try #require(
            rep.colorAt(x: pixelX, y: pixelY),
            "Expected color at pixel (\(pixelX), \(pixelY))"
        )
        let srgb = try #require(rawColor.usingColorSpace(.sRGB))
        let r = UInt32((srgb.redComponent * 255.0).rounded())
        let g = UInt32((srgb.greenComponent * 255.0).rounded())
        let b = UInt32((srgb.blueComponent * 255.0).rounded())
        return (r << 16) | (g << 8) | b
    }

    private func colorsAreClose(_ lhs: UInt32, _ rhs: UInt32, tolerance: Int = 6) -> Bool {
        let lr = Int((lhs >> 16) & 0xFF)
        let lg = Int((lhs >> 8) & 0xFF)
        let lb = Int(lhs & 0xFF)
        let rr = Int((rhs >> 16) & 0xFF)
        let rg = Int((rhs >> 8) & 0xFF)
        let rb = Int(rhs & 0xFF)
        return abs(lr - rr) <= tolerance && abs(lg - rg) <= tolerance && abs(lb - rb) <= tolerance
    }

    private func hexString(_ value: UInt32) -> String {
        String(format: "#%06X", value)
    }

    private func makeOffscreenWindow<Content: View>(
        rootView: Content,
        size: NSSize,
        appearance: NSAppearance?
    ) -> NSWindow {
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
        window.appearance = appearance
        window.contentViewController = hostingController
        window.setContentSize(size)
        window.orderBack(nil)
        settleLayout(in: window)
        return window
    }

    private func settleLayout(in window: NSWindow) {
        for _ in 0..<3 {
            window.layoutIfNeeded()
            window.displayIfNeeded()
            _ = CFRunLoopRunInMode(.defaultMode, 0.08, false)
        }
        window.layoutIfNeeded()
        window.displayIfNeeded()
    }

    private func resolveHexRGB(_ color: NSColor, in appearance: NSAppearance) throws -> UInt32 {
        var resolved: NSColor?
        appearance.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB)
        }
        let srgb = try #require(resolved, "Expected sRGB color for appearance \(appearance.name.rawValue)")
        let r = UInt32((srgb.redComponent * 255.0).rounded())
        let g = UInt32((srgb.greenComponent * 255.0).rounded())
        let b = UInt32((srgb.blueComponent * 255.0).rounded())
        return (r << 16) | (g << 8) | b
    }

    private func locateMiddlePaneView(in window: NSWindow) -> NSView? {
        guard let rootView = window.contentView else { return nil }
        let splitViews = descendants(of: rootView, matching: NSSplitView.self)
        guard let masterDetailSplitView = splitViews.last(where: { $0.arrangedSubviews.count >= 2 }) else {
            return nil
        }
        return masterDetailSplitView.arrangedSubviews[0]
    }

    private func descendantViewClassNames(in view: NSView) -> [String] {
        var result: [String] = [NSStringFromClass(type(of: view))]
        for subview in view.subviews {
            result.append(contentsOf: descendantViewClassNames(in: subview))
        }
        return result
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

    private func makeAppState(
        initialQuoteCount: Int
    ) throws -> (AppState, CapturedSource, [UUID], () -> Void) {
        let repo = SQLiteHighlightRepository(dbWriter: try DatabaseManager.openInMemory().dbWriter)
        let source = CapturedSource(
            kind: .web,
            title: "SwiftUI List Selection Style Test",
            url: "https://example.com/list-selection-style",
            filePath: nil,
            appName: "Safari",
            appBundleID: "com.apple.Safari",
            canonicalKey: "web:https://example.com/list-selection-style"
        )

        var savedIDs: [UUID] = []
        for index in 0..<initialQuoteCount {
            let saved = try repo.saveCaptured(
                CapturedPayload(
                    quote: "Highlight quote #\(index + 1) for list selection background verification.",
                    source: source,
                    capturedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index * 60))
                ),
                note: index == 0 ? "Sample note" : "",
                tagNames: index == 0 ? ["reading"] : []
            )
            savedIDs.append(saved.id)
        }

        let suiteName = "quietslip.tests.selectionstyle.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = AppSettings(defaults: defaults)
        let stubAX = SelectionStyleStubAccessibilityClient()
        let coordinator = CaptureCoordinator(
            repository: repo,
            accessibility: stubAX,
            frontmostAppProvider: SelectionStyleStubFrontmostAppProvider(),
            textExtractor: SelectionStyleStubTextExtractor(),
            sourceResolver: SelectionStyleStubSourceResolver(),
            settings: settings
        )
        let appState = AppState(
            repository: repo,
            coordinator: coordinator,
            settings: settings,
            databaseURL: URL(fileURLWithPath: "/tmp/selection-style-test.sqlite"),
            accessibility: stubAX,
            hotkeyService: SelectionStyleStubHotkeyService()
        )
        return (appState, source, savedIDs, { defaults.removePersistentDomain(forName: suiteName) })
    }
}

private struct SelectionStyleStubAccessibilityClient: AccessibilityClient, Sendable {
    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { nil }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { nil }
}

private struct SelectionStyleStubFrontmostAppProvider: FrontmostAppProviding, Sendable {
    func currentFrontmostApp() -> FrontmostAppInfo? { nil }
}

private struct SelectionStyleStubTextExtractor: TextExtracting, Sendable {
    func extractSelectedText(pid: pid_t) async -> String? { nil }
}

private struct SelectionStyleStubSourceResolver: SourceResolving, Sendable {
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

private struct SelectionStyleStubHotkeyService: HotkeyServicing, Sendable {
    @MainActor func register(onTrigger: @escaping @Sendable (CaptureMode) -> Void) {}
}
