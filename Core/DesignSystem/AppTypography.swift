import SwiftUI

/// Semantic typography roles for the design system.
///
/// Every role uses a relative text style so Dynamic Type keeps working.
/// Numeric roles keep the rounded design already used by the app.
enum AppTypography {
    /// Large screen-level title, e.g. the dashboard greeting.
    static let screenTitle = Font.title2.bold()

    /// Title of a section inside a screen or card.
    static let sectionTitle = Font.title3.weight(.semibold)

    /// Primary title of a row or card.
    static let rowTitle = Font.headline

    /// Default reading text.
    static let body = Font.body

    /// Supporting text below a title.
    static let caption = Font.caption

    /// Medium numeric display, e.g. a ring percentage.
    static let metric = Font.system(.headline, design: .rounded).monospacedDigit()

    /// Large numeric display, e.g. a summary card count.
    static let metricLarge = Font.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()
}

extension View {
    /// Applies the user's in-app text-size preference without capping larger
    /// system Accessibility sizes.
    ///
    /// The in-app setting is a baseline for users who have not changed the
    /// system size. When the system is already in an Accessibility size, the
    /// system value wins instead of being silently clamped down.
    func appTextSize(_ size: AppTextSize) -> some View {
        modifier(AppTextSizeModifier(size: size))
    }
}

private struct AppTextSizeModifier: ViewModifier {
    let size: AppTextSize
    @Environment(\.dynamicTypeSize) private var systemSize

    func body(content: Content) -> some View {
        if systemSize.isAccessibilitySize {
            content
        } else {
            content.dynamicTypeSize(size.dynamicTypeSize)
        }
    }
}
