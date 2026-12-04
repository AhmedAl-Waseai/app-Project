import SwiftUI

/// Generic list/section header with an optional symbol, count badge, and
/// subtitle. Keeps `.textCase(nil)` so Arabic headers never get uppercased.
struct SectionHeader: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = AppColors.secondaryText
    var count: Int? = nil
    var subtitle: String? = nil

    var body: some View {
        HStack(spacing: AppSpacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
            .foregroundStyle(AppColors.secondaryText)

            if let count {
                Text("\(count)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(tint.opacity(0.15), in: Capsule())
            }
        }
        .font(.subheadline.weight(.semibold))
        .textCase(nil)
    }
}

#Preview("SectionHeader") {
    VStack(alignment: .leading, spacing: AppSpacing.sm) {
        SectionHeader(title: "اليوم", systemImage: "checkmark.circle.fill", tint: .orange)
        SectionHeader(title: "متأخرة", tint: AppColors.warning, count: 3)
        SectionHeader(title: "ليست ضمن جدول اليوم", subtitle: "تظهر هنا العادات غير المجدولة")
    }
    .padding()
}
