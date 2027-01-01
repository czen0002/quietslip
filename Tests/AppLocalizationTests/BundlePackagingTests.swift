import Foundation
import Testing

@Suite("App Bundle Localization Packaging")
struct BundlePackagingTests {
    private static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // AppLocalizationTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    @Test("AppSupport/Info.plist declares Quietslip bundle identity and all three CFBundleLocalizations")
    func infoPlistDeclaresAllThreeCFBundleLocalizations() throws {
        let infoPlistURL = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("Info.plist", isDirectory: false)
        let data = try Data(contentsOf: infoPlistURL)
        let plistObject = try PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: nil
        )
        let plist = try #require(plistObject as? [String: Any])

        let displayName = try #require(plist["CFBundleDisplayName"] as? String)
        #expect(displayName == "Quietslip")

        let bundleName = try #require(plist["CFBundleName"] as? String)
        #expect(bundleName == "Quietslip")

        let executable = try #require(plist["CFBundleExecutable"] as? String)
        #expect(executable == "QuietslipApp")

        let bundleIdentifier = try #require(plist["CFBundleIdentifier"] as? String)
        #expect(bundleIdentifier == "io.github.czen0002.quietslip")

        let localizations = try #require(plist["CFBundleLocalizations"] as? [String])
        #expect(localizations == ["en", "zh-Hans", "zh-Hant"])

        let developmentRegion = try #require(plist["CFBundleDevelopmentRegion"] as? String)
        #expect(developmentRegion == "en")

        let fallbackUsageDescription = try #require(plist["NSAppleEventsUsageDescription"] as? String)
        #expect(fallbackUsageDescription == "Quietslip 需要读取浏览器当前标签页的网址和标题，以便自动归类你的阅读高亮。")
    }

    @Test("InfoPlist.strings exist, use Quietslip in NSAppleEventsUsageDescription, and never override display name")
    func infoPlistStringsExistAndDefineAppleEventsUsageDescriptionForAllLanguages() throws {
        let expectedDescriptions: [(code: String, description: String)] = [
            (
                "en",
                "Quietslip needs to read the URL and title of your active browser tab to automatically organize your reading highlights."
            ),
            (
                "zh-Hans",
                "Quietslip 需要读取浏览器当前标签页的网址和标题，以便自动归类你的阅读高亮。"
            ),
            (
                "zh-Hant",
                "Quietslip 需要讀取瀏覽器目前分頁的網址與標題，以便自動歸類你的閱讀高亮。"
            )
        ]

        let localizationsDir = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("Localizations", isDirectory: true)

        for entry in expectedDescriptions {
            let stringsURL = localizationsDir
                .appendingPathComponent("\(entry.code).lproj", isDirectory: true)
                .appendingPathComponent("InfoPlist.strings", isDirectory: false)

            #expect(
                FileManager.default.fileExists(atPath: stringsURL.path),
                "Missing \(entry.code).lproj/InfoPlist.strings at \(stringsURL.path)"
            )

            let dictionary = try #require(
                NSDictionary(contentsOf: stringsURL) as? [String: String],
                "Failed to parse \(entry.code).lproj/InfoPlist.strings"
            )
            let actualDescription = try #require(
                dictionary["NSAppleEventsUsageDescription"],
                "Missing NSAppleEventsUsageDescription in \(entry.code).lproj/InfoPlist.strings"
            )
            #expect(actualDescription == entry.description)
            #expect(
                dictionary["CFBundleDisplayName"] == nil,
                "\(entry.code).lproj/InfoPlist.strings must not override CFBundleDisplayName"
            )
            #expect(
                dictionary["CFBundleName"] == nil,
                "\(entry.code).lproj/InfoPlist.strings must not override CFBundleName"
            )
        }
    }

    @Test("bundle-app.sh uses an explicit resource bundle allowlist and validates bundled localization assets")
    func bundleScriptReferencesLocalizationsAndValidation() throws {
        let scriptURL = Self.repositoryRoot
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("bundle-app.sh", isDirectory: false)
        let contents = try String(contentsOf: scriptURL, encoding: .utf8)

        #expect(contents.contains("AppSupport/Localizations"))
        #expect(contents.contains("Quietslip_AppLocalization.bundle"))
        #expect(contents.contains("Quietslip_QuietslipUI.bundle"))
        #expect(contents.contains("KeyboardShortcuts_KeyboardShortcuts.bundle"))
        #expect(contents.contains("GRDB_GRDB.bundle"))
        #expect(!contents.contains("\"${BIN_DIR}\"/*.bundle"))
        #expect(!contents.contains("*.bundle"))
        #expect(contents.contains("InfoPlist.strings"))
        #expect(contents.contains("zh-Hans"))
        #expect(contents.contains("zh-Hant"))
    }
}
