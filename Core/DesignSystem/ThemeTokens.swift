import SwiftUI

/// الرموز البصرية الموحدة لكل ثيم (Classic / Frost / Aurora) في الوضعين الفاتح والداكن،
/// مع احترام تفضيل تقليل الشفافية (Reduce Transparency).
struct ThemeTokens: Sendable {
    // Canvas
    let canvasTop: Color
    let canvasMid: Color
    let canvasBottom: Color
    let ambientPrimary: Color
    let ambientSecondary: Color

    // Surfaces
    let cardFill: Color
    let cardTopTint: Color
    let cardBottomTint: Color
    let elevatedFill: Color
    let fieldFill: Color
    let fieldInnerShadow: Color
    let usesMaterialOnCards: Bool

    // Strokes & Dividers
    let cardTopHighlight: Color
    let cardStroke: Color
    let divider: Color

    // Shadows (Frost uses dual light + dark shadows; Aurora uses soft depth)
    let lightShadowColor: Color
    let lightShadowRadius: CGFloat
    let lightShadowOffset: CGSize
    let darkShadowColor: Color
    let darkShadowRadius: CGFloat
    let darkShadowOffset: CGSize

    // Typography
    let primaryText: Color
    let secondaryText: Color

    // Geometry
    let cardRadius: CGFloat
    let heroRadius: CGFloat
    let controlRadius: CGFloat
    let fieldRadius: CGFloat
    let pillRadius: CGFloat

    static func resolve(
        for visualTheme: AppVisualTheme,
        colorScheme: ColorScheme,
        reduceTransparency: Bool = false,
        colorIdentity: AppColorIdentity = .emeraldTeal
    ) -> ThemeTokens {
        switch visualTheme {
        case .classic:
            return classic(colorScheme: colorScheme, reduceTransparency: reduceTransparency, identity: colorIdentity)
        case .frost:
            return frost(colorScheme: colorScheme, reduceTransparency: reduceTransparency)
        case .aurora:
            return aurora(colorScheme: colorScheme, reduceTransparency: reduceTransparency)
        }
    }

    // MARK: - Classic (Preserves current Oasis Mist / AppColorIdentity)

