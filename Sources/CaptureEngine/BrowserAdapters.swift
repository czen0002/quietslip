import AppKit
import CoreModel
import Foundation
import os

public protocol BrowserAppRegistry: Sendable {
    func isBrowser(bundleID: String) -> Bool
}

public final class LiveBrowserAppRegistry: BrowserAppRegistry, Sendable {
    private struct CacheState: Sendable {
        var bundleIDs: Set<String> = []
        var lastRefreshUptime: TimeInterval?
    }

    public static let shared = LiveBrowserAppRegistry()

    private static let discoveryLock = NSLock()

    private let cache = OSAllocatedUnfairLock(initialState: CacheState())
    private let refreshLock = NSLock()
    private let refreshInterval: TimeInterval
    private let bundleIDProvider: @Sendable () -> Set<String>

    public init(
        refreshInterval: TimeInterval = 30,
        bundleIDProvider: @escaping @Sendable () -> Set<String> = {
            LiveBrowserAppRegistry.discoverHTTPSHandlerBundleIDs()
        }
    ) {
        self.refreshInterval = refreshInterval
        self.bundleIDProvider = bundleIDProvider
    }

    public func isBrowser(bundleID: String) -> Bool {
        let normalized = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return false }

        if let cachedBundleIDs = cachedBundleIDs(atUptime: ProcessInfo.processInfo.systemUptime) {
            return cachedBundleIDs.contains(normalized)
        }

        let refreshed: Set<String> = refreshLock.withLock {
            if let cachedBundleIDs = cachedBundleIDs(atUptime: ProcessInfo.processInfo.systemUptime) {
                return cachedBundleIDs
            }
            let fetched = bundleIDProvider()
            cache.withLock { state in
                state.bundleIDs = fetched
                state.lastRefreshUptime = ProcessInfo.processInfo.systemUptime
            }
            return fetched
        }
        return refreshed.contains(normalized)
    }

    private func cachedBundleIDs(atUptime uptime: TimeInterval) -> Set<String>? {
        cache.withLock { state in
            if let lastRefreshUptime = state.lastRefreshUptime {
                let elapsed = uptime - lastRefreshUptime
                if elapsed >= 0 && elapsed < refreshInterval {
                    return state.bundleIDs
                }
            }
            return nil
        }
    }

    public static func discoverHTTPSHandlerBundleIDs() -> Set<String> {
        discoveryLock.withLock {
            guard let probeURL = URL(string: "https://example.com") else {
                return []
            }
            let appURLs = NSWorkspace.shared.urlsForApplications(toOpen: probeURL)
            var bundleIDs: Set<String> = []
            bundleIDs.reserveCapacity(appURLs.count)
            for appURL in appURLs {
                if let bundleID = Bundle(url: appURL)?.bundleIdentifier?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !bundleID.isEmpty {
                    bundleIDs.insert(bundleID)
                }
            }
            return bundleIDs
        }
    }
}

private enum BrowserAdapterHelpers {
    static func normalizedURL(_ rawURL: String?) -> String? {
        rawURL.flatMap { LiveAccessibilityClient.extractBrowserURL(from: $0) }
    }

