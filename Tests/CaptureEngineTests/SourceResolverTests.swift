import Foundation
import KeyboardShortcuts
import os
import Testing
@testable import CoreModel
@testable import CaptureEngine

@Suite("CaptureEngine SourceResolver")
struct SourceResolverTests {
    @Test("Safari and Chromium adapters resolve URL/title via AppleScript and fall back to AX window title")
    func safariAndChromiumAdapters() {
        let ax = StubAX(windowTitle: "Fallback Title - Google Chrome", docPath: nil, firefoxURL: nil)
        let okScript = StubScript(output: "https://paulgraham.com/work.html?utm_source=x\nHow to Do Great Work")
        let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: okScript)

        let chrome = resolver.resolve(app: FrontmostAppInfo(pid: 1, name: "Google Chrome", bundleID: "com.google.Chrome"))
        #expect(chrome.kind == .web)
        #expect(chrome.title == "How to Do Great Work")
        #expect(chrome.url == "https://paulgraham.com/work.html?utm_source=x")
        #expect(chrome.appName == "Web Browser")
        #expect(chrome.appBundleID == "com.google.Chrome")
        #expect(chrome.canonicalKey == "web:https://paulgraham.com/work.html")

        let deniedResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: nil))
        let degraded = deniedResolver.resolve(app: FrontmostAppInfo(pid: 1, name: "Google Chrome", bundleID: "com.google.Chrome"))
        #expect(degraded.kind == .web)
        #expect(degraded.url == nil)
        #expect(degraded.title == "Fallback Title")
        #expect(degraded.appName == "Web Browser")
    }

    @Test("Firefox adapter strips suffix and uses AX address bar URL when available")
    func firefoxAdapter() {
        let ax = StubAX(windowTitle: "Local-First Software — Mozilla Firefox", docPath: nil, firefoxURL: "https://www.inkandswitch.com/local-first/#intro")
        let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: nil))
        let res = resolver.resolve(app: FrontmostAppInfo(pid: 2, name: "Firefox", bundleID: "org.mozilla.firefox"))
        #expect(res.kind == .web)
        #expect(res.title == "Local-First Software")
        #expect(res.appName == "Web Browser")
        #expect(res.appBundleID == "org.mozilla.firefox")
        #expect(res.canonicalKey == "web:https://www.inkandswitch.com/local-first/")
    }

    @Test("Firefox channels and cross-browser captures unify canonicalKey and Web Browser appName")
    func firefoxChannelsAndCrossBrowserUnification() {
        let devAx = StubAX(
            windowTitle: "How to Do Great Work — Firefox Developer Edition",
            docPath: nil,
            firefoxURL: "paulgraham.com/work.html#top"
        )
        let devResolver = SourceResolver.makeDefault(ax: devAx, scriptRunner: StubScript(output: nil))
        let devResult = devResolver.resolve(
            app: FrontmostAppInfo(pid: 201, name: "Firefox Developer Edition", bundleID: "org.mozilla.firefoxdeveloperedition")
        )
        #expect(devResult.kind == .web)
        #expect(devResult.title == "How to Do Great Work")
        #expect(devResult.url == "https://paulgraham.com/work.html#top")
        #expect(devResult.appName == "Web Browser")
        #expect(devResult.appBundleID == "org.mozilla.firefoxdeveloperedition")
        #expect(devResult.canonicalKey == "web:https://paulgraham.com/work.html")

        let nightlyAx = StubAX(
            windowTitle: "How to Do Great Work — Firefox Nightly",
            docPath: nil,
            firefoxURL: "https://paulgraham.com/work.html?ref=hn"
        )
        let nightlyResolver = SourceResolver.makeDefault(ax: nightlyAx, scriptRunner: StubScript(output: nil))
        let nightlyResult = nightlyResolver.resolve(
            app: FrontmostAppInfo(pid: 202, name: "Firefox Nightly", bundleID: "org.mozilla.nightly")
        )
        #expect(nightlyResult.kind == .web)
        #expect(nightlyResult.title == "How to Do Great Work")
        #expect(nightlyResult.appName == "Web Browser")
        #expect(nightlyResult.appBundleID == "org.mozilla.nightly")
        #expect(nightlyResult.canonicalKey == "web:https://paulgraham.com/work.html")

        let script = StubScript(output: "https://paulgraham.com/work.html?utm_source=newsletter\nHow to Do Great Work")
        let emptyAx = StubAX(windowTitle: nil, docPath: nil, firefoxURL: nil)
        let browserResolver = SourceResolver.makeDefault(ax: emptyAx, scriptRunner: script)

        let chromeResult = browserResolver.resolve(
            app: FrontmostAppInfo(pid: 203, name: "Google Chrome", bundleID: "com.google.Chrome")
        )
        let safariResult = browserResolver.resolve(
            app: FrontmostAppInfo(pid: 204, name: "Safari", bundleID: "com.apple.Safari")
        )

        #expect(chromeResult.canonicalKey == safariResult.canonicalKey)
        #expect(chromeResult.canonicalKey == devResult.canonicalKey)
        #expect(chromeResult.canonicalKey == nightlyResult.canonicalKey)
        #expect(chromeResult.appName == "Web Browser")
        #expect(safariResult.appName == "Web Browser")
    }

    @Test("PDF adapter reads AXDocument path and cleans trailing app name suffix")
    func pdfAdapter() {
        let ax = StubAX(windowTitle: "DDIA.pdf - PDF Expert", docPath: "/Users/czen/Books/DDIA.pdf", firefoxURL: nil)
        let resolver = SourceResolver.makeDefault(
            ax: ax,
            scriptRunner: StubScript(output: nil),
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )
        let res = resolver.resolve(app: FrontmostAppInfo(pid: 3, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac"))
        #expect(res.kind == .pdf)
        #expect(res.title == "DDIA.pdf")
        #expect(res.appName == "PDF Expert")
        #expect(res.filePath == "/Users/czen/Books/DDIA.pdf")
        #expect(res.canonicalKey == "file:/Users/czen/Books/DDIA.pdf")
    }

    @Test("Generic fallback adapter handles unknown apps with window title or app name")
    func genericFallback() {
        let ax = StubAX(windowTitle: nil, docPath: nil, firefoxURL: nil)
        let resolver = SourceResolver.makeDefault(
            ax: ax,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: []),
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )
        let res = resolver.resolve(app: FrontmostAppInfo(pid: 9, name: "Kindle", bundleID: "com.amazon.Kindle"))
        #expect(res.kind == .app)
        #expect(res.title == "Kindle")
        #expect(res.appName == "Kindle")
        #expect(res.canonicalKey == "app:com.amazon.Kindle:Kindle")
    }

    @Test("Safari adapter resolves via AppleScript and degrades to cleaned AX title on script denial")
    func safariAdapterSuccessAndFallback() {
        let ax = StubAX(windowTitle: "Swift Evolution — Safari", docPath: nil, firefoxURL: nil)
        let okScript = RecordingScript(output: "https://swift.org/evolution/?ref=hn#proposals\nSwift Evolution Proposals")
        let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: okScript)

        let safari = resolver.resolve(app: FrontmostAppInfo(pid: 10, name: "Safari", bundleID: "com.apple.Safari"))
        #expect(safari.kind == .web)
        #expect(safari.title == "Swift Evolution Proposals")
        #expect(safari.url == "https://swift.org/evolution/?ref=hn#proposals")
        #expect(safari.appName == "Web Browser")
        #expect(safari.canonicalKey == "web:https://swift.org/evolution/")
        #expect(okScript.lastScript?.contains("tell application \"Safari\"") == true)
        #expect(okScript.lastScript?.contains("URL of front document") == true)
        #expect(okScript.lastScript?.contains("if rawURL is missing value then set rawURL to \"\"") == true)
        #expect(okScript.lastScript?.contains("name of front document") == true)
        #expect(okScript.lastScript?.contains("if rawTitle is missing value then set rawTitle to \"\"") == true)

        let deniedResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: nil))
        let degraded = deniedResolver.resolve(app: FrontmostAppInfo(pid: 10, name: "Safari", bundleID: "com.apple.Safari"))
        #expect(degraded.kind == .web)
        #expect(degraded.url == nil)
        #expect(degraded.title == "Swift Evolution")
        #expect(degraded.canonicalKey == "app:com.apple.Safari:Swift Evolution")
    }

    @Test("Chromium adapter routes Arc, Edge, Brave, and Vivaldi and escapes AppleScript app names")
    func chromiumBundleRoutingAndEscaping() {
        let browsers: [(name: String, bundleID: String)] = [
            ("Arc", "company.thebrowser.Browser"),
            ("Microsoft Edge", "com.microsoft.edgemac"),
            ("Brave Browser", "com.brave.Browser"),
            ("Vivaldi", "com.vivaldi.Vivaldi")
        ]

        for (index, browser) in browsers.enumerated() {
            let ax = StubAX(windowTitle: "Docs — \(browser.name)", docPath: nil, firefoxURL: nil)
            let script = RecordingScript(output: "https://example.com/\(index)?utm_medium=email\nArticle \(index)")
            let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: script)

            let result = resolver.resolve(app: FrontmostAppInfo(pid: pid_t(20 + index), name: browser.name, bundleID: browser.bundleID))
            #expect(result.kind == .web)
            #expect(result.title == "Article \(index)")
            #expect(result.url == "https://example.com/\(index)?utm_medium=email")
            #expect(result.appName == "Web Browser")
            #expect(result.canonicalKey == "web:https://example.com/\(index)")
            #expect(script.lastScript?.contains("tell application \"\(browser.name)\"") == true)
            #expect(script.lastScript?.contains("if rawURL is missing value then set rawURL to \"\"") == true)
            #expect(script.lastScript?.contains("if rawTitle is missing value then set rawTitle to \"\"") == true)
        }

        // Verify quotes, backslashes, and newlines in app.name are escaped before interpolation into AppleScript.
        let trickyName = "My \"Chrome\" \\ Test\nApp"
        let script = RecordingScript(output: nil)
        let ax = StubAX(windowTitle: nil, docPath: nil, firefoxURL: nil)
        let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: script)
        let escapedResult = resolver.resolve(app: FrontmostAppInfo(pid: 99, name: trickyName, bundleID: "com.google.Chrome"))
        #expect(escapedResult.kind == .web)
        #expect(escapedResult.title == trickyName)
        #expect(script.lastScript?.contains("tell application \"My \\\"Chrome\\\" \\\\ Test\\nApp\"") == true)
    }

    @Test("Chromium adapter routes Opera channels, unifies canonicalKey across browsers, and degrades on script denial")
    func operaChannelsRoutingUnificationAndFallback() {
        let channels: [(name: String, bundleID: String)] = [
            ("Opera", "com.operasoftware.Opera"),
            ("Opera GX", "com.operasoftware.OperaGX"),
            ("Opera Beta", "com.operasoftware.OperaNext"),
            ("Opera Developer", "com.operasoftware.OperaDeveloper")
        ]

        var operaCanonicalKeys: [String] = []
        for (index, channel) in channels.enumerated() {
            let ax = StubAX(windowTitle: "Fallback Article - \(channel.name)", docPath: nil, firefoxURL: nil)
            let url = "https://paulgraham.com/work.html?utm_source=opera_\(index)#intro"
            let script = RecordingScript(output: "\(url)\nHow to Do Great Work")
            let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: script)

            let result = resolver.resolve(
                app: FrontmostAppInfo(pid: pid_t(250 + index), name: channel.name, bundleID: channel.bundleID)
            )
            #expect(result.kind == .web)
            #expect(result.title == "How to Do Great Work")
            #expect(result.url == url)
            #expect(result.appName == "Web Browser")
            #expect(result.appBundleID == channel.bundleID)
            #expect(result.canonicalKey == "web:https://paulgraham.com/work.html")
            #expect(script.lastScript?.contains("tell application \"\(channel.name)\"") == true)
            #expect(script.lastScript?.contains("URL of active tab of front window") == true)
            #expect(script.lastScript?.contains("title of active tab of front window") == true)
            #expect(script.lastScript?.contains("if rawURL is missing value then set rawURL to \"\"") == true)
            #expect(script.lastScript?.contains("if rawTitle is missing value then set rawTitle to \"\"") == true)
            operaCanonicalKeys.append(result.canonicalKey)

            for separator in [" - ", " — "] {
                let degradedAX = StubAX(
                    windowTitle: "Fallback Article\(separator)\(channel.name)",
                    docPath: nil,
                    firefoxURL: nil
                )
                let deniedResolver = SourceResolver.makeDefault(ax: degradedAX, scriptRunner: StubScript(output: nil))
                let degraded = deniedResolver.resolve(
                    app: FrontmostAppInfo(pid: pid_t(260 + index), name: channel.name, bundleID: channel.bundleID)
                )
                #expect(degraded.kind == .web)
                #expect(degraded.url == nil)
                #expect(degraded.appName == "Web Browser")
                #expect(degraded.appBundleID == channel.bundleID)
                #expect(degraded.title == "Fallback Article")
                #expect(degraded.canonicalKey == "app:\(channel.bundleID):Fallback Article")
            }
        }

        // Cross-browser canonicalKey unification across Opera channels, Chrome, and Safari.
        let emptyAX = StubAX(windowTitle: nil, docPath: nil, firefoxURL: nil)
        let chromeResult = SourceResolver.makeDefault(
            ax: emptyAX,
            scriptRunner: StubScript(output: "https://paulgraham.com/work.html?utm_medium=newsletter\nHow to Do Great Work")
        ).resolve(app: FrontmostAppInfo(pid: 270, name: "Google Chrome", bundleID: "com.google.Chrome"))
        let safariResult = SourceResolver.makeDefault(
            ax: emptyAX,
            scriptRunner: StubScript(output: "https://paulgraham.com/work.html?ref=hn\nHow to Do Great Work")
        ).resolve(app: FrontmostAppInfo(pid: 271, name: "Safari", bundleID: "com.apple.Safari"))

        for key in operaCanonicalKeys {
            #expect(key == chromeResult.canonicalKey)
            #expect(key == safariResult.canonicalKey)
        }
    }

    @Test("Chromium adapter falls back to cleaned AX title when AppleScript omits title line or returns whitespace")
    func chromiumScriptPartialAndEmptyOutput() {
        let ax = StubAX(windowTitle: "Fallback Article - Google Chrome", docPath: nil, firefoxURL: nil)

        let urlOnlyResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: "https://example.com/post\n   "))
        let urlOnly = urlOnlyResolver.resolve(app: FrontmostAppInfo(pid: 11, name: "Google Chrome", bundleID: "com.google.Chrome"))
        #expect(urlOnly.kind == .web)
        #expect(urlOnly.url == "https://example.com/post")
        #expect(urlOnly.title == "Fallback Article")
        #expect(urlOnly.canonicalKey == "web:https://example.com/post")

        let blankResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: "   \n  "))
        let blank = blankResolver.resolve(app: FrontmostAppInfo(pid: 11, name: "Google Chrome", bundleID: "com.google.Chrome"))
        #expect(blank.kind == .web)
        #expect(blank.url == nil)
        #expect(blank.title == "Fallback Article")
        #expect(blank.canonicalKey == "app:com.google.Chrome:Fallback Article")

        let missingValueResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: "missing value\nStart Page"))
        let missingValue = missingValueResolver.resolve(app: FrontmostAppInfo(pid: 11, name: "Google Chrome", bundleID: "com.google.Chrome"))
        #expect(missingValue.kind == .web)
        #expect(missingValue.url == nil)
        #expect(missingValue.title == "Start Page")
        #expect(missingValue.canonicalKey == "app:com.google.Chrome:Start Page")

        // When AppleScript coerces missing value URL to "" before concatenation, output starts with "\n".
        let startPageResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: "\nStart Page"))
        let startPage = startPageResolver.resolve(app: FrontmostAppInfo(pid: 11, name: "Safari", bundleID: "com.apple.Safari"))
        #expect(startPage.kind == .web)
        #expect(startPage.url == nil)
        #expect(startPage.title == "Start Page")
        #expect(startPage.canonicalKey == "app:com.apple.Safari:Start Page")
    }

    @Test("Firefox adapter falls back cleanly when address bar URL or window title is missing")
    func firefoxFallbackWithoutURLOrTitle() {
        let axNoURL = StubAX(windowTitle: "Rust Book - Mozilla Firefox", docPath: nil, firefoxURL: nil)
        let resolverNoURL = SourceResolver.makeDefault(ax: axNoURL, scriptRunner: StubScript(output: nil))
        let resNoURL = resolverNoURL.resolve(app: FrontmostAppInfo(pid: 12, name: "Firefox", bundleID: "org.mozilla.firefox"))
        #expect(resNoURL.kind == .web)
        #expect(resNoURL.url == nil)
        #expect(resNoURL.title == "Rust Book")
        #expect(resNoURL.canonicalKey == "app:org.mozilla.firefox:Rust Book")

        let axEmpty = StubAX(windowTitle: nil, docPath: nil, firefoxURL: nil)
        let resolverEmpty = SourceResolver.makeDefault(ax: axEmpty, scriptRunner: StubScript(output: nil))
        let resEmpty = resolverEmpty.resolve(app: FrontmostAppInfo(pid: 13, name: "Firefox", bundleID: "org.mozilla.firefox"))
        #expect(resEmpty.kind == .web)
        #expect(resEmpty.url == nil)
        #expect(resEmpty.title == "Firefox")
        #expect(resEmpty.canonicalKey == "app:org.mozilla.firefox:Firefox")
    }

    @Test("PDF adapter routes Preview, Skim, Zotero, Adobe Reader, and Acrobat Pro and handles missing AXDocument")
    func pdfBundleRoutingAndMissingDocumentFallback() {
        let readers: [(name: String, bundleID: String)] = [
            ("Preview", "com.apple.Preview"),
            ("PDF Expert", "com.readdle.PDFExpert-Mac"),
            ("Skim", "net.sourceforge.skim-app.skim"),
            ("Zotero", "org.zotero.zotero"),
            ("Adobe Acrobat Reader", "com.adobe.Reader"),
            ("Adobe Acrobat", "com.adobe.Acrobat.Pro")
        ]

        for (index, reader) in readers.enumerated() {
            let axWithDoc = StubAX(
                windowTitle: "Paper \(index).pdf — \(reader.name)",
                docPath: "/Users/czen/Papers/Paper \(index).pdf",
                firefoxURL: nil
            )
            let resolver = SourceResolver.makeDefault(
                ax: axWithDoc,
                scriptRunner: StubScript(output: nil),
                browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
            )
            let res = resolver.resolve(app: FrontmostAppInfo(pid: pid_t(30 + index), name: reader.name, bundleID: reader.bundleID))
            #expect(res.kind == .pdf)
            #expect(res.title == "Paper \(index).pdf")
            #expect(res.filePath == "/Users/czen/Papers/Paper \(index).pdf")
            #expect(res.canonicalKey == "file:/Users/czen/Papers/Paper \(index).pdf")
        }

        // Missing AXDocument falls back to app-scoped canonical key.
        let axNoDoc = StubAX(windowTitle: "Unsaved Draft.pdf - Preview", docPath: nil, firefoxURL: nil)
        let noDocResolver = SourceResolver.makeDefault(
            ax: axNoDoc,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: []),
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )
        let noDoc = noDocResolver.resolve(app: FrontmostAppInfo(pid: 40, name: "Preview", bundleID: "com.apple.Preview"))
        #expect(noDoc.kind == .pdf)
        #expect(noDoc.title == "Unsaved Draft.pdf")
        #expect(noDoc.filePath == nil)
        #expect(noDoc.canonicalKey == "app:com.apple.Preview:Unsaved Draft.pdf")

        // Missing window title with valid AXDocument falls back to file basename.
        let axNoTitle = StubAX(windowTitle: nil, docPath: "/Users/czen/Papers/Attention.pdf", firefoxURL: nil)
        let noTitleResolver = SourceResolver.makeDefault(
            ax: axNoTitle,
            scriptRunner: StubScript(output: nil),
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )
        let noTitle = noTitleResolver.resolve(app: FrontmostAppInfo(pid: 41, name: "Preview", bundleID: "com.apple.Preview"))
        #expect(noTitle.kind == .pdf)
        #expect(noTitle.title == "Attention.pdf")
        #expect(noTitle.canonicalKey == "file:/Users/czen/Papers/Attention.pdf")
    }

    @Test("Title cleaning handles em-dash, en-dash, hyphen, whitespace, suffix-only titles, and unrelated dashes")
    func titleCleaningEdgeCases() {
        let emptyRegistry = StubBrowserAppRegistry(bundleIDs: [])
        let emptyInspector = RecordingOpenFileInspector(paths: [])
        let resolverUnrelated = SourceResolver.makeDefault(
            ax: StubAX(windowTitle: "Chapter 1 - Overview", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil),
            openFileInspector: emptyInspector,
            browserRegistry: emptyRegistry
        )
        let unrelated = resolverUnrelated.resolve(app: FrontmostAppInfo(pid: 50, name: "Books", bundleID: "com.apple.iBooksX"))
        #expect(unrelated.title == "Chapter 1 - Overview")
        #expect(unrelated.canonicalKey == "app:com.apple.iBooksX:Chapter 1 - Overview")

        let resolverSuffixOnly = SourceResolver.makeDefault(
            ax: StubAX(windowTitle: "   - Notes  ", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil),
            openFileInspector: emptyInspector,
            browserRegistry: emptyRegistry
        )
        let suffixOnly = resolverSuffixOnly.resolve(app: FrontmostAppInfo(pid: 51, name: "Notes", bundleID: "com.apple.Notes"))
        #expect(suffixOnly.title == "Notes")

        let resolverEmDash = SourceResolver.makeDefault(
            ax: StubAX(windowTitle: "  Design Doc  — Notes  ", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil),
            openFileInspector: emptyInspector,
            browserRegistry: emptyRegistry
        )
        let emDash = resolverEmDash.resolve(app: FrontmostAppInfo(pid: 52, name: "Notes", bundleID: "com.apple.Notes"))
        #expect(emDash.title == "Design Doc")

        let resolverEnDash = SourceResolver.makeDefault(
            ax: StubAX(windowTitle: "Roadmap – Notes", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil),
            openFileInspector: emptyInspector,
            browserRegistry: emptyRegistry
        )
        let enDash = resolverEnDash.resolve(app: FrontmostAppInfo(pid: 53, name: "Notes", bundleID: "com.apple.Notes"))
        #expect(enDash.title == "Roadmap")
    }

    @Test("PDF Expert falls back to open PDF inspector when AXDocument is unavailable")
    func pdfExpertOpenFileInspectorFallbackSingleAndMobileDocuments() {
        let iCloudPath = "/Users/czen/Library/Mobile Documents/3L68KQB4HG~com~readdle~CommonDocuments/Documents/2025/Fundamentals of Software Engineering (Author).pdf"
        let ax = StubAX(
            windowTitle: "Fundamentals of Software Engineering (Author)",
            docPath: nil,
            firefoxURL: nil
        )
        let inspector = RecordingOpenFileInspector(paths: [iCloudPath])
        let resolver = SourceResolver.makeDefault(
            ax: ax,
            scriptRunner: StubScript(output: nil),
            openFileInspector: inspector,
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )

        let res = resolver.resolve(
            app: FrontmostAppInfo(pid: 401, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac")
        )
        #expect(res.kind == .pdf)
        #expect(res.title == "Fundamentals of Software Engineering (Author)")
        #expect(res.filePath == iCloudPath)
        #expect(res.canonicalKey == "file:\(iCloudPath)")
        #expect(inspector.callCount == 1)
    }

    @Test("PDF fallback disambiguates multi-tab PDFs by exact stem and exact filename")
    func pdfMultiTabExactStemAndFilenameMatching() {
        let candidates = [
            "/Users/czen/Books/DDIA.pdf",
            "/Users/czen/Books/Operating Systems.pdf",
            "/Users/czen/Books/Database Internals.pdf"
        ]

        // Exact stem match (window title omits .pdf)
        let emptyRegistry = StubBrowserAppRegistry(bundleIDs: [])
        let axStem = StubAX(windowTitle: "Operating Systems - PDF Expert", docPath: nil, firefoxURL: nil)
        let resolverStem = SourceResolver.makeDefault(
            ax: axStem,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: candidates),
            browserRegistry: emptyRegistry
        )
        let stemRes = resolverStem.resolve(
            app: FrontmostAppInfo(pid: 402, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac")
        )
        #expect(stemRes.filePath == "/Users/czen/Books/Operating Systems.pdf")
        #expect(stemRes.canonicalKey == "file:/Users/czen/Books/Operating Systems.pdf")
        #expect(stemRes.title == "Operating Systems")

        // Exact filename match (window title includes .pdf)
        let axFile = StubAX(windowTitle: "DDIA.pdf — PDF Expert", docPath: nil, firefoxURL: nil)
        let resolverFile = SourceResolver.makeDefault(
            ax: axFile,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: candidates),
            browserRegistry: emptyRegistry
        )
        let fileRes = resolverFile.resolve(
            app: FrontmostAppInfo(pid: 403, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac")
        )
        #expect(fileRes.filePath == "/Users/czen/Books/DDIA.pdf")
        #expect(fileRes.canonicalKey == "file:/Users/czen/Books/DDIA.pdf")
        #expect(fileRes.title == "DDIA.pdf")
    }

    @Test("PDF fallback matches trailing page/status suffixes and prefers longest stem prefix")
    func pdfMultiTabTrailingSuffixAndLongestPrefix() {
        let paperCandidates = [
            "/Users/czen/Papers/Other.pdf",
            "/Users/czen/Papers/Paper.pdf"
        ]

        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: paperCandidates,
                cleanedWindowTitle: "Paper.pdf (page 3 of 12)"
            ) == "/Users/czen/Papers/Paper.pdf"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: paperCandidates,
                cleanedWindowTitle: "Paper — Edited"
            ) == "/Users/czen/Papers/Paper.pdf"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: paperCandidates,
                cleanedWindowTitle: "Paper [Read-Only]"
            ) == "/Users/czen/Papers/Paper.pdf"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: paperCandidates,
                cleanedWindowTitle: "Paper - Page 2"
            ) == "/Users/czen/Papers/Paper.pdf"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: paperCandidates,
                cleanedWindowTitle: "Paper – Annotated"
            ) == "/Users/czen/Papers/Paper.pdf"
        )

        // Longer stem prefix wins over shorter prefix when both match a suffix delimiter
        let prefixCandidates = [
            "/Users/czen/Reports/Report.pdf",
            "/Users/czen/Reports/Report 2026.pdf",
            "/Users/czen/Reports/Report (2026).pdf"
        ]
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: prefixCandidates,
                cleanedWindowTitle: "Report 2026 — Edited"
            ) == "/Users/czen/Reports/Report 2026.pdf"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: prefixCandidates,
                cleanedWindowTitle: "Report (2026) (page 3 of 12)"
            ) == "/Users/czen/Reports/Report (2026).pdf"
        )
    }

    @Test("PDF fallback handles Unicode NFD paths vs NFC titles and case-insensitive .PDF extension")
    func pdfUnicodeNormalizationAndCaseInsensitiveExtension() {
        let nfdPath = "/Users/czen/Docs/Cafe\u{0301}.PDF"
        let otherPath = "/Users/czen/Docs/Other.pdf"

        let matched = GenericLocalSourceAdapter.matchOpenDocumentPath(
            candidates: [otherPath, nfdPath],
            cleanedWindowTitle: "Café"
        )
        #expect(matched == nfdPath)

        let matchedWithExt = GenericLocalSourceAdapter.matchOpenDocumentPath(
            candidates: [otherPath, nfdPath],
            cleanedWindowTitle: "Café.pdf"
        )
        #expect(matchedWithExt == nfdPath)
    }

    @Test("PDF fallback returns nil for ambiguous duplicate filenames in different directories")
    func pdfAmbiguousDuplicateFilenamesDegradeSafely() {
        let candidates = [
            "/Users/czen/dirA/paper.pdf",
            "/Users/czen/dirB/paper.pdf"
        ]

        // Tier 1 ambiguous exact match
        let axExact = StubAX(windowTitle: "paper - PDF Expert", docPath: nil, firefoxURL: nil)
        let resolver = SourceResolver.makeDefault(
            ax: axExact,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: candidates),
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )
        let res = resolver.resolve(
            app: FrontmostAppInfo(pid: 404, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac")
        )
        #expect(res.kind == .pdf)
        #expect(res.filePath == nil)
        #expect(res.title == "paper")
        #expect(res.canonicalKey == "app:com.readdle.PDFExpert-Mac:paper")

        // Tier 2 ambiguous suffix match
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: candidates,
                cleanedWindowTitle: "paper (page 4 of 10)"
            ) == nil
        )
    }

    @Test("PDF fallback uses single open PDF when title is metadata title, nil, or app-name-only")
    func pdfSingleOpenFallbackWithMetadataOrMissingTitle() {
        let singlePath = "/Users/czen/Papers/1706.03762v7.pdf"

        let emptyRegistry = StubBrowserAppRegistry(bundleIDs: [])

        // Internal PDF metadata title that doesn't match filename
        let axMetadata = StubAX(windowTitle: "Attention Is All You Need", docPath: nil, firefoxURL: nil)
        let metadataResolver = SourceResolver.makeDefault(
            ax: axMetadata,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: [singlePath]),
            browserRegistry: emptyRegistry
        )
        let metaRes = metadataResolver.resolve(
            app: FrontmostAppInfo(pid: 405, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac")
        )
        #expect(metaRes.filePath == singlePath)
        #expect(metaRes.title == "Attention Is All You Need")
        #expect(metaRes.canonicalKey == "file:\(singlePath)")

        // Nil window title -> resolves single open PDF and uses basename as title
        let axNil = StubAX(windowTitle: nil, docPath: nil, firefoxURL: nil)
        let nilResolver = SourceResolver.makeDefault(
            ax: axNil,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: [singlePath]),
            browserRegistry: emptyRegistry
        )
        let nilRes = nilResolver.resolve(
            app: FrontmostAppInfo(pid: 406, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac")
        )
        #expect(nilRes.filePath == singlePath)
        #expect(nilRes.title == "1706.03762v7.pdf")
        #expect(nilRes.canonicalKey == "file:\(singlePath)")

        // App-name-only window title -> treated as nil cleaned title, resolves single open PDF and uses basename
        let axAppNameOnly = StubAX(windowTitle: "PDF Expert", docPath: nil, firefoxURL: nil)
        let appNameResolver = SourceResolver.makeDefault(
            ax: axAppNameOnly,
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingOpenFileInspector(paths: [singlePath]),
            browserRegistry: emptyRegistry
        )
        let appNameRes = appNameResolver.resolve(
            app: FrontmostAppInfo(pid: 407, name: "PDF Expert", bundleID: "com.readdle.PDFExpert-Mac")
        )
        #expect(appNameRes.filePath == singlePath)
        #expect(appNameRes.title == "1706.03762v7.pdf")
        #expect(appNameRes.canonicalKey == "file:\(singlePath)")
    }

    @Test("PDF fallback returns nil when multiple open PDFs match none of the window title")
    func pdfMultipleOpenUnmatchedReturnsNil() {
        let candidates = [
            "/Users/czen/Papers/1706.03762v7.pdf",
            "/Users/czen/Papers/2303.08774.pdf"
        ]
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: candidates,
                cleanedWindowTitle: "Attention Is All You Need"
            ) == nil
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: candidates,
                cleanedWindowTitle: nil
            ) == nil
        )
    }

    @Test("ProcessOpenFileInspector candidate filtering excludes system/app/cache/non-PDF and keeps user cloud paths")
    func openFileCandidateFiltering() {
        let rawPaths = [
            "   ",
            "relative/path/book.pdf",
            "/Users/czen/Notes/readme.txt",
            "/System/Library/Frameworks/PDFKit.framework/Sample.pdf",
            "/Applications/PDF Expert.app/Contents/Resources/Welcome.pdf",
            "/Users/czen/Library/Caches/com.readdle.PDFExpert-Mac/thumb.pdf",
            "  /Users/czen/Library/Mobile Documents/3L68KQB4HG~com~readdle~CommonDocuments/Documents/Book.pdf  ",
            "/Users/czen/Library/Mobile Documents/3L68KQB4HG~com~readdle~CommonDocuments/Documents/./Book.pdf",
            "/Users/czen/Zotero/storage/ABCD1234/Paper.PDF",
            "/Volumes/External/Books/Manual.pdf"
        ]

        let filtered = LiveProcessOpenFileInspector.filterCandidatePDFPaths(rawPaths)
        #expect(
            filtered == [
                "/Users/czen/Library/Mobile Documents/3L68KQB4HG~com~readdle~CommonDocuments/Documents/Book.pdf",
                "/Users/czen/Zotero/storage/ABCD1234/Paper.PDF",
                "/Volumes/External/Books/Manual.pdf"
            ]
        )
    }

    @Test("AXDocument takes precedence over openFileInspector and skips invoking inspector")
    func axDocumentPrioritySkipsOpenFileInspector() {
        let ax = StubAX(
            windowTitle: "Other.pdf - Preview",
            docPath: "/Users/czen/Books/FromAXDocument.pdf",
            firefoxURL: nil
        )
        let inspector = RecordingOpenFileInspector(paths: ["/Users/czen/Books/Other.pdf"])
        let resolver = SourceResolver.makeDefault(
            ax: ax,
            scriptRunner: StubScript(output: nil),
            openFileInspector: inspector,
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )

        let res = resolver.resolve(
            app: FrontmostAppInfo(pid: 408, name: "Preview", bundleID: "com.apple.Preview")
        )
        #expect(res.kind == .pdf)
        #expect(res.filePath == "/Users/czen/Books/FromAXDocument.pdf")
        #expect(res.canonicalKey == "file:/Users/czen/Books/FromAXDocument.pdf")
        #expect(inspector.callCount == 0)
    }

    @Test("LiveProcessOpenFileInspector handles invalid pids and detects open PDF and document files in current process")
    func liveProcessOpenFileInspectorSelfProcess() throws {
        let inspector = LiveProcessOpenFileInspector()
        #expect(inspector.openPDFFilePaths(pid: 0).isEmpty)
        #expect(inspector.openPDFFilePaths(pid: -1).isEmpty)
        #expect(inspector.openDocumentFilePaths(pid: 0).isEmpty)
        #expect(inspector.openDocumentFilePaths(pid: -1).isEmpty)

        // Place temp files in a non-dot directory outside /private/ so neither /private/
        // nor hidden dot-directory exclusions filter out the test fixture (including when
        // running inside a git worktree under `.worktrees/`).
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        var visibleBaseDir = packageRoot
        while visibleBaseDir.pathComponents.contains(where: { $0.hasPrefix(".") && $0 != "." && $0 != ".." }) {
            let parent = visibleBaseDir.deletingLastPathComponent()
            if parent.path == visibleBaseDir.path { break }
            visibleBaseDir = parent
        }
        let fixtureDir = visibleBaseDir
            .appendingPathComponent("build", isDirectory: true)
            .appendingPathComponent("test-open-file-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fixtureDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixtureDir) }

        let pdfURL = fixtureDir.appendingPathComponent("JustHighlightsTest-\(UUID().uuidString).pdf")
        let mdURL = fixtureDir.appendingPathComponent("JustHighlightsTest-\(UUID().uuidString).md")
        let logURL = fixtureDir.appendingPathComponent("JustHighlightsTest-\(UUID().uuidString).log")
        try Data("%PDF-1.4\n".utf8).write(to: pdfURL)
        try Data("# Heading\n".utf8).write(to: mdURL)
        try Data("debug\n".utf8).write(to: logURL)

        let pdfHandle = try FileHandle(forReadingFrom: pdfURL)
        defer { try? pdfHandle.close() }
        let mdHandle = try FileHandle(forReadingFrom: mdURL)
        defer { try? mdHandle.close() }
        let logHandle = try FileHandle(forReadingFrom: logURL)
        defer { try? logHandle.close() }

        let openPDFs = inspector.openPDFFilePaths(pid: getpid())
        #expect(openPDFs.contains { ($0 as NSString).lastPathComponent == pdfURL.lastPathComponent })
        #expect(!openPDFs.contains { ($0 as NSString).lastPathComponent == mdURL.lastPathComponent })

        let openDocs = inspector.openDocumentFilePaths(pid: getpid())
        #expect(openDocs.contains { ($0 as NSString).lastPathComponent == pdfURL.lastPathComponent })
        #expect(openDocs.contains { ($0 as NSString).lastPathComponent == mdURL.lastPathComponent })
        #expect(!openDocs.contains { ($0 as NSString).lastPathComponent == logURL.lastPathComponent })
    }

    @Test("Safari adapter prefers AX page info without invoking AppleScript")
    func safariAdapterPrefersAXWithoutInvokingAppleScript() {
        let ax = StubAX(
            windowTitle: "Developing a major version update — Safari",
            docPath: nil,
            firefoxURL: nil,
            browserPageInfo: BrowserAXPageInfo(
                url: "https://go.dev/doc/modules/major-version",
                title: "Developing a major version update"
            )
        )
        let script = RecordingScript(output: "https://wrong.example.com/\nWrong Title")
        let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: script)

        let safari = resolver.resolve(app: FrontmostAppInfo(pid: 1001, name: "Safari", bundleID: "com.apple.Safari"))
        #expect(safari.kind == .web)
        #expect(safari.url == "https://go.dev/doc/modules/major-version")
        #expect(safari.title == "Developing a major version update")
        #expect(safari.appName == "Web Browser")
        #expect(safari.canonicalKey == "web:https://go.dev/doc/modules/major-version")
        #expect(script.callCount == 0)
    }

    @Test("Safari adapter falls back to AppleScript when AX has no URL and degrades cleanly when script fails")
    func safariAdapterFallsBackToAppleScriptWhenAXHasNoURL() {
        let ax = StubAX(
            windowTitle: "Swift Evolution — Safari",
            docPath: nil,
            firefoxURL: nil,
            browserPageInfo: BrowserAXPageInfo(url: nil, title: nil)
        )
        let okScript = RecordingScript(output: "https://swift.org/evolution/?ref=hn#proposals\nSwift Evolution Proposals")
        let resolver = SourceResolver.makeDefault(ax: ax, scriptRunner: okScript)

        let safari = resolver.resolve(app: FrontmostAppInfo(pid: 1002, name: "Safari", bundleID: "com.apple.Safari"))
        #expect(okScript.callCount == 1)
        #expect(safari.kind == .web)
        #expect(safari.url == "https://swift.org/evolution/?ref=hn#proposals")
        #expect(safari.title == "Swift Evolution Proposals")
        #expect(safari.canonicalKey == "web:https://swift.org/evolution/")

        let deniedScript = RecordingScript(output: nil)
        let deniedResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: deniedScript)
        let degraded = deniedResolver.resolve(app: FrontmostAppInfo(pid: 1002, name: "Safari", bundleID: "com.apple.Safari"))
        #expect(deniedScript.callCount == 1)
        #expect(degraded.kind == .web)
        #expect(degraded.url == nil)
        #expect(degraded.title == "Swift Evolution")
        #expect(degraded.canonicalKey == "app:com.apple.Safari:Swift Evolution")
    }

    @Test("Chromium adapter falls back to AX and cleans profile suffix on script denial without overriding script success")
    func chromiumAdapterFallsBackToAXAndCleansProfileSuffixOnScriptDenial() {
        let ax = StubAX(
            windowTitle: "Developing a major version update - The Go Programming Language - Google Chrome – czen0002",
            docPath: nil,
            firefoxURL: nil,
            browserPageInfo: BrowserAXPageInfo(
                url: "https://go.dev/doc/modules/major-version",
                title: nil
            )
        )
        let deniedResolver = SourceResolver.makeDefault(ax: ax, scriptRunner: StubScript(output: nil))
        let fallback = deniedResolver.resolve(
            app: FrontmostAppInfo(pid: 1003, name: "Google Chrome", bundleID: "com.google.Chrome")
        )
        #expect(fallback.kind == .web)
        #expect(fallback.url == "https://go.dev/doc/modules/major-version")
        #expect(fallback.title == "Developing a major version update - The Go Programming Language")
        #expect(fallback.canonicalKey == "web:https://go.dev/doc/modules/major-version")

        let okAX = RecordingBrowserAX(
            windowTitle: "Developing a major version update - The Go Programming Language - Google Chrome – czen0002",
            browserPageInfo: BrowserAXPageInfo(
                url: "https://go.dev/doc/modules/major-version",
                title: "AX Title Should Not Override"
            )
        )
        let okScript = StubScript(output: "https://script.example.com/guide?utm_source=test\nScript Authoritative Title")
        let okResolver = SourceResolver.makeDefault(ax: okAX, scriptRunner: okScript)
        let authoritative = okResolver.resolve(
            app: FrontmostAppInfo(pid: 1003, name: "Google Chrome", bundleID: "com.google.Chrome")
        )
        #expect(authoritative.kind == .web)
        #expect(authoritative.url == "https://script.example.com/guide?utm_source=test")
        #expect(authoritative.title == "Script Authoritative Title")
        #expect(authoritative.canonicalKey == "web:https://script.example.com/guide")
        #expect(okAX.browserPageInfoCallCount == 0)
    }

    @Test("Generic browser adapter handles unlisted browser with URL and falls through without URL")
    func genericBrowserAdapterHandlesUnlistedBrowserWithURLAndFallsThroughWithoutURL() {
        let registry = StubBrowserAppRegistry(bundleIDs: [
            "app.zen-browser.zen",
            "com.sindresorhus.Velja"
        ])

        let zenAX = StubAX(
            windowTitle: "Zen Article — Zen Browser",
            docPath: nil,
            firefoxURL: nil,
            browserPageInfo: BrowserAXPageInfo(
                url: "https://example.com/article?utm_source=x",
                title: "Zen Article"
            )
        )
        let zenScript = RecordingScript(output: "https://should-not-run.example.com\nNope")
        let zenResolver = SourceResolver.makeDefault(
            ax: zenAX,
            scriptRunner: zenScript,
            browserRegistry: registry
        )
        let zen = zenResolver.resolve(
            app: FrontmostAppInfo(pid: 1004, name: "Zen Browser", bundleID: "app.zen-browser.zen")
        )
        #expect(zen.kind == .web)
        #expect(zen.appName == "Web Browser")
        #expect(zen.url == "https://example.com/article?utm_source=x")
        #expect(zen.title == "Zen Article")
        #expect(zen.canonicalKey == "web:https://example.com/article")
        #expect(zenScript.callCount == 0)

        let veljaAX = StubAX(
            windowTitle: "Preferences — Velja",
            docPath: nil,
            firefoxURL: nil,
            browserPageInfo: BrowserAXPageInfo(url: nil, title: nil)
        )
        let veljaScript = RecordingScript(output: nil)
        let veljaApp = FrontmostAppInfo(pid: 1005, name: "Velja", bundleID: "com.sindresorhus.Velja")

        let directGeneric = GenericBrowserAdapter(registry: registry)
        #expect(directGeneric.resolveIfApplicable(app: veljaApp, ax: veljaAX, scriptRunner: veljaScript) == nil)

        let veljaResolver = SourceResolver.makeDefault(
            ax: veljaAX,
            scriptRunner: veljaScript,
            openFileInspector: RecordingOpenFileInspector(paths: []),
            browserRegistry: registry
        )
        let velja = veljaResolver.resolve(app: veljaApp)
        #expect(velja.kind == .app)
        #expect(velja.appName == "Velja")
        #expect(velja.title == "Preferences")
        #expect(velja.url == nil)
        #expect(veljaScript.callCount == 0)
    }

    @Test("Title cleaning handles prefix app names, versioned suffixes, and browser-gated profile suffixes")
    func titleCleaningHandlesPrefixVersionSuffixAndBrowserGatedProfileSuffix() {
        #expect(
            SourceAdapterUtilities.cleanWindowTitleOptional(
                "Readest - 血月",
                strippingAppNames: ["Readest"]
            ) == "血月"
        )
        #expect(
            SourceAdapterUtilities.cleanWindowTitleOptional(
                "Readest — Chapter 1",
                strippingAppNames: ["Readest"]
            ) == "Chapter 1"
        )
        #expect(
            SourceAdapterUtilities.cleanWindowTitleOptional(
                "Timeouts, retries and backoff with jitter - my-wiki - Obsidian 1.16.2",
                strippingAppNames: ["Obsidian"]
            ) == "Timeouts, retries and backoff with jitter - my-wiki"
        )
        #expect(
            SourceAdapterUtilities.cleanWindowTitleOptional(
                "Note — App v2.0.1-beta.1",
                strippingAppNames: ["App"]
            ) == "Note"
        )
        #expect(
            SourceAdapterUtilities.cleanWindowTitleOptional(
                "Docs - Google Chrome – czen0002",
                strippingAppNames: ["Google Chrome"],
                stripProfileSuffix: true
            ) == "Docs"
        )
        #expect(
            SourceAdapterUtilities.cleanWindowTitleOptional(
                "Meeting - Notes - Draft",
                strippingAppNames: ["Notes"]
            ) == "Meeting - Notes - Draft"
        )
        #expect(
            SourceAdapterUtilities.cleanWindowTitleOptional(
                "Meeting - Notes - Draft",
                strippingAppNames: ["Notes"],
                stripProfileSuffix: false
            ) == "Meeting - Notes - Draft"
        )
    }

    @Test("LiveAccessibilityClient.validateDocumentPath rejects directories and allows regular files")
    func validateDocumentPathRejectsDirectoriesAndAllowsFiles() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("JustHighlightsDirCheck-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        #expect(LiveAccessibilityClient.validateDocumentPath(tempDir.path) == nil)

        let tempFile = tempDir.appendingPathComponent("sample.txt")
        try Data("hello".utf8).write(to: tempFile)
        #expect(LiveAccessibilityClient.validateDocumentPath(tempFile.path) == tempFile.path)
    }

    @Test("LiveBrowserAppRegistry caches provider results within TTL and discovers HTTPS handlers safely")
    func liveBrowserAppRegistryCachesAndDiscoversHTTPSHandlers() {
        let calls = OSAllocatedUnfairLock<Int>(initialState: 0)
        let registry = LiveBrowserAppRegistry(refreshInterval: 30) {
            calls.withLock { $0 += 1 }
            return ["app.zen-browser.zen"]
        }

        #expect(registry.isBrowser(bundleID: "app.zen-browser.zen"))
        #expect(!registry.isBrowser(bundleID: "com.apple.Notes"))
        #expect(!registry.isBrowser(bundleID: "   "))
        #expect(calls.withLock { $0 } == 1)

        let zeroTTLCalls = OSAllocatedUnfairLock<Int>(initialState: 0)
        let uncachedRegistry = LiveBrowserAppRegistry(refreshInterval: 0) {
            zeroTTLCalls.withLock { $0 += 1 }
            return ["app.zen-browser.zen"]
        }
        #expect(uncachedRegistry.isBrowser(bundleID: "app.zen-browser.zen"))
        #expect(uncachedRegistry.isBrowser(bundleID: "app.zen-browser.zen"))
        #expect(zeroTTLCalls.withLock { $0 } == 2)

        // Smoke test live LaunchServices discovery via the shared registry.
        _ = LiveBrowserAppRegistry.shared.isBrowser(bundleID: "com.apple.Safari")
    }

    @Test("Generic local adapter extracts AXDocument for any native app and classifies kind strictly by extension")
    func genericLocalAdapterExtractsAXDocumentForAnyNativeAppAndClassifiesKindByExtension() {
        let emptyRegistry = StubBrowserAppRegistry(bundleIDs: [])

        // 1. Sublime Text opening .txt -> kind == .app, file: canonicalKey, displayAppName == "TXT", displayCategory == .document, skips inspector.
        let sublimeInspector = RecordingDocumentFileInspector(paths: ["/Users/czen/Downloads/other.txt"])
        let sublimeResolver = SourceResolver.makeDefault(
            ax: StubAX(
                windowTitle: "sample3.txt",
                docPath: "/Users/czen/Downloads/sample3.txt",
                firefoxURL: nil
            ),
            scriptRunner: StubScript(output: nil),
            openFileInspector: sublimeInspector,
            browserRegistry: emptyRegistry
        )
        let sublime = sublimeResolver.resolve(
            app: FrontmostAppInfo(pid: 2001, name: "Sublime Text", bundleID: "com.sublimetext.4")
        )
        #expect(sublime.kind == .app)
        #expect(sublime.filePath == "/Users/czen/Downloads/sample3.txt")
        #expect(sublime.canonicalKey == "file:/Users/czen/Downloads/sample3.txt")
        #expect(sublime.displayAppName == "TXT")
        #expect(sublime.displayCategory == .document)
        #expect(sublimeInspector.callCount == 0)

        // 2. Unlisted PDF reader (Foxit) opening .pdf -> kind == .pdf.
        let foxitInspector = RecordingDocumentFileInspector(paths: [])
        let foxitResolver = SourceResolver.makeDefault(
            ax: StubAX(
                windowTitle: "paper.pdf - Foxit PDF Reader",
                docPath: "/Users/czen/Papers/paper.pdf",
                firefoxURL: nil
            ),
            scriptRunner: StubScript(output: nil),
            openFileInspector: foxitInspector,
            browserRegistry: emptyRegistry
        )
        let foxit = foxitResolver.resolve(
            app: FrontmostAppInfo(pid: 2002, name: "Foxit PDF Reader", bundleID: "com.foxitsoftware.FoxitPDFReader")
        )
        #expect(foxit.kind == .pdf)
        #expect(foxit.filePath == "/Users/czen/Papers/paper.pdf")
        #expect(foxit.canonicalKey == "file:/Users/czen/Papers/paper.pdf")
        #expect(foxit.displayAppName == "PDF")
        #expect(foxit.displayCategory == .document)
        #expect(foxitInspector.callCount == 0)

        // 3. Review Focus #3: Preview opening .png -> kind == .app (NOT .pdf!), displayAppName == "Preview", displayCategory == .app.
        let previewPNGResolver = SourceResolver.makeDefault(
            ax: StubAX(
                windowTitle: "diagram.png - Preview",
                docPath: "/Users/czen/diagram.png",
                firefoxURL: nil
            ),
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingDocumentFileInspector(paths: []),
            browserRegistry: emptyRegistry
        )
        let previewPNG = previewPNGResolver.resolve(
            app: FrontmostAppInfo(pid: 2003, name: "Preview", bundleID: "com.apple.Preview")
        )
        #expect(previewPNG.kind == .app)
        #expect(previewPNG.title == "diagram.png")
        #expect(previewPNG.filePath == "/Users/czen/diagram.png")
        #expect(previewPNG.canonicalKey == "file:/Users/czen/diagram.png")
        #expect(previewPNG.displayAppName == "Preview")
        #expect(previewPNG.displayCategory == .app)

        // 4. Legacy PDF reader with nil filePath retains kind == .pdf.
        let previewNilResolver = SourceResolver.makeDefault(
            ax: StubAX(
                windowTitle: "Unsaved Draft.pdf - Preview",
                docPath: nil,
                firefoxURL: nil
            ),
            scriptRunner: StubScript(output: nil),
            openFileInspector: RecordingDocumentFileInspector(paths: []),
            browserRegistry: emptyRegistry
        )
        let previewNil = previewNilResolver.resolve(
            app: FrontmostAppInfo(pid: 2004, name: "Preview", bundleID: "com.apple.Preview")
        )
        #expect(previewNil.kind == .pdf)
        #expect(previewNil.title == "Unsaved Draft.pdf")
        #expect(previewNil.filePath == nil)
        #expect(previewNil.canonicalKey == "app:com.apple.Preview:Unsaved Draft.pdf")
    }

    @Test("Generic local adapter resolves explicit window title file path when existing regular file on disk")
    func genericLocalAdapterResolvesExplicitWindowTitleFilePathWhenExistsOnDisk() {
        let expectedExpanded = ("~/Downloads/notes.tex" as NSString).expandingTildeInPath
        let expectedStandardized = (expectedExpanded as NSString).standardizingPath

        // Hit: tilde path with trailing unsaved bullet " •" -> resolves path, skips openFileInspector.
        let hitInspector = RecordingDocumentFileInspector(paths: ["/Users/czen/Downloads/fallback.tex"])
        let hitAdapter = GenericLocalSourceAdapter(
            openFileInspector: hitInspector,
            isExistingRegularFile: { $0 == expectedStandardized }
        )
        let hit = hitAdapter.resolve(
            app: FrontmostAppInfo(pid: 2010, name: "Sublime Text", bundleID: "com.sublimetext.4"),
            ax: StubAX(windowTitle: "~/Downloads/notes.tex •", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil)
        )
        #expect(hit.kind == .app)
        #expect(hit.filePath == expectedStandardized)
        #expect(hit.canonicalKey == "file:\(expectedStandardized)")
        #expect(hit.displayAppName == "TEX")
        #expect(hit.displayCategory == .document)
        #expect(hitInspector.callCount == 0)

        // Miss: isExistingRegularFile returns false -> ignores title path and proceeds to L3 / fallback.
        let missInspector = RecordingDocumentFileInspector(paths: ["/Users/czen/Downloads/actual.tex"])
        let missAdapter = GenericLocalSourceAdapter(
            openFileInspector: missInspector,
            isExistingRegularFile: { _ in false }
        )
        let miss = missAdapter.resolve(
            app: FrontmostAppInfo(pid: 2011, name: "Sublime Text", bundleID: "com.sublimetext.4"),
            ax: StubAX(windowTitle: "~/Downloads/missing.tex •", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil)
        )
        #expect(missInspector.callCount == 1)
        #expect(miss.kind == .app)
        #expect(miss.filePath == "/Users/czen/Downloads/actual.tex")

        // Rejected system/cache paths even when isExistingRegularFile returns true.
        let rejectedPaths = [
            "/System/Library/CoreServices/SystemVersion.txt",
            "/usr/share/doc/readme.txt",
            "/private/var/folders/xx/temp.txt",
            "/Library/Caches/com.example/cached.txt",
            "~/Library/Caches/com.example/cached.txt"
        ]
        for rejectedPath in rejectedPaths {
            let inspector = RecordingDocumentFileInspector(paths: [])
            let adapter = GenericLocalSourceAdapter(
                openFileInspector: inspector,
                isExistingRegularFile: { _ in true }
            )
            let res = adapter.resolve(
                app: FrontmostAppInfo(pid: 2012, name: "Sublime Text", bundleID: "com.sublimetext.4"),
                ax: StubAX(windowTitle: rejectedPath, docPath: nil, firefoxURL: nil),
                scriptRunner: StubScript(output: nil)
            )
            #expect(res.filePath == nil)
            #expect(inspector.callCount == 1)
        }
    }

    @Test("Generic local adapter matches generalized open document files and disambiguates multi-tab documents")
    func genericLocalAdapterMatchesGeneralizedOpenDocumentFilesAndDisambiguatesMultiTab() {
        let macdownPath = "/Users/czen/Documents/NoteBookLM/philosophy-of-software-design-chapter-guide.md"
        let macdownInspector = RecordingDocumentFileInspector(paths: [macdownPath])
        let resolver = SourceResolver.makeDefault(
            ax: StubAX(
                windowTitle: "philosophy-of-software-design-chapter-guide.md",
                docPath: nil,
                firefoxURL: nil
            ),
            scriptRunner: StubScript(output: nil),
            openFileInspector: macdownInspector,
            browserRegistry: StubBrowserAppRegistry(bundleIDs: [])
        )
        let macdown = resolver.resolve(
            app: FrontmostAppInfo(pid: 2020, name: "MacDown 3000", bundleID: "app.macdown.macdown3000")
        )
        #expect(macdown.kind == .app)
        #expect(macdown.filePath == macdownPath)
        #expect(macdown.canonicalKey == "file:\(macdownPath)")
        #expect(macdown.displayAppName == "MD")
        #expect(macdown.displayCategory == .document)
        #expect(macdownInspector.callCount == 1)

        // Multi-tab .md / .epub / .tex / .pdf matching: exact filename, exact stem, longest suffix prefix, NFD/NFC, ambiguity.
        let multiCandidates = [
            "/Users/czen/Notes/guide.md",
            "/Users/czen/Notes/guide 2026.md",
            "/Users/czen/Books/novel.epub",
            "/Users/czen/Papers/thesis.tex",
            "/Users/czen/Papers/paper.pdf",
            "/Users/czen/Notes/Cafe\u{0301}.md"
        ]

        // Exact filename match
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: multiCandidates,
                cleanedWindowTitle: "novel.epub"
            ) == "/Users/czen/Books/novel.epub"
        )
        // Exact stem match across .md, .epub, .tex, .pdf
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: multiCandidates,
                cleanedWindowTitle: "guide"
            ) == "/Users/czen/Notes/guide.md"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: multiCandidates,
                cleanedWindowTitle: "novel"
            ) == "/Users/czen/Books/novel.epub"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: multiCandidates,
                cleanedWindowTitle: "thesis"
            ) == "/Users/czen/Papers/thesis.tex"
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: multiCandidates,
                cleanedWindowTitle: "paper"
            ) == "/Users/czen/Papers/paper.pdf"
        )
        // Longest suffix-delimited prefix match
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: multiCandidates,
                cleanedWindowTitle: "guide 2026 — Edited"
            ) == "/Users/czen/Notes/guide 2026.md"
        )
        // Unicode NFD path vs NFC title
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: multiCandidates,
                cleanedWindowTitle: "Café"
            ) == "/Users/czen/Notes/Cafe\u{0301}.md"
        )
        // Ambiguous duplicate filenames in different directories return nil
        let ambiguousCandidates = [
            "/Users/czen/dirA/chapter.md",
            "/Users/czen/dirB/chapter.md"
        ]
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: ambiguousCandidates,
                cleanedWindowTitle: "chapter"
            ) == nil
        )
        #expect(
            GenericLocalSourceAdapter.matchOpenDocumentPath(
                candidates: ambiguousCandidates,
                cleanedWindowTitle: "chapter.md (Edited)"
            ) == nil
        )
    }

    @Test("filterCandidateDocumentPaths excludes system, app-internal, cache, tool dirs and non-document extensions while preserving iCloud Mobile Documents")
    func filterCandidateDocumentPathsExclusionsAndICloudPreservation() {
        let rawPaths = [
            "   ",
            "relative/notes.md",
            "/System/Library/Frameworks/PDFKit.framework/Sample.pdf",
            "/usr/share/doc/readme.txt",
            "/bin/readme.txt",
            "/sbin/readme.txt",
            "/dev/fd.txt",
            "/private/var/folders/ab/cd/T/temp.pdf",
            "/Library/Documentation/manual.pdf",
            "/Applications/Obsidian.app/Contents/Resources/guide.md",
            "/Library/Frameworks/Example.framework/Headers/readme.txt",
            "/Users/czen/Library/Application Support/obsidian/obsidian.log",
            "/Users/czen/Library/Application Support/obsidian/notes.md",
            "/Users/czen/Library/Application Support/com.bilingify.readest/Readest/statistics.db",
            "/Users/czen/Library/Containers/com.apple.iBooksX/Data/Documents/BKLibrary/a.md",
            "/Users/czen/Library/Group Containers/group.example/shared.md",
            "/Users/czen/Library/Caches/com.readdle.PDFExpert-Mac/a.pdf",
            "/Users/czen/Library/Logs/SomeApp/trace.txt",
            "/Users/czen/Library/Preferences/config.txt",
            "/Users/czen/Library/Saved Application State/app.txt",
            "/Users/czen/Library/Metadata/index.md",
            "/Users/czen/.git/HEAD.txt",
            "/Users/czen/.obsidian/notes.md",
            "/Users/czen/.vscode/readme.txt",
            "/Users/czen/.cursor/rules.md",
            "/Users/czen/.config/tool/notes.md",
            "/Users/czen/.local/share/doc.txt",
            "/Users/czen/.venv/lib/readme.md",
            "/Users/czen/.idea/notes.md",
            "/Users/czen/.Trash/old.pdf",
            "/Volumes/External/.Trashes/501/deleted.md",
            "/Users/czen/.m2/repository/readme.txt",
            "/Users/czen/.gradle/caches/readme.txt",
            "/Users/czen/.sdkman/candidates/readme.md",
            "/Users/czen/.cache/tool/notes.txt",
            "/Users/czen/project/node_modules/pkg/README.md",
            "/Users/czen/app/debug.log",
            "/Users/czen/app/config.json",
            "  /Users/czen/Library/Mobile Documents/com~apple~CloudDocs/notes.md  ",
            "/Users/czen/Library/Mobile Documents/com~apple~CloudDocs/./notes.md",
            "/Users/czen/Library/Mobile Documents/3L68KQB4HG~com~readdle~CommonDocuments/Documents/Book.pdf",
            "/Users/czen/Documents/chapter.tex",
            "/Users/czen/Books/novel.epub",
            "/Volumes/External/readme.txt"
        ]

        let filtered = LiveProcessOpenFileInspector.filterCandidateDocumentPaths(rawPaths)
        #expect(
            filtered == [
                "/Users/czen/Library/Mobile Documents/com~apple~CloudDocs/notes.md",
                "/Users/czen/Library/Mobile Documents/3L68KQB4HG~com~readdle~CommonDocuments/Documents/Book.pdf",
                "/Users/czen/Documents/chapter.tex",
                "/Users/czen/Books/novel.epub",
                "/Volumes/External/readme.txt"
            ]
        )
    }

    @Test("Readest and Obsidian degrade gracefully with cleaned titles and app-scoped canonical keys")
    func readestAndObsidianGracefulDegradationWithCleanedTitles() {
        let emptyRegistry = StubBrowserAppRegistry(bundleIDs: [])
        let emptyInspector = RecordingDocumentFileInspector(paths: [])

        let readestResolver = SourceResolver.makeDefault(
            ax: StubAX(windowTitle: "Readest - 血月", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil),
            openFileInspector: emptyInspector,
            browserRegistry: emptyRegistry
        )
        let readest = readestResolver.resolve(
            app: FrontmostAppInfo(pid: 2030, name: "Readest", bundleID: "com.bilingify.readest")
        )
        #expect(readest.kind == .app)
        #expect(readest.title == "血月")
        #expect(readest.filePath == nil)
        #expect(readest.canonicalKey == "app:com.bilingify.readest:血月")
        #expect(readest.displayAppName == "Readest")
        #expect(readest.displayCategory == .app)

        let obsidianResolver = SourceResolver.makeDefault(
            ax: StubAX(windowTitle: "Timeouts - my-wiki - Obsidian 1.16.2", docPath: nil, firefoxURL: nil),
            scriptRunner: StubScript(output: nil),
            openFileInspector: emptyInspector,
            browserRegistry: emptyRegistry
        )
        let obsidian = obsidianResolver.resolve(
            app: FrontmostAppInfo(pid: 2031, name: "Obsidian", bundleID: "md.obsidian")
        )
        #expect(obsidian.kind == .app)
        #expect(obsidian.title == "Timeouts - my-wiki")
        #expect(obsidian.filePath == nil)
        #expect(obsidian.canonicalKey == "app:md.obsidian:Timeouts - my-wiki")
        #expect(obsidian.displayAppName == "Obsidian")
        #expect(obsidian.displayCategory == .app)
    }

    @Test("walkOutermostWebArea selects outermost HTTP AXWebArea across nested iframes, ignores non-HTTP, and stops at AXWindow/AXApplication")
    func walkOutermostWebAreaPrefersOuterDocumentAndRespectsBoundaries() {
        struct FakeAXNode {
            let id: Int
            let role: String?
            let url: String?
            let title: String?
            let parentID: Int?
        }

        func runWalk(nodes: [FakeAXNode], startID: Int, maxSteps: Int = 40) -> BrowserAXPageInfo? {
            let byID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
            guard let start = byID[startID] else { return nil }
            return LiveAccessibilityClient.walkOutermostWebArea(
                startingAt: start,
                maxSteps: maxSteps,
                isSameNode: { $0.id == $1.id },
                role: { $0.role },
                url: { $0.url },
                title: { $0.title },
                parent: { node in node.parentID.flatMap { byID[$0] } }
            )
        }

        // 1. Nested iframe AXWebArea -> enclosing outer document AXWebArea -> AXWindow
        let nestedNodes = [
            FakeAXNode(id: 1, role: "AXStaticText", url: nil, title: nil, parentID: 2),
            FakeAXNode(id: 2, role: "AXWebArea", url: "https://embed.example.com/widget", title: "Embedded Widget", parentID: 3),
            FakeAXNode(id: 3, role: "AXGroup", url: nil, title: nil, parentID: 4),
            FakeAXNode(id: 4, role: "AXWebArea", url: "https://docs.example.com/article", title: "Main Article", parentID: 5),
            FakeAXNode(id: 5, role: "AXWindow", url: nil, title: "Main Article — Safari", parentID: 6),
            FakeAXNode(id: 6, role: "AXApplication", url: nil, title: "Safari", parentID: nil)
        ]
        #expect(
            runWalk(nodes: nestedNodes, startID: 1)
                == BrowserAXPageInfo(url: "https://docs.example.com/article", title: "Main Article")
        )

        // 2. Non-HTTP outer AXWebArea is ignored; inner valid HTTP AXWebArea is preserved
        let nonHTTPOuterNodes = [
            FakeAXNode(id: 1, role: "AXStaticText", url: nil, title: nil, parentID: 2),
            FakeAXNode(id: 2, role: "AXWebArea", url: "https://article.example.com/post", title: "Article", parentID: 3),
            FakeAXNode(id: 3, role: "AXWebArea", url: "about:blank", title: "Blank", parentID: 4),
            FakeAXNode(id: 4, role: "AXWebArea", url: "file:///tmp/local.html", title: "Local", parentID: 5),
            FakeAXNode(id: 5, role: "AXWindow", url: nil, title: nil, parentID: nil)
        ]
        #expect(
            runWalk(nodes: nonHTTPOuterNodes, startID: 1)
                == BrowserAXPageInfo(url: "https://article.example.com/post", title: "Article")
        )

        // 3. Only non-HTTP AXWebAreas -> returns nil
        let onlyNonHTTPNodes = [
            FakeAXNode(id: 1, role: "AXWebArea", url: "about:srcdoc", title: "Srcdoc", parentID: 2),
            FakeAXNode(id: 2, role: "AXWindow", url: nil, title: nil, parentID: nil)
        ]
        #expect(runWalk(nodes: onlyNonHTTPNodes, startID: 1) == nil)

        // 4. Stops at AXWindow and AXApplication (does not walk past boundary)
        let windowBoundaryNodes = [
            FakeAXNode(id: 1, role: "AXWebArea", url: "https://inner.example.com/page", title: "Inner", parentID: 2),
            FakeAXNode(id: 2, role: "AXWindow", url: nil, title: nil, parentID: 3),
            FakeAXNode(id: 3, role: "AXWebArea", url: "https://above-window.example.com", title: "Should Not Reach", parentID: nil)
        ]
        #expect(
            runWalk(nodes: windowBoundaryNodes, startID: 1)
                == BrowserAXPageInfo(url: "https://inner.example.com/page", title: "Inner")
        )

        let appBoundaryNodes = [
            FakeAXNode(id: 1, role: "AXWebArea", url: "https://inner.example.com/page", title: "Inner", parentID: 2),
            FakeAXNode(id: 2, role: "AXApplication", url: nil, title: nil, parentID: 3),
            FakeAXNode(id: 3, role: "AXWebArea", url: "https://above-app.example.com", title: "Should Not Reach", parentID: nil)
        ]
        #expect(
            runWalk(nodes: appBoundaryNodes, startID: 1)
                == BrowserAXPageInfo(url: "https://inner.example.com/page", title: "Inner")
        )

        // 5. Cycle detection terminates cleanly and returns outermost valid AXWebArea encountered
        let cyclicNodes = [
            FakeAXNode(id: 1, role: "AXWebArea", url: "https://first.example.com", title: "First", parentID: 2),
            FakeAXNode(id: 2, role: "AXWebArea", url: "https://second.example.com", title: "Second", parentID: 1)
        ]
        #expect(
            runWalk(nodes: cyclicNodes, startID: 1)
                == BrowserAXPageInfo(url: "https://second.example.com", title: "Second")
        )
    }

    @Test("HotkeyService defines expected default shortcuts Option+Shift+H and Option+Shift+N")
    func hotkeyDefaultShortcuts() {
        #expect(
            KeyboardShortcuts.Name.captureSilent.defaultShortcut
                == KeyboardShortcuts.Shortcut(.h, modifiers: [.option, .shift])
        )
        #expect(
            KeyboardShortcuts.Name.captureWithNote.defaultShortcut
                == KeyboardShortcuts.Shortcut(.n, modifiers: [.option, .shift])
        )
        #expect(CaptureMode.silent != CaptureMode.withNote)
        let _: any HotkeyServicing = HotkeyService()
    }
}

