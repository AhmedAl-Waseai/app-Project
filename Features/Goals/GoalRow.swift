import SwiftUI

/// صف هدف مضغوط وواضح: حلقة عدّ تنازلي، موعد نهائي، وشريط تقدّم مشتق.
struct GoalRow: View {
    let goal: Goal
    let progress: GoalProgress
    var isSelected: Bool = false

    private var accentTint: Color {
        if goal.isCompleted { return AppColors.emerald }
        if goal.isTargetOverdue() { return AppColors.crimson }
        if let days = goal.daysUntilTarget(), days <= 3 { return AppColors.luminousAmber }
        return AppColors.brightTeal
    }

    private var countdownCenter: String {
        if goal.isCompleted { return "✓" }
        if let days = goal.daysUntilTarget() {
            return "\(abs(days))"
        }
        return "\(Int((progress.fraction * 100).rounded()))٪"
    }

    private var countdownSubtitle: String? {
        if goal.isCompleted { return nil }
        guard let days = goal.daysUntilTarget() else { return nil }
        return days < 0 ? "تأخير" : "يوم"
    }

    private var deadlineBadge: (text: String, tone: DeadlinePill.Tone)? {
        if goal.isCompleted {
            return ("مكتمل", .completed)
        }
        guard let target = goal.targetDate else { return nil }
        let dateText = target.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
        if goal.isTargetOverdue() {
            return ("فات الموعد · \(dateText)", .overdue)
        }
        if let days = goal.daysUntilTarget() {
            switch days {
            case 0: return ("اليوم · \(dateText)", .approaching)
            case 1...3: return ("متبقي \(days) أيام · \(dateText)", .approaching)
            default: return (dateText, .normal)
            }
        }
        return (dateText, .normal)
    }

    var body: some View {
        HStack(spacing: AppSpacing.md) {
            CountdownRing(
                progress: goal.isCompleted ? 1 : progress.fraction,
                tint: accentTint,
                lineWidth: 3.5,
                centerValue: countdownCenter,
                centerSubtitle: countdownSubtitle
            )
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(goal.title)
                        .font(.subheadline.weight(.semibold))
                        .strikethrough(goal.isCompleted, color: AppColors.secondaryText)
                        .foregroundStyle(goal.isCompleted ? AppColors.secondaryText : Color.primary)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    if let badge = deadlineBadge {
                        DeadlinePill(text: badge.text, systemImage: nil, tone: badge.tone)
                    }
                }

                if progress.total > 0 {
                    HStack(spacing: AppSpacing.sm) {
                        ProgressBar(
                            fraction: progress.fraction,
                            tint: accentTint,
                            height: 5
                        )

                        Text("\(progress.done)/\(progress.total)")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle")
                            .font(.caption2)
                        Text("اربط مهام بالهدف")
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(AppColors.accent.opacity(0.85))
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .listRowBackground(
            isSelected
                ? AppColors.accent.opacity(0.10)
                : AppColors.cardBackground
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [goal.title]
        if goal.isCompleted { parts.append("مكتمل") }
        if let badge = deadlineBadge { parts.append(badge.text) }
        if progress.total > 0 {
            parts.append("\(progress.done) من \(progress.total) مهام منجزة")
        } else {
            parts.append("لا توجد مهام مرتبطة")
        }
        return parts.joined(separator: ". ")
    }
}
