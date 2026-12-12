import SwiftUI

/// بطاقة التوصية الأساسية الواحدة (Primary Recommendation Card) — تعرض توصية واحدة فقط
/// بأولوية واضحة وزر إجراء مباشر واحد، مع توهج مضبوط ودعم RTL وAccessibility.
struct PrimaryRecommendationCard: View {
    let domainTitle: String
    let domainIcon: String
    let domainTint: Color
    let headline: String
    let reason: String
    var evidence: String? = nil
    var basisLabel: String? = nil
    let actionTitle: String
    var actionIcon: String = "arrow.forward.circle.fill"
    var onDismiss: (() -> Void)? = nil
    let onAction: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                DomainBadge(title: domainTitle, systemImage: domainIcon, tint: domainTint)

                if let basisLabel, !basisLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(basisLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppColors.secondarySurface, in: Capsule())
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if let onDismiss {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.secondaryText)
                            .frame(width: 28, height: 28)
                            .background(AppColors.secondarySurface, in: Circle())
                            #if os(iOS)
                            .frame(minWidth: DesignTokens.HitTarget.minimum, minHeight: DesignTokens.HitTarget.minimum)
                            #endif
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("تجاهل التوصية اليوم")
                    .help("تجاهل التوصية اليوم")
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: DesignTokens.IconSize.xs, weight: .semibold))
                        .foregroundStyle(domainTint)
                        .accessibilityHidden(true)
                }
            }

            Text(headline)
                .font(AppTypography.rowTitle)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(reason)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let evidence, !evidence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Label(evidence, systemImage: "chart.line.uptrend.xyaxis")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(domainTint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            actionButtonRow
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.hero, glowTint: domainTint)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var actionButtonRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Button(action: onAction) {
                Label(actionTitle, systemImage: actionIcon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: DesignTokens.HitTarget.minimum)
                    .background(domainTint, in: Capsule())
            }
            .buttonStyle(.plain)
            .help(actionTitle)
        } else {
            HStack {
                Spacer(minLength: 0)
                Button(action: onAction) {
                    Label(actionTitle, systemImage: actionIcon)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .foregroundStyle(.white)
                        .padding(.horizontal, AppSpacing.md)
                        #if os(iOS)
                        .frame(minHeight: DesignTokens.HitTarget.minimum)
                        #else
                        .frame(minHeight: 36)
                        #endif
                        .background(domainTint, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(actionTitle)
            }
        }
    }
}
