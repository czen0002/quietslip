import AppKit
import AppLocalization
import CaptureCoordinator
import CaptureEngine
import SwiftUI

public struct SettingsView: View {
    public static let windowSize = NSSize(width: 600, height: 580)

    @ObservedObject private var appState: AppState
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var shortcutStore: AppShortcutStore
    @StateObject private var hostWindowBox = SettingsHostWindowBox()
    @Environment(\.appLanguage) private var language

    public init(appState: AppState) {
        self.appState = appState
        self.settings = appState.settings
        self.shortcutStore = appState.shortcutStore
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerSection
            hairlineDivider

            ScrollView {
                VStack(alignment: .leading, spacing: SageSpacing.gutterXL) {
                    shortcutsSection
                    generalAndAppearanceSection
                    accessibilitySection
                    localStorageSection
                }
                .padding(SageSpacing.gutterXL)
            }
        }
        .frame(width: Self.windowSize.width, height: Self.windowSize.height)
        .background(SageColors.surface)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .background(
            SettingsWindowAccessor { window in
                hostWindowBox.attach(to: window)
            }
        )
        .onAppear {
            appState.refreshAccessibilityTrust()
            shortcutStore.refreshConflicts()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard let hostWindow = hostWindowBox.window,
                  (notification.object as? NSWindow) === hostWindow else {
                return
            }
            hostWindowBox.reapplyWindowChromeIfNeeded()
            shortcutStore.refreshConflicts()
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

    // MARK: - Custom Stitch Header

    private var headerSection: some View {
        HStack(spacing: SageSpacing.gutterMD) {
            ZStack {
                RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
                    .fill(SageColors.primary)
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SageColors.onPrimary)
            }
            .frame(width: 32, height: 32)

            Text(L10n.Settings.headerTitle(language: language))
                .sageText(.titleLg, color: SageColors.onSurface)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, SageSpacing.gutterXL)
        .padding(.top, SageSpacing.gutterXS)
        .padding(.bottom, SageSpacing.gutterLG)
        .background(SageColors.surfaceContainerLow, ignoresSafeAreaEdges: .top)
    }

    // MARK: - Section 1: Shortcuts

    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            HStack(spacing: SageSpacing.gutterSM) {
                SageSectionHeader(
                    L10n.Settings.shortcutsSection(language: language),
                    systemImage: "keyboard"
                )

                Spacer(minLength: SageSpacing.gutterSM)

                Button {
                    shortcutStore.resetAll()
                } label: {
                    Text(L10n.Settings.resetShortcutsButton(language: language))
                }
                .buttonStyle(SageSecondaryButtonStyle(compact: true))
                .fixedSize()
                .disabled(!shortcutStore.hasCustomOrDisabledBindings)
            }
            .padding(.horizontal, SageSpacing.gutterXS)

