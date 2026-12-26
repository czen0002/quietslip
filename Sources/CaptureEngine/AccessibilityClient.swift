import ApplicationServices
import Foundation

public struct BrowserAXPageInfo: Equatable, Sendable {
    public let url: String?
    public let title: String?

    public init(url: String?, title: String?) {
        self.url = url
        self.title = title
    }
}

public protocol AccessibilityClient: Sendable {
    func isTrusted() -> Bool
    func requestTrustPrompt() -> Bool
    func focusedSelectedText(pid: pid_t) -> String?
    func focusedWindowTitle(pid: pid_t) -> String?
    func focusedWindowDocumentPath(pid: pid_t) -> String?
    func firefoxAddressBarURL(pid: pid_t) -> String?
    func browserAXPageInfo(pid: pid_t) -> BrowserAXPageInfo
}

public extension AccessibilityClient {
    func browserAXPageInfo(pid: pid_t) -> BrowserAXPageInfo {
        let url = firefoxAddressBarURL(pid: pid)
            .flatMap { LiveAccessibilityClient.extractBrowserURL(from: $0) }
        return BrowserAXPageInfo(url: url, title: nil)
    }
}

public struct LiveAccessibilityClient: AccessibilityClient, Sendable {
    private static let browserMaxParentSteps = 40
    private static let browserMaxWalkDepth = 12
    private static let browserMaxVisitedNodes = 600

    public init() {}

