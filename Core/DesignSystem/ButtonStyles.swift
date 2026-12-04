import SwiftUI

/// زر أساسي بتدرج الصنوبر العميق وحركة Spring استجابية.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.rowTitle)
            .foregroundStyle(.white)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .frame(minHeight: minimumHeight)
            .background(
                LinearGradient(
                    colors: [AppColors.accent, AppColors.accent.opacity(0.82)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(isEnabled ? 1 : 0.45),
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .shadow(color: AppColors.accent.opacity(isEnabled ? 0.22 : 0), radius: 6, x: 0, y: 3)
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

/// زر ثانوي هادئ.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.rowTitle)
            .foregroundStyle(AppColors.accent)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .frame(minHeight: minimumHeight)
            .background(
                AppColors.accent.opacity(isEnabled ? 0.11 : 0.05),
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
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

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.rowTitle)
            .foregroundStyle(.white)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .frame(minHeight: minimumHeight)
            .background(
                AppColors.danger.opacity(isEnabled ? 1 : 0.45),
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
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

/// زر إضافة عائم بتدرج الصنوبر واليشم وحلقة زجاجية دقيقة.
struct FloatingAddButton: View {
    var accessibilityLabel: String = "إضافة"
    var tint: Color = AppColors.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(
                    LinearGradient(
                        colors: [tint, tint.opacity(0.82)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Circle()
                )
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                }
                .shadow(color: tint.opacity(0.30), radius: 12, x: 0, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
