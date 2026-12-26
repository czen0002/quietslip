import CoreModel
import Foundation

public struct FrontmostAppInfo: Equatable, Sendable {
    public let pid: pid_t
    public let name: String
    public let bundleID: String

    public init(pid: pid_t, name: String, bundleID: String) {
        self.pid = pid
        self.name = name
        self.bundleID = bundleID
    }
}

public protocol AppleScriptRunner: Sendable {
    func run(_ script: String) -> String?
}

public final class LiveAppleScriptRunner: AppleScriptRunner, Sendable {
    private let executionLock = NSLock()

    public init() {}

    public func run(_ script: String) -> String? {
        executionLock.withLock {
            guard let appleScript = NSAppleScript(source: script) else {
                return nil
            }
            var errorInfo: NSDictionary?
            let descriptor = appleScript.executeAndReturnError(&errorInfo)
            guard errorInfo == nil else {
                return nil
            }
            guard let output = descriptor.stringValue, !output.isEmpty else {
                return nil
            }
            return output
        }
    }
}

public protocol SourceAdapter: Sendable {
    func canHandle(bundleID: String) -> Bool
    func resolve(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource
    func resolveIfApplicable(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource?
}

public extension SourceAdapter {
    func resolveIfApplicable(
        app: FrontmostAppInfo,
        ax: any AccessibilityClient,
        scriptRunner: any AppleScriptRunner
    ) -> CapturedSource? {
        resolve(app: app, ax: ax, scriptRunner: scriptRunner)
    }
}

internal enum SourceAdapterUtilities {
    private static let titleSeparators = [" — ", " - ", " – "]
    private static let leadingSeparatorPrefixes = ["— ", "- ", "– "]

    static func escapeAppleScriptString(_ raw: String) -> String {
        var escaped = ""
        escaped.reserveCapacity(raw.count)
        for scalar in raw.unicodeScalars {
            switch scalar {
            case "\\":
                escaped.append("\\\\")
            case "\"":
                escaped.append("\\\"")
            case "\n":
                escaped.append("\\n")
            case "\r":
                escaped.append("\\r")
            case "\t":
                escaped.append("\\t")
            default:
                escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }

    static func cleanWindowTitle(
        _ rawTitle: String?,
        strippingAppNames appNames: [String],
        stripProfileSuffix: Bool = false,
        fallback: String
    ) -> String {
        cleanWindowTitleOptional(
            rawTitle,
            strippingAppNames: appNames,
            stripProfileSuffix: stripProfileSuffix
        ) ?? fallback
    }

    static func cleanWindowTitleOptional(
        _ rawTitle: String?,
        strippingAppNames appNames: [String],
        stripProfileSuffix: Bool = false
    ) -> String? {
        guard let rawTitle else {
            return nil
        }
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        var uniqueNames: [String] = []
        for rawName in appNames {
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty && !uniqueNames.contains(name) {
                uniqueNames.append(name)
            }
        }

        for name in uniqueNames {
            if trimmed == name {
                return nil
            }
            for prefix in leadingSeparatorPrefixes {
                if trimmed == "\(prefix)\(name)" {
                    return nil
                }
            }
        }

        // 1. Exact trailing suffix: "<title><sep><name>"
        for name in uniqueNames {
            for separator in titleSeparators {
                let suffix = "\(separator)\(name)"
                if trimmed.hasSuffix(suffix) {
                    let stripped = String(trimmed.dropLast(suffix.count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    return validatedCleanedTitle(stripped, appNames: uniqueNames)
                }
            }
        }

        // 2. Versioned trailing suffix: "<title><sep><name> <version>"
        for name in uniqueNames {
            for separator in titleSeparators {
                let marker = "\(separator)\(name) "
                if let range = trimmed.range(of: marker, options: .backwards) {
                    let versionCandidate = String(trimmed[range.upperBound...])
                    if isVersionString(versionCandidate) {
                        let stripped = String(trimmed[..<range.lowerBound])
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        return validatedCleanedTitle(stripped, appNames: uniqueNames)
                    }
                }
            }
        }

        // 3. Opt-in browser multi-profile suffix: "<title><sep1><name><sep2><profile>"
        if stripProfileSuffix {
            for name in uniqueNames {
                for sep1 in titleSeparators {
                    for sep2 in titleSeparators {
                        let marker = "\(sep1)\(name)\(sep2)"
                        if let range = trimmed.range(of: marker, options: .backwards) {
                            let rawProfile = String(trimmed[range.upperBound...])
                            let trimmedProfile = rawProfile.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmedProfile.isEmpty,
                               !titleSeparators.contains(where: { rawProfile.contains($0) }) {
                                let stripped = String(trimmed[..<range.lowerBound])
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                return validatedCleanedTitle(stripped, appNames: uniqueNames)
                            }
                        }
                    }
                }
            }
        }

        // 4. Leading app name prefix: "<name><sep><rest>"
        for name in uniqueNames {
            for separator in titleSeparators {
                let prefix = "\(name)\(separator)"
                if trimmed.hasPrefix(prefix) {
                    let stripped = String(trimmed.dropFirst(prefix.count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    return validatedCleanedTitle(stripped, appNames: uniqueNames)
                }
            }
        }

        return trimmed
    }

    private static func validatedCleanedTitle(_ stripped: String, appNames: [String]) -> String? {
        if stripped.isEmpty || appNames.contains(stripped) {
            return nil
        }
        return stripped
    }

    /// Matches `^[vV]?[0-9]+(\.[0-9]+){1,3}(-[A-Za-z0-9.]+)?$`.
    private static func isVersionString(_ raw: String) -> Bool {
        guard !raw.isEmpty else { return false }
        var slice = Substring(raw)
        if let first = slice.first, first == "v" || first == "V" {
            slice = slice.dropFirst()
        }
        guard !slice.isEmpty else { return false }

        let numericPart: Substring
        if let hyphenIndex = slice.firstIndex(of: "-") {
            numericPart = slice[..<hyphenIndex]
            let prerelease = slice[slice.index(after: hyphenIndex)...]
            guard !prerelease.isEmpty,
                  prerelease.unicodeScalars.allSatisfy({ scalar in
                      (scalar.value >= 0x30 && scalar.value <= 0x39) // 0-9
                          || (scalar.value >= 0x41 && scalar.value <= 0x5A) // A-Z
                          || (scalar.value >= 0x61 && scalar.value <= 0x7A) // a-z
                          || scalar.value == 0x2E // .
                  }) else {
                return false
            }
        } else {
            numericPart = slice
        }

        let components = numericPart.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...4).contains(components.count) else {
            return false
        }
        return components.allSatisfy { component in
            !component.isEmpty && component.allSatisfy { $0.isASCII && $0.isNumber }
        }
    }

    static func parseScriptURLAndTitle(_ rawOutput: String?) -> (url: String?, title: String?) {
        guard let rawOutput else {
            return (nil, nil)
        }
        let normalized = rawOutput
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let urlPart: String
        let titlePart: String?
        if let newlineIndex = normalized.firstIndex(of: "\n") {
            urlPart = String(normalized[..<newlineIndex])
            titlePart = String(normalized[normalized.index(after: newlineIndex)...])
        } else {
            urlPart = normalized
            titlePart = nil
        }

        let trimmedURL = urlPart.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = titlePart?.trimmingCharacters(in: .whitespacesAndNewlines)

        let url = (!trimmedURL.isEmpty && trimmedURL.caseInsensitiveCompare("missing value") != .orderedSame)
            ? trimmedURL
            : nil
        let title: String?
        if let trimmedTitle,
           !trimmedTitle.isEmpty,
           trimmedTitle.caseInsensitiveCompare("missing value") != .orderedSame {
            title = trimmedTitle
        } else {
            title = nil
        }
        return (url, title)
    }
}
