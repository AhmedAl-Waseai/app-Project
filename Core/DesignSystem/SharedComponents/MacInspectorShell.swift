import SwiftUI

/// حاوية Inspector سياقية على macOS (بعرض 320–360pt) تعرض تفاصيل العنصر المحدد
/// دون حجب الشاشة بـ Sheet، ولا تُفرض على الشاشات التي لا تحتاجها.
struct MacInspectorShell<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String = "sidebar.trailing"
    var onClose: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    @Environment(AppTheme.self) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.system(size: DesignTokens.IconSize.sm, weight: .semibold))
                    .foregroundStyle(theme.colorIdentity.accent)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(AppTypography.rowTitle)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: DesignTokens.IconSize.xs, weight: .bold))
                            .foregroundStyle(AppColors.secondaryText)
                            .frame(width: 26, height: 26)
                            .background(AppColors.secondarySurface, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppLanguage.current() == .english ? "Close Inspector" : "إغلاق لوحة التفاصيل")
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm + 4)

            Divider().opacity(0.4)

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    content()
                }
                .padding(AppSpacing.md)
            }
        }
        #if os(macOS)
        .frame(minWidth: 300, idealWidth: 340, maxWidth: 360)
        #endif
        .background(AppColors.cardBackground)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppColors.rowSeparator)
                .frame(width: DesignTokens.Border.hairline)
        }
    }
}
