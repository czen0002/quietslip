import AppLocalization
import Foundation
import Testing

@Suite("AppLocalization", .serialized)
struct AppLocalizationTests {
    @Test("All languages have identical non-empty keys and matching format specifiers")
    func allLanguagesHaveIdenticalNonEmptyKeysAndMatchingFormatSpecifiers() throws {
        let en = try #require(AppLocalization.stringsTable(for: .en), "Missing en.lproj/Localizable.strings")
        let zhHans = try #require(AppLocalization.stringsTable(for: .zhHans), "Missing zh-Hans.lproj/Localizable.strings")
        let zhHant = try #require(AppLocalization.stringsTable(for: .zhHant), "Missing zh-Hant.lproj/Localizable.strings")

        #expect(!en.isEmpty)
        #expect(Set(zhHans.keys) == Set(en.keys))
        #expect(Set(zhHant.keys) == Set(en.keys))

        let tables: [(ResolvedLanguage, [String: String])] = [
            (.en, en),
            (.zhHans, zhHans),
            (.zhHant, zhHant)
        ]

        for (language, table) in tables {
            for (key, value) in table {
                #expect(
                    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "Empty value for key '\(key)' in \(language.rawValue)"
                )
            }
        }

        for key in en.keys.sorted() {
            let enValue = try #require(en[key])
            let zhHansValue = try #require(zhHans[key])
            let zhHantValue = try #require(zhHant[key])

            let enSignature = try extractFormatSignature(from: enValue, key: key, language: .en)
            let zhHansSignature = try extractFormatSignature(from: zhHansValue, key: key, language: .zhHans)
            let zhHantSignature = try extractFormatSignature(from: zhHantValue, key: key, language: .zhHant)

            #expect(
                zhHansSignature == enSignature,
                "Format specifier mismatch for '\(key)': en=\(enSignature), zh-Hans=\(zhHansSignature)"
            )
            #expect(
                zhHantSignature == enSignature,
                "Format specifier mismatch for '\(key)': en=\(enSignature), zh-Hant=\(zhHantSignature)"
            )
        }
    }

    @Test("System preferred languages resolve to zh-Hans, zh-Hant, or en fallback")
    func systemPreferredLanguagesResolutionAndFallback() {
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-Hans-CN"]) == .zhHans)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-CN"]) == .zhHans)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-SG"]) == .zhHans)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh"]) == .zhHans)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh_CN"]) == .zhHans)

        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-Hant-TW"]) == .zhHant)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-Hant-HK"]) == .zhHant)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-TW"]) == .zhHant)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-HK"]) == .zhHant)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh-MO"]) == .zhHant)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["zh_Hant_TW"]) == .zhHant)

        #expect(ResolvedLanguage.resolve(preferredLanguages: ["en-US"]) == .en)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["en-GB"]) == .en)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["ja-JP"]) == .en)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["fr-FR"]) == .en)
        #expect(ResolvedLanguage.resolve(preferredLanguages: []) == .en)

        #expect(ResolvedLanguage.resolve(preferredLanguages: ["ja-JP", "zh-Hant-HK"]) == .zhHant)
        #expect(ResolvedLanguage.resolve(preferredLanguages: ["ko-KR", "zh-Hans-SG", "en-US"]) == .zhHans)

        #expect(ResolvedLanguage.zhHans.keyboardShortcutsCode == "zh-Hans")
        #expect(ResolvedLanguage.zhHant.keyboardShortcutsCode == "zh-TW")
        #expect(ResolvedLanguage.en.keyboardShortcutsCode == "en")
    }

    @Test("Picker display names use native labels for explicit languages and localized Follow System")
    func pickerDisplayNamesUseNativeLabelsForExplicitLanguages() {
        for uiLanguage in ResolvedLanguage.allCases {
            #expect(AppLanguagePreference.zhHans.displayName(in: uiLanguage) == "简体中文")
            #expect(AppLanguagePreference.zhHant.displayName(in: uiLanguage) == "繁體中文")
            #expect(AppLanguagePreference.en.displayName(in: uiLanguage) == "English")
        }

        #expect(AppLanguagePreference.system.displayName(in: .zhHans) == "跟随系统")
        #expect(AppLanguagePreference.system.displayName(in: .zhHant) == "跟隨系統")
        #expect(AppLanguagePreference.system.displayName(in: .en) == "Follow System")
    }

    @Test("L10n spot checks confirmed terminology, pluralization, and withLanguage restore semantics")
    func l10nSpotChecksConfirmedTerminologyAndPluralization() {
        // App
        #expect(L10n.App.displayName(language: .en) == "Quietslip")
        #expect(L10n.App.displayName(language: .zhHans) == "静摘")
        #expect(L10n.App.displayName(language: .zhHant) == "靜摘")

        // MainWindow
        #expect(L10n.MainWindow.exportButton(language: .zhHans) == "导出 Markdown")
        #expect(L10n.MainWindow.exportButton(language: .zhHant) == "匯出 Markdown")
        #expect(L10n.MainWindow.exportButton(language: .en) == "Export Markdown")

        #expect(L10n.MainWindow.boardMode(language: .en) == "Board View")
        #expect(L10n.MainWindow.boardMode(language: .zhHans) == "看板视图")
        #expect(L10n.MainWindow.boardMode(language: .zhHant) == "看板檢視")

        #expect(L10n.MainWindow.listMode(language: .en) == "List View")
        #expect(L10n.MainWindow.listMode(language: .zhHans) == "列表视图")
        #expect(L10n.MainWindow.listMode(language: .zhHant) == "列表檢視")

        #expect(L10n.MainWindow.searchPlaceholder(language: .en) == "Search slips, #tags…")
        #expect(L10n.MainWindow.searchPlaceholder(language: .zhHans) == "搜索摘录、#标签…")
        #expect(L10n.MainWindow.searchPlaceholder(language: .zhHant) == "搜尋摘錄、#標籤…")

        #expect(L10n.MainWindow.highlightCount(1, language: .zhHans) == "1 条摘录")
        #expect(L10n.MainWindow.highlightCount(1, language: .zhHant) == "1 則摘錄")
        #expect(L10n.MainWindow.highlightCount(1, language: .en) == "1 slip")
        #expect(L10n.MainWindow.highlightCount(0, language: .en) == "0 slips")
        #expect(L10n.MainWindow.highlightCount(3, language: .zhHans) == "3 条摘录")
        #expect(L10n.MainWindow.highlightCount(3, language: .zhHant) == "3 則摘錄")
        #expect(L10n.MainWindow.highlightCount(3, language: .en) == "3 slips")

        // Sidebar
        #expect(L10n.Sidebar.sourcesSection(language: .zhHans) == "来源")
        #expect(L10n.Sidebar.sourcesSection(language: .zhHant) == "來源")
        #expect(L10n.Sidebar.sourcesSection(language: .en) == "SOURCES")

        #expect(L10n.Sidebar.tagsSection(language: .zhHans) == "标签")
        #expect(L10n.Sidebar.tagsSection(language: .zhHant) == "標籤")
        #expect(L10n.Sidebar.tagsSection(language: .en) == "TAGS")

        #expect(L10n.Sidebar.allHighlights(language: .zhHans) == "全部摘录")
        #expect(L10n.Sidebar.allHighlights(language: .zhHant) == "全部摘錄")
        #expect(L10n.Sidebar.allHighlights(language: .en) == "All Slips")

        #expect(L10n.Sidebar.annotated(language: .zhHans) == "已批注")
        #expect(L10n.Sidebar.annotated(language: .zhHant) == "已批註")
        #expect(L10n.Sidebar.annotated(language: .en) == "Noted")

        #expect(L10n.Sidebar.unannotated(language: .zhHans) == "未批注")
        #expect(L10n.Sidebar.unannotated(language: .zhHant) == "未批註")
        #expect(L10n.Sidebar.unannotated(language: .en) == "Unnoted")

        // Inspector
        #expect(L10n.Inspector.copyText(language: .zhHans) == "复制原文")
        #expect(L10n.Inspector.copyText(language: .zhHant) == "複製原文")
        #expect(L10n.Inspector.copyText(language: .en) == "Copy Quote")

        #expect(L10n.Inspector.copied(language: .zhHans) == "已复制")
        #expect(L10n.Inspector.copied(language: .zhHant) == "已複製")
        #expect(L10n.Inspector.copied(language: .en) == "Copied")

        #expect(L10n.Inspector.goToSource(language: .zhHans) == "前往来源")
        #expect(L10n.Inspector.goToSource(language: .zhHant) == "前往來源")
        #expect(L10n.Inspector.goToSource(language: .en) == "Go to Source")

        #expect(L10n.Inspector.quoteTitle(language: .zhHans) == "原文")
        #expect(L10n.Inspector.quoteTitle(language: .zhHant) == "原文")
        #expect(L10n.Inspector.quoteTitle(language: .en) == "Quote")

        #expect(L10n.Inspector.noteTitle(language: .zhHans) == "批注")
        #expect(L10n.Inspector.noteTitle(language: .zhHant) == "批註")
        #expect(L10n.Inspector.noteTitle(language: .en) == "Note")

        #expect(L10n.Inspector.tagsTitle(language: .zhHans) == "标签")
        #expect(L10n.Inspector.tagsTitle(language: .zhHant) == "標籤")
        #expect(L10n.Inspector.tagsTitle(language: .en) == "Tags")

        #expect(L10n.Inspector.sourceInfoTitle(language: .zhHans) == "来源信息")
        #expect(L10n.Inspector.sourceInfoTitle(language: .zhHant) == "來源資訊")
        #expect(L10n.Inspector.sourceInfoTitle(language: .en) == "Source Info")

        #expect(L10n.Inspector.sourceTitleFieldLabel(language: .zhHans) == "标题")
        #expect(L10n.Inspector.sourceTitleFieldLabel(language: .zhHant) == "標題")
        #expect(L10n.Inspector.sourceTitleFieldLabel(language: .en) == "Title")

        #expect(L10n.Inspector.openLink(language: .zhHans) == "打开链接")
        #expect(L10n.Inspector.openLink(language: .zhHant) == "開啟連結")
        #expect(L10n.Inspector.openLink(language: .en) == "Open Link")

        #expect(L10n.Inspector.localFileLabel(language: .zhHans) == "本地文件")
        #expect(L10n.Inspector.localFileLabel(language: .zhHant) == "本機檔案")
        #expect(L10n.Inspector.localFileLabel(language: .en) == "Local File")

        #expect(L10n.Inspector.openFile(language: .zhHans) == "打开文件")
        #expect(L10n.Inspector.openFile(language: .zhHant) == "開啟檔案")
        #expect(L10n.Inspector.openFile(language: .en) == "Open File")

        // Settings
        #expect(L10n.Settings.generalAndAppearanceSection(language: .zhHans) == "通用与外观")
        #expect(L10n.Settings.generalAndAppearanceSection(language: .zhHant) == "一般與外觀")
        #expect(L10n.Settings.generalAndAppearanceSection(language: .en) == "General & Appearance")

        #expect(L10n.Settings.languageLabel(language: .zhHans) == "界面语言")
        #expect(L10n.Settings.languageLabel(language: .zhHant) == "介面語言")
        #expect(L10n.Settings.languageLabel(language: .en) == "Language")

        #expect(L10n.Settings.restartButton(language: .zhHans) == "重新启动")
        #expect(L10n.Settings.restartButton(language: .zhHant) == "重新啟動")
        #expect(L10n.Settings.restartButton(language: .en) == "Restart")

        #expect(L10n.Settings.revealInFinder(language: .zhHans) == "在 Finder 中显示")
        #expect(L10n.Settings.revealInFinder(language: .zhHant) == "在 Finder 中顯示")
        #expect(L10n.Settings.revealInFinder(language: .en) == "Reveal in Finder")

        // Onboarding
        #expect(L10n.Onboarding.windowTitle(language: .zhHans) == "欢迎使用静摘")
        #expect(L10n.Onboarding.windowTitle(language: .zhHant) == "歡迎使用靜摘")
        #expect(L10n.Onboarding.windowTitle(language: .en) == "Welcome to Quietslip")

        #expect(L10n.Onboarding.stepAccessibility(language: .zhHans) == "1. 辅助功能权限")
        #expect(L10n.Onboarding.stepAccessibility(language: .zhHant) == "1. 輔助使用權限")
        #expect(L10n.Onboarding.stepAccessibility(language: .en) == "1. Accessibility")

        #expect(L10n.Onboarding.stepShortcutsAndPractice(language: .zhHans) == "2. 快捷键与捕获体验")
        #expect(L10n.Onboarding.stepShortcutsAndPractice(language: .zhHant) == "2. 快速鍵與擷取體驗")
        #expect(L10n.Onboarding.stepShortcutsAndPractice(language: .en) == "2. Shortcuts & Practice")

        #expect(L10n.Onboarding.finishButton(language: .zhHans) == "完成并开始使用")
        #expect(L10n.Onboarding.finishButton(language: .zhHant) == "完成並開始使用")
        #expect(L10n.Onboarding.finishButton(language: .en) == "Finish & Get Started")

        // Multi-argument positional formatters & pluralization
        #expect(
            L10n.Sidebar.mergeSingleSubtitle(sourceTitle: "Book A", highlightCount: 1, language: .en)
                == "Move 1 slip from \"Book A\" into the target source and delete the original source."
        )
        #expect(
            L10n.Sidebar.mergeSingleSubtitle(sourceTitle: "Book A", highlightCount: 4, language: .en)
                == "Move 4 slips from \"Book A\" into the target source and delete the original source."
        )
        #expect(
            L10n.Sidebar.mergeSingleSubtitle(sourceTitle: "Book A", highlightCount: 4, language: .zhHans)
                == "将「Book A」中的 4 条摘录迁移到目标来源，并删除原来源。"
        )
        #expect(
            L10n.Sidebar.mergeSingleSubtitle(sourceTitle: "Book A", highlightCount: 4, language: .zhHant)
                == "將「Book A」中的 4 則摘錄遷移到目標來源，並刪除原來源。"
        )
        #expect(
            L10n.Sidebar.mergeMultipleSubtitleSelected(movingSourceCount: 1, movingHighlightCount: 1, language: .en)
                == "Choose a target source to keep. 1 slip from the other 1 source will be moved into it, and the original source will be deleted."
        )
        #expect(
            L10n.Sidebar.mergeMultipleSubtitleSelected(movingSourceCount: 2, movingHighlightCount: 5, language: .en)
                == "Choose a target source to keep. 5 slips from the other 2 sources will be moved into it, and the original sources will be deleted."
        )
        #expect(
            L10n.Sidebar.deleteSingleSourceMessage(sourceTitle: "Paper", highlightCount: 1, language: .en)
                == "Are you sure you want to delete \"Paper\" and its 1 slip? This action cannot be undone."
        )
        #expect(
            L10n.Sidebar.deleteMultipleSourcesMessage(sourceCount: 3, highlightCount: 2, language: .zhHant)
                == "確定要刪除所選的 3 個來源及其包含的 2 則摘錄嗎？此動作無法復原。"
        )

        // Unknown key fallback returns key itself
        #expect(AppLocalization.string("nonexistent.test.key", language: .zhHans) == "nonexistent.test.key")

        // withLanguage temporary switch and restore semantics
        let original = AppLocalization.activeLanguage
        defer { AppLocalization.setActiveLanguage(original) }

        AppLocalization.setActiveLanguage(.zhHans)
        #expect(AppLocalization.activeLanguage == .zhHans)
        #expect(L10n.MainWindow.exportButton() == "导出 Markdown")

        let nestedResult = AppLocalization.withLanguage(.en) {
            #expect(AppLocalization.activeLanguage == .en)
            return L10n.MainWindow.exportButton()
        }
        #expect(nestedResult == "Export Markdown")
        #expect(AppLocalization.activeLanguage == .zhHans)
        #expect(L10n.MainWindow.exportButton() == "导出 Markdown")
    }

    @Test("Stitch Sage Archive aligned copy and all new tri-lingual keys resolve accurately")
    func stitchAlignedAndNewTriLingualKeys() {
        // Remaining aligned keys
        #expect(L10n.MenuBar.accessibilityGranted(language: .en) == "Ready")
        #expect(L10n.MenuBar.accessibilityGranted(language: .zhHans) == "已就绪")
        #expect(L10n.MenuBar.accessibilityGranted(language: .zhHant) == "已就緒")

        #expect(L10n.MenuBar.openMainWindow(language: .en) == "Open Main Window")
        #expect(L10n.MenuBar.openMainWindow(language: .zhHans) == "打开主窗口")
        #expect(L10n.MenuBar.openMainWindow(language: .zhHant) == "開啟主視窗")

        #expect(L10n.QuickNote.windowTitle(language: .en) == "Quick Note")
        #expect(L10n.QuickNote.windowTitle(language: .zhHans) == "快捷批注")
        #expect(L10n.QuickNote.windowTitle(language: .zhHant) == "快速批註")

        #expect(L10n.Settings.quickSaveLabel(language: .en) == "Quick Save")
        #expect(L10n.Settings.quickSaveLabel(language: .zhHans) == "静默快存")
        #expect(L10n.Settings.quickSaveLabel(language: .zhHant) == "靜默快存")

        #expect(L10n.Settings.captureWithNoteLabel(language: .en) == "Capture with Note")
        #expect(L10n.Settings.captureWithNoteLabel(language: .zhHans) == "捕获并批注")
        #expect(L10n.Settings.captureWithNoteLabel(language: .zhHant) == "擷取並批註")

        // New App & Sidebar keys
        #expect(L10n.App.close(language: .en) == "Close")
        #expect(L10n.App.close(language: .zhHans) == "关闭")
        #expect(L10n.App.close(language: .zhHant) == "關閉")

        #expect(L10n.App.toggleSidebar(language: .en) == "Toggle Sidebar")
        #expect(L10n.App.toggleSidebar(language: .zhHans) == "切换侧边栏")
        #expect(L10n.App.toggleSidebar(language: .zhHant) == "切換側邊欄")

        #expect(L10n.App.searchHighlights(language: .en) == "Search Slips…")
        #expect(L10n.App.searchHighlights(language: .zhHans) == "搜索摘录…")
        #expect(L10n.App.searchHighlights(language: .zhHant) == "搜尋摘錄…")

        #expect(L10n.Sidebar.librarySection(language: .en) == "Library")
        #expect(L10n.Sidebar.librarySection(language: .zhHans) == "资料库")
        #expect(L10n.Sidebar.librarySection(language: .zhHant) == "資料庫")

        #expect(L10n.Sidebar.filterPlaceholder(language: .en) == "Filter sources & tags…")
        #expect(L10n.Sidebar.filterPlaceholder(language: .zhHans) == "筛选来源与标签…")
        #expect(L10n.Sidebar.filterPlaceholder(language: .zhHant) == "篩選來源與標籤…")

        #expect(L10n.Sidebar.toggleHideHelp(language: .en) == "Hide Sidebar (⌘1)")
        #expect(L10n.Sidebar.toggleHideHelp(language: .zhHans) == "隐藏侧边栏 (⌘1)")
        #expect(L10n.Sidebar.toggleHideHelp(language: .zhHant) == "隱藏側邊欄 (⌘1)")

        #expect(L10n.Sidebar.toggleShowHelp(language: .en) == "Show Sidebar (⌘1)")
        #expect(L10n.Sidebar.toggleShowHelp(language: .zhHans) == "显示侧边栏 (⌘1)")
        #expect(L10n.Sidebar.toggleShowHelp(language: .zhHant) == "顯示側邊欄 (⌘1)")

        #expect(L10n.Sidebar.sourceActionsHelp(language: .en) == "Source Actions")
        #expect(L10n.Sidebar.sourceActionsHelp(language: .zhHans) == "来源操作")
        #expect(L10n.Sidebar.sourceActionsHelp(language: .zhHant) == "來源操作")

        #expect(L10n.Sidebar.renameSubtitle(1, language: .en) == "Updates the display title across all 1 slip from this source.")
        #expect(L10n.Sidebar.renameSubtitle(8, language: .en) == "Updates the display title across all 8 slips from this source.")
        #expect(L10n.Sidebar.renameSubtitle(8, language: .zhHans) == "将同步更新该来源下全部 8 条摘录的显示标题。")
        #expect(L10n.Sidebar.renameSubtitle(8, language: .zhHant) == "將同步更新此來源下全部 8 則摘錄的顯示標題。")

        // New MainWindow collapsed filter keys
        #expect(L10n.MainWindow.collapsedAllSources(language: .en) == "All Sources")
        #expect(L10n.MainWindow.collapsedAllSources(language: .zhHans) == "全部来源")
        #expect(L10n.MainWindow.collapsedAllSources(language: .zhHant) == "全部來源")

        #expect(L10n.MainWindow.collapsedFilterSourcesPlaceholder(language: .en) == "Filter sources…")
        #expect(L10n.MainWindow.collapsedFilterSourcesPlaceholder(language: .zhHans) == "筛选来源…")
        #expect(L10n.MainWindow.collapsedFilterSourcesPlaceholder(language: .zhHant) == "篩選來源…")

        #expect(L10n.MainWindow.collapsedAllTags(language: .en) == "All Tags")
        #expect(L10n.MainWindow.collapsedAllTags(language: .zhHans) == "全部标签")
        #expect(L10n.MainWindow.collapsedAllTags(language: .zhHant) == "全部標籤")

        // New Inspector keys
        #expect(L10n.Inspector.noteAutoSaved(language: .en) == "Auto-saved")
        #expect(L10n.Inspector.noteAutoSaved(language: .zhHans) == "自动保存")
        #expect(L10n.Inspector.noteAutoSaved(language: .zhHant) == "自動儲存")

        #expect(L10n.Inspector.addTagButton(language: .en) == "Add Tag")
        #expect(L10n.Inspector.addTagButton(language: .zhHans) == "添加标签")
        #expect(L10n.Inspector.addTagButton(language: .zhHant) == "新增標籤")

        // New Board keys
        #expect(L10n.Board.cardCount(1, language: .en) == "1 slip")
        #expect(L10n.Board.cardCount(3, language: .en) == "3 slips")
        #expect(L10n.Board.cardCount(3, language: .zhHans) == "3 条摘录")
        #expect(L10n.Board.cardCount(3, language: .zhHant) == "3 則摘錄")

        #expect(L10n.Board.dragHintShort(language: .en) == "Drag same-source slips to merge · Double-click to quick edit")
        #expect(L10n.Board.dragHintShort(language: .zhHans) == "拖拽同来源摘录合并 · 双击快速编辑")
        #expect(L10n.Board.dragHintShort(language: .zhHant) == "拖曳同來源摘錄合併 · 連按兩下快速編輯")

        #expect(L10n.Board.undoBadge(language: .en) == "Undo ⌘Z")
        #expect(L10n.Board.undoBadge(language: .zhHans) == "撤销 ⌘Z")
        #expect(L10n.Board.undoBadge(language: .zhHant) == "復原 ⌘Z")

        // New QuickEdit keys
        #expect(L10n.QuickEdit.tagsSuggestedLabel(language: .en) == "Suggested:")
        #expect(L10n.QuickEdit.tagsSuggestedLabel(language: .zhHans) == "推荐标签：")
        #expect(L10n.QuickEdit.tagsSuggestedLabel(language: .zhHant) == "推薦標籤：")

        #expect(L10n.QuickEdit.saveChanges(language: .en) == "Save Changes")
        #expect(L10n.QuickEdit.saveChanges(language: .zhHans) == "保存更改")
        #expect(L10n.QuickEdit.saveChanges(language: .zhHant) == "儲存變更")

        // New Toast & QuickNote keys
        #expect(L10n.Toast.savedTitle(language: .en) == "Slip Saved")
        #expect(L10n.Toast.savedTitle(language: .zhHans) == "摘录已保存")
        #expect(L10n.Toast.savedTitle(language: .zhHant) == "摘錄已儲存")

        #expect(L10n.Toast.noticeReveal(language: .en) == "Reveal")
        #expect(L10n.Toast.noticeReveal(language: .zhHans) == "查看")
        #expect(L10n.Toast.noticeReveal(language: .zhHant) == "檢視")

        #expect(L10n.QuickNote.sourceTitleLabel(language: .en) == "Source Title")
        #expect(L10n.QuickNote.sourceTitleLabel(language: .zhHans) == "来源标题")
        #expect(L10n.QuickNote.sourceTitleLabel(language: .zhHant) == "來源標題")

        // New Settings keys
        #expect(L10n.Settings.headerTitle(language: .en) == "Settings")
        #expect(L10n.Settings.headerTitle(language: .zhHans) == "设置")
        #expect(L10n.Settings.headerTitle(language: .zhHant) == "設定")

        #expect(L10n.Settings.cleanPDFLineBreaksDescription(language: .en) == "Automatically unwrap hard line breaks and hyphenation from PDFs")
        #expect(L10n.Settings.cleanPDFLineBreaksDescription(language: .zhHans) == "自动合并 PDF 中的硬换行与断词连字符")
        #expect(L10n.Settings.cleanPDFLineBreaksDescription(language: .zhHant) == "自動合併 PDF 中的硬換行與斷詞連字號")

        #expect(L10n.Settings.showDockIconDescription(language: .en) == "Keep Quietslip visible in the macOS Dock and Cmd+Tab switcher")
        #expect(L10n.Settings.showDockIconDescription(language: .zhHans) == "在 macOS 程序坞与 Command+Tab 切换器中显示图标")
        #expect(L10n.Settings.showDockIconDescription(language: .zhHant) == "在 macOS Dock 與 Command+Tab 切換器中顯示圖示")

        #expect(L10n.Settings.setupGuidePrompt(language: .en) == "Need to review the two-step permission walkthrough?")
        #expect(L10n.Settings.setupGuidePrompt(language: .zhHans) == "需要重新查看两步权限配置引导吗？")
        #expect(L10n.Settings.setupGuidePrompt(language: .zhHant) == "需要重新檢視兩步驟權限設定引導嗎？")

        #expect(L10n.Settings.storagePathLabel(language: .en) == "SQLite Library Path")
        #expect(L10n.Settings.storagePathLabel(language: .zhHans) == "SQLite 资料库路径")
        #expect(L10n.Settings.storagePathLabel(language: .zhHant) == "SQLite 資料庫路徑")
    }

    @Test("L10n exposes orthogonal filter and filtered empty-state strings across all languages")
    func orthogonalFilterAndFilteredEmptyStateStrings() {
        #expect(L10n.MainWindow.selectedTagsHeader(1, language: .en) == "1 Selected Tag")
        #expect(L10n.MainWindow.selectedTagsHeader(2, language: .en) == "2 Selected Tags")
        #expect(L10n.MainWindow.selectedTagsHeader(1, language: .zhHans) == "已选 1 个标签")
        #expect(L10n.MainWindow.selectedTagsHeader(2, language: .zhHans) == "已选 2 个标签")
        #expect(L10n.MainWindow.selectedTagsHeader(1, language: .zhHant) == "已選 1 個標籤")
        #expect(L10n.MainWindow.selectedTagsHeader(2, language: .zhHant) == "已選 2 個標籤")

        #expect(L10n.MainWindow.clearAllFilters(language: .en) == "Clear")
        #expect(L10n.MainWindow.clearAllFilters(language: .zhHans) == "清除")
        #expect(L10n.MainWindow.clearAllFilters(language: .zhHant) == "清除")

        #expect(L10n.MainWindow.removeFilterAccessibility("#AI", language: .en) == "Remove filter #AI")
        #expect(L10n.MainWindow.removeFilterAccessibility("#AI", language: .zhHans) == "移除筛选 #AI")
        #expect(L10n.MainWindow.removeFilterAccessibility("#AI", language: .zhHant) == "移除篩選 #AI")

        #expect(L10n.HighlightList.emptyFilteredTitle(language: .en) == "No Matching Slips")
        #expect(L10n.HighlightList.emptyFilteredTitle(language: .zhHans) == "没有符合筛选条件的摘录")
        #expect(L10n.HighlightList.emptyFilteredTitle(language: .zhHant) == "沒有符合篩選條件的摘錄")

        #expect(
            L10n.HighlightList.emptyFilteredDescription(language: .en)
                == "Try removing a source, tag, or note filter to see more slips."
        )
        #expect(
            L10n.HighlightList.emptyFilteredDescription(language: .zhHans)
                == "尝试移除部分来源、标签或批注筛选条件以查看更多摘录。"
        )
        #expect(
            L10n.HighlightList.emptyFilteredDescription(language: .zhHant)
                == "請嘗試移除部分來源、標籤或批註篩選條件以檢視更多摘錄。"
        )

        #expect(L10n.HighlightList.clearFiltersButton(language: .en) == "Clear Filters")
        #expect(L10n.HighlightList.clearFiltersButton(language: .zhHans) == "清除筛选条件")
        #expect(L10n.HighlightList.clearFiltersButton(language: .zhHant) == "清除篩選條件")
    }

    @Test("Customizable shortcut settings and conflict warning strings resolve accurately across all languages")
    func customizableShortcutSettingsAndConflictStrings() {
        // App.toggleBoardMode
        #expect(L10n.App.toggleBoardMode(language: .en) == "Toggle Board View")
        #expect(L10n.App.toggleBoardMode(language: .zhHans) == "切换看板视图")
        #expect(L10n.App.toggleBoardMode(language: .zhHant) == "切換看板檢視")

        // Settings shortcut section, reset, groups, and action labels/descriptions
        #expect(L10n.Settings.shortcutsSection(language: .en) == "Shortcuts")
        #expect(L10n.Settings.shortcutsSection(language: .zhHans) == "快捷键")
        #expect(L10n.Settings.shortcutsSection(language: .zhHant) == "快速鍵")

        #expect(L10n.Settings.resetShortcutsButton(language: .en) == "Reset to Defaults")
        #expect(L10n.Settings.resetShortcutsButton(language: .zhHans) == "恢复默认")
        #expect(L10n.Settings.resetShortcutsButton(language: .zhHant) == "恢復預設")

        let settingsHelpers: [(String, (ResolvedLanguage) -> String)] = [
            ("shortcutsSection", { L10n.Settings.shortcutsSection(language: $0) }),
            ("resetShortcutsButton", { L10n.Settings.resetShortcutsButton(language: $0) }),
            ("globalShortcutsGroupTitle", { L10n.Settings.globalShortcutsGroupTitle(language: $0) }),
            ("globalShortcutsGroupSubtitle", { L10n.Settings.globalShortcutsGroupSubtitle(language: $0) }),
            ("windowShortcutsGroupTitle", { L10n.Settings.windowShortcutsGroupTitle(language: $0) }),
            ("windowShortcutsGroupSubtitle", { L10n.Settings.windowShortcutsGroupSubtitle(language: $0) }),
            ("panelShortcutsGroupTitle", { L10n.Settings.panelShortcutsGroupTitle(language: $0) }),
            ("panelShortcutsGroupSubtitle", { L10n.Settings.panelShortcutsGroupSubtitle(language: $0) }),
            ("openMainWindowShortcutLabel", { L10n.Settings.openMainWindowShortcutLabel(language: $0) }),
            ("openMainWindowShortcutDescription", { L10n.Settings.openMainWindowShortcutDescription(language: $0) }),
            ("toggleSidebarShortcutLabel", { L10n.Settings.toggleSidebarShortcutLabel(language: $0) }),
            ("toggleSidebarShortcutDescription", { L10n.Settings.toggleSidebarShortcutDescription(language: $0) }),
            ("toggleBoardModeShortcutLabel", { L10n.Settings.toggleBoardModeShortcutLabel(language: $0) }),
            ("toggleBoardModeShortcutDescription", { L10n.Settings.toggleBoardModeShortcutDescription(language: $0) }),
            ("focusSearchShortcutLabel", { L10n.Settings.focusSearchShortcutLabel(language: $0) }),
            ("focusSearchShortcutDescription", { L10n.Settings.focusSearchShortcutDescription(language: $0) }),
            ("quickSaveNoteShortcutLabel", { L10n.Settings.quickSaveNoteShortcutLabel(language: $0) }),
            ("quickSaveNoteShortcutDescription", { L10n.Settings.quickSaveNoteShortcutDescription(language: $0) }),
            ("quickSaveAndViewShortcutLabel", { L10n.Settings.quickSaveAndViewShortcutLabel(language: $0) }),
            ("quickSaveAndViewShortcutDescription", { L10n.Settings.quickSaveAndViewShortcutDescription(language: $0) })
        ]

        for (name, helper) in settingsHelpers {
            let enValue = helper(.en)
            let zhHansValue = helper(.zhHans)
            let zhHantValue = helper(.zhHant)

            assertCleanLocalizedString(enValue, context: "Settings.\(name) [en]")
            assertCleanLocalizedString(zhHansValue, context: "Settings.\(name) [zh-Hans]")
            assertCleanLocalizedString(zhHantValue, context: "Settings.\(name) [zh-Hant]")
            #expect(enValue != zhHansValue, "Settings.\(name) should be localized between en and zh-Hans")
        }

        // Existing Settings shortcut labels remain intact
        #expect(L10n.Settings.globalShortcutsSection(language: .en) == "Global Shortcuts")
        #expect(L10n.Settings.quickSaveLabel(language: .en) == "Quick Save")
        #expect(L10n.Settings.captureWithNoteLabel(language: .en) == "Capture with Note")

        // ShortcutRecorder static labels
        #expect(L10n.ShortcutRecorder.recordPlaceholder(language: .en) == "Record Shortcut")
        #expect(L10n.ShortcutRecorder.recordPlaceholder(language: .zhHans) == "点击录制")
        #expect(L10n.ShortcutRecorder.recordPlaceholder(language: .zhHant) == "點擊錄製")

        #expect(L10n.ShortcutRecorder.pressPlaceholder(language: .en) == "Press Shortcut…")
        #expect(L10n.ShortcutRecorder.pressPlaceholder(language: .zhHans) == "请按快捷键…")
        #expect(L10n.ShortcutRecorder.pressPlaceholder(language: .zhHant) == "請按快速鍵…")

        #expect(L10n.ShortcutRecorder.clearAccessibilityLabel(language: .en) == "Clear Shortcut")
        #expect(L10n.ShortcutRecorder.clearAccessibilityLabel(language: .zhHans) == "清空快捷键")
        #expect(L10n.ShortcutRecorder.clearAccessibilityLabel(language: .zhHant) == "清除快速鍵")

        #expect(L10n.ShortcutRecorder.alertUseAnywayButton(language: .en) == "Use Anyway")
        #expect(L10n.ShortcutRecorder.alertUseAnywayButton(language: .zhHans) == "仍要使用")
        #expect(L10n.ShortcutRecorder.alertUseAnywayButton(language: .zhHant) == "仍要使用")

        #expect(L10n.ShortcutRecorder.alertRecordAgainButton(language: .en) == "Record Again")
        #expect(L10n.ShortcutRecorder.alertRecordAgainButton(language: .zhHans) == "重新录制")
        #expect(L10n.ShortcutRecorder.alertRecordAgainButton(language: .zhHant) == "重新錄製")

        let recorderStaticHelpers: [(String, (ResolvedLanguage) -> String)] = [
            ("conflictSystemInline", { L10n.ShortcutRecorder.conflictSystemInline(language: $0) }),
            ("alertSystemConflictTitle", { L10n.ShortcutRecorder.alertSystemConflictTitle(language: $0) }),
            ("alertSystemConflictMessage", { L10n.ShortcutRecorder.alertSystemConflictMessage(language: $0) })
        ]

        for (name, helper) in recorderStaticHelpers {
            let enValue = helper(.en)
            let zhHansValue = helper(.zhHans)
            let zhHantValue = helper(.zhHant)

            assertCleanLocalizedString(enValue, context: "ShortcutRecorder.\(name) [en]")
            assertCleanLocalizedString(zhHansValue, context: "ShortcutRecorder.\(name) [zh-Hans]")
            assertCleanLocalizedString(zhHantValue, context: "ShortcutRecorder.\(name) [zh-Hant]")
            #expect(enValue != zhHansValue, "ShortcutRecorder.\(name) should be localized between en and zh-Hans")
        }

        // ShortcutRecorder formatted conflict messages include their dynamic titles
        for language in ResolvedLanguage.allCases {
            let appInline = L10n.ShortcutRecorder.conflictAppInline("Toggle Sidebar", language: language)
            assertCleanLocalizedString(appInline, context: "conflictAppInline [\(language.rawValue)]")
            #expect(appInline.contains("Toggle Sidebar"))

            let menuInline = L10n.ShortcutRecorder.conflictMenuInline("Close Window", language: language)
            assertCleanLocalizedString(menuInline, context: "conflictMenuInline [\(language.rawValue)]")
            #expect(menuInline.contains("Close Window"))

            let appAlert = L10n.ShortcutRecorder.alertAppConflictTitle("Quick Save", language: language)
            assertCleanLocalizedString(appAlert, context: "alertAppConflictTitle [\(language.rawValue)]")
            #expect(appAlert.contains("Quick Save"))

            let menuAlert = L10n.ShortcutRecorder.alertMenuConflictTitle("Hide Quietslip", language: language)
            assertCleanLocalizedString(menuAlert, context: "alertMenuConflictTitle [\(language.rawValue)]")
            #expect(menuAlert.contains("Hide Quietslip"))
        }

        #expect(
            L10n.ShortcutRecorder.conflictAppInline("X", language: .en)
                != L10n.ShortcutRecorder.conflictAppInline("X", language: .zhHans)
        )
        #expect(
            L10n.ShortcutRecorder.conflictMenuInline("X", language: .en)
                != L10n.ShortcutRecorder.conflictMenuInline("X", language: .zhHans)
        )
        #expect(
            L10n.ShortcutRecorder.alertAppConflictTitle("X", language: .en)
                != L10n.ShortcutRecorder.alertAppConflictTitle("X", language: .zhHans)
        )
        #expect(
            L10n.ShortcutRecorder.alertMenuConflictTitle("X", language: .en)
                != L10n.ShortcutRecorder.alertMenuConflictTitle("X", language: .zhHans)
        )
    }

    @Test("Parameterized shortcut hints render custom values and clean fallbacks for nil or whitespace")
    func parameterizedShortcutHintsCustomAndFallbackBehavior() {
        let nilOrBlankInputs: [String?] = [nil, "", "   ", "\t\n "]

        for language in ResolvedLanguage.allCases {
            // Sidebar.toggleHideHelp
            let customHide = L10n.Sidebar.toggleHideHelp(shortcut: "⌃⌥S", language: language)
            assertCleanLocalizedString(customHide, context: "toggleHideHelp custom [\(language.rawValue)]")
            #expect(customHide.contains("(⌃⌥S)"))

            let trimmedHide = L10n.Sidebar.toggleHideHelp(shortcut: " ⌃⌥S ", language: language)
            #expect(trimmedHide == customHide)

            for blank in nilOrBlankInputs {
                let fallback = L10n.Sidebar.toggleHideHelp(shortcut: blank, language: language)
                assertCleanLocalizedString(fallback, context: "toggleHideHelp nil [\(language.rawValue)]")
                #expect(!fallback.contains("("))
                #expect(!fallback.contains(")"))
            }

            // Sidebar.toggleShowHelp
            let customShow = L10n.Sidebar.toggleShowHelp(shortcut: "⌃⌥S", language: language)
            assertCleanLocalizedString(customShow, context: "toggleShowHelp custom [\(language.rawValue)]")
            #expect(customShow.contains("(⌃⌥S)"))

            for blank in nilOrBlankInputs {
                let fallback = L10n.Sidebar.toggleShowHelp(shortcut: blank, language: language)
                assertCleanLocalizedString(fallback, context: "toggleShowHelp nil [\(language.rawValue)]")
                #expect(!fallback.contains("("))
                #expect(!fallback.contains(")"))
            }

            // MainWindow.toggleViewModeHelp
            let defaultViewMode = L10n.MainWindow.toggleViewModeHelp(language: language)
            assertCleanLocalizedString(defaultViewMode, context: "toggleViewModeHelp default [\(language.rawValue)]")
            #expect(defaultViewMode.contains("(⌘2)"))

            let customViewMode = L10n.MainWindow.toggleViewModeHelp(shortcut: "⌃2", language: language)
            assertCleanLocalizedString(customViewMode, context: "toggleViewModeHelp custom [\(language.rawValue)]")
            #expect(customViewMode.contains("(⌃2)"))

            for blank in nilOrBlankInputs {
                let fallback = L10n.MainWindow.toggleViewModeHelp(shortcut: blank, language: language)
                assertCleanLocalizedString(fallback, context: "toggleViewModeHelp nil [\(language.rawValue)]")
                #expect(!fallback.contains("("))
                #expect(!fallback.contains(")"))
            }

            // Board.returnToListButton
            let defaultReturn = L10n.Board.returnToListButton(language: language)
            assertCleanLocalizedString(defaultReturn, context: "returnToListButton default [\(language.rawValue)]")
            #expect(defaultReturn.contains("(⌘2)"))

            let customReturn = L10n.Board.returnToListButton(shortcut: "⌃2", language: language)
            assertCleanLocalizedString(customReturn, context: "returnToListButton custom [\(language.rawValue)]")
            #expect(customReturn.contains("(⌃2)"))

            for blank in nilOrBlankInputs {
                let fallback = L10n.Board.returnToListButton(shortcut: blank, language: language)
                assertCleanLocalizedString(fallback, context: "returnToListButton nil [\(language.rawValue)]")
                #expect(!fallback.contains("("))
                #expect(!fallback.contains(")"))
            }

            // MenuBar.recentHighlightsEmpty
            let defaultMenuEmpty = L10n.MenuBar.recentHighlightsEmpty(language: language)
            assertCleanLocalizedString(defaultMenuEmpty, context: "recentHighlightsEmpty default [\(language.rawValue)]")
            #expect(defaultMenuEmpty.contains("⌥⇧H"))

            let customMenuEmpty = L10n.MenuBar.recentHighlightsEmpty(shortcut: "⌃⇧K", language: language)
            assertCleanLocalizedString(customMenuEmpty, context: "recentHighlightsEmpty custom [\(language.rawValue)]")
            #expect(customMenuEmpty.contains("⌃⇧K"))

            for blank in nilOrBlankInputs {
                let fallback = L10n.MenuBar.recentHighlightsEmpty(shortcut: blank, language: language)
                assertCleanLocalizedString(fallback, context: "recentHighlightsEmpty nil [\(language.rawValue)]")
                #expect(!fallback.contains("⌥⇧H"))
            }

            // HighlightList.emptyDescription — all 4 combinations + whitespace normalization
            let hlDefault = L10n.HighlightList.emptyDescription(language: language)
            assertCleanLocalizedString(hlDefault, context: "HighlightList.emptyDescription default [\(language.rawValue)]")
            #expect(hlDefault.contains("⌥⇧H"))
            #expect(hlDefault.contains("⌥⇧N"))

            let hlBoth = L10n.HighlightList.emptyDescription(
                quickSaveShortcut: "⌃⇧A",
                captureWithNoteShortcut: "⌃⇧B",
                language: language
            )
            assertCleanLocalizedString(hlBoth, context: "HighlightList.emptyDescription both [\(language.rawValue)]")
            #expect(hlBoth.contains("⌃⇧A"))
            #expect(hlBoth.contains("⌃⇧B"))

            let hlQuickOnly = L10n.HighlightList.emptyDescription(
                quickSaveShortcut: "⌃⇧A",
                captureWithNoteShortcut: nil,
                language: language
            )
            assertCleanLocalizedString(hlQuickOnly, context: "HighlightList.emptyDescription quickOnly [\(language.rawValue)]")
            #expect(hlQuickOnly.contains("⌃⇧A"))
            #expect(!hlQuickOnly.contains("⌥⇧N"))

            let hlQuickOnlyBlankOther = L10n.HighlightList.emptyDescription(
                quickSaveShortcut: " ⌃⇧A ",
                captureWithNoteShortcut: "   ",
                language: language
            )
            #expect(hlQuickOnlyBlankOther == hlQuickOnly)

            let hlNoteOnly = L10n.HighlightList.emptyDescription(
                quickSaveShortcut: nil,
                captureWithNoteShortcut: "⌃⇧B",
                language: language
            )
            assertCleanLocalizedString(hlNoteOnly, context: "HighlightList.emptyDescription noteOnly [\(language.rawValue)]")
            #expect(hlNoteOnly.contains("⌃⇧B"))
            #expect(!hlNoteOnly.contains("⌥⇧H"))

            let hlNeither = L10n.HighlightList.emptyDescription(
                quickSaveShortcut: nil,
                captureWithNoteShortcut: nil,
                language: language
            )
            assertCleanLocalizedString(hlNeither, context: "HighlightList.emptyDescription neither [\(language.rawValue)]")
            #expect(!hlNeither.contains("⌥⇧H"))
            #expect(!hlNeither.contains("⌥⇧N"))

            let hlNeitherBlank = L10n.HighlightList.emptyDescription(
                quickSaveShortcut: " ",
                captureWithNoteShortcut: "\t",
                language: language
            )
            #expect(hlNeitherBlank == hlNeither)

            // QuickNote.saveAndViewHelp (shortcut-free)
            let saveAndViewHelp = L10n.QuickNote.saveAndViewHelp(language: language)
            assertCleanLocalizedString(saveAndViewHelp, context: "QuickNote.saveAndViewHelp [\(language.rawValue)]")
            #expect(!saveAndViewHelp.contains("("))
            #expect(!saveAndViewHelp.contains(")"))
            #expect(!saveAndViewHelp.contains("⇧⌘↩"))

            // Onboarding.samplePassage — all 4 combinations + whitespace normalization
            let obDefault = L10n.Onboarding.samplePassage(language: language)
            assertCleanLocalizedString(obDefault, context: "Onboarding.samplePassage default [\(language.rawValue)]")
            #expect(obDefault.contains("⌥⇧H"))
            #expect(obDefault.contains("⌥⇧N"))

            let obBoth = L10n.Onboarding.samplePassage(
                quickSaveShortcut: "⌃⇧H",
                captureWithNoteShortcut: "⌃⇧N",
                language: language
            )
            assertCleanLocalizedString(obBoth, context: "Onboarding.samplePassage both [\(language.rawValue)]")
            #expect(obBoth.contains("⌃⇧H"))
            #expect(obBoth.contains("⌃⇧N"))

            let obQuickOnly = L10n.Onboarding.samplePassage(
                quickSaveShortcut: "⌃⇧H",
                captureWithNoteShortcut: nil,
                language: language
            )
            assertCleanLocalizedString(obQuickOnly, context: "Onboarding.samplePassage quickOnly [\(language.rawValue)]")
            #expect(obQuickOnly.contains("⌃⇧H"))
            #expect(!obQuickOnly.contains("⌥⇧N"))

            let obNoteOnly = L10n.Onboarding.samplePassage(
                quickSaveShortcut: "  ",
                captureWithNoteShortcut: "⌃⇧N",
                language: language
            )
            assertCleanLocalizedString(obNoteOnly, context: "Onboarding.samplePassage noteOnly [\(language.rawValue)]")
            #expect(obNoteOnly.contains("⌃⇧N"))
            #expect(!obNoteOnly.contains("⌥⇧H"))

            let obNeither = L10n.Onboarding.samplePassage(
                quickSaveShortcut: nil,
                captureWithNoteShortcut: nil,
                language: language
            )
            assertCleanLocalizedString(obNeither, context: "Onboarding.samplePassage neither [\(language.rawValue)]")
            #expect(!obNeither.contains("⌥⇧H"))
            #expect(!obNeither.contains("⌥⇧N"))
            #expect(!obNeither.contains("("))
            #expect(!obNeither.contains("（"))
        }

        // Exact spot checks for key nil fallbacks across all 3 locales
        #expect(L10n.Sidebar.toggleHideHelp(shortcut: nil, language: .en) == "Hide Sidebar")
        #expect(L10n.Sidebar.toggleHideHelp(shortcut: nil, language: .zhHans) == "隐藏侧边栏")
        #expect(L10n.Sidebar.toggleHideHelp(shortcut: nil, language: .zhHant) == "隱藏側邊欄")

        #expect(L10n.Sidebar.toggleShowHelp(shortcut: nil, language: .en) == "Show Sidebar")
        #expect(L10n.Sidebar.toggleShowHelp(shortcut: nil, language: .zhHans) == "显示侧边栏")
        #expect(L10n.Sidebar.toggleShowHelp(shortcut: nil, language: .zhHant) == "顯示側邊欄")

        #expect(L10n.Board.returnToListButton(shortcut: nil, language: .en) == "Return to List View")
        #expect(L10n.Board.returnToListButton(shortcut: nil, language: .zhHans) == "返回列表视图")
        #expect(L10n.Board.returnToListButton(shortcut: nil, language: .zhHant) == "返回列表檢視")

        #expect(L10n.QuickNote.saveAndViewHelp(language: .en) == "Save and view this slip in the main window")
        #expect(L10n.QuickNote.saveAndViewHelp(language: .zhHans) == "保存并在主窗口查看该摘录")
        #expect(L10n.QuickNote.saveAndViewHelp(language: .zhHant) == "儲存並在主視窗檢視此摘錄")
    }

    @Test("Removed shortcut hint keys do not exist in any localization table")
    func removedShortcutHintKeysAreAbsentFromAllTables() throws {
        let removedKeys = [
            "sidebar.shortcut_hint",
            "sidebar.shortcut_hint_no_shortcut",
            "sidebar.footer.capture_shortcut",
            "quick_edit.footer.hint",
            "quick_edit.footer.hint_with_shortcut",
            "quick_note.footer.hint",
            "quick_note.footer.hint_save_only",
            "quick_note.footer.hint_view_only",
            "quick_note.footer.hint_no_shortcuts",
            "quick_note.action.save_and_view_help_with_shortcut"
        ]

        for language in ResolvedLanguage.allCases {
            let table = try #require(
                AppLocalization.stringsTable(for: language),
                "Missing Localizable.strings for \(language.rawValue)"
            )
            for key in removedKeys {
                #expect(
                    table[key] == nil,
                    "Removed key '\(key)' should not exist in \(language.rawValue).lproj/Localizable.strings"
                )
            }
        }
    }

    @Test("Removed onboarding.subtitle key does not exist in any localization table")
    func removedOnboardingSubtitleKeyIsAbsentFromAllTables() throws {
        for language in ResolvedLanguage.allCases {
            let table = try #require(
                AppLocalization.stringsTable(for: language),
                "Missing Localizable.strings for \(language.rawValue)"
            )
            #expect(
                table["onboarding.subtitle"] == nil,
                "Removed key 'onboarding.subtitle' should not exist in \(language.rawValue).lproj/Localizable.strings"
            )
        }
    }

    @Test("Removed quick-note expand and source-title placeholder keys do not exist in any localization table")
    func removedQuickNoteLegacyKeysAreAbsentFromAllTables() throws {
        let removedKeys = [
            "quick_note.source_title_placeholder",
            "quick_note.quote.show_full",
            "quick_note.quote.collapse"
        ]

        for language in ResolvedLanguage.allCases {
            let table = try #require(
                AppLocalization.stringsTable(for: language),
                "Missing Localizable.strings for \(language.rawValue)"
            )
            for key in removedKeys {
                #expect(
                    table[key] == nil,
                    "Removed key '\(key)' should not exist in \(language.rawValue).lproj/Localizable.strings"
                )
            }
        }
    }

    @Test("Removed quick-edit optional note and legacy tag placeholder keys do not exist in any localization table")
    func removedQuickEditLegacyKeysAreAbsentFromAllTables() throws {
        let removedKeys = [
            "quick_edit.note.optional",
            "quick_edit.tags.placeholder"
        ]

        for language in ResolvedLanguage.allCases {
            let table = try #require(
                AppLocalization.stringsTable(for: language),
                "Missing Localizable.strings for \(language.rawValue)"
            )
            for key in removedKeys {
                #expect(
                    table[key] == nil,
                    "Removed key '\(key)' should not exist in \(language.rawValue).lproj/Localizable.strings"
                )
            }
        }
    }

    @Test("L10n.Panels.chooseLocalFileTitle resolves across en, zh-Hans, and zh-Hant")
    func panelsChooseLocalFileTitleResolvesAcrossAllLanguages() {
        #expect(L10n.Panels.chooseLocalFileTitle(language: .en) == "Choose Local File")
        #expect(L10n.Panels.chooseLocalFileTitle(language: .zhHans) == "选择本地文件")
        #expect(L10n.Panels.chooseLocalFileTitle(language: .zhHant) == "選擇本機檔案")
    }

    @Test("All localization tables use Quietslip brand copy with no legacy JustHighlights strings")
    func localizationTablesUseQuietslipBrandCopy() throws {
        #expect(L10n.MenuBar.quit(language: .en) == "Quit Quietslip")
        #expect(L10n.MenuBar.quit(language: .zhHans) == "退出 Quietslip")
        #expect(L10n.MenuBar.quit(language: .zhHant) == "結束 Quietslip")

        for language in ResolvedLanguage.allCases {
            let table = try #require(
                AppLocalization.stringsTable(for: language),
                "Missing Localizable.strings for \(language.rawValue)"
            )
            for (key, value) in table {
                #expect(
                    !value.localizedCaseInsensitiveContains("JustHighlights"),
                    "Legacy brand name found in \(language.rawValue).lproj/Localizable.strings for key '\(key)': \(value)"
                )
            }
        }
    }

    @Test("All localization tables comply with GLOSSARY.md terminology rules")
    func allLocalizationTablesComplyWithGlossary() throws {
        let en = try #require(AppLocalization.stringsTable(for: .en), "Missing en.lproj/Localizable.strings")
        let zhHans = try #require(AppLocalization.stringsTable(for: .zhHans), "Missing zh-Hans.lproj/Localizable.strings")
        let zhHant = try #require(AppLocalization.stringsTable(for: .zhHant), "Missing zh-Hant.lproj/Localizable.strings")

        // MARK: English forbidden terms
        let enForbiddenSubstrings = [
            "highlight",
            "annotation",
            "annotated",
            "unannotated",
            "focus board",
            "captured passage",
            "preferences",
            "open library",
            "list mode",
            "copy text",
            "view in library",
            "in library",
            "silent save",
            "capture with a note"
        ]
        let enCardWordRegex = try NSRegularExpression(pattern: #"\bcards?\b"#, options: [.caseInsensitive])

        for (key, value) in en.sorted(by: { $0.key < $1.key }) {
            for forbidden in enForbiddenSubstrings {
                #expect(
                    !value.localizedCaseInsensitiveContains(forbidden),
                    "Forbidden English term '\(forbidden)' in en.lproj key '\(key)': \(value)"
                )
            }
            let fullRange = NSRange(value.startIndex..<value.endIndex, in: value)
            #expect(
                enCardWordRegex.firstMatch(in: value, range: fullRange) == nil,
                "Forbidden standalone word 'card'/'cards' in en.lproj key '\(key)': \(value)"
            )
        }

        // MARK: English canonical checks
        #expect(en["main_window.search.placeholder"] == "Search slips, #tags…")
        #expect(en["inspector.section.quote"] == "Quote")
        #expect(en["inspector.section.note"] == "Note")
        #expect(en["inspector.action.copy_text"] == "Copy Quote")
        #expect(en["highlight_list.menu.copy_text"] == "Copy Quote")
        #expect(en["menubar.recent.click_to_copy"] == "Click to copy quote")
        #expect(en["sidebar.all_highlights"] == "All Slips")
        #expect(en["sidebar.annotated"] == "Noted")
        #expect(en["sidebar.unannotated"] == "Unnoted")
        #expect(en["menubar.action.open_main_window"] == "Open Main Window")
        #expect(en["settings.shortcut.quick_save_and_view"] == "Save & View in Main Window")
        #expect(en["app.menu.toggle_board_mode"] == "Toggle Board View")
        #expect(en["board.card_count_one"] == "%d slip")
        #expect(en["board.card_count_other"] == "%d slips")
        #expect(en["board.empty.return_to_list"] == "Return to List View")
        #expect(en["toast.saved.title"] == "Slip Saved")
        #expect(en["settings.shortcut.quick_save"] == "Quick Save")
        #expect(en["settings.shortcut.capture_with_note"] == "Capture with Note")

        // MARK: zh-Hans forbidden terms
        let zhHansForbiddenSubstrings = [
            "高亮",
            "聚焦看板",
            "偏好设置",
            "捕获摘录",
            "试抓",
            "抓取",
            "正文",
            "卡片",
            "列表模式",
            "右侧详情栏",
            "资料库边栏",
            "资料库主窗口",
            "打开资料库",
            "在资料库查看",
            "来源分组",
            "文档来源",
            "静默保存",
            "捕获并添加批注",
            "Toast",
            "笔记"
        ]

        for (key, value) in zhHans.sorted(by: { $0.key < $1.key }) {
            for forbidden in zhHansForbiddenSubstrings {
                #expect(
                    !value.localizedCaseInsensitiveContains(forbidden),
                    "Forbidden zh-Hans term '\(forbidden)' in zh-Hans.lproj key '\(key)': \(value)"
                )
            }
        }

        // MARK: zh-Hans canonical checks
        #expect(zhHans["app.display_name"] == "静摘")
        #expect(zhHans["onboarding.window_title"] == "欢迎使用静摘")
        #expect(zhHans["menubar.action.quit"] == "退出 Quietslip")
        #expect(zhHans["settings.header.title"] == "设置")
        #expect(zhHans["menubar.action.settings"] == "设置")
        #expect(zhHans["sidebar.section.library"] == "资料库")
        #expect(zhHans["settings.storage.path_label"] == "SQLite 资料库路径")
        #expect(zhHans["menubar.action.open_main_window"] == "打开主窗口")
        #expect(zhHans["settings.shortcut.quick_save_and_view"] == "保存并在主窗口查看")
        #expect(zhHans["inspector.section.quote"] == "原文")
        #expect(zhHans["inspector.action.copy_text"] == "复制原文")
        #expect(zhHans["highlight_list.menu.copy_text"] == "复制原文")
        #expect(zhHans["menubar.recent.click_to_copy"] == "点击复制原文")
        #expect(zhHans["main_window.inspector.hide_help"] == "隐藏详情栏")
        #expect(zhHans["main_window.inspector.show_help"] == "显示详情栏")
        #expect(zhHans["board.card_count_one"] == "%d 条摘录")
        #expect(zhHans["board.card_count_other"] == "%d 条摘录")
        #expect(zhHans["board.empty.return_to_list"] == "返回列表视图")
        #expect(zhHans["onboarding.shortcuts.quick_save_description"]?.contains("轻提示") == true)
        #expect(zhHans["onboarding.practice.captured_badge"] == "捕获成功")

        // MARK: zh-Hant forbidden terms
        let zhHantForbiddenSubstrings = [
            "高亮",
            "聚焦看板",
            "偏好設定",
            "擷取摘錄",
            "試抓",
            "抓取",
            "內文",
            "卡片",
            "列表模式",
            "右側詳情欄",
            "資料庫邊欄",
            "資料庫主視窗",
            "開啟資料庫",
            "在資料庫檢視",
            "來源分組",
            "文件來源",
            "靜默儲存",
            "擷取並新增批註",
            "Toast",
            "通知",
            "筆記"
        ]

        for (key, value) in zhHant.sorted(by: { $0.key < $1.key }) {
            for forbidden in zhHantForbiddenSubstrings {
                #expect(
                    !value.localizedCaseInsensitiveContains(forbidden),
                    "Forbidden zh-Hant term '\(forbidden)' in zh-Hant.lproj key '\(key)': \(value)"
                )
            }
        }

        // MARK: zh-Hant canonical checks
        #expect(zhHant["app.display_name"] == "靜摘")
        #expect(zhHant["onboarding.window_title"] == "歡迎使用靜摘")
        #expect(zhHant["menubar.action.quit"] == "結束 Quietslip")
        #expect(zhHant["settings.header.title"] == "設定")
        #expect(zhHant["menubar.action.settings"] == "設定")
        #expect(zhHant["sidebar.section.library"] == "資料庫")
        #expect(zhHant["settings.storage.path_label"] == "SQLite 資料庫路徑")
        #expect(zhHant["menubar.action.open_main_window"] == "開啟主視窗")
        #expect(zhHant["settings.shortcut.quick_save_and_view"] == "儲存並在主視窗檢視")
        #expect(zhHant["inspector.section.quote"] == "原文")
        #expect(zhHant["inspector.action.copy_text"] == "複製原文")
        #expect(zhHant["highlight_list.menu.copy_text"] == "複製原文")
        #expect(zhHant["menubar.recent.click_to_copy"] == "點擊複製原文")
        #expect(zhHant["main_window.inspector.hide_help"] == "隱藏詳情欄")
        #expect(zhHant["main_window.inspector.show_help"] == "顯示詳情欄")
        #expect(zhHant["board.card_count_one"] == "%d 則摘錄")
        #expect(zhHant["board.card_count_other"] == "%d 則摘錄")
        #expect(zhHant["board.empty.return_to_list"] == "返回列表檢視")
        #expect(zhHant["onboarding.shortcuts.quick_save_description"]?.contains("輕提示") == true)
        #expect(zhHant["onboarding.practice.captured_badge"] == "擷取成功")
    }

    // MARK: - Helpers

    private func assertCleanLocalizedString(_ value: String, context: String) {
        #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(context) must not be empty")
        #expect(!value.contains("()"), "\(context) must not contain empty parentheses '()': \(value)")
        #expect(!value.contains("( )"), "\(context) must not contain blank parentheses '( )': \(value)")
        #expect(!value.contains("（）"), "\(context) must not contain empty full-width parentheses '（）': \(value)")
        #expect(!value.contains("（ ）"), "\(context) must not contain blank full-width parentheses '（ ）': \(value)")
        #expect(!value.contains("%@"), "\(context) must not contain unformatted placeholder '%@': \(value)")
        #expect(!value.contains("%1$@"), "\(context) must not contain unformatted placeholder '%1$@': \(value)")
        #expect(!value.contains("%2$@"), "\(context) must not contain unformatted placeholder '%2$@': \(value)")
        #expect(!value.contains("  "), "\(context) must not contain double spaces: \(value)")
    }

    private func extractFormatSignature(
        from template: String,
        key: String,
        language: ResolvedLanguage
    ) throws -> [Int: String] {
        // Strip escaped literal percent signs first so "%%d" is not misclassified.
        let sanitized = template.replacingOccurrences(of: "%%", with: "")
        let regex = try NSRegularExpression(
            pattern: #"%(\d+\$)?((?:ll|l|h|hh|z|t)?[@dDuUxXoOfFeEgGcCsSp])"#
        )
        let range = NSRange(sanitized.startIndex..<sanitized.endIndex, in: sanitized)
        let matches = regex.matches(in: sanitized, range: range)

        var signature: [Int: String] = [:]
        var nextImplicitIndex = 1
        var sawPositional = false
        var sawImplicit = false

        for match in matches {
            let typeRange = try #require(Range(match.range(at: 2), in: sanitized))
            let typeToken = String(sanitized[typeRange])

            let index: Int
            if let posRange = Range(match.range(at: 1), in: sanitized) {
                sawPositional = true
                let posDigits = sanitized[posRange].dropLast() // drop "$"
                index = try #require(
                    Int(posDigits),
                    "Invalid positional index in '\(key)' (\(language.rawValue))"
                )
            } else {
                sawImplicit = true
                index = nextImplicitIndex
                nextImplicitIndex += 1
            }

            if let existing = signature[index] {
                #expect(
                    existing == typeToken,
                    "Conflicting format types at arg \(index) in '\(key)' (\(language.rawValue))"
                )
            } else {
                signature[index] = typeToken
            }
        }

        #expect(
            !(sawPositional && sawImplicit),
            "Mixed positional and implicit format specifiers in '\(key)' (\(language.rawValue))"
        )
        return signature
    }
}