private struct StubAX: AccessibilityClient, Sendable {
    let windowTitle: String?
    let docPath: String?
    let firefoxURL: String?
    let browserPageInfo: BrowserAXPageInfo?

    init(
        windowTitle: String?,
        docPath: String?,
        firefoxURL: String?,
        browserPageInfo: BrowserAXPageInfo? = nil
    ) {
        self.windowTitle = windowTitle
        self.docPath = docPath
        self.firefoxURL = firefoxURL
        self.browserPageInfo = browserPageInfo
    }

    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { windowTitle }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { docPath }
    func firefoxAddressBarURL(pid: pid_t) -> String? { firefoxURL }

    func browserAXPageInfo(pid: pid_t) -> BrowserAXPageInfo {
        if let browserPageInfo {
            return browserPageInfo
        }
        let url = firefoxURL.flatMap { LiveAccessibilityClient.extractBrowserURL(from: $0) }
        return BrowserAXPageInfo(url: url, title: nil)
    }
}

private final class RecordingBrowserAX: AccessibilityClient, Sendable {
    private let windowTitle: String?
    private let browserPageInfo: BrowserAXPageInfo
    private let pageInfoCalls = OSAllocatedUnfairLock<Int>(initialState: 0)

    init(windowTitle: String?, browserPageInfo: BrowserAXPageInfo) {
        self.windowTitle = windowTitle
        self.browserPageInfo = browserPageInfo
    }

