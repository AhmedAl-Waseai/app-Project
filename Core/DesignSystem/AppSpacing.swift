import SwiftUI

enum AppSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32

    static let cardCorner: CGFloat = AppRadius.card
    static let cardPadding: CGFloat = 16

    /// هوامش قياسية: 16pt للهواتف و24pt للـ Mac.
    static var screenPadding: CGFloat {
        #if os(macOS)
        24
        #else
        16
        #endif
    }
}
