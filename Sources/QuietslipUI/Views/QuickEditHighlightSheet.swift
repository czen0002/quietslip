import AppKit
import AppLocalization
import CaptureCoordinator
import CoreModel
import SwiftUI

internal enum QuickEditLayoutRegionID: Hashable, Sendable {
    case quoteSection
    case noteSection
    case tagsSection
}

internal struct QuickEditLayoutRegionFramesKey: PreferenceKey {
    static let defaultValue: [QuickEditLayoutRegionID: CGRect] = [:]

    static func reduce(
        value: inout [QuickEditLayoutRegionID: CGRect],
        nextValue: () -> [QuickEditLayoutRegionID: CGRect]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private extension View {
    func reportQuickEditLayoutRegionFrame(_ id: QuickEditLayoutRegionID) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: QuickEditLayoutRegionFramesKey.self,
                    value: [id: proxy.frame(in: .global)]
                )
            }
        )
    }
}

public struct QuickEditHighlightSheet: View {
    public let detail: HighlightDetail
    public let availableTags: [Tag]
    public let onDismiss: (() -> Void)?
    public let onSave: (_ quote: String, _ note: String, _ tagNames: [String]) -> Void

    private let shortcutStore: AppShortcutStore
    private var enablesCancelKeyboardShortcut: Bool = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLanguage) private var language

    @State private var quoteDraft: String
    @State private var noteDraft: String
    @State private var tagNamesDraft: [String]
    @State private var newTagInput: String = ""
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
        _quoteDraft = State(initialValue: detail.highlight.quote)
        _noteDraft = State(initialValue: detail.highlight.note)
        _tagNamesDraft = State(initialValue: detail.tags.map(\.name))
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
                quoteSection
                    .reportQuickEditLayoutRegionFrame(.quoteSection)

                noteSection
                    .reportQuickEditLayoutRegionFrame(.noteSection)

                tagsSection
                    .reportQuickEditLayoutRegionFrame(.tagsSection)
            }
        }
        .padding(SageSpacing.gutterXL)
        .frame(width: QuickEditPanelController.panelWidth, alignment: .leading)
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

            Text(L10n.QuickEdit.title(language: language))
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
                Image(systemName: detail.source.displaySymbolName)
                    .font(.system(size: 14))
                    .foregroundStyle(SageColors.onSurfaceVariant)

                Text(detail.source.title)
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

    internal var quoteSection: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
        let isFocused = focusedField == .quote
        let verticalInset = SageTextStyle.quoteMd.cjkTopOverflowInset

        return VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
            SageSectionHeader(L10n.Inspector.quoteTitle(language: language))

            TextEditor(text: $quoteDraft)
                .font(SageTypography.font(for: .quoteMd))
                .foregroundStyle(SageColors.onSurface)
                .lineSpacing(SageTextStyle.quoteMd.lineSpacing)
                .scrollContentBackground(.hidden)
                .focused($focusedField, equals: .quote)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .sageTextEditorVerticalInset(verticalInset)
                .padding(.horizontal, SageSpacing.gutterMD)
                .padding(.vertical, max(0, SageSpacing.gutterMD - verticalInset))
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

    internal var noteSection: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
        let isFocused = focusedField == .note

        return VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
            SageSectionHeader(L10n.Inspector.noteTitle(language: language))

            ZStack(alignment: .topLeading) {
                TextEditor(text: $noteDraft)
                    .font(SageTypography.font(for: .bodyMd))
                    .foregroundStyle(SageColors.onSurface)
                    .lineSpacing(SageTextStyle.bodyMd.lineSpacing)
                    .scrollContentBackground(.hidden)
                    .focused($focusedField, equals: .note)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(SageSpacing.gutterMD)

                if noteDraft.isEmpty {
                    Text(L10n.Inspector.notePlaceholder(language: language))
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

    internal var tagsSection: some View {
        let isInputFocused = focusedField == .tagInput

        return VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
            SageSectionHeader(L10n.Inspector.tagsTitle(language: language))

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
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

                        TextField(
                            L10n.QuickNote.tagsPlaceholder(language: language),
                            text: $newTagInput,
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
                            commitPendingTagInput()
                        }
                        .onChange(of: newTagInput) { _, newValue in
                            if newValue.contains(",") || newValue.contains("，") {
                                commitPendingTagInput()
                            }
                        }
                    }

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
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    internal var footerSection: some View {
        HStack(spacing: SageSpacing.gutterMD) {
            cancelButton

            Spacer(minLength: SageSpacing.gutterSM)

            Button(L10n.QuickEdit.saveChanges(language: language)) {
                save()
            }
            .buttonStyle(SagePrimaryButtonStyle())
            .disabled(!canSave)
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
