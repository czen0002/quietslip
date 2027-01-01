import AppKit
import AppLocalization
import CaptureCoordinator
import CaptureEngine
import SwiftUI

public struct OnboardingView: View {
    public static let windowSize = NSSize(width: 576, height: 520)
    internal static let languageSwitcherAccessibilityIdentifier = "onboarding.languageSwitcher"

    public enum Step: Int, CaseIterable {
        case accessibility = 1
        case shortcutsAndPractice = 2
    }

    @ObservedObject private var appState: AppState
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var shortcutStore: AppShortcutStore
    @StateObject private var hostWindowBox = OnboardingHostWindowBox()
    @Environment(\.appLanguage) private var language
    private let onDismiss: (() -> Void)?

    @State private var currentStep: Step = .accessibility
    @State private var baselineLibraryRevision: Int = 0
    @State private var practiceCapturedQuote: String?
    @State private var isLanguageSwitcherHovered = false
    @State private var languageMenuAnchor = OnboardingLanguageMenuAnchor()

    public init(appState: AppState, onDismiss: (() -> Void)? = nil) {
        self.appState = appState
        self.settings = appState.settings
        self.shortcutStore = appState.shortcutStore
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
            hairlineDivider
            stepIndicator
            hairlineDivider

            ScrollView(.vertical) {
                Group {
                    switch currentStep {
                    case .accessibility:
                        accessibilityStepView
                    case .shortcutsAndPractice:
                        shortcutsPracticeStepView
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            hairlineDivider
            footerSection
        }
        .frame(width: Self.windowSize.width, height: Self.windowSize.height)
        .background(SageColors.surface)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .background(
            OnboardingWindowAccessor { window in
                hostWindowBox.attach(to: window)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        )
        .onAppear {
            baselineLibraryRevision = appState.libraryRevision
            appState.refreshAccessibilityTrust()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard let hostWindow = hostWindowBox.window,
                  (notification.object as? NSWindow) === hostWindow else {
                return
            }
            hostWindowBox.reapplyWindowChromeIfNeeded()
        }
        .onChange(of: appState.libraryRevision) { _, newRevision in
            if newRevision > baselineLibraryRevision,
               let latest = appState.recentHighlights.first {
                practiceCapturedQuote = latest.highlight.quote
            }
        }
        .task {
            while !Task.isCancelled {
                appState.refreshAccessibilityTrust()
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    break
                }
            }
        }
    }

    // MARK: - Header & Step Indicator

    private var headerSection: some View {
        HStack(alignment: .center, spacing: SageSpacing.gutterMD) {
            SageBrandLogo(size: 44, cornerRadius: 10)

            Text(L10n.Onboarding.windowTitle(language: language))
                .sageText(.titleLg, color: SageColors.onSurface)

            Spacer(minLength: SageSpacing.gutterSM)

            languageSwitcherButton
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.top, SageSpacing.gutterXS)
        .padding(.bottom, SageSpacing.gutterMD)
        .background(SageColors.surfaceContainerLow, ignoresSafeAreaEdges: .top)
    }

    private var languageSwitcherButton: some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
        let currentDisplayName = settings.languagePreference.displayName(in: language)
        let tooltip = L10n.Onboarding.languageMenuTooltip(language: language)

        return Button {
            presentLanguageMenu()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SageColors.primary)
                Text(currentDisplayName)
                    .sageText(.labelMd, color: SageColors.onSurface)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(SageColors.onSurfaceVariant)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                shape.fill(
                    isLanguageSwitcherHovered
                        ? SageColors.surfaceContainer
                        : SageColors.surfaceContainerLowest
                )
            )
            .overlay(
                shape.strokeBorder(
                    isLanguageSwitcherHovered
                        ? SageColors.outline
                        : SageColors.outlineVariant,
                    lineWidth: SageBorder.hairline
                )
            )
            .shadow(color: Color.black.opacity(0.04), radius: 1, x: 0, y: 1)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contentShape(shape)
        .accessibilityIdentifier(Self.languageSwitcherAccessibilityIdentifier)
        .accessibilityLabel(tooltip)
        .accessibilityValue(currentDisplayName)
        .background(
            OnboardingLanguageMenuAnchorView(anchor: languageMenuAnchor)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )
        .onHover { hovering in
            withAnimation(SageMotion.stateChange) {
                isLanguageSwitcherHovered = hovering
            }
        }
        .fixedSize()
        .help(tooltip)
    }

