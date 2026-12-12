import SwiftUI

/// شارة مجال دلالية موحدة (المهام، العادات، الأهداف، النوم، المالية، المعرفة، التخطيط، التحليلات).
/// تدعم الوضعين الفاتح والداكن وRTL وأحجام الخط الديناميكية.
struct DomainBadge: View {
    let title: String
    let systemImage: String
    let tint: Color
    var style: Style = .soft

    enum Style {
        case soft
        case filled
    }

    var body: some View {
        Label {
            Text(title)
                .font(AppTypography.caption.weight(.semibold))
                .lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
                .font(.system(size: DesignTokens.IconSize.xs, weight: .bold))
        }
        .foregroundStyle(style == .filled ? Color.white : tint)
        .padding(.horizontal, AppSpacing.sm + 2)
        .padding(.vertical, AppSpacing.xs + 1)
        .background(
            style == .filled ? tint : tint.opacity(0.13),
            in: Capsule()
        )
        .overlay {
            if style == .soft {
                Capsule()
                    .strokeBorder(tint.opacity(0.24), lineWidth: DesignTokens.Border.hairline)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension DomainBadge {
    init(section: AppSection, style: Style = .soft) {
        self.init(
            title: section.title,
            systemImage: section.systemImage,
            tint: section.domainColor,
            style: style
        )
    }
}
