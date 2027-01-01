import AppKit
import AppLocalization
import CaptureCoordinator
import CoreModel
import os
import SwiftUI

private struct QuickEditHeightReporterLayout: Layout {
    let minExpectedWidth: CGFloat
    let onMeasure: @Sendable (CGFloat) -> Void

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(proposal)
        if size.width >= minExpectedWidth && size.height > 0 {
            onMeasure(size.height)
        }
        return size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        subviews.first?.place(
            at: bounds.origin,
            proposal: ProposedViewSize(bounds.size)
        )
    }
}

private final class QuickEditHeightTracker: Sendable {
    private struct Measurements {
        var header: CGFloat = 0
        var body: CGFloat = 0
        var footer: CGFloat = 0
        var lastReportedTotal: CGFloat = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: Measurements())

    func update(
        header: CGFloat? = nil,
        body: CGFloat? = nil,
        footer: CGFloat? = nil
    ) -> CGFloat? {
        state.withLock { measurements in
            if let header, header > 0 {
                measurements.header = header
            }
            if let body, body > 0 {
                measurements.body = body
            }
            if let footer, footer > 0 {
                measurements.footer = footer
            }
            guard measurements.header > 0, measurements.body > 0, measurements.footer > 0 else {
                return nil
            }
            let total = measurements.header
                + measurements.body
                + measurements.footer
                + SageBorder.hairline * 2
            guard abs(total - measurements.lastReportedTotal) > 0.5 else {
                return nil
            }
            measurements.lastReportedTotal = total
            return total
        }
    }
}

public struct QuickEditHighlightSheet: View {
    public let detail: HighlightDetail
    public let availableTags: [Tag]
    public let onDismiss: (() -> Void)?
    public let onSave: (_ quote: String, _ note: String, _ tagNames: [String]) -> Void

    private let shortcutStore: AppShortcutStore
    private var onPreferredHeightChange: (@Sendable (CGFloat) -> Void)?
    private var enablesCancelKeyboardShortcut: Bool = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var language