    private static func classic(
        colorScheme: ColorScheme,
        reduceTransparency: Bool,
        identity: AppColorIdentity
    ) -> ThemeTokens {
        let isDark = colorScheme == .dark
        return ThemeTokens(
            canvasTop: isDark ? identity.darkBackgroundTop : identity.lightBackgroundTop,
            canvasMid: isDark ? identity.darkBackgroundMid : identity.lightBackgroundMid,
            canvasBottom: isDark ? identity.darkBackgroundBottom : identity.lightBackgroundBottom,
            ambientPrimary: identity.accent.opacity(isDark ? 0.22 : 0.11),
            ambientSecondary: (isDark ? identity.secondaryAccent : identity.lightSecondaryAccent).opacity(isDark ? 0.06 : 0.05),
            cardFill: reduceTransparency
                ? (isDark ? Color(red: 0.10, green: 0.12, blue: 0.16) : Color.white)
                : (isDark ? identity.darkCardSurface : identity.lightCardSurface),
            cardTopTint: .clear,
            cardBottomTint: .clear,
            elevatedFill: isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.92),
            fieldFill: isDark ? Color.white.opacity(0.065) : identity.accent.opacity(0.068),
            fieldInnerShadow: .clear,
            usesMaterialOnCards: !reduceTransparency,
            cardTopHighlight: isDark ? identity.accent.opacity(0.34) : Color.white.opacity(0.95),
            cardStroke: isDark ? identity.accent.opacity(0.20) : identity.accent.opacity(0.18),
            divider: isDark ? Color.white.opacity(0.085) : identity.accent.opacity(0.12),
            lightShadowColor: .clear,
            lightShadowRadius: 0,
            lightShadowOffset: .zero,
            darkShadowColor: identity.accent.opacity(isDark ? 0.10 : 0.09),
            darkShadowRadius: isDark ? AppElevation.cardRadius : 10,
            darkShadowOffset: CGSize(width: 0, height: isDark ? AppElevation.cardY : 4),
            primaryText: .primary,
            secondaryText: .secondary,
            cardRadius: AppRadius.card,
            heroRadius: AppRadius.hero,
            controlRadius: AppRadius.control,
            fieldRadius: AppRadius.control,
            pillRadius: 999
        )
    }

    // MARK: - Frost (REF-1: Cool grey-blue, translucent white gradient, 1pt top highlight, dual soft shadows)

    private static func frost(
        colorScheme: ColorScheme,
        reduceTransparency: Bool
    ) -> ThemeTokens {
        let isDark = colorScheme == .dark
        if isDark {
            return ThemeTokens(
                canvasTop: Color(red: 0.063, green: 0.086, blue: 0.125),    // #101620
                canvasMid: Color(red: 0.082, green: 0.114, blue: 0.165),    // #151D2A
                canvasBottom: Color(red: 0.047, green: 0.067, blue: 0.102), // #0C111A
                ambientPrimary: Color(red: 0.220, green: 0.310, blue: 0.460).opacity(0.36),
                ambientSecondary: Color(red: 0.420, green: 0.560, blue: 0.780).opacity(0.14),
                cardFill: reduceTransparency
                    ? Color(red: 0.122, green: 0.153, blue: 0.208)
                    : Color(red: 0.145, green: 0.184, blue: 0.251).opacity(0.66),
                cardTopTint: Color.white.opacity(reduceTransparency ? 0.06 : 0.11),
                cardBottomTint: Color.black.opacity(reduceTransparency ? 0.06 : 0.12),
                elevatedFill: Color(red: 0.165, green: 0.212, blue: 0.286).opacity(reduceTransparency ? 1.0 : 0.80),
                fieldFill: Color(red: 0.067, green: 0.090, blue: 0.133).opacity(0.75),
                fieldInnerShadow: Color.black.opacity(0.45),
                usesMaterialOnCards: !reduceTransparency,
                cardTopHighlight: Color.white.opacity(0.32),
                cardStroke: Color.white.opacity(0.12),
                divider: Color.white.opacity(0.10),
                lightShadowColor: Color.white.opacity(0.06),
                lightShadowRadius: 8,
                lightShadowOffset: CGSize(width: -2, height: -2),
                darkShadowColor: Color.black.opacity(0.38),
                darkShadowRadius: 14,
                darkShadowOffset: CGSize(width: 4, height: 6),
                primaryText: .white,
                secondaryText: Color(red: 0.710, green: 0.765, blue: 0.843),
                cardRadius: 28,
                heroRadius: 30,
                controlRadius: 18,
                fieldRadius: 22,
                pillRadius: 999
            )
        } else {
            return ThemeTokens(
                canvasTop: Color(red: 0.855, green: 0.894, blue: 0.937),    // #DAE4EF
                canvasMid: Color(red: 0.898, green: 0.929, blue: 0.961),    // #E5EDF5
                canvasBottom: Color(red: 0.835, green: 0.878, blue: 0.929), // #D5E0ED
                ambientPrimary: Color.white.opacity(0.88),
                ambientSecondary: Color(red: 0.725, green: 0.820, blue: 0.925).opacity(0.38),
                cardFill: reduceTransparency
                    ? Color(red: 0.965, green: 0.976, blue: 0.992)
                    : Color.white.opacity(0.72),
                cardTopTint: Color.white.opacity(reduceTransparency ? 0.35 : 0.88),
                cardBottomTint: Color(red: 0.910, green: 0.937, blue: 0.969).opacity(reduceTransparency ? 0.25 : 0.52),
                elevatedFill: Color.white.opacity(reduceTransparency ? 1.0 : 0.86),
                fieldFill: Color(red: 0.835, green: 0.875, blue: 0.922).opacity(0.55),
                fieldInnerShadow: Color(red: 0.420, green: 0.500, blue: 0.620).opacity(0.20),
                usesMaterialOnCards: !reduceTransparency,
                cardTopHighlight: Color.white.opacity(0.98),
                cardStroke: Color(red: 0.765, green: 0.824, blue: 0.894).opacity(0.55),
                divider: Color(red: 0.450, green: 0.530, blue: 0.640).opacity(0.16),
                lightShadowColor: Color.white.opacity(0.82),
                lightShadowRadius: 8,
                lightShadowOffset: CGSize(width: -3, height: -3),
                darkShadowColor: Color(red: 0.160, green: 0.230, blue: 0.340).opacity(0.10),
                darkShadowRadius: 14,
                darkShadowOffset: CGSize(width: 4, height: 6),
                primaryText: Color(red: 0.075, green: 0.094, blue: 0.133),  // High-contrast ink
                secondaryText: Color(red: 0.325, green: 0.376, blue: 0.451),
                cardRadius: 28,
                heroRadius: 30,
                controlRadius: 18,
                fieldRadius: 22,
                pillRadius: 999
            )
        }
    }

    // MARK: - Aurora (REF-2: Steel-blue + blurred indigo/pink/white ribbons, strong-blur glass panels)

    private static func aurora(
        colorScheme: ColorScheme,
        reduceTransparency: Bool
    ) -> ThemeTokens {
        let isDark = colorScheme == .dark
        if isDark {
            return ThemeTokens(
                canvasTop: Color(red: 0.063, green: 0.129, blue: 0.243),    // #10213E steel blue
                canvasMid: Color(red: 0.098, green: 0.188, blue: 0.345),    // #193058
                canvasBottom: Color(red: 0.055, green: 0.102, blue: 0.196), // #0E1A32
                ambientPrimary: Color(red: 0.388, green: 0.400, blue: 0.945).opacity(0.52),   // Indigo ribbon
                ambientSecondary: Color(red: 0.925, green: 0.282, blue: 0.600).opacity(0.42), // Pink ribbon
                cardFill: reduceTransparency
                    ? Color(red: 0.094, green: 0.141, blue: 0.247)
                    : Color(red: 0.086, green: 0.133, blue: 0.239).opacity(0.56),
                cardTopTint: Color.white.opacity(reduceTransparency ? 0.04 : 0.10),
                cardBottomTint: Color(red: 0.040, green: 0.070, blue: 0.150).opacity(reduceTransparency ? 0.08 : 0.24),
                elevatedFill: Color(red: 0.122, green: 0.180, blue: 0.310).opacity(reduceTransparency ? 1.0 : 0.72),
                fieldFill: Color.white.opacity(reduceTransparency ? 0.12 : 0.10),
                fieldInnerShadow: Color.black.opacity(0.28),
                usesMaterialOnCards: !reduceTransparency,
                cardTopHighlight: Color.white.opacity(0.36),
                cardStroke: Color.white.opacity(0.22),
                divider: Color.white.opacity(0.14),
                lightShadowColor: Color.white.opacity(0.05),
                lightShadowRadius: 6,
                lightShadowOffset: CGSize(width: 0, height: -1),
                darkShadowColor: Color.black.opacity(0.36),
                darkShadowRadius: 18,
                darkShadowOffset: CGSize(width: 0, height: 8),
                primaryText: .white,
                secondaryText: Color(red: 0.780, green: 0.835, blue: 0.935),
                cardRadius: 24,
                heroRadius: 28,
                controlRadius: 16,
                fieldRadius: 20,
                pillRadius: 999
            )
        } else {
            return ThemeTokens(
                canvasTop: Color(red: 0.620, green: 0.753, blue: 0.882),    // #9EC0E1 steel blue
                canvasMid: Color(red: 0.722, green: 0.824, blue: 0.918),    // #B8D2EA
                canvasBottom: Color(red: 0.796, green: 0.867, blue: 0.941), // #CBDDF0
                ambientPrimary: Color(red: 0.388, green: 0.400, blue: 0.945).opacity(0.34),
                ambientSecondary: Color(red: 0.925, green: 0.282, blue: 0.600).opacity(0.28),
                cardFill: reduceTransparency
                    ? Color(red: 0.945, green: 0.965, blue: 0.992)
                    : Color.white.opacity(0.56),
                cardTopTint: Color.white.opacity(reduceTransparency ? 0.30 : 0.68),
                cardBottomTint: Color.white.opacity(reduceTransparency ? 0.15 : 0.38),
                elevatedFill: Color.white.opacity(reduceTransparency ? 1.0 : 0.76),
                fieldFill: Color.white.opacity(reduceTransparency ? 0.85 : 0.48),
                fieldInnerShadow: Color(red: 0.180, green: 0.260, blue: 0.420).opacity(0.14),
                usesMaterialOnCards: !reduceTransparency,
                cardTopHighlight: Color.white.opacity(0.88),
                cardStroke: Color.white.opacity(0.55),
                divider: Color(red: 0.180, green: 0.250, blue: 0.400).opacity(0.14),
                lightShadowColor: Color.white.opacity(0.55),
                lightShadowRadius: 8,
                lightShadowOffset: CGSize(width: -2, height: -2),
                darkShadowColor: Color(red: 0.082, green: 0.141, blue: 0.282).opacity(0.13),
                darkShadowRadius: 16,
                darkShadowOffset: CGSize(width: 0, height: 6),
                primaryText: Color(red: 0.067, green: 0.098, blue: 0.180),  // Dark ink on light glass panels
                secondaryText: Color(red: 0.235, green: 0.294, blue: 0.412),
                cardRadius: 24,
                heroRadius: 28,
                controlRadius: 16,
                fieldRadius: 20,
                pillRadius: 999
            )
        }
    }
}
