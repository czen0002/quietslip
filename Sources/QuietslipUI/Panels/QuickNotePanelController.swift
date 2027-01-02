import AppKit
import AppLocalization
import CaptureCoordinator
import CaptureEngine
import CoreModel
import SwiftUI

public enum QuickNoteSaveMode: Equatable, Sendable {
    case saveOnly
    case saveAndOpen
}

internal enum QuickNoteKeyAction: Equatable, Sendable {
    case cancel
    case saveOnly
    case saveAndOpen
}

private final class QuickNotePanel: NSPanel {
    var onSaveShortcut: (() -> Void)?
    var onSaveAndOpenShortcut: (() -> Void)?
    var onCancelShortcut: (() -> Void)?
    var saveComboProvider: (() -> ShortcutKeyCombo?)?
    var saveAndOpenComboProvider: (() -> ShortcutKeyCombo?)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        title = L10n.QuickNote.windowTitle()
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        minSize = NSSize(width: 1, height: 1)
        maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        let hasMarkedText = (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
        guard !hasMarkedText else { return }
        onCancelShortcut?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown {
            let hasMarkedText = (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && flags.isEmpty && hasMarkedText {
                return false
            }
            if handleShortcutKeyDown(event) {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && handleShortcutKeyDown(event) {
            return
        }
        super.sendEvent(event)
    }

    private func handleShortcutKeyDown(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else {
            return false
        }
        let hasMarkedText = (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == 53 && flags.isEmpty && hasMarkedText {
            return false
        }
        guard let action = QuickNotePanelController.resolveKeyAction(
            keyCode: event.keyCode,
            modifierFlags: event.modifierFlags,
            hasMarkedText: hasMarkedText,
            saveCombo: saveComboProvider?(),
            saveAndOpenCombo: saveAndOpenComboProvider?()
        ) else {
            return false
        }
        switch action {
        case .cancel:
            onCancelShortcut?()
        case .saveOnly:
            makeFirstResponder(nil)
            onSaveShortcut?()
        case .saveAndOpen:
            makeFirstResponder(nil)
            onSaveAndOpenShortcut?()
        }
        return true
    }
}

@MainActor
internal final class QuickNoteDraft: ObservableObject {
    @Published var note: String
    @Published var tagInput = ""
    @Published var selectedTags: [String]

    let sourceTitle: String
    let quote: String
    let sourceDisplayCategory: SourceDisplayCategory
    let availableTags: [Tag]

    init(detail: HighlightDetail, availableTags: [Tag]) {
        self.sourceTitle = detail.source.title
        self.note = detail.highlight.note
        self.selectedTags = detail.tags.map(\.name)
        self.quote = detail.highlight.quote
        self.sourceDisplayCategory = detail.source.displayCategory
        self.availableTags = availableTags
    }

    init(payload: CapturedPayload, initialSourceTitle: String, availableTags: [Tag]) {
        self.sourceTitle = initialSourceTitle
        self.note = ""
        self.selectedTags = []
        self.quote = payload.quote
        self.sourceDisplayCategory = payload.source.displayCategory
        self.availableTags = availableTags
    }

    var unselectedAvailableTags: [Tag] {
        let selectedNormalized = Set(selectedTags.compactMap { Tag.normalize($0)?.normalized })
        return availableTags.filter { !selectedNormalized.contains($0.normalizedName) }
    }

    func commitPendingTagInput() {
        let separators = CharacterSet(charactersIn: ",，\n")
        let pieces = tagInput.components(separatedBy: separators)
        for piece in pieces {
            addTag(piece)
        }
        tagInput = ""
    }

    func addTag(_ raw: String) {
        guard let normalized = Tag.normalize(raw) else { return }
        let exists = selectedTags.contains { existing in
            Tag.normalize(existing)?.normalized == normalized.normalized
        }
        guard !exists else { return }
        selectedTags.append(normalized.name)
    }

    func removeTag(_ name: String) {
        guard let target = Tag.normalize(name)?.normalized else { return }
        selectedTags.removeAll { Tag.normalize($0)?.normalized == target }
    }

    func finalizedPayload() -> (note: String, tags: [String]) {
        commitPendingTagInput()
        return (note: note, tags: selectedTags)
    }
}

@MainActor
public final class QuickNotePanelController: NSObject, NSWindowDelegate {
    internal nonisolated static let panelWidth: CGFloat = 560

    private static let screenMargin: CGFloat = 24

    internal static func clampedPanelFrame(
        for desiredSize: NSSize,
        in visibleFrame: NSRect,
        existingFrame: NSRect? = nil
    ) -> NSRect {
        let horizontalMargin = floor(min(screenMargin, max(0, visibleFrame.width * 0.05)))
        let verticalMargin = floor(min(screenMargin, max(0, visibleFrame.height * 0.05)))
        let maxAvailableWidth = max(1, floor(visibleFrame.width - horizontalMargin * 2))
        let maxAvailableHeight = max(1, floor(visibleFrame.height - verticalMargin * 2))

        let width = min(round(max(1, desiredSize.width)), maxAvailableWidth)
        let height = min(round(max(1, desiredSize.height)), maxAvailableHeight)

        let rawOriginX: CGFloat
        let rawOriginY: CGFloat
        if let existingFrame {
            rawOriginX = existingFrame.midX - width / 2
            rawOriginY = existingFrame.maxY - height
        } else {
            rawOriginX = visibleFrame.midX - width / 2
            rawOriginY = visibleFrame.midY - height / 2 + 40
        }

        let minX = visibleFrame.minX + horizontalMargin
        let maxX = max(minX, visibleFrame.maxX - width - horizontalMargin)
        let minY = visibleFrame.minY + verticalMargin
        let maxY = max(minY, visibleFrame.maxY - height - verticalMargin)

        let originX = min(max(round(rawOriginX), minX), maxX)
        let originY = min(max(round(rawOriginY), minY), maxY)

        return NSRect(x: originX, y: originY, width: width, height: height)
    }

    internal static func resolveKeyAction(
        keyCode: UInt16,
        modifierFlags: NSEvent.ModifierFlags,
        hasMarkedText: Bool,
        saveCombo: ShortcutKeyCombo? = AppShortcutAction.quickSave.defaultCombo,
        saveAndOpenCombo: ShortcutKeyCombo? = AppShortcutAction.quickSaveAndView.defaultCombo
    ) -> QuickNoteKeyAction? {
        let flags = modifierFlags.intersection([.command, .option, .control, .shift])
        if keyCode == 53 && flags.isEmpty {
            return hasMarkedText ? nil : .cancel
        }
        if let saveAndOpenCombo, saveAndOpenCombo.matches(keyCode: keyCode, modifierFlags: modifierFlags) {
            return .saveAndOpen
        }
        if let saveCombo, saveCombo.matches(keyCode: keyCode, modifierFlags: modifierFlags) {
            return .saveOnly
        }
        return nil
    }

    private let shortcutStore: AppShortcutStore
    private var panel: QuickNotePanel?
    private var draft: QuickNoteDraft?
    private var onSaveHandler: ((_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode) -> Void)?
    private var didFinish = false

    internal var visibleFrameProvider: ((NSPanel) -> NSRect)?

    internal var currentPanel: NSPanel? {
        panel
    }

    public init(shortcutStore: AppShortcutStore? = nil) {
        self.shortcutStore = shortcutStore ?? AppShortcutStore.makeEphemeralDefault()
        super.init()
    }

    public func present(
        for detail: HighlightDetail,
        availableTags: [Tag],
        onSave: @escaping (_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode) -> Void
    ) {
        let newDraft = QuickNoteDraft(detail: detail, availableTags: availableTags)
        presentDraft(newDraft, onSave: onSave)
    }

    public func presentPendingCapture(
        _ payload: CapturedPayload,
        initialSourceTitle: String,
        availableTags: [Tag],
        onSave: @escaping (_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode) -> Void
    ) {
        let newDraft = QuickNoteDraft(
            payload: payload,
            initialSourceTitle: initialSourceTitle,
            availableTags: availableTags
        )
        presentDraft(newDraft, onSave: onSave)
    }

    public func dismiss() {
        guard !didFinish else {
            panel?.orderOut(nil)
            panel?.contentView = nil
            return
        }
        didFinish = true
        onSaveHandler = nil
        draft = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
    }

    public func windowWillClose(_ notification: Notification) {
        didFinish = true
        onSaveHandler = nil
        draft = nil
        panel?.contentView = nil
    }

    internal var isPresented: Bool {
        !didFinish && draft != nil
    }

    internal var currentSourceTitle: String? {
        draft?.sourceTitle
    }

    internal var currentQuote: String? {
        draft?.quote
    }

    internal func updateDraft(
        note: String? = nil,
        selectedTags: [String]? = nil,
        tagInput: String? = nil
    ) {
        guard !didFinish, let draft else { return }
        if let note {
            draft.note = note
        }
        if let selectedTags {
            draft.selectedTags = selectedTags
        }
        if let tagInput {
            draft.tagInput = tagInput
        }
    }

    internal func performSaveAction() {
        commitSave(mode: .saveOnly)
    }

    internal func performSaveAndOpenAction() {
        commitSave(mode: .saveAndOpen)
    }

    // MARK: - Private Helpers

    private func presentDraft(
        _ newDraft: QuickNoteDraft,
        onSave: @escaping (_ note: String, _ tags: [String], _ mode: QuickNoteSaveMode) -> Void
    ) {
        draft = newDraft
        onSaveHandler = onSave
        didFinish = false

        guard NSApp != nil else { return }

        let language = AppLocalization.activeLanguage
        let targetPanel = ensurePanel()
        targetPanel.title = L10n.QuickNote.windowTitle(language: language)
        targetPanel.onSaveShortcut = { [weak self] in
            self?.commitSave(mode: .saveOnly)
        }
        targetPanel.onSaveAndOpenShortcut = { [weak self] in
            self?.commitSave(mode: .saveAndOpen)
        }
        targetPanel.onCancelShortcut = { [weak self] in
            self?.dismiss()
        }
        targetPanel.saveComboProvider = { [weak self] in
            self?.shortcutStore.combo(for: .quickSave)
        }
        targetPanel.saveAndOpenComboProvider = { [weak self] in
            self?.shortcutStore.combo(for: .quickSaveAndView)
        }

        let rootView = QuickNoteContentView(
            draft: newDraft,
            onSave: { [weak self] in
                self?.commitSave(mode: .saveOnly)
            },
            onSaveAndOpen: { [weak self] in
                self?.commitSave(mode: .saveAndOpen)
            },
            onCancel: { [weak self] in
                self?.dismiss()
            }
        )
        .environment(\.appLanguage, language)

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = [.intrinsicContentSize]
        hostingView.frame = NSRect(
            origin: .zero,
            size: NSSize(width: Self.panelWidth, height: 2000)
        )
        hostingView.layoutSubtreeIfNeeded()
        let fittedHeight = ceil(hostingView.fittingSize.height)
        hostingView.sizingOptions = []

        let desiredSize = NSSize(
            width: Self.panelWidth,
            height: max(1, fittedHeight)
        )
        let visibleFrame = currentVisibleFrame(for: targetPanel)
        let frame = Self.clampedPanelFrame(for: desiredSize, in: visibleFrame)
        targetPanel.minSize = NSSize(width: 1, height: 1)
        hostingView.frame = NSRect(origin: .zero, size: frame.size)
        targetPanel.contentView = hostingView
        targetPanel.setFrame(frame, display: true)
        targetPanel.invalidateShadow()

        NSApp?.activate(ignoringOtherApps: true)
        targetPanel.makeKeyAndOrderFront(nil)
    }

    private func commitSave(mode: QuickNoteSaveMode) {
        guard !didFinish, let draft else { return }
        panel?.makeFirstResponder(nil)
        didFinish = true
        let payload = draft.finalizedPayload()
        let handler = onSaveHandler
        onSaveHandler = nil
        self.draft = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        handler?(payload.note, payload.tags, mode)
    }

    private func ensurePanel() -> QuickNotePanel {
        if let panel {
            return panel
        }
        let created = QuickNotePanel(
            contentRect: NSRect(
                origin: .zero,
                size: NSSize(width: Self.panelWidth, height: 600)
            )
        )
        created.delegate = self
        panel = created
        return created
    }

    private func currentVisibleFrame(for panel: NSPanel) -> NSRect {
        if let visibleFrameProvider {
            return visibleFrameProvider(panel)
        }
        return (panel.isVisible ? panel.screen?.visibleFrame : nil)
            ?? NSScreen.main?.visibleFrame
            ?? NSScreen.screens.first?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
    }
}

// MARK: - Proportional Layout & Region Measurement

internal enum QuickNoteLayoutMetrics {
    static let baseSectionsTotalHeight: CGFloat = 400
    static let quoteWeight: CGFloat = 5
    static let noteWeight: CGFloat = 3
    static let tagsWeight: CGFloat = 2
    static let totalWeight: CGFloat = 10
}

internal enum QuickNoteLayoutRegionID: Hashable, Sendable {
    case quoteSection
    case noteSection
    case tagsSection
}

internal struct QuickNoteLayoutRegionFramesKey: PreferenceKey {
    static let defaultValue: [QuickNoteLayoutRegionID: CGRect] = [:]

    static func reduce(
        value: inout [QuickNoteLayoutRegionID: CGRect],
        nextValue: () -> [QuickNoteLayoutRegionID: CGRect]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private extension View {
    func reportQuickNoteLayoutRegionFrame(_ id: QuickNoteLayoutRegionID) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: QuickNoteLayoutRegionFramesKey.self,
                    value: [id: proxy.frame(in: .global)]
                )
            }
        )
    }
}

internal struct QuickNoteProportionalSectionsLayout: Layout {
    let weights: [CGFloat]
    let baseSectionsTotalHeight: CGFloat
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let width = proposal.width ?? QuickNotePanelController.panelWidth
        let totalSpacing = spacing * CGFloat(max(0, subviews.count - 1))
        let idealHeight = baseSectionsTotalHeight + totalSpacing
        if let proposedHeight = proposal.height, proposedHeight.isFinite {
            return CGSize(width: width, height: max(0, proposedHeight))
        }
        return CGSize(width: width, height: idealHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard !subviews.isEmpty else { return }
        let totalSpacing = spacing * CGFloat(max(0, subviews.count - 1))
        let availableHeight = max(0, bounds.height - totalSpacing)
        let weightSum = weights.prefix(subviews.count).reduce(0, +)
        var cursorY = bounds.minY
        var remainingHeight = availableHeight

        for (index, subview) in subviews.enumerated() {
            let allocatedHeight: CGFloat
            if index == subviews.count - 1 {
                allocatedHeight = max(0, remainingHeight)
            } else {
                let weight = index < weights.count ? weights[index] : 1
                let fraction = weightSum > 0 ? (weight / weightSum) : (1 / CGFloat(subviews.count))
                allocatedHeight = max(0, floor(availableHeight * fraction))
                remainingHeight -= allocatedHeight
            }
            subview.place(
                at: CGPoint(x: bounds.minX, y: cursorY),
                proposal: ProposedViewSize(width: bounds.width, height: allocatedHeight)
            )
            cursorY += allocatedHeight + spacing
        }
    }
}

// MARK: - SwiftUI Content View

internal struct QuickNoteContentView: View {
    @ObservedObject var draft: QuickNoteDraft
    let onSave: () -> Void
    let onSaveAndOpen: () -> Void
    let onCancel: () -> Void

    @Environment(\.appLanguage) private var language
    @FocusState private var focusedField: FocusField?

    private enum FocusField: Hashable {
        case note
        case tagInput
    }

    @MainActor
    init(
        draft: QuickNoteDraft,
        onSave: @escaping () -> Void,
        onSaveAndOpen: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.draft = draft
        self.onSave = onSave
        self.onSaveAndOpen = onSaveAndOpen
        self.onCancel = onCancel
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: SageRadius.lg, style: .continuous)

        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .fixedSize(horizontal: false, vertical: true)

            Rectangle()
                .fill(SageColors.outlineVariant)
                .frame(height: SageBorder.hairline)

            bodyFields
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(SageColors.surface)

            Rectangle()
                .fill(SageColors.outlineVariant)
                .frame(height: SageBorder.hairline)

            footerSection
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: QuickNotePanelController.panelWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(cardShape.fill(SageColors.surface))
        .clipShape(cardShape)
        .overlay(
            cardShape.strokeBorder(SageColors.outlineVariant, lineWidth: SageBorder.hairline)
        )
        .ignoresSafeArea()
        .onAppear {
            DispatchQueue.main.async {
                focusedField = .note
            }
        }
    }

    // MARK: - Sections

    private var bodyFields: some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterLG) {
            sourceTitleSection
                .fixedSize(horizontal: false, vertical: true)

            QuickNoteProportionalSectionsLayout(
                weights: [
                    QuickNoteLayoutMetrics.quoteWeight,
                    QuickNoteLayoutMetrics.noteWeight,
                    QuickNoteLayoutMetrics.tagsWeight,
                ],
                baseSectionsTotalHeight: QuickNoteLayoutMetrics.baseSectionsTotalHeight,
                spacing: SageSpacing.gutterLG
            ) {
                capturedPassageSection
                    .reportQuickNoteLayoutRegionFrame(.quoteSection)

                noteSection
                    .reportQuickNoteLayoutRegionFrame(.noteSection)

                tagsSection
                    .reportQuickNoteLayoutRegionFrame(.tagsSection)
            }
        }
        .padding(SageSpacing.gutterXL)
        .frame(width: QuickNotePanelController.panelWidth, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    internal var headerSection: some View {
        HStack(spacing: SageSpacing.gutterSM) {
            RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
                .fill(SageColors.primary)
                .frame(width: 28, height: 28)
                .overlay {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(SageColors.onPrimary)
                }
                .allowsHitTesting(false)

            Text(L10n.QuickNote.windowTitle(language: language))
                .sageText(.titleMd, color: SageColors.onSurface)
                .lineLimit(1)
                .allowsHitTesting(false)

            Spacer(minLength: SageSpacing.gutterSM)
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.vertical, SageSpacing.gutterMD)
        .background {
            ZStack {
                SageColors.surfaceContainerLow
                WindowTitlebarInteractionView(allowsDoubleClickAction: false)
            }
        }
    }

    internal var sourceTitleSection: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)

