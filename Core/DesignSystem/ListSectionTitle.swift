import SwiftUI

/// عنوان قسم داخل قائمة بستايل البطاقات.
struct ListSectionTitle: View {
    let title: String
    var subtitle: String? = nil
    /// شريط تقدّم اختياري أسفل العنوان (مثلاً تقدّم اليوم).
    var progress: Double? = nil
    var tint: Color = AppColors.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(AppTypography.sectionTitle)
            if let subtitle {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(AppColors.secondaryText)
            }
            if let progress {
                ProgressBar(fraction: progress, tint: tint, height: 6)
                    .padding(.top, 4)
            }
        }
        .padding(.top, AppSpacing.sm)
        .appListRow()
    }
}