    public func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public func requestTrustPrompt() -> Bool {
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        let options = [promptKey: kCFBooleanTrue as Any] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public func focusedSelectedText(pid: pid_t) -> String? {
        let appElement = AXUIElementCreateApplication(pid)
        guard let focusedElement = elementAttribute(kAXFocusedUIElementAttribute, on: appElement) else {
            return nil
        }
        return stringAttribute(kAXSelectedTextAttribute, on: focusedElement)
    }

    public func focusedWindowTitle(pid: pid_t) -> String? {
        let appElement = AXUIElementCreateApplication(pid)
        guard let window = elementAttribute(kAXFocusedWindowAttribute, on: appElement),
              let title = stringAttribute(kAXTitleAttribute, on: window) else {
            return nil
        }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func focusedWindowDocumentPath(pid: pid_t) -> String? {
        let appElement = AXUIElementCreateApplication(pid)
        var candidateWindows: [AXUIElement] = []

        if let focusedWindow = elementAttribute(kAXFocusedWindowAttribute, on: appElement) {
            candidateWindows.append(focusedWindow)
        }
        if let mainWindow = elementAttribute(kAXMainWindowAttribute, on: appElement),
           !candidateWindows.contains(where: { CFEqual($0, mainWindow) }) {
            candidateWindows.append(mainWindow)
        }

        for window in candidateWindows {
            if let rawDocument = urlAttribute(kAXDocumentAttribute, on: window),
               let decoded = Self.decodeDocumentPath(rawDocument),
               let validated = Self.validateDocumentPath(decoded) {
                return validated
            }
        }
        return nil
    }

    public func firefoxAddressBarURL(pid: pid_t) -> String? {
        browserAXPageInfo(pid: pid).url
    }

    public func browserAXPageInfo(pid: pid_t) -> BrowserAXPageInfo {
        let appElement = AXUIElementCreateApplication(pid)

        // Path 1 (Primary): Walk up from the focused AX element to the enclosing AXWebArea and read AXURL + AXTitle.
        if let webAreaPageInfo = webAreaPageInfoFromFocusedElement(appElement: appElement) {
            return webAreaPageInfo
        }

        // Path 2 (Fallback): Window BFS inspecting AXToolbar/address bar and top-level AXWebArea nodes
        // without descending into web page DOM subtrees.
        return pageInfoFromWindowBFS(appElement: appElement)
    }

    private func webAreaPageInfoFromFocusedElement(appElement: AXUIElement) -> BrowserAXPageInfo? {
        guard let focused = elementAttribute(kAXFocusedUIElementAttribute, on: appElement) else {
            return nil
        }

        return Self.walkOutermostWebArea(
            startingAt: focused,
            maxSteps: Self.browserMaxParentSteps,
            isSameNode: { CFEqual($0, $1) },
            role: { stringAttribute(kAXRoleAttribute, on: $0) },
            url: { urlAttribute(kAXURLAttribute, on: $0) },
            title: { nonEmptyStringAttribute(kAXTitleAttribute, on: $0) },
            parent: { elementAttribute(kAXParentAttribute, on: $0) }
        )
    }

    internal static func walkOutermostWebArea<Node>(
        startingAt start: Node,
        maxSteps: Int = browserMaxParentSteps,
        isSameNode: (Node, Node) -> Bool,
        role: (Node) -> String?,
        url: (Node) -> String?,
        title: (Node) -> String?,
        parent: (Node) -> Node?
    ) -> BrowserAXPageInfo? {
        guard maxSteps > 0 else { return nil }

        var current = start
        var seen: [Node] = []
        seen.reserveCapacity(maxSteps)
        var outermostWebArea: BrowserAXPageInfo?

        for _ in 0..<maxSteps {
            if seen.contains(where: { isSameNode($0, current) }) {
                break
            }
            seen.append(current)

            let currentRole = role(current)
            if currentRole == kAXWindowRole || currentRole == kAXApplicationRole {
                break
            }

            if currentRole == "AXWebArea",
               let rawURL = url(current),
               let validURL = extractHTTPURL(from: rawURL) {
                let trimmedTitle = title(current)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let normalizedTitle = (trimmedTitle?.isEmpty == false) ? trimmedTitle : nil
                outermostWebArea = BrowserAXPageInfo(url: validURL, title: normalizedTitle)
            }

            guard let nextParent = parent(current) else {
                break
            }
            current = nextParent
        }

        return outermostWebArea
    }

    private func pageInfoFromWindowBFS(appElement: AXUIElement) -> BrowserAXPageInfo {
        let rootElement = elementAttribute(kAXFocusedWindowAttribute, on: appElement)
            ?? elementAttribute(kAXMainWindowAttribute, on: appElement)
            ?? appElement

        typealias QueueNode = (element: AXUIElement, depth: Int, inToolbar: Bool, knownRole: String?)
        var priorityQueue: [QueueNode] = []
        var normalQueue: [QueueNode] = [(rootElement, 0, false, nil)]
        var deferredQueue: [QueueNode] = []
        var priorityCursor = 0
        var normalCursor = 0
        var deferredCursor = 0
        var visitedCount = 0

        while visitedCount < Self.browserMaxVisitedNodes {
            let node: QueueNode
            if priorityCursor < priorityQueue.count {
                node = priorityQueue[priorityCursor]
                priorityCursor += 1
            } else if normalCursor < normalQueue.count {
                node = normalQueue[normalCursor]
                normalCursor += 1
            } else if deferredCursor < deferredQueue.count {
                node = deferredQueue[deferredCursor]
                deferredCursor += 1
            } else {
                break
            }

            visitedCount += 1
            let role = node.knownRole ?? stringAttribute(kAXRoleAttribute, on: node.element)

            // Read AXURL and AXTitle directly on AXWebArea, while NEVER descending into its DOM children.
            if role == "AXWebArea" {
                if let rawURL = urlAttribute(kAXURLAttribute, on: node.element),
                   let url = Self.extractHTTPURL(from: rawURL) {
                    let title = nonEmptyStringAttribute(kAXTitleAttribute, on: node.element)
                    return BrowserAXPageInfo(url: url, title: title)
                }
                continue
            }

            if role == kAXTextFieldRole || role == kAXComboBoxRole {
                if let value = stringAttribute(kAXValueAttribute, on: node.element),
                   let url = Self.extractBrowserURL(from: value),
                   node.inToolbar || isBrowserURLBar(node.element) {
                    return BrowserAXPageInfo(url: url, title: nil)
                }
            }

            guard node.depth < Self.browserMaxWalkDepth else { continue }
            if let role, Self.browserLeafRoles.contains(role) { continue }

            let nextInToolbar = node.inToolbar || role == kAXToolbarRole
            let isInTabGroup = role == kAXTabGroupRole
            for child in children(of: node.element) {
                if isInTabGroup {
                    if deferredQueue.count < Self.browserMaxVisitedNodes {
                        deferredQueue.append((child, node.depth + 1, false, nil))
                    }
                } else if nextInToolbar {
                    // Defer AXTabGroup so many open tabs never starve the navigation toolbar or content area.
                    let childRole = stringAttribute(kAXRoleAttribute, on: child)
                    if childRole == kAXTabGroupRole {
                        if deferredQueue.count < Self.browserMaxVisitedNodes {
                            deferredQueue.append((child, node.depth + 1, false, childRole))
                        }
                    } else if priorityQueue.count < Self.browserMaxVisitedNodes {
                        priorityQueue.append((child, node.depth + 1, true, childRole))
                    }
                } else if node.depth <= 3 {
                    let childRole = stringAttribute(kAXRoleAttribute, on: child)
                    if childRole == kAXToolbarRole || childRole == "AXWebArea" {
                        if priorityQueue.count < Self.browserMaxVisitedNodes {
                            priorityQueue.append((child, node.depth + 1, childRole == kAXToolbarRole, childRole))
                        }
                    } else if childRole == kAXTabGroupRole {
                        if deferredQueue.count < Self.browserMaxVisitedNodes {
                            deferredQueue.append((child, node.depth + 1, false, childRole))
                        }
                    } else if normalQueue.count < Self.browserMaxVisitedNodes {
                        normalQueue.append((child, node.depth + 1, false, childRole))
                    }
                } else if normalQueue.count < Self.browserMaxVisitedNodes {
                    normalQueue.append((child, node.depth + 1, false, nil))
                }
            }
        }

        return BrowserAXPageInfo(url: nil, title: nil)
    }

    private static let browserLeafRoles: Set<String> = [
        kAXStaticTextRole,
        kAXImageRole,
        kAXButtonRole,
        kAXRadioButtonRole,
        kAXCheckBoxRole,
        kAXMenuItemRole
    ]

    private static let browserURLBarKeywords: [String] = [
        "address and search",
        "address bar",
        "location",
        "omnibox",
        "地址",
        "網址"
    ]

    private func isBrowserURLBar(_ element: AXUIElement) -> Bool {
        if let domID = stringAttribute("AXDOMIdentifier", on: element)?.lowercased(),
           domID.contains("urlbar") {
            return true
        }
        if let identifier = stringAttribute(kAXIdentifierAttribute, on: element)?.lowercased(),
           identifier.contains("urlbar") || identifier == "web_browser_address_and_search_field" {
            return true
        }

        let descriptiveAttributes = [
            kAXDescriptionAttribute,
            kAXTitleAttribute,
            kAXPlaceholderValueAttribute
        ]
        for attribute in descriptiveAttributes {
            if let value = stringAttribute(attribute, on: element)?.lowercased(),
               Self.browserURLBarKeywords.contains(where: { value.contains($0) }) {
                return true
            }
        }
        return false
    }

    internal static func validateDocumentPath(_ path: String) -> String? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return nil
        }
        return trimmed
    }