    private func presentLanguageMenu() {
        guard let anchorView = languageMenuAnchor.view else { return }
        let (menu, target) = makeLanguageMenu(language: language)
        let location = Self.languageMenuPopupOrigin(in: anchorView)
        _ = withExtendedLifetime(target) {
            menu.popUp(positioning: nil, at: location, in: anchorView)
        }
        if let window = anchorView.window {
            let mouseInAnchor = anchorView.convert(window.mouseLocationOutsideOfEventStream, from: nil)
            if !anchorView.bounds.contains(mouseInAnchor) {
                withAnimation(SageMotion.stateChange) {
                    isLanguageSwitcherHovered = false
                }
            }
        }
    }

    @MainActor
    internal func makeLanguageMenu(
        language: ResolvedLanguage
    ) -> (menu: NSMenu, target: OnboardingLanguageMenuTarget) {
        let settings = self.settings
        return Self.makeLanguageMenu(
            selectedPreference: settings.languagePreference,
            language: language,
            onSelect: { option in
                settings.languagePreference = option
            }
        )
    }

    @MainActor
    internal static func makeLanguageMenu(
        selectedPreference: AppLanguagePreference,
        language: ResolvedLanguage,
        onSelect: @escaping @MainActor (AppLanguagePreference) -> Void
    ) -> (menu: NSMenu, target: OnboardingLanguageMenuTarget) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let target = OnboardingLanguageMenuTarget(onSelect: onSelect)

        for option in AppLanguagePreference.allCases {
            let item = NSMenuItem(
                title: option.displayName(in: language),
                action: #selector(OnboardingLanguageMenuTarget.selectLanguage(_:)),
                keyEquivalent: ""
            )
            item.target = target
            item.representedObject = option
            item.state = (selectedPreference == option) ? .on : .off
            item.isEnabled = true
            menu.addItem(item)
        }