            VStack(alignment: .leading, spacing: SageSpacing.gutterMD) {
                ForEach(AppShortcutScope.allCases, id: \.self) { scope in
                    shortcutScopeCard(for: scope)
                }
            }
        }
    }

    private func shortcutScopeCard(for scope: AppShortcutScope) -> some View {
        let actions = AppShortcutAction.actions(in: scope)
        return groupedCard {
            VStack(alignment: .leading, spacing: 2) {
                Text(scopeGroupTitle(for: scope))
                    .sageText(.labelMd, color: SageColors.onSurface)
                Text(scopeGroupSubtitle(for: scope))
                    .sageText(.labelSm, color: SageColors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SageSpacing.gutterLG)
            .padding(.vertical, 10)
            .background(SageColors.surfaceContainerLow)

            hairlineDivider

            ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                if index > 0 {
                    hairlineDivider
                }
                shortcutRow(for: action)
            }
        }
    }

    private func shortcutRow(for action: AppShortcutAction) -> some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            HStack(spacing: SageSpacing.gutterLG) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.localizedTitle(language: language))
                        .sageText(.bodyMd, color: SageColors.onSurface)
                    Text(action.localizedDescription(language: language))
                        .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: SageSpacing.gutterSM)

                SageShortcutRecorder(action: action, store: shortcutStore)
            }

            if let rowConflicts = shortcutStore.conflicts[action], !rowConflicts.isEmpty {
                VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
                    ForEach(Array(rowConflicts.enumerated()), id: \.offset) { _, conflict in
                        conflictWarningStrip(for: conflict)
                    }
                }
            }
        }
        .padding(.horizontal, SageSpacing.gutterLG)
        .padding(.vertical, SageSpacing.gutterMD)
    }

    private func conflictWarningStrip(for conflict: ShortcutConflict) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SageColors.onSecondaryContainer)

            Text(conflictMessage(for: conflict))
                .sageText(.bodySm, color: SageColors.onSecondaryContainer)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, SageSpacing.gutterMD)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
                .fill(SageColors.secondaryContainer)
        )
    }

    private func scopeGroupTitle(for scope: AppShortcutScope) -> String {
        switch scope {
        case .global:
            return L10n.Settings.globalShortcutsGroupTitle(language: language)
        case .appWindow:
            return L10n.Settings.windowShortcutsGroupTitle(language: language)
        case .modalPanel:
            return L10n.Settings.panelShortcutsGroupTitle(language: language)
        }
    }

    private func scopeGroupSubtitle(for scope: AppShortcutScope) -> String {
        switch scope {
        case .global:
            return L10n.Settings.globalShortcutsGroupSubtitle(language: language)
        case .appWindow:
            return L10n.Settings.windowShortcutsGroupSubtitle(language: language)
        case .modalPanel:
            return L10n.Settings.panelShortcutsGroupSubtitle(language: language)
        }
    }

    private func conflictMessage(for conflict: ShortcutConflict) -> String {
        switch conflict {
        case .systemShortcut:
            return L10n.ShortcutRecorder.conflictSystemInline(language: language)
        case .appShortcut(let otherAction):
            return L10n.ShortcutRecorder.conflictAppInline(
                otherAction.localizedTitle(language: language),
                language: language
            )
        case .reservedMenuItem(let title):
            return L10n.ShortcutRecorder.conflictMenuInline(title, language: language)
        }
    }

    // MARK: - Section 2: General & Appearance

    private var generalAndAppearanceSection: some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            SageSectionHeader(
                L10n.Settings.generalAndAppearanceSection(language: language),
                systemImage: "slider.horizontal.3"
            )
            .padding(.horizontal, SageSpacing.gutterXS)

            groupedCard {
                VStack(alignment: .leading, spacing: SageSpacing.gutterMD) {
                    HStack(spacing: SageSpacing.gutterLG) {
                        Text(L10n.Settings.languageLabel(language: language))
                            .sageText(.bodyMd, color: SageColors.onSurface)

                        Spacer(minLength: SageSpacing.gutterSM)

                        Picker(
                            L10n.Settings.languageLabel(language: language),
                            selection: $settings.languagePreference
                        ) {
                            ForEach(AppLanguagePreference.allCases) { option in
                                Text(option.displayName(in: language))
                                    .tag(option)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 170, alignment: .trailing)
                    }

                    if appState.needsRestartForSystemChrome {
                        HStack(spacing: SageSpacing.gutterMD) {
                            Text(L10n.Settings.restartHint(language: language))
                                .sageText(.bodySm, color: SageColors.onSecondaryContainer)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: SageSpacing.gutterSM)

                            if appState.canRelaunchApplication {
                                Button {
                                    appState.relaunchApplication()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.system(size: 11, weight: .medium))
                                        Text(L10n.Settings.restartButton(language: language))
                                    }
                                }
                                .buttonStyle(SageSecondaryButtonStyle(compact: true))
                                .fixedSize()
                            }
                        }
                        .padding(.horizontal, SageSpacing.gutterMD)
                        .padding(.vertical, SageSpacing.gutterSM)
                        .background(
                            RoundedRectangle(cornerRadius: SageRadius.defaultRadius, style: .continuous)
                                .fill(SageColors.secondaryContainer)
                        )
                    }
                }
                .padding(.horizontal, SageSpacing.gutterLG)
                .padding(.vertical, SageSpacing.gutterMD)

                hairlineDivider

                HStack(spacing: SageSpacing.gutterLG) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.Settings.cleanPDFLineBreaksToggle(language: language))
                            .sageText(.bodyMd, color: SageColors.onSurface)
                        Text(L10n.Settings.cleanPDFLineBreaksDescription(language: language))
                            .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: SageSpacing.gutterSM)

                    Toggle(isOn: $settings.cleanPDFLineBreaks) {
                        EmptyView()
                    }
                    .labelsHidden()
                    .toggleStyle(SageToggleStyle())
                    .accessibilityLabel(L10n.Settings.cleanPDFLineBreaksToggle(language: language))
                }
                .padding(.horizontal, SageSpacing.gutterLG)
                .padding(.vertical, SageSpacing.gutterMD)

                hairlineDivider

                HStack(spacing: SageSpacing.gutterLG) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.Settings.showDockIconToggle(language: language))
                            .sageText(.bodyMd, color: SageColors.onSurface)
                        Text(L10n.Settings.showDockIconDescription(language: language))
                            .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: SageSpacing.gutterSM)

                    Toggle(isOn: $settings.showDockIcon) {
                        EmptyView()
                    }
                    .labelsHidden()
                    .toggleStyle(SageToggleStyle())
                    .accessibilityLabel(L10n.Settings.showDockIconToggle(language: language))
                    .onChange(of: settings.showDockIcon) { _, _ in
                        appState.applyDockVisibility()
                        NSApp?.activate(ignoringOtherApps: true)
                    }
                }
                .padding(.horizontal, SageSpacing.gutterLG)
                .padding(.vertical, SageSpacing.gutterMD)
            }
        }
    }

    // MARK: - Section 3: Accessibility

    private var accessibilitySection: some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            SageSectionHeader(
                L10n.Settings.accessibilitySection(language: language),
                systemImage: "accessibility"
            )
            .padding(.horizontal, SageSpacing.gutterXS)

            groupedCard {
                HStack(spacing: SageSpacing.gutterLG) {
                    HStack(spacing: SageSpacing.gutterMD) {
                        ZStack {
                            Circle()
                                .fill(
                                    appState.isAccessibilityTrusted
                                        ? SageColors.surfaceVariant
                                        : SageColors.secondaryContainer
                                )
                            Image(
                                systemName: appState.isAccessibilityTrusted
                                    ? "checkmark.circle.fill"
                                    : "exclamationmark.triangle.fill"
                            )
                            .font(.system(size: appState.isAccessibilityTrusted ? 16 : 14, weight: .semibold))
                            .foregroundStyle(
                                appState.isAccessibilityTrusted
                                    ? SageColors.primary
                                    : SageColors.onSecondaryContainer
                            )
                        }
                        .frame(width: 32, height: 32)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                appState.isAccessibilityTrusted
                                    ? L10n.Settings.accessibilityGranted(language: language)
                                    : L10n.Settings.accessibilityNotGranted(language: language)
                            )
                            .sageText(.bodyMd, color: SageColors.onSurface)

                            Text(
                                appState.isAccessibilityTrusted
                                    ? L10n.Settings.accessibilityGrantedDescription(language: language)
                                    : L10n.Settings.accessibilityNotGrantedDescription(language: language)
                            )
                            .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer(minLength: SageSpacing.gutterSM)

                    Button {
                        appState.openAccessibilitySettings()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.forward.square")
                                .font(.system(size: 11, weight: .medium))
                            Text(L10n.Settings.openSystemSettingsButton(language: language))
                        }
                    }
                    .buttonStyle(SageSecondaryButtonStyle(compact: true))
                    .fixedSize()
                }
                .padding(.horizontal, SageSpacing.gutterLG)
                .padding(.vertical, SageSpacing.gutterMD)

                hairlineDivider

                HStack(spacing: SageSpacing.gutterMD) {
                    Text(L10n.Settings.setupGuidePrompt(language: language))
                        .sageText(.bodySm, color: SageColors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: SageSpacing.gutterSM)

                    Button {
                        appState.presentOnboarding()
                    } label: {
                        Text(L10n.Settings.openSetupGuideButton(language: language))
                            .sageText(.labelMd, color: SageColors.primary)
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                }
                .padding(.horizontal, SageSpacing.gutterLG)
                .padding(.vertical, 10)
                .background(SageColors.surfaceContainerLow)
            }
        }
    }

    // MARK: - Section 4: Local Storage

    private var localStorageSection: some View {
        VStack(alignment: .leading, spacing: SageSpacing.gutterSM) {
            SageSectionHeader(
                L10n.Settings.localStorageSection(language: language),
                systemImage: "folder"
            )
            .padding(.horizontal, SageSpacing.gutterXS)

            groupedCard {
                HStack(spacing: SageSpacing.gutterLG) {
                    VStack(alignment: .leading, spacing: SageSpacing.gutterXS) {
                        Text(L10n.Settings.storagePathLabel(language: language))
                            .sageText(.labelSm, color: SageColors.onSurfaceVariant)

                        Text(appState.databaseURL.path(percentEncoded: false))
                            .sageText(.monoSm, color: SageColors.onSurface)
                            .textSelection(.enabled)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: SageSpacing.gutterSM)

                    Button {
                        appState.revealDatabaseInFinder()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "folder")
                                .font(.system(size: 11, weight: .medium))
                            Text(L10n.Settings.revealInFinder(language: language))
                        }
                    }
                    .buttonStyle(SageSecondaryButtonStyle(compact: true))
                    .fixedSize()
                }
                .padding(.horizontal, SageSpacing.gutterLG)
                .padding(.vertical, SageSpacing.gutterMD)
            }
        }
    }

    // MARK: - Helpers

    private func groupedCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: SageRadius.md, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SageColors.surfaceContainerLowest)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(SageColors.outlineVariant, lineWidth: SageBorder.hairline)
        )
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(SageColors.outlineVariant)
            .frame(height: SageBorder.hairline)
    }

    @MainActor
    fileprivate static func configureHostWindow(_ window: NSWindow) {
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

@MainActor
private final class SettingsHostWindowBox: ObservableObject {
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
        SettingsView.configureHostWindow(window)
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

private struct SettingsWindowAccessor: NSViewRepresentable {
    let onResolve: @MainActor (NSWindow?) -> Void

    func makeNSView(context: Context) -> SettingsWindowObserverNSView {
        let view = SettingsWindowObserverNSView()
        view.onWindowChange = onResolve
        return view
    }

    func updateNSView(_ nsView: SettingsWindowObserverNSView, context: Context) {
        nsView.onWindowChange = onResolve
        onResolve(nsView.window)
    }
}

private final class SettingsWindowObserverNSView: NSView {
    var onWindowChange: (@MainActor (NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}
