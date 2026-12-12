import SwiftUI

/// زر أساسي: يستخدم زجاج النظام البارز (`.glassProminent`) في Frost وAurora،
/// ويحتفظ بتدرّج Classic في الثيم الكلاسيكي.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let isGlassTheme = theme.visualTheme != .classic && !reduceTransparency

        configuration.label
            .font(AppTypography.rowTitle)
            .foregroundStyle(.white)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .frame(minHeight: minimumHeight)
            .background {
                if !isGlassTheme {
                    LinearGradient(
                        colors: [AppColors.accent, AppColors.accent.opacity(0.82)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .opacity(isEnabled ? 1 : 0.45)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
                }
            }
            .modifier(ButtonGlassModifier(
                active: isGlassTheme,
                tint: AppColors.accent.opacity(isEnabled ? 0.85 : 0.35),
                shape: Capsule()
            ))
            .shadow(color: isGlassTheme ? .clear : AppColors.accent.opacity(isEnabled ? 0.22 : 0), radius: 6, x: 0, y: 3)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }

    private var minimumHeight: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }
}

/// زر ثانوي: يستخدم زجاج النظام (`.glass`) في Frost وAurora،
/// ويحتفظ بالخلفية الهادئة في Classic.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let isGlassTheme = theme.visualTheme != .classic && !reduceTransparency

        configuration.label
            .font(AppTypography.rowTitle)
            .foregroundStyle(isGlassTheme ? .primary : AppColors.accent)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .frame(minHeight: minimumHeight)
            .background {
                if !isGlassTheme {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .fill(AppColors.accent.opacity(isEnabled ? 0.11 : 0.05))
                }
            }
            .modifier(ButtonGlassModifier(active: isGlassTheme, tint: nil, shape: Capsule()))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }

    private var minimumHeight: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }
}

/// زر حذف واضح.
struct DestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let isGlassTheme = theme.visualTheme != .classic && !reduceTransparency

        configuration.label
            .font(AppTypography.rowTitle)
            .foregroundStyle(.white)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .frame(minHeight: minimumHeight)
            .background {
                if !isGlassTheme {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .fill(AppColors.danger.opacity(isEnabled ? 1 : 0.45))
                }
            }
            .modifier(ButtonGlassModifier(
                active: isGlassTheme,
                tint: AppColors.danger.opacity(isEnabled ? 0.85 : 0.35),
                shape: Capsule()
            ))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72),
                value: configuration.isPressed
            )
    }

    private var minimumHeight: CGFloat {
        #if os(iOS)
        44
        #else
        32
        #endif
    }
}

private struct ButtonGlassModifier<S: InsettableShape>: ViewModifier {
    let active: Bool
    let tint: Color?
    let shape: S

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            if #available(iOS 26.0, macOS 26.0, *) {
                if let tint {
                    content.glassEffect(.regular.tint(tint).interactive(), in: shape)
                } else {
                    content.glassEffect(.regular.interactive(), in: shape)
                }
            } else {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .background { if let tint { shape.fill(tint.opacity(0.65)) } }
            }
        } else {
            content
        }
    }
}

extension View {
    /// يطبّق `.buttonStyle(.glassProminent)` في Frost/Aurora مع بديل `< 26.0` وClassic.
    @ViewBuilder
    func appPrimaryButtonStyle(tint: Color = AppColors.accent) -> some View {
        modifier(AppSystemPrimaryButtonModifier(tint: tint))
    }

    /// يطبّق `.buttonStyle(.glass)` في Frost/Aurora مع بديل `< 26.0` وClassic.
    @ViewBuilder
    func appSecondaryButtonStyle() -> some View {
        modifier(AppSystemSecondaryButtonModifier())
    }
}

private struct AppSystemPrimaryButtonModifier: ViewModifier {
    let tint: Color
    @Environment(AppTheme.self) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme.visualTheme == .classic {
            content.buttonStyle(PrimaryButtonStyle())
        } else if #available(iOS 26.0, macOS 26.0, *) {
            content
                .buttonStyle(.glassProminent)
                .tint(tint)
        } else {
            content
                .buttonStyle(.borderedProminent)
                .tint(tint)
        }
    }
}

private struct AppSystemSecondaryButtonModifier: ViewModifier {
    @Environment(AppTheme.self) private var theme

    @ViewBuilder
    func body(content: Content) -> some View {
        if theme.visualTheme == .classic {
            content.buttonStyle(SecondaryButtonStyle())
        } else if #available(iOS 26.0, macOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

/// زر إضافة عائم بتدرج الصنوبر واليشم في Classic، وزجاج النظام التفاعلي في Frost وAurora.
struct FloatingAddButton: View {
    var accessibilityLabel: String = "إضافة"
    var tint: Color = AppColors.accent
    let action: () -> Void

    @Environment(AppTheme.self) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background {
                    if theme.visualTheme == .classic {
                        Circle().fill(
                            LinearGradient(
                                colors: [tint, tint.opacity(0.82)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
                .modifier(ButtonGlassModifier(
                    active: theme.visualTheme != .classic,
                    tint: tint.opacity(0.86),
                    shape: Circle()
                ))
                .overlay {
                    if theme.visualTheme == .classic {
                        Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                    }
                }
                .shadow(color: theme.visualTheme == .classic ? tint.opacity(0.30) : .clear, radius: 12, x: 0, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