        return (menu, target)
    }

    internal static func languageMenuPopupOrigin(in anchorView: NSView) -> NSPoint {
        NSPoint(x: 0, y: anchorView.isFlipped ? anchorView.bounds.maxY + 4 : -4)
    }

    private var stepIndicator: some View {
        HStack(spacing: SageSpacing.gutterSM) {
            stepBadge(
                step: .accessibility,
                title: Self.stepBadgeTitle(for: .accessibility, language: language),
                isComplete: appState.isAccessibilityTrusted
            )
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(SageColors.onSurfaceVariant)
            stepBadge(
                step: .shortcutsAndPractice,
                title: Self.stepBadgeTitle(for: .shortcutsAndPractice, language: language),
                isComplete: practiceCapturedQuote != nil
            )
            Spacer()
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.vertical, SageSpacing.gutterSM)
        .background(SageColors.surface)
    }

    private func stepBadge(step: Step, title: String, isComplete: Bool) -> some View {
        let isActive = currentStep == step
        let foreground = isActive ? SageColors.onPrimary : SageColors.onSurfaceVariant

        return Button {
            currentStep = step
        } label: {
            HStack(spacing: 6) {
                if isComplete {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isActive ? SageColors.onPrimary : SageColors.primary)
                } else {
                    Text("\(step.rawValue)")
                        .sageText(.monoSm, color: foreground, tabularNums: true)
                }
                Text(title)
                    .sageText(.labelMd, color: foreground)
            }
            .padding(.horizontal, SageSpacing.gutterMD)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(isActive ? SageColors.primary : SageColors.surfaceContainerLow)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isActive ? SageColors.primary : SageColors.outlineVariant,
                        lineWidth: SageBorder.hairline
                    )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    internal static func stepBadgeTitle(for step: Step, language: ResolvedLanguage) -> String {
        let rawTitle: String = switch step {
        case .accessibility:
            L10n.Onboarding.stepAccessibility(language: language)
        case .shortcutsAndPractice:
            L10n.Onboarding.stepShortcutsAndPractice(language: language)
        }
        let prefix = "\(step.rawValue). "
        if rawTitle.hasPrefix(prefix) {
            return String(rawTitle.dropFirst(prefix.count))
        }
        return rawTitle
    }

    // MARK: - Step 1: Accessibility Permission

    private var accessibilityStepView: some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterLG) {
            VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
                Text(L10n.Onboarding.accessibilityTitle(language: language))
                    .sageText(.titleMd, color: SageColors.onSurface)

                Text(L10n.Onboarding.accessibilityDescription(language: language))
                    .sageText(.bodyMd, color: SageColors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: SageSpacing.gutterMD) {
                ZStack {
                    Circle()
                        .fill(
                            appState.isAccessibilityTrusted
                                ? SageColors.surfaceVariant
                                : SageColors.secondaryContainer
                        )
                    Image(systemName: appState.isAccessibilityTrusted ? "checkmark.circle.fill" : "lock.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(
                            appState.isAccessibilityTrusted
                                ? SageColors.primary
                                : SageColors.onSecondaryContainer
                        )
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        appState.isAccessibilityTrusted
                            ? L10n.Onboarding.accessibilityGrantedTitle(language: language)
                            : L10n.Onboarding.accessibilityNotGrantedTitle(language: language)
                    )
                    .sageText(.titleMd, color: SageColors.onSurface)

                    Text(
                        appState.isAccessibilityTrusted
                            ? L10n.Onboarding.accessibilityGrantedDescription(language: language)
                            : L10n.Onboarding.accessibilityNotGrantedDescription(language: language)
                    )
                    .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: SageSpacing.gutterSM)

                if !appState.isAccessibilityTrusted {
                    Button {
                        appState.openAccessibilitySettings()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.forward.square")
                                .font(.system(size: 12, weight: .medium))
                            Text(L10n.Onboarding.openSystemSettingsButton(language: language))
                        }
                    }
                    .buttonStyle(SagePrimaryButtonStyle(compact: true))
                    .fixedSize()
                }
            }
            .padding(SageSpacing.gutterLG)
            .background(
                RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
                    .fill(SageColors.surfaceContainerLowest)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
                    .strokeBorder(
                        appState.isAccessibilityTrusted
                            ? SageColors.primary
                            : SageColors.outlineVariant,
                        lineWidth: SageBorder.hairline
                    )
            )

            Text(L10n.Onboarding.automationTip(language: language))
                .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(SageSpacing.gutterXL)
    }

    // MARK: - Step 2: Shortcuts & Sample Passage

    private var shortcutsPracticeStepView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.Onboarding.shortcutsTitle(language: language))
                .sageText(.titleMd, color: SageColors.onSurface)

            VStack(spacing: 0) {
                HStack(spacing: SageSpacing.gutterMD) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L10n.Onboarding.quickSaveTitle(language: language))
                            .sageText(.bodyMd, color: SageColors.onSurface)
                        Text(L10n.Onboarding.quickSaveDescription(language: language))
                            .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: SageSpacing.gutterSM)
                    SageShortcutRecorder(action: .captureSilent, store: shortcutStore)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                hairlineDivider

                HStack(spacing: SageSpacing.gutterMD) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L10n.Onboarding.captureWithNoteTitle(language: language))
                            .sageText(.bodyMd, color: SageColors.onSurface)
                        Text(L10n.Onboarding.captureWithNoteDescription(language: language))
                            .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: SageSpacing.gutterSM)
                    SageShortcutRecorder(action: .captureWithNote, store: shortcutStore)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .background(
                RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
                    .fill(SageColors.surfaceContainerLowest)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
                    .strokeBorder(SageColors.outlineVariant, lineWidth: SageBorder.hairline)
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: SageSpacing.gutterSM) {
                    Text(L10n.Onboarding.samplePrompt(language: language))
                        .sageText(.labelSm, color: SageColors.onSurfaceVariant)
                    Spacer()
                    if practiceCapturedQuote != nil {
                        HStack(spacing: SageSpacing.gutterXS) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text(L10n.Onboarding.capturedBadge(language: language))
                                .sageText(.labelSm, color: SageColors.primary)
                        }
                        .foregroundStyle(SageColors.primary)
                        .padding(.horizontal, SageSpacing.gutterSM)
                        .padding(.vertical, 3)
                        .background(SageColors.surfaceVariant, in: Capsule())
                    }
                }

                SelectableSampleTextView(
                    text: L10n.Onboarding.samplePassage(
                        quickSaveShortcut: shortcutStore.displayString(for: .captureSilent),
                        captureWithNoteShortcut: shortcutStore.displayString(for: .captureWithNote),
                        language: language
                    )
                )
                    .frame(height: 68)
                    .padding(.horizontal, SageSpacing.gutterMD)
                    .padding(.vertical, SageSpacing.gutterSM)
                    .background(
                        RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
                            .fill(SageColors.surfaceContainerLowest)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
                            .strokeBorder(
                                practiceCapturedQuote != nil
                                    ? SageColors.primary
                                    : SageColors.outlineVariant,
                                lineWidth: SageBorder.hairline
                            )
                    )
            }
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.vertical, 12)
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: SageSpacing.gutterMD) {
            if currentStep == .shortcutsAndPractice {
                Button {
                    currentStep = .accessibility
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 11, weight: .medium))
                        Text(L10n.Onboarding.backButton(language: language))
                    }
                }
                .buttonStyle(SageSecondaryButtonStyle())
                .fixedSize()
            }

            Spacer()

            if currentStep == .accessibility {
                Button {
                    baselineLibraryRevision = appState.libraryRevision
                    currentStep = .shortcutsAndPractice
                } label: {
                    HStack(spacing: 5) {
                        Text(L10n.Onboarding.nextButton(language: language))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                .buttonStyle(SagePrimaryButtonStyle())
                .fixedSize()
            } else {
                Button {
                    appState.completeOnboarding()
                    onDismiss?()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L10n.Onboarding.finishButton(language: language))
                    }
                }
                .buttonStyle(SagePrimaryButtonStyle())
                .fixedSize()
            }
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.vertical, 10)
        .background(SageColors.surfaceContainerLow)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(SageColors.outlineVariant)
            .frame(height: SageBorder.hairline)
    }

    @MainActor
    internal static func configureHostWindow(_ window: NSWindow) {
        if window.titleVisibility != .hidden {
            window.titleVisibility = .hidden
        }
        if !window.titlebarAppearsTransparent {
            window.titlebarAppearsTransparent = true
        }
        if window.titlebarSeparatorStyle != .none {
            window.titlebarSeparatorStyle = .none
        }
        if window.backgroundColor != SageNSColors.surfaceContainerLow {
            window.backgroundColor = SageNSColors.surfaceContainerLow
        }
    }
}

