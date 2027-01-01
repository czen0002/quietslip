import AppLocalization
import Foundation
import SwiftUI

private struct AppLanguageEnvironmentKey: EnvironmentKey {
    static var defaultValue: ResolvedLanguage {
        AppLocalization.activeLanguage
    }
}

extension EnvironmentValues {
    public var appLanguage: ResolvedLanguage {
        get { self[AppLanguageEnvironmentKey.self] }
        set { self[AppLanguageEnvironmentKey.self] = newValue }
    }
}

extension Notification.Name {
    public static let quietslipFlushPendingEdits = Notification.Name("quietslip.flushPendingEdits")
    public static let quietslipToggleSidebar = Notification.Name("quietslip.toggleSidebar")
    public static let quietslipToggleBoardMode = Notification.Name("quietslip.toggleBoardMode")
    public static let quietslipFocusSearch = Notification.Name("quietslip.focusSearch")
}