    static func nonEmptyTrimmed(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public struct SafariAdapter: SourceAdapter, Sendable {
    public init() {}

    public func canHandle(bundleID: String) -> Bool {
        bundleID == "com.apple.Safari"
    }

    public func resolve(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource {
        // A1: Prefer Accessibility AXWebArea page info first to avoid triggering the Automation prompt.
        let pageInfo = ax.browserAXPageInfo(pid: app.pid)
        let axURL = BrowserAdapterHelpers.normalizedURL(pageInfo.url)
        let axTitle = BrowserAdapterHelpers.nonEmptyTrimmed(pageInfo.title)

        let resolvedURL: String?
        let resolvedTitle: String?
        if let axURL {
            resolvedURL = axURL
            resolvedTitle = axTitle
        } else {
            let script = """
            tell application "Safari"
                if (count of documents) > 0 then
                    set rawURL to URL of front document
                    if rawURL is missing value then set rawURL to ""
                    set rawTitle to name of front document
                    if rawTitle is missing value then set rawTitle to ""
                    return (rawURL as text) & "\\n" & (rawTitle as text)
                end if
            end tell
            """
            let parsed = SourceAdapterUtilities.parseScriptURLAndTitle(scriptRunner.run(script))
            resolvedURL = parsed.url
            resolvedTitle = parsed.title ?? axTitle
        }

        let title = resolvedTitle ?? SourceAdapterUtilities.cleanWindowTitle(
            ax.focusedWindowTitle(pid: app.pid),
            strippingAppNames: [app.name, "Safari"],
            stripProfileSuffix: true,
            fallback: app.name
        )
        let canonicalKey = URLNormalizer.canonicalKey(
            kind: .web,
            url: resolvedURL,
            filePath: nil,
            appBundleID: app.bundleID,
            cleanedTitle: title
        )

        return CapturedSource(
            kind: .web,
            title: title,
            url: resolvedURL,
            filePath: nil,
            appName: Source.webBrowserAppName,
            appBundleID: app.bundleID,
            canonicalKey: canonicalKey
        )
    }
}

public struct ChromiumAdapter: SourceAdapter, Sendable {
    public static let supportedBundleIDs: Set<String> = [
        "com.google.Chrome",
        "company.thebrowser.Browser",
        "com.microsoft.edgemac",
        "com.brave.Browser",
        "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera",
        "com.operasoftware.OperaGX",
        "com.operasoftware.OperaNext",
        "com.operasoftware.OperaDeveloper"
    ]

    public init() {}

    public func canHandle(bundleID: String) -> Bool {
        Self.supportedBundleIDs.contains(bundleID)
    }

    public func resolve(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource {
        let escapedAppName = SourceAdapterUtilities.escapeAppleScriptString(app.name)
        let script = """
        tell application "\(escapedAppName)"
            if (count of windows) > 0 then
                set rawURL to URL of active tab of front window
                if rawURL is missing value then set rawURL to ""
                set rawTitle to title of active tab of front window
                if rawTitle is missing value then set rawTitle to ""
                return (rawURL as text) & "\\n" & (rawTitle as text)
            end if
        end tell
        """
        let parsed = SourceAdapterUtilities.parseScriptURLAndTitle(scriptRunner.run(script))

        let axPageInfo: BrowserAXPageInfo? = parsed.url == nil ? ax.browserAXPageInfo(pid: app.pid) : nil
        let axURL = BrowserAdapterHelpers.normalizedURL(axPageInfo?.url)
        let axTitle = BrowserAdapterHelpers.nonEmptyTrimmed(axPageInfo?.title)

        let url = parsed.url ?? axURL
        let title = parsed.title ?? axTitle ?? SourceAdapterUtilities.cleanWindowTitle(
            ax.focusedWindowTitle(pid: app.pid),
            strippingAppNames: [app.name],
            stripProfileSuffix: true,
            fallback: app.name
        )
        let canonicalKey = URLNormalizer.canonicalKey(
            kind: .web,
            url: url,
            filePath: nil,
            appBundleID: app.bundleID,
            cleanedTitle: title
        )

        return CapturedSource(
            kind: .web,
            title: title,
            url: url,
            filePath: nil,
            appName: Source.webBrowserAppName,
            appBundleID: app.bundleID,
            canonicalKey: canonicalKey
        )
    }
}

public struct FirefoxAdapter: SourceAdapter, Sendable {
    public static let supportedBundleIDs: Set<String> = [
        "org.mozilla.firefox",
        "org.mozilla.firefoxdeveloperedition",
        "org.mozilla.nightly"
    ]

    public init() {}

    public func canHandle(bundleID: String) -> Bool {
        Self.supportedBundleIDs.contains(bundleID)
    }

    public func resolve(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource {
        let pageInfo = ax.browserAXPageInfo(pid: app.pid)
        let url = BrowserAdapterHelpers.normalizedURL(pageInfo.url)
        let axTitle = BrowserAdapterHelpers.nonEmptyTrimmed(pageInfo.title)
        let title = axTitle ?? SourceAdapterUtilities.cleanWindowTitle(
            ax.focusedWindowTitle(pid: app.pid),
            strippingAppNames: [
                "Mozilla Firefox",
                "Firefox Developer Edition",
                "Firefox Nightly",
                app.name
            ],
            stripProfileSuffix: true,
            fallback: app.name
        )
        let canonicalKey = URLNormalizer.canonicalKey(
            kind: .web,
            url: url,
            filePath: nil,
            appBundleID: app.bundleID,
            cleanedTitle: title
        )

        return CapturedSource(
            kind: .web,
            title: title,
            url: url,
            filePath: nil,
            appName: Source.webBrowserAppName,
            appBundleID: app.bundleID,
            canonicalKey: canonicalKey
        )
    }
}

public struct GenericBrowserAdapter: SourceAdapter, Sendable {
    private let registry: any BrowserAppRegistry

    public init(registry: any BrowserAppRegistry = LiveBrowserAppRegistry.shared) {
        self.registry = registry
    }

    public func canHandle(bundleID: String) -> Bool {
        registry.isBrowser(bundleID: bundleID)
    }

    public func resolveIfApplicable(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource? {
        let pageInfo = ax.browserAXPageInfo(pid: app.pid)
        guard let url = BrowserAdapterHelpers.normalizedURL(pageInfo.url) else {
            return nil
        }
        return makeCapturedSource(app: app, url: url, axTitle: pageInfo.title, ax: ax)
    }

    public func resolve(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource {
        let pageInfo = ax.browserAXPageInfo(pid: app.pid)
        let url = BrowserAdapterHelpers.normalizedURL(pageInfo.url)
        return makeCapturedSource(app: app, url: url, axTitle: pageInfo.title, ax: ax)
    }

    private func makeCapturedSource(
        app: FrontmostAppInfo,
        url: String?,
        axTitle: String?,
        ax: any AccessibilityClient
    ) -> CapturedSource {
        let title = BrowserAdapterHelpers.nonEmptyTrimmed(axTitle) ?? SourceAdapterUtilities.cleanWindowTitle(
            ax.focusedWindowTitle(pid: app.pid),
            strippingAppNames: [app.name],
            stripProfileSuffix: true,
            fallback: app.name
        )
        let canonicalKey = URLNormalizer.canonicalKey(
            kind: .web,
            url: url,
            filePath: nil,
            appBundleID: app.bundleID,
            cleanedTitle: title
        )

        return CapturedSource(
            kind: .web,
            title: title,
            url: url,
            filePath: nil,
            appName: Source.webBrowserAppName,
            appBundleID: app.bundleID,
            canonicalKey: canonicalKey
        )
    }
}