private struct SelectableSampleTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = SageTypography.nsFont(for: .quoteMd)
        textView.textColor = SageNSColors.onSurface
        textView.string = text
        textView.textContainerInset = NSSize(
            width: 2,
            height: SageTextStyle.quoteMd.cjkTopOverflowInset
        )
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? NSTextView else { return }
        let targetFont = SageTypography.nsFont(for: .quoteMd)
        if textView.font != targetFont {
            textView.font = targetFont
        }
        if textView.textColor != SageNSColors.onSurface {
            textView.textColor = SageNSColors.onSurface
        }
        let targetInset = NSSize(
            width: 2,
            height: SageTextStyle.quoteMd.cjkTopOverflowInset
        )
        if textView.textContainerInset != targetInset {
            textView.textContainerInset = targetInset
        }
        if textView.string != text {
            textView.string = text
        }
    }
}

@MainActor
internal final class OnboardingLanguageMenuTarget: NSObject {
    private let onSelect: @MainActor (AppLanguagePreference) -> Void

    init(onSelect: @escaping @MainActor (AppLanguagePreference) -> Void) {
        self.onSelect = onSelect
        super.init()
    }

    @objc func selectLanguage(_ sender: NSMenuItem) {
        guard let option = sender.representedObject as? AppLanguagePreference else {
            return
        }
        onSelect(option)
    }
}