    internal static func decodeDocumentPath(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("/") {
            return trimmed
        }

        if let url = URL(string: trimmed), url.isFileURL {
            let path = url.path(percentEncoded: false)
            return path.isEmpty ? nil : path
        }

        if trimmed.lowercased().hasPrefix("file://") {
            var remainder = String(trimmed.dropFirst("file://".count))
            if remainder.lowercased().hasPrefix("localhost/") {
                remainder = String(remainder.dropFirst("localhost".count))
            }
            let decoded = remainder.removingPercentEncoding ?? remainder
            return decoded.hasPrefix("/") ? decoded : nil
        }

        return nil
    }

    internal static func extractHTTPURL(from rawValue: String) -> String? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowered = trimmed.lowercased()
        guard lowered.hasPrefix("http://") || lowered.hasPrefix("https://") else {
            return nil
        }
        guard let components = URLComponents(string: trimmed),
              let host = components.host, !host.isEmpty else {
            return nil
        }
        return trimmed
    }

    internal static func extractBrowserURL(from rawValue: String) -> String? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let direct = extractHTTPURL(from: trimmed) {
            return direct
        }

        if trimmed.unicodeScalars.contains(where: {
            CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0)
        }) {
            return nil
        }

        if trimmed.contains("://") {
            return nil
        }

        let lowered = trimmed.lowercased()
        let forbiddenPrefixes = [
            "about:",
            "moz-extension:",
            "file:",
            "javascript:",
            "data:",
            "blob:",
            "view-source:",
            "chrome:",
            "resource:",
            "mailto:",
            "tel:"
        ]
        if forbiddenPrefixes.contains(where: { lowered.hasPrefix($0) }) {
            return nil
        }

        let authorityEnd = trimmed.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) ?? trimmed.endIndex
        let authority = String(trimmed[..<authorityEnd])
        guard !authority.isEmpty, !authority.contains("@") else {
            return nil
        }

        let hostPart: String
        if let colonIndex = authority.firstIndex(of: ":") {
            guard authority.lastIndex(of: ":") == colonIndex else { return nil }
            hostPart = String(authority[..<colonIndex])
            let rawPort = String(authority[authority.index(after: colonIndex)...])
            guard !rawPort.isEmpty,
                  rawPort.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let portNumber = Int(rawPort),
                  (1...65535).contains(portNumber) else {
                return nil
            }
        } else {
            hostPart = authority
        }

        let lowerHost = hostPart.lowercased()
        guard isValidBrowserHost(lowerHost) else {
            return nil
        }

        let scheme = (lowerHost == "localhost" || lowerHost == "127.0.0.1") ? "http://" : "https://"
        let candidate = scheme + trimmed
        guard let components = URLComponents(string: candidate),
              let parsedHost = components.host, !parsedHost.isEmpty else {
            return nil
        }
        return candidate
    }

    private static func isValidBrowserHost(_ lowerHost: String) -> Bool {
        guard !lowerHost.isEmpty else { return false }
        if lowerHost == "localhost" {
            return true
        }

        guard lowerHost.contains("."),
              !lowerHost.hasPrefix("."),
              !lowerHost.hasSuffix("."),
              !lowerHost.contains("..") else {
            return false
        }

        let labels = lowerHost.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return false }

        if labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy({ $0.isASCII && $0.isNumber }) }) {
            guard labels.count == 4 else { return false }
            return labels.allSatisfy { label in
                guard let octet = Int(label), (0...255).contains(octet) else {
                    return false
                }
                return true
            }
        }

        for label in labels {
            guard !label.isEmpty,
                  label.count <= 63,
                  !label.hasPrefix("-"),
                  !label.hasSuffix("-") else {
                return false
            }
            let validChars = label.unicodeScalars.allSatisfy { scalar in
                if scalar.isASCII {
                    return (scalar.value >= 0x30 && scalar.value <= 0x39)
                        || (scalar.value >= 0x61 && scalar.value <= 0x7A)
                        || scalar.value == 0x2D
                }
                return CharacterSet.alphanumerics.contains(scalar)
            }
            guard validChars else { return false }
        }

        guard let tld = labels.last,
              tld.count >= 2,
              !tld.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return false
        }

        return true
    }

    private func elementAttribute(_ attribute: String, on element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard status == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    private func stringAttribute(_ attribute: String, on element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard status == .success else { return nil }
        return value as? String
    }

    private func nonEmptyStringAttribute(_ attribute: String, on element: AXUIElement) -> String? {
        guard let raw = stringAttribute(attribute, on: element) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func urlAttribute(_ attribute: String, on element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard status == .success, let value else { return nil }
        if let url = value as? URL {
            return url.absoluteString
        }
        if let raw = value as? String {
            return raw
        }
        return nil
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard status == .success, let rawChildren = value as? [AnyObject] else {
            return []
        }

        let axTypeID = AXUIElementGetTypeID()
        return rawChildren.compactMap { item in
            let cfItem = item as CFTypeRef
            guard CFGetTypeID(cfItem) == axTypeID else { return nil }
            return unsafeBitCast(cfItem, to: AXUIElement.self)
        }
    }
}
