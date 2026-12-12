import SwiftUI

/// Corner radii used across the app. Crisp, restrained geometry for high-craft
/// productivity surfaces.
enum AppRadius {
    /// Rounded square behind a symbol, e.g. summary card icon tiles.
    static let iconTile: CGFloat = 9

    /// One day cell in the activity/heatmap grids.
    static let activityCell: CGFloat = 4

    /// Standard content cards and grouped containers.
    static let card: CGFloat = 14

    /// Hero summary containers.
    static let hero: CGFloat = 18

    /// Small controls and chips that are not capsules.
    static let control: CGFloat = 10

    /// Medium containers such as priority rows and compact chips.
    static let medium: CGFloat = 12
}

/// Named shadow measurements. Kept subtle so hierarchy comes from surface
/// contrast and 1pt hairlines rather than heavy drop shadows.
enum AppElevation {
    static let cardRadius: CGFloat = 4
    static let cardY: CGFloat = 1

    static let heroRadius: CGFloat = 10
    static let heroY: CGFloat = 4

    static let floatingRadius: CGFloat = 12
    static let floatingY: CGFloat = 4
    static let floatingOpacity: Double = 0.14
}
