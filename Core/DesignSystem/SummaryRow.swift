import SwiftUI

/// صف ملخّص: عنوان + القيمة الحالية + سهم، يفتح منتقياً. يستخدم للخيارات
/// غير المطلوبة حتى تبقى الشاشة قصيرة وقابلة للمسح البصري.
struct SummaryRow: View {
    let title: String
    var systemImage: String = "chevron.forward"
    var value: String
    var tint: Color = AppColors.accent
    var isPlaceholder: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.sm) {
                IconTile(
                    systemImage: systemImage,
                    tint: isEnabled ? tint : AppColors.secondaryText,
                    size: 32,
                    iconFont: .footnote.weight(.semibold)
                )

                Text(title)
                    .font(AppTypography.rowTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(isPlaceholder ? AppColors.secondaryText : tint)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.trailing)

                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityHint("يفتح خيارات \(title)")
    }
}
