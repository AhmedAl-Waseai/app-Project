import SwiftUI

/// نمط السطح الموحّد: يتبدّل تلقائياً بين Classic وFrost (REF-1) وAurora (REF-2)
/// مع احترام الوضعين الفاتح والداكن وتقليل الشفافية.
struct CardStyle: ViewModifier {
    var padding: CGFloat = AppSpacing.md
    var cornerRadius: CGFloat? = nil
    var glowTint: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    func body(content: Content) -> some View {
        let tokens = ThemeTokens.resolve(
            for: theme.visualTheme,
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            colorIdentity: theme.colorIdentity
        )
        let resolvedRadius = resolveCornerRadius(tokens: tokens)
        let shape = RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)

        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(ThemeCardSurface(shape: shape, tokens: tokens, visualTheme: theme.visualTheme, glowTint: glowTint))
    }

    private func resolveCornerRadius(tokens: ThemeTokens) -> CGFloat {
        guard let cornerRadius else { return tokens.cardRadius }
        if theme.visualTheme == .classic { return cornerRadius }
        if cornerRadius <= 12 { return tokens.controlRadius }
        if cornerRadius <= 16 { return tokens.cardRadius }
        return max(cornerRadius, tokens.cardRadius)
    }
}

/// حاوية مجمّعة نظيفة للقوائم المترابطة، متكيفة مع الثيم النشط.
struct GroupedContainerStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    func body(content: Content) -> some View {
        let tokens = ThemeTokens.resolve(
            for: theme.visualTheme,
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            colorIdentity: theme.colorIdentity
        )
        let shape = RoundedRectangle(cornerRadius: tokens.cardRadius, style: .continuous)
        content
            .modifier(ThemeCardSurface(shape: shape, tokens: tokens, visualTheme: theme.visualTheme, glowTint: nil))
    }
}

/// سطح موحّد لعناصر التحكم والأزرار العائمة والشرائح (pills / round controls).
struct ControlSurfaceStyle<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive: Bool = false
    var preferSystemGlass: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        let tokens = ThemeTokens.resolve(
            for: theme.visualTheme,
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            colorIdentity: theme.colorIdentity
        )

        if preferSystemGlass, !reduceTransparency, theme.visualTheme != .classic {
            if #available(iOS 26.0, macOS 26.0, *) {
                if let tint {
                    content.glassEffect(
                        interactive ? .regular.tint(tint.opacity(0.28)).interactive() : .regular.tint(tint.opacity(0.28)),
                        in: shape
                    )
                } else {
                    content.glassEffect(
                        interactive ? .regular.interactive() : .regular,
                        in: shape
                    )
                }
            } else {
                fallbackSurface(content: content, tokens: tokens)
            }
        } else {
            fallbackSurface(content: content, tokens: tokens)
        }
    }

    @ViewBuilder
    private func fallbackSurface(content: Content, tokens: ThemeTokens) -> some View {
        content
            .background {
                ZStack {
                    if tokens.usesMaterialOnCards {
                        shape.fill(.ultraThinMaterial)
                    }
                    shape.fill(tint?.opacity(0.14) ?? tokens.elevatedFill)
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [tokens.cardTopHighlight, tokens.cardStroke],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
            }
            .shadow(color: tokens.lightShadowColor, radius: tokens.lightShadowRadius, x: tokens.lightShadowOffset.width, y: tokens.lightShadowOffset.height)
            .shadow(color: tokens.darkShadowColor, radius: tokens.darkShadowRadius, x: tokens.darkShadowOffset.width, y: tokens.darkShadowOffset.height)
    }
}

/// سطح حقول الإدخال: في Frost كبسولة غائرة بظل داخلي خفيف، وفي Aurora/Classic سطح هادئ.
struct FieldSurfaceStyle: ViewModifier {
    var cornerRadius: CGFloat? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    func body(content: Content) -> some View {
        let tokens = ThemeTokens.resolve(
            for: theme.visualTheme,
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            colorIdentity: theme.colorIdentity
        )
        let radius = cornerRadius ?? tokens.fieldRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content
            .background(tokens.fieldFill, in: shape)
            .overlay {
                if theme.visualTheme == .frost {
                    shape
                        .strokeBorder(tokens.fieldInnerShadow, lineWidth: 1.2)
                        .mask(
                            LinearGradient(
                                colors: [.black, .clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                }
            }
            .overlay {
                shape.strokeBorder(tokens.cardStroke.opacity(0.65), lineWidth: 0.75)
            }
    }
}

private struct ThemeCardSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let tokens: ThemeTokens
    let visualTheme: AppVisualTheme
    let glowTint: Color?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppTheme.self) private var theme

    func body(content: Content) -> some View {
        let strokeAccent = glowTint ?? theme.colorIdentity.accent

        content
            .background {
                ZStack {
                    if visualTheme == .classic && tokens.usesMaterialOnCards {
                        shape.fill(.ultraThinMaterial)
                    }
                    shape.fill(tokens.cardFill)
                    if visualTheme != .classic {
                        shape.fill(
                            LinearGradient(
                                colors: [tokens.cardTopTint, tokens.cardBottomTint],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                }
            }
            .overlay {
                if visualTheme == .classic {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [strokeAccent.opacity(0.34), Color.white.opacity(0.10), strokeAccent.opacity(0.14)]
                                : [Color.white.opacity(0.95), strokeAccent.opacity(0.22), strokeAccent.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                } else {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [tokens.cardTopHighlight, tokens.cardStroke, tokens.cardStroke.opacity(0.45)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                }
            }
            .shadow(
                color: visualTheme == .classic
                    ? strokeAccent.opacity(colorScheme == .dark ? 0.10 : 0.09)
                    : tokens.darkShadowColor.opacity(0.45),
                radius: visualTheme == .classic ? tokens.darkShadowRadius : 7,
                x: 0,
                y: visualTheme == .classic ? tokens.darkShadowOffset.height : 3
            )
    }
}

extension View {
    func appCard(padding: CGFloat = AppSpacing.md, cornerRadius: CGFloat = AppRadius.card, glowTint: Color? = nil) -> some View {
        modifier(CardStyle(padding: padding, cornerRadius: cornerRadius, glowTint: glowTint))
    }

    func appGroupedContainer() -> some View {
        modifier(GroupedContainerStyle())
    }

    func appControlSurface<S: InsettableShape>(
        shape: S = Capsule(),
        tint: Color? = nil,
        interactive: Bool = false,
        preferSystemGlass: Bool = true
    ) -> some View {
        modifier(ControlSurfaceStyle(shape: shape, tint: tint, interactive: interactive, preferSystemGlass: preferSystemGlass))
    }

    func appFieldSurface(cornerRadius: CGFloat? = nil) -> some View {
        modifier(FieldSurfaceStyle(cornerRadius: cornerRadius))
    }
}

struct CardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.8),
                value: configuration.isPressed
            )
    }
}
