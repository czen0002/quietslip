import CoreModel
import Foundation

public struct GenericLocalSourceAdapter: SourceAdapter, Sendable {
    /// Legacy dedicated PDF reader bundle IDs retained for nil-path fallback compatibility.
    public static let legacyPDFReaderBundleIDs: Set<String> = [
        "com.apple.Preview",
        "com.readdle.PDFExpert-Mac",
        "net.sourceforge.skim-app.skim",
        "org.zotero.zotero",
        "com.adobe.Reader",
        "com.adobe.Acrobat.Pro"
    ]

    private static let titleSuffixDelimiters = [" (", " [", " — ", " - ", " – "]
    private static let excludedExplicitTitlePrefixes = [
        "/System/",
        "/usr/",
        "/private/",
        "/Library/Caches/"
    ]

    private let openFileInspector: any ProcessOpenFileInspecting
    private let isExistingRegularFile: @Sendable (String) -> Bool

    public init(
        openFileInspector: any ProcessOpenFileInspecting = LiveProcessOpenFileInspector(),
        isExistingRegularFile: @escaping @Sendable (String) -> Bool = GenericLocalSourceAdapter.defaultIsExistingRegularFile
    ) {
        self.openFileInspector = openFileInspector
        self.isExistingRegularFile = isExistingRegularFile
    }

    @Sendable
    public static func defaultIsExistingRegularFile(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            return false
        }
        return !isDirectory.boolValue
    }

    public func canHandle(bundleID: String) -> Bool {
        true
    }

    public func resolve(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource {
        let rawWindowTitle = ax.focusedWindowTitle(pid: app.pid)
        let cleanedWindowTitle = SourceAdapterUtilities.cleanWindowTitleOptional(
            rawWindowTitle,
            strippingAppNames: [app.name]
        )

        // L1: AXDocument (any native app, any file extension).
        let rawAXPath = ax.focusedWindowDocumentPath(pid: app.pid)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryPath = (rawAXPath?.isEmpty == false) ? rawAXPath : nil

        let filePath: String?
        if let primaryPath {
            filePath = primaryPath
        } else if let explicitTitlePath = Self.extractExplicitTitleFilePath(
            from: cleanedWindowTitle,
            isExistingRegularFile: isExistingRegularFile
        ) {
            // L2: Explicit file path displayed in window title (verified as regular file on disk).
            filePath = explicitTitlePath
        } else {
            // L3: Generalized process open document file inspection.
            let candidates = openFileInspector.openDocumentFilePaths(pid: app.pid)
            filePath = Self.matchOpenDocumentPath(
                candidates: candidates,
                cleanedWindowTitle: cleanedWindowTitle
            )
        }

        let kind: SourceKind
        if let filePath {
            kind = LocalDocumentFormat.isPDF(filePath: filePath) ? .pdf : .app
        } else {
            kind = Self.legacyPDFReaderBundleIDs.contains(app.bundleID) ? .pdf : .app
        }

        let documentFallbackTitle: String
        if let filePath {
            let baseName = (filePath as NSString).lastPathComponent
                .trimmingCharacters(in: .whitespacesAndNewlines)
            documentFallbackTitle = baseName.isEmpty ? app.name : baseName
        } else {
            documentFallbackTitle = app.name
        }

        let title = cleanedWindowTitle ?? documentFallbackTitle
        let canonicalKey = URLNormalizer.canonicalKey(
            kind: kind,
            url: nil,
            filePath: filePath,
            appBundleID: app.bundleID,
            cleanedTitle: title
        )

        return CapturedSource(
            kind: kind,
            title: title,
            url: nil,
            filePath: filePath,
            appName: app.name,
            appBundleID: app.bundleID,
            canonicalKey: canonicalKey
        )
    }

    internal static func extractExplicitTitleFilePath(
        from cleanedWindowTitle: String?,
        isExistingRegularFile: (String) -> Bool
    ) -> String? {
        guard var candidate = cleanedWindowTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
              !candidate.isEmpty else {
            return nil
        }

        if candidate.hasSuffix(" •") {
            candidate = String(candidate.dropLast(2))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard candidate.hasPrefix("/") || candidate.hasPrefix("~/") else {
            return nil
        }

        let expanded = (candidate as NSString).expandingTildeInPath
        let standardized = (expanded as NSString).standardizingPath
        guard standardized.hasPrefix("/"), standardized != "/" else {
            return nil
        }

        if Self.excludedExplicitTitlePrefixes.contains(where: {
            expanded.hasPrefix($0) || standardized.hasPrefix($0)
        }) || standardized.contains("/Library/Caches/") {
            return nil
        }

        guard isExistingRegularFile(standardized) else {
            return nil
        }
        return standardized
    }

    internal static func matchOpenDocumentPath(
        candidates: [String],
        cleanedWindowTitle: String?,
        allowedExtensions: Set<String> = LocalDocumentFormat.processInspectableExtensions
    ) -> String? {
        let filteredCandidates = LiveProcessOpenFileInspector.filterCandidateDocumentPaths(
            candidates,
            allowedExtensions: allowedExtensions
        )
        guard !filteredCandidates.isEmpty else { return nil }

        let normalizedTitle = cleanedWindowTitle.map(Self.normalizeForComparison)
        if let normalizedTitle, !normalizedTitle.isEmpty {
            let entries = filteredCandidates.map { path -> (path: String, normalizedFileName: String, normalizedStem: String) in
                let fileName = (path as NSString).lastPathComponent
                let stem = (fileName as NSString).deletingPathExtension
                return (
                    path: path,
                    normalizedFileName: Self.normalizeForComparison(fileName),
                    normalizedStem: Self.normalizeForComparison(stem)
                )
            }

            // Tier 1: Exact match against normalized filename or stem.
            let exactMatches = entries.filter { entry in
                normalizedTitle == entry.normalizedFileName
                    || (!entry.normalizedStem.isEmpty && normalizedTitle == entry.normalizedStem)
            }
            if !exactMatches.isEmpty {
                return exactMatches.count == 1 ? exactMatches[0].path : nil
            }

            // Tier 2: Title starts with normalized filename or stem followed by a trailing suffix delimiter.
            var suffixMatches: [(path: String, prefixLength: Int)] = []
            for entry in entries {
                var bestPrefixLength = 0
                for base in [entry.normalizedFileName, entry.normalizedStem] where !base.isEmpty {
                    for delimiter in Self.titleSuffixDelimiters {
                        let prefix = base + delimiter
                        if normalizedTitle.hasPrefix(prefix) {
                            bestPrefixLength = max(bestPrefixLength, prefix.count)
                        }
                    }
                }
                if bestPrefixLength > 0 {
                    suffixMatches.append((entry.path, bestPrefixLength))
                }
            }
            if let maxPrefixLength = suffixMatches.map(\.prefixLength).max() {
                let bestMatches = suffixMatches.filter { $0.prefixLength == maxPrefixLength }
                return bestMatches.count == 1 ? bestMatches[0].path : nil
            }
        }

        // Tier 3: Single open document fallback (e.g. internal metadata title or missing window title).
        if filteredCandidates.count == 1 {
            return filteredCandidates[0]
        }

        return nil
    }

    private static func normalizeForComparison(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }
}