    var browserPageInfoCallCount: Int {
        pageInfoCalls.withLock { $0 }
    }

    func isTrusted() -> Bool { true }
    func requestTrustPrompt() -> Bool { true }
    func focusedSelectedText(pid: pid_t) -> String? { nil }
    func focusedWindowTitle(pid: pid_t) -> String? { windowTitle }
    func focusedWindowDocumentPath(pid: pid_t) -> String? { nil }
    func firefoxAddressBarURL(pid: pid_t) -> String? { browserPageInfo.url }

    func browserAXPageInfo(pid: pid_t) -> BrowserAXPageInfo {
        pageInfoCalls.withLock { $0 += 1 }
        return browserPageInfo
    }
}

private struct StubBrowserAppRegistry: BrowserAppRegistry, Sendable {
    let bundleIDs: Set<String>

    func isBrowser(bundleID: String) -> Bool {
        bundleIDs.contains(bundleID)
    }
}

private struct StubScript: AppleScriptRunner, Sendable {
    let output: String?

    func run(_ script: String) -> String? {
        output
    }
}

private final class RecordingScript: AppleScriptRunner, Sendable {
    private let output: String?
    private let state = OSAllocatedUnfairLock<(lastScript: String?, callCount: Int)>(
        initialState: (nil, 0)
    )

