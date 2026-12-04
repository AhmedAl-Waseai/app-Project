import SwiftUI

/// بطاقة مختصرة لوحدة داخل الصفحة الرئيسية.
struct SummaryCard: View {
    let title: String
    let systemImage: String
    let tint: Color
    let done: Int
    let total: Int
    let caption: String
    var captionTint: Color = AppColors.secondaryText
    let action: () -> Void

    private var fraction: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.sm) {
                    IconTile(systemImage: systemImage, tint: tint)

                    Text(title)
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(.primary)

                    Spacer(minLength: AppSpacing.xs)

                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }

                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Text("\(done)")
                        .font(AppTypography.metricLarge)
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())

                    Text("من \(total)")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)

                    Spacer()
                }

                ProgressView(value: fraction)
                    .tint(tint)
                    .animation(.snappy, value: fraction)

                Text(caption)
                    .font(.footnote)
                    .foregroundStyle(captionTint)
                    .lineLimit(2)
            }
            .appCard()
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)، \(done) من \(total). \(caption)")
        .accessibilityHint("افتح \(title)")
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    SummaryCard(
        title: "العادات",
        systemImage: "checkmark.circle.fill",
        tint: .orange,
        done: 3,
        total: 5,
        caption: "باقي عادتان",
        action: {}
    )
    .padding()
}