        return VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
            SageSectionHeader(L10n.QuickNote.sourceTitleLabel(language: language))

            HStack(spacing: SageSpacing.gutterSM) {
                Image(systemName: draft.sourceDisplayCategory.symbolName)
                    .font(.system(size: 14))
                    .foregroundStyle(SageColors.onSurfaceVariant)

                Text(draft.sourceTitle)
                    .sageText(.bodyMd, color: SageColors.onSurface)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, SageSpacing.gutterMD)
            .padding(.vertical, SageSpacing.gutterSM)
            .background(shape.fill(SageColors.surfaceContainerLow))
            .overlay(
                shape.strokeBorder(
                    SageColors.outlineVariant,
                    lineWidth: SageBorder.hairline
                )
            )
        }
    }

    internal var capturedPassageSection: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)

        return VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
            SageSectionHeader(L10n.Inspector.quoteTitle(language: language))

            ScrollView(.vertical, showsIndicators: true) {
                Text(displayQuote)
                    .sageText(.quoteMd, color: SageColors.onSurface)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, SageSpacing.gutterMD)
                    .padding(.top, max(SageSpacing.gutterMD, SageTextStyle.quoteMd.cjkTopOverflowInset))
                    .padding(.bottom, SageSpacing.gutterMD)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(shape.fill(SageColors.surfaceContainerLow))
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(SageColors.outlineVariant, lineWidth: SageBorder.hairline)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    internal var noteSection: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
        let isFocused = focusedField == .note

        return VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
            SageSectionHeader(L10n.Inspector.noteTitle(language: language))

            ZStack(alignment: .topLeading) {
                TextEditor(text: $draft.note)
                    .font(SageTypography.font(for: .bodyMd))
                    .foregroundStyle(SageColors.onSurface)
                    .lineSpacing(SageTextStyle.bodyMd.lineSpacing)
                    .scrollContentBackground(.hidden)
                    .focused($focusedField, equals: .note)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(SageSpacing.gutterMD)

                if draft.note.isEmpty {
                    Text(L10n.QuickNote.notePlaceholder(language: language))
                        .sageText(.bodyMd, color: SageColors.onSurfaceVariant.opacity(0.65))
                        .padding(.horizontal, SageSpacing.gutterMD + 5)
                        .padding(.vertical, SageSpacing.gutterMD + 1)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(shape.fill(SageColors.surfaceContainerLowest))
            .overlay(
                shape.strokeBorder(
                    isFocused ? SageColors.primary : SageColors.outlineVariant,
                    lineWidth: SageBorder.hairline
                )
            )
            .animation(SageMotion.stateChange, value: isFocused)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var tagsSection: some View {
        let isInputFocused = focusedField == .tagInput

        return VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
            SageSectionHeader(L10n.Inspector.tagsTitle(language: language))

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
                    SageFlowLayout(
                        horizontalSpacing: SageSpacing.gutterSM,
                        verticalSpacing: SageSpacing.gutterSM
                    ) {
                        ForEach(draft.selectedTags, id: \.self) { tagName in
                            SageTagChip(
                                name: tagName,
                                onRemove: {
                                    draft.removeTag(tagName)
                                }
                            )
                        }

                        TextField(
                            L10n.QuickNote.tagsPlaceholder(language: language),
                            text: $draft.tagInput,
                            prompt: Text(L10n.QuickNote.tagsPlaceholder(language: language))
                                .font(SageTypography.font(for: .labelMd))
                                .foregroundStyle(SageColors.onSurfaceVariant.opacity(0.75))
                        )
                        .textFieldStyle(.plain)
                        .sageText(.labelMd, color: SageColors.onSurface)
                        .focused($focusedField, equals: .tagInput)
                        .frame(minWidth: 108, idealWidth: 132, maxWidth: 180)
                        .padding(.horizontal, SageSpacing.gutterMD)
                        .padding(.vertical, SageSpacing.gutterXS)
                        .background(Capsule().fill(SageColors.surfaceContainerLowest))
                        .overlay(
                            Capsule().strokeBorder(
                                isInputFocused ? SageColors.primary : SageColors.outlineVariant,
                                lineWidth: SageBorder.hairline
                            )
                        )
                        .animation(SageMotion.stateChange, value: isInputFocused)
                        .onSubmit {
                            draft.commitPendingTagInput()
                        }
                        .onChange(of: draft.tagInput) { _, newValue in
                            if newValue.contains(",") || newValue.contains("，") {
                                draft.commitPendingTagInput()
                            }
                        }
                    }

                    if !draft.unselectedAvailableTags.isEmpty {
                        SageFlowLayout(
                            horizontalSpacing: SageSpacing.gutterXS,
                            verticalSpacing: SageSpacing.gutterXS
                        ) {
                            Text(L10n.QuickEdit.tagsSuggestedLabel(language: language))
                                .sageText(.labelSm, color: SageColors.onSurfaceVariant)
                                .padding(.trailing, SageSpacing.gutterXS)

                            ForEach(draft.unselectedAvailableTags.prefix(8)) { tag in
                                SageSuggestionChip(name: tag.name) {
                                    draft.addTag(tag.name)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var footerSection: some View {
        HStack(spacing: SageSpacing.gutterMD) {
            Button(action: onCancel) {
                Text(L10n.App.cancel(language: language))
            }
            .buttonStyle(SageSecondaryButtonStyle())

            Spacer(minLength: SageSpacing.gutterSM)

            HStack(spacing: SageSpacing.gutterSM) {
                Button(action: onSaveAndOpen) {
                    Text(L10n.QuickNote.saveAndViewButton(language: language))
                }
                .buttonStyle(SageSecondaryButtonStyle())
                .help(L10n.QuickNote.saveAndViewHelp(language: language))

                Button(action: onSave) {
                    Text(L10n.App.save(language: language))
                }
                .buttonStyle(SagePrimaryButtonStyle())
            }
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.vertical, SageSpacing.gutterMD)
        .background {
            ZStack {
                SageColors.surfaceContainerLow
                WindowTitlebarInteractionView(allowsDoubleClickAction: false)
            }
        }
    }

    private var displayQuote: String {
        draft.quote.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