    init(output: String?) {
        self.output = output
    }

    var lastScript: String? {
        state.withLock { $0.lastScript }
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    func run(_ script: String) -> String? {
        state.withLock {
            $0.lastScript = script
            $0.callCount += 1
        }
        return output
    }
}

private final class RecordingOpenFileInspector: ProcessOpenFileInspecting, Sendable {
    private let paths: [String]
    private let invocations = OSAllocatedUnfairLock<Int>(initialState: 0)

    init(paths: [String]) {
        self.paths = paths
    }

    var callCount: Int {
        invocations.withLock { $0 }
    }

    func openPDFFilePaths(pid: pid_t) -> [String] {
        invocations.withLock { $0 += 1 }
        return paths
    }
}

private final class RecordingDocumentFileInspector: ProcessOpenFileInspecting, Sendable {
    private let paths: [String]
    private let invocations = OSAllocatedUnfairLock<Int>(initialState: 0)

    init(paths: [String]) {
        self.paths = paths
    }

    var callCount: Int {
        invocations.withLock { $0 }
    }

    func openPDFFilePaths(pid: pid_t) -> [String] {
        invocations.withLock { $0 += 1 }
        return LiveProcessOpenFileInspector.filterCandidatePDFPaths(paths)
    }

    func openDocumentFilePaths(pid: pid_t) -> [String] {
        invocations.withLock { $0 += 1 }
        return paths
    }
}
