import SwiftUI

/// قسم مطوي بعنوان ملخّص. يستخدم للخيارات المتقدمة التي لا تحتاج أن تكون
/// ظاهرة في الشاشة الأولى، مع بقاء كل خيار داخله قابلاً للوصول.
struct DisclosureSection<Content: View>: View {
    let title: String
    var systemImage: String = "slider.horizontal.3"
    var summary: String? = nil
    @Binding var isExpanded: Bool
    var tint: Color = AppColors.accent
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: AppSpacing.sm) {
                    IconTile(
                        systemImage: systemImage,
                        tint: tint,
                        size: 32,
                        iconFont: .footnote.weight(.semibold)
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(AppTypography.rowTitle)
                            .foregroundStyle(.primary)
                        if let summary, !summary.isEmpty {
                            Text(summary)
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(isExpanded ? "مفتوح" : "مغلق")
            .accessibilityHint("يفتح أو يغلق الخيارات الإضافية")

            if isExpanded {
                Divider()
                    .opacity(0.5)
                    .padding(.vertical, AppSpacing.sm)

                content()
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColors.cardBackground,
            in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
    }
}