    @State private var quoteDraft: String
    @State private var noteDraft: String
    @State private var tagNamesDraft: [String]
    @State private var newTagInput: String = ""
    @State private var heightTracker = QuickEditHeightTracker()
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case quote
        case note
        case tagInput
    }

    @MainActor
    public init(
        detail: HighlightDetail,
        availableTags: [Tag] = [],
        shortcutStore: AppShortcutStore? = nil,
        onDismiss: (() -> Void)? = nil,
        onSave: @escaping (_ quote: String, _ note: String, _ tagNames: [String]) -> Void
    ) {
        self.detail = detail
        self.availableTags = availableTags
        self.shortcutStore = shortcutStore ?? AppShortcutStore.makeEphemeralDefault()
        self.onDismiss = onDismiss
        self.onSave = onSave
        self.onPreferredHeightChange = nil
        _quoteDraft = State(initialValue: detail.highlight.quote)
        _noteDraft = State(initialValue: detail.highlight.note)
        _tagNamesDraft = State(initialValue: detail.tags.map(\.name))
    }

    internal func onPreferredHeightChange(
        _ handler: @escaping @Sendable (CGFloat) -> Void
    ) -> Self {
        var copy = self
        copy.onPreferredHeightChange = handler
        return copy
    }

    internal func enablesCancelKeyboardShortcut(_ enabled: Bool) -> Self {
        var copy = self
        copy.enablesCancelKeyboardShortcut = enabled
        return copy
    }

    private var canSave: Bool {
        !quoteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var unselectedSuggestions: [Tag] {
        let selectedNormalized = Set(tagNamesDraft.compactMap { Tag.normalize($0)?.normalized })
        return availableTags.filter { !selectedNormalized.contains($0.normalizedName) }
    }

    public var body: some View {
        let tracker = heightTracker
        let callback = onPreferredHeightChange
        let expectedWidth = QuickEditPanelController.panelWidth - 1

        VStack(alignment: .leading, spacing: 0) {
            QuickEditHeightReporterLayout(
                minExpectedWidth: 1,
                onMeasure: { newHeight in
                    if let total = tracker.update(header: newHeight) {
                        callback?(total)
                    }
                }
            ) {
                headerSection
            }

            Rectangle()
                .fill(SageColors.outlineVariant)
                .frame(height: SageBorder.hairline)

            middleBodyContainer(
                tracker: tracker,
                callback: callback,
                expectedWidth: expectedWidth
            )

            Rectangle()
                .fill(SageColors.outlineVariant)
                .frame(height: SageBorder.hairline)

            QuickEditHeightReporterLayout(
                minExpectedWidth: 1,
                onMeasure: { newHeight in
                    if let total = tracker.update(footer: newHeight) {
                        callback?(total)
                    }
                }
            ) {
                footerSection
            }
        }
        .frame(width: QuickEditPanelController.panelWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(SageColors.surface)
        .background {
            QuickEditSaveShortcutMonitor(
                shortcutStore: shortcutStore,
                onSaveIfEnabled: {
                    guard canSave else { return }
                    save()
                }
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .onAppear {
            DispatchQueue.main.async {
                focusedField = .note
            }
        }
    }

    // MARK: - Sections

    private func middleBodyContainer(
        tracker: QuickEditHeightTracker,
        callback: (@Sendable (CGFloat) -> Void)?,
        expectedWidth: CGFloat
    ) -> some View {
        let measuredBody = QuickEditHeightReporterLayout(
            minExpectedWidth: expectedWidth,
            onMeasure: { newHeight in
                if let total = tracker.update(body: newHeight) {
                    callback?(total)
                }
            }
        ) {
            bodyFields
                .fixedSize(horizontal: false, vertical: true)
        }

        return ViewThatFits(in: .vertical) {
            measuredBody

            ScrollView(.vertical, showsIndicators: true) {
                measuredBody
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(SageColors.surface)
    }

    private var bodyFields: some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterXL) {
            quoteSection
            noteSection
            tagsSection
        }
        .padding(SageSpacing.gutterXL)
        .frame(width: QuickEditPanelController.panelWidth, alignment: .leading)
    }

    private var headerSection: some View {
        HStack(spacing: SageSpacing.gutterMD) {
            RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
                .fill(SageColors.primary)
                .frame(width: 32, height: 32)
                .overlay {
                    Image(systemName: detail.source.displaySymbolName)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(SageColors.onPrimary)
                }
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.QuickEdit.title(language: language))
                    .sageText(.titleMd, color: SageColors.onSurface)
                    .lineLimit(1)

                Text(detail.source.title)
                    .sageText(.labelSm, color: SageColors.onSurfaceVariant)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .allowsHitTesting(false)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.vertical, SageSpacing.gutterLG)
        .background {
            ZStack {
                SageColors.surfaceContainerLow
                WindowTitlebarInteractionView(allowsDoubleClickAction: false)
            }
        }
    }

    private var quoteSection: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
        let isFocused = focusedField == .quote
        let verticalInset = SageTextStyle.quoteMd.cjkTopOverflowInset

        return VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            SageSectionHeader(L10n.Inspector.quoteTitle(language: language))

            TextEditor(text: $quoteDraft)
                .font(SageTypography.font(for: .quoteMd))
                .foregroundStyle(SageColors.onSurface)
                .lineSpacing(SageTextStyle.quoteMd.lineSpacing)
                .scrollContentBackground(.hidden)
                .focused($focusedField, equals: .quote)
                .frame(minHeight: 108 + verticalInset * 2, maxHeight: 164 + verticalInset * 2)
                .sageTextEditorVerticalInset(verticalInset)
                .padding(.horizontal, SageSpacing.gutterLG)
                .padding(.vertical, max(0, SageSpacing.gutterLG - verticalInset))
                .background(shape.fill(SageColors.surfaceContainerLowest))
                .overlay(
                    shape.strokeBorder(
                        isFocused ? SageColors.primary : SageColors.outlineVariant,
                        lineWidth: SageBorder.hairline
                    )
                )
                .animation(SageMotion.stateChange, value: isFocused)
        }
    }

    private var noteSection: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
        let isFocused = focusedField == .note

        return VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            HStack(spacing: SageSpacing.gutterSM) {
                SageSectionHeader(L10n.Inspector.noteTitle(language: language))

                Spacer(minLength: SageSpacing.gutterSM)

                Text(L10n.QuickEdit.noteOptional(language: language))
                    .sageText(.monoSm, color: SageColors.onSurfaceVariant)
                    .lineLimit(1)
                    .fixedSize()
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $noteDraft)
                    .font(SageTypography.font(for: .bodyMd))
                    .foregroundStyle(SageColors.onSurface)
                    .lineSpacing(SageTextStyle.bodyMd.lineSpacing)
                    .scrollContentBackground(.hidden)
                    .focused($focusedField, equals: .note)
                    .frame(minHeight: 80, maxHeight: 132)
                    .padding(SageSpacing.gutterLG)

                if noteDraft.isEmpty {
                    Text(L10n.Inspector.notePlaceholder(language: language))
                        .sageText(.bodyMd, color: SageColors.onSurfaceVariant.opacity(0.65))
                        .padding(.horizontal, SageSpacing.gutterLG + 5)
                        .padding(.vertical, SageSpacing.gutterLG + 1)
                        .allowsHitTesting(false)
                }
            }
            .background(shape.fill(SageColors.surfaceContainerLowest))
            .overlay(
                shape.strokeBorder(
                    isFocused ? SageColors.primary : SageColors.outlineVariant,
                    lineWidth: SageBorder.hairline
                )
            )
            .animation(SageMotion.stateChange, value: isFocused)
        }
    }

    private var tagsSection: some View {
        let inputShape = RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
        let isInputFocused = focusedField == .tagInput

        return VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            SageSectionHeader(L10n.Inspector.tagsTitle(language: language))

            if !tagNamesDraft.isEmpty {
                SageFlowLayout(
                    horizontalSpacing: SageSpacing.gutterSM,
                    verticalSpacing: SageSpacing.gutterSM
                ) {
                    ForEach(tagNamesDraft, id: \.self) { tagName in
                        SageTagChip(
                            name: tagName,
                            onRemove: {
                                removeTag(tagName)
                            }
                        )
                    }
                }
            }

            HStack(spacing: SageSpacing.gutterSM) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isInputFocused ? SageColors.primary : SageColors.onSurfaceVariant)

                TextField(
                    L10n.QuickEdit.tagsPlaceholder(language: language),
                    text: $newTagInput,
                    prompt: Text(L10n.QuickEdit.tagsPlaceholder(language: language))
                        .font(SageTypography.font(for: .bodySm))
                        .foregroundStyle(SageColors.onSurfaceVariant.opacity(0.75))
                )
                .textFieldStyle(.plain)
                .sageText(.bodySm, color: SageColors.onSurface)
                .focused($focusedField, equals: .tagInput)
                .onSubmit {
                    commitPendingTagInput()
                }
                .onChange(of: newTagInput) { _, newValue in
                    if newValue.contains(",") || newValue.contains("，") {
                        commitPendingTagInput()
                    }
                }
            }
            .padding(.horizontal, SageSpacing.gutterMD)
            .padding(.vertical, SageSpacing.gutterSM)
            .background(inputShape.fill(SageColors.surfaceContainerLowest))
            .overlay(
                inputShape.strokeBorder(
                    isInputFocused ? SageColors.primary : SageColors.outlineVariant,
                    lineWidth: SageBorder.hairline
                )
            )
            .animation(SageMotion.stateChange, value: isInputFocused)

            if !unselectedSuggestions.isEmpty {
                SageFlowLayout(
                    horizontalSpacing: SageSpacing.gutterXS,
                    verticalSpacing: SageSpacing.gutterXS
                ) {
                    Text(L10n.QuickEdit.tagsSuggestedLabel(language: language))
                        .sageText(.labelSm, color: SageColors.onSurfaceVariant)
                        .padding(.trailing, SageSpacing.gutterXS)

                    ForEach(unselectedSuggestions.prefix(8)) { tag in
                        SageSuggestionChip(name: tag.name) {
                            addTag(tag.name)
                        }
                    }
                }
            }
        }
    }

    private var footerSection: some View {
        HStack(spacing: SageSpacing.gutterMD) {
            Spacer(minLength: SageSpacing.gutterSM)

            HStack(spacing: SageSpacing.gutterSM) {
                cancelButton

                Button(L10n.QuickEdit.saveChanges(language: language)) {
                    save()
                }
                .buttonStyle(SagePrimaryButtonStyle())
                .disabled(!canSave)
            }
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.vertical, SageSpacing.gutterLG)
        .background {
            ZStack {
                SageColors.surfaceContainerLow
                WindowTitlebarInteractionView(allowsDoubleClickAction: false)
            }
        }
    }

    @ViewBuilder
    private var cancelButton: some View {
        let button = Button(L10n.App.cancel(language: language)) {
            performDismiss()
        }
        .buttonStyle(SageSecondaryButtonStyle())

        if enablesCancelKeyboardShortcut {
            button.keyboardShortcut(.cancelAction)
        } else {
            button
        }
    }

    // MARK: - Actions

    internal static func mergePendingTagInput(
        _ rawInput: String,
        into existingTags: [String]
    ) -> [String] {
        let separators = CharacterSet(charactersIn: ",，\n")
        let pieces = rawInput.components(separatedBy: separators)
        var updated = existingTags
        for piece in pieces {
            guard let normalized = Tag.normalize(piece) else { continue }
            let exists = updated.contains {
                Tag.normalize($0)?.normalized == normalized.normalized
            }
            guard !exists else { continue }
            updated.append(normalized.name)
        }
        return updated
    }

    private func commitPendingTagInput() {
        tagNamesDraft = Self.mergePendingTagInput(newTagInput, into: tagNamesDraft)
        newTagInput = ""
    }

    private func addTag(_ raw: String) {
        tagNamesDraft = Self.mergePendingTagInput(raw, into: tagNamesDraft)
    }

    private func removeTag(_ name: String) {
        guard let target = Tag.normalize(name)?.normalized else { return }
        tagNamesDraft.removeAll { Tag.normalize($0)?.normalized == target }
    }

    private func performDismiss() {
        if let onDismiss {
            onDismiss()
        } else {
            dismiss()
        }
    }

    private func save() {
        NSApp?.keyWindow?.makeFirstResponder(nil)
        commitPendingTagInput()
        guard canSave else { return }
        onSave(quoteDraft, noteDraft, tagNamesDraft)
        performDismiss()
    }
}

