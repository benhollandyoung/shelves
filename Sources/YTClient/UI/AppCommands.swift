import SwiftUI

/// Notifications that menu commands send to views. Defined here so both sides agree on the names.
extension Notification.Name {
    /// Sent by ⌘F. The Desk listens and moves focus to its search field.
    static let focusSearch = Notification.Name("shelves.focusSearch")
}