@MainActor
private final class OnboardingLanguageMenuAnchor {
    weak var view: NSView?
}

internal final class OnboardingLanguageMenuAnchorNSView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func isAccessibilityElement() -> Bool {
        false
    }
}

private struct OnboardingLanguageMenuAnchorView: NSViewRepresentable {
    let anchor: OnboardingLanguageMenuAnchor

    func makeNSView(context: Context) -> OnboardingLanguageMenuAnchorNSView {
        let view = OnboardingLanguageMenuAnchorNSView(frame: .zero)
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: OnboardingLanguageMenuAnchorNSView, context: Context) {
        anchor.view = nsView
    }
}

@MainActor
private final class OnboardingHostWindowBox: ObservableObject {
    weak var window: NSWindow?
    private var observations: [NSKeyValueObservation] = []
    private var isChromeReapplyScheduled = false

    func attach(to window: NSWindow?) {
        if let window, window === self.window {
            reapplyWindowChromeIfNeeded()
            return
        }

        observations.removeAll()
        isChromeReapplyScheduled = false
        self.window = window

        guard let window else { return }

        observations = [
            window.observe(\.titleVisibility, options: [.new]) { [weak self] observedWindow, change in
                guard Self.driftedFromExpected(
                    changeValue: change.newValue,
                    readCurrent: { observedWindow.titleVisibility },
                    expected: .hidden
                ) else { return }
                self?.scheduleChromeReapplyFromKVO()
            },
            window.observe(\.titlebarAppearsTransparent, options: [.new]) { [weak self] observedWindow, change in
                guard Self.driftedFromExpected(
                    changeValue: change.newValue,
                    readCurrent: { observedWindow.titlebarAppearsTransparent },
                    expected: true
                ) else { return }
                self?.scheduleChromeReapplyFromKVO()
            },
            window.observe(\.titlebarSeparatorStyle, options: [.new]) { [weak self] observedWindow, change in
                guard Self.driftedFromExpected(
                    changeValue: change.newValue,
                    readCurrent: { observedWindow.titlebarSeparatorStyle },
                    expected: NSTitlebarSeparatorStyle.none
                ) else { return }
                self?.scheduleChromeReapplyFromKVO()
            }
        ]

        reapplyWindowChromeIfNeeded()
    }

    func reapplyWindowChromeIfNeeded() {
        guard let window else { return }
        OnboardingView.configureHostWindow(window)
    }

    private nonisolated static func driftedFromExpected<Value: Equatable>(
        changeValue: Value?,
        readCurrent: @MainActor () -> Value,
        expected: Value
    ) -> Bool {
        if let changeValue {
            return changeValue != expected
        }
        guard Thread.isMainThread else {
            return true
        }
        return MainActor.assumeIsolated {
            readCurrent() != expected
        }
    }

    private nonisolated func scheduleChromeReapplyFromKVO() {
        if Thread.isMainThread {
            let shouldSchedule = MainActor.assumeIsolated { () -> Bool in
                guard !self.isChromeReapplyScheduled else { return false }
                self.isChromeReapplyScheduled = true
                return true
            }
            guard shouldSchedule else { return }
        }
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isChromeReapplyScheduled = false
                self.reapplyWindowChromeIfNeeded()
            }
        }
    }
}

private struct OnboardingWindowAccessor: NSViewRepresentable {
    let onResolve: @MainActor (NSWindow?) -> Void

    func makeNSView(context: Context) -> OnboardingWindowObserverNSView {
        let view = OnboardingWindowObserverNSView()
        view.onWindowChange = onResolve
        return view
    }

    func updateNSView(_ nsView: OnboardingWindowObserverNSView, context: Context) {
        nsView.onWindowChange = onResolve
        onResolve(nsView.window)
    }
}

internal final class OnboardingWindowObserverNSView: NSView {
    var onWindowChange: (@MainActor (NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func isAccessibilityElement() -> Bool {
        false
    }
}