// MARK: - Sheet-Scoped Save Shortcut Monitor

internal struct QuickEditSaveShortcutMonitor: NSViewRepresentable {
    let shortcutStore: AppShortcutStore
    let onSaveIfEnabled: () -> Void

    func makeNSView(context: Context) -> QuickEditSaveShortcutMonitorNSView {
        QuickEditSaveShortcutMonitorNSView(
            shortcutStore: shortcutStore,
            onSaveIfEnabled: onSaveIfEnabled
        )
    }

    func updateNSView(_ nsView: QuickEditSaveShortcutMonitorNSView, context: Context) {
        nsView.shortcutStore = shortcutStore
        nsView.onSaveIfEnabled = onSaveIfEnabled
    }
}

@MainActor
internal final class QuickEditSaveShortcutMonitorNSView: NSView {
    var shortcutStore: AppShortcutStore
    var onSaveIfEnabled: () -> Void

    private nonisolated(unsafe) var localEventMonitor: Any?

    internal var isMonitorInstalled: Bool {
        localEventMonitor != nil
    }

    init(
        shortcutStore: AppShortcutStore,
        onSaveIfEnabled: @escaping () -> Void
    ) {
        self.shortcutStore = shortcutStore
        self.onSaveIfEnabled = onSaveIfEnabled
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let monitor = localEventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    override var intrinsicContentSize: NSSize {
        .zero
    }

    override var acceptsFirstResponder: Bool {
        false
    }

    override var canBecomeKeyView: Bool {
        false
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            installEventMonitor()
        } else {
            removeEventMonitor()
        }
    }

    internal func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        guard event.type == .keyDown else {
            return event
        }
        guard let hostWindow = window,
              event.window === hostWindow,
              hostWindow.attachedSheet == nil else {
            return event
        }
        guard let combo = shortcutStore.combo(for: .quickSave),
              combo.matches(keyCode: event.keyCode, modifierFlags: event.modifierFlags) else {
            return event
        }
        onSaveIfEnabled()
        return nil
    }

    private func installEventMonitor() {
        guard localEventMonitor == nil else { return }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let incoming = QuickEditUncheckedEventBox(event: event)
            let outgoing = MainActor.assumeIsolated { () -> QuickEditUncheckedEventBox? in
                guard let self else { return incoming }
                return self.handleKeyEvent(incoming.event).map(QuickEditUncheckedEventBox.init(event:))
            }
            return outgoing?.event
        }
    }

    private func removeEventMonitor() {
        if let monitor = localEventMonitor {
            NSEvent.removeMonitor(monitor)
            localEventMonitor = nil
        }
    }
}

private struct QuickEditUncheckedEventBox: @unchecked Sendable {
    let event: NSEvent
}
