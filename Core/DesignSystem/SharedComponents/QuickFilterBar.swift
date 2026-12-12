import SwiftUI

/// عنصر في شريط الفلاتر السريعة.
struct QuickFilterItem<ID: Hashable>: Identifiable {
    let id: ID
    let title: String
    var count: Int? = nil
    var systemImage: String? = nil
}

/// شريط فلاتر كبسولي أفقي قابل للتمرير يدعم RTL وDynamic Type وأهداف اللمس القياسية.
struct QuickFilterBar<ID: Hashable>: View {
    let items: [QuickFilterItem<ID>]
    @Binding var selection: ID
    var tint: Color? = nil

    @Environment(AppTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var resolvedTint: Color {
        tint ?? theme.colorIdentity.accent
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(items) { item in
                    let isSelected = item.id == selection
                    Button {
                        withAnimation(DesignTokens.Motion.resolve(DesignTokens.Motion.snappy, reduceMotion: reduceMotion)) {
                            selection = item.id
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if let icon = item.systemImage {
                                Image(systemName: icon)
                                    .font(.system(size: DesignTokens.IconSize.xs, weight: .semibold))
                            }
                            Text(item.title)
                                .font(.caption.weight(isSelected ? .bold : .semibold))
                                .lineLimit(1)
                            if let count = item.count, count > 0 {
                                Text("\(count)")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(
                                        isSelected ? Color.white.opacity(0.24) : resolvedTint.opacity(0.14),
                                        in: Capsule()
                                    )
                            }
                        }
                        .foregroundStyle(isSelected ? Color.white : AppColors.secondaryText)
                        .padding(.horizontal, 12)
                        .frame(minHeight: DesignTokens.HitTarget.minimum == 44 ? 38 : 30)
                        .background(
                            isSelected ? resolvedTint : AppColors.cardBackground,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule()
                                .strokeBorder(
                                    isSelected ? resolvedTint : AppColors.cardStroke,
                                    lineWidth: DesignTokens.Border.hairline
                                )
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }
}
