import SwiftUI

/// زر إنجاز موحّد للعادات والمهام.
///
/// في Classic يحتفظ بالحلقة المرسومة، وفي Frost وAurora يستخدم زجاج النظام التفاعلي
/// مع الحفاظ على مساحة لمس لا تقل عن 44×44 نقطة.
struct CompletionButton: View {
    let isDone: Bool
    var tint: Color = AppColors.accent
    /// القطر المرئي للحلقة؛ الإطار القابل للمس يبقى 44×44.
    var size: CGFloat = 28
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(AppTheme.self) private var theme

    private var usesGlass: Bool {
        theme.visualTheme != .classic && !reduceTransparency
    }

    private var ringFill: AnyShapeStyle {
        if isDone {
            AnyShapeStyle(
                LinearGradient(
                    colors: [tint.opacity(0.92), tint],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        } else {
            AnyShapeStyle(
                colorScheme == .dark
                    ? Color.white.opacity(0.055)
                    : Color.black.opacity(0.035)
            )
        }
    }

    private var ringStroke: AnyShapeStyle {
        if isDone {
            AnyShapeStyle(Color.white.opacity(0.34))
        } else {
            AnyShapeStyle(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [tint.opacity(0.65), tint.opacity(0.28)]
                        : [tint.opacity(0.88), tint.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if usesGlass, #available(iOS 26.0, macOS 26.0, *) {
                    Circle()
                        .fill(isDone ? tint.opacity(0.18) : Color.clear)
                        .glassEffect(
                            isDone
                                ? .regular.tint(tint.opacity(0.85)).interactive()
                                : .regular.interactive(),
                            in: Circle()
                        )

                    if !isDone {
                        Circle()
                            .strokeBorder(tint.opacity(colorScheme == .dark ? 0.55 : 0.70), lineWidth: 1.5)
                    }
                } else {
                    Circle()
                        .fill(ringFill)

                    Circle()
                        .strokeBorder(ringStroke, lineWidth: isDone ? 1 : (colorScheme == .dark ? 1.5 : 1.8))

                    Circle()
                        .strokeBorder(Color.white.opacity(isDone ? 0.22 : 0.0), lineWidth: 1)
                        .padding(2)
                }

                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.46, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .scaleEffect(isDone ? 1 : 0.35)
                    .opacity(isDone ? 1 : 0)
            }
            .frame(width: size, height: size)
            .shadow(color: isDone ? tint.opacity(0.38) : .clear, radius: 5, x: 0, y: 2)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: isDone)
        .animation(.spring(response: 0.32, dampingFraction: 0.62), value: isDone)
        .accessibilityLabel(isDone ? "إلغاء الإنجاز" : "تم الإنجاز")
    }
}
