import SwiftUI

/// صف هدف مضغوط وواضح: نقطة حالة متوهجة، حلقة عدّ تنازلي متدرجة، ربط مباشر للمهام، ومؤشرات المعالم والأهداف القابلة للقياس.
struct GoalRow: View {
    let goal: Goal
    let progress: GoalProgress
    var extended: GoalExtendedData = GoalExtendedData()
    var combinedFraction: Double? = nil
    var healthLabel: (text: String, tint: Color)? = nil
    var isSelected: Bool = false
    var showsChevron: Bool = false
    var onLinkTasks: (() -> Void)? = nil

    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var effectiveFraction: Double {
        if goal.isCompleted { return 1 }
        return combinedFraction ?? progress.fraction
    }

    private var accentTint: Color {
        if goal.isCompleted { return AppColors.emerald }
        if goal.isTargetOverdue() { return AppColors.crimson }
        if let days = goal.daysUntilTarget(), days <= 3 { return AppColors.luminousAmber }
        return AppColors.electricIndigo
    }

    private var ringGradientColors: [Color] {
        if goal.isCompleted {
            return [AppColors.emerald, AppColors.brightTeal, AppColors.emerald]
        }
        if goal.isTargetOverdue() {
            return [AppColors.crimson, AppColors.emberCoral, AppColors.crimson]
        }
        if let days = goal.daysUntilTarget(), days <= 3 {
            return [AppColors.luminousAmber, AppColors.emberCoral, AppColors.luminousAmber]
        }
        return [AppColors.brightTeal, Color.cyan, AppColors.electricIndigo, AppColors.goalPlum]
    }

    private var countdownCenter: String {
        if goal.isCompleted { return "✓" }
        if let days = goal.daysUntilTarget() {
            return "\(abs(days))"
        }
        return "\(Int((effectiveFraction * 100).rounded()))٪"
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

    private var hasSmartExtras: Bool {
        extended.target != nil || !extended.milestones.isEmpty || !extended.linkedHabitIDs.isEmpty
    }

    var body: some View {
        HStack(spacing: AppSpacing.md) {
            Circle()
                .fill(accentTint)
                .frame(width: 8, height: 8)
                .shadow(color: accentTint.opacity(0.75), radius: 5)

            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08), lineWidth: 4)

                Circle()
                    .trim(from: 0, to: goal.isCompleted ? 1 : max(effectiveFraction, goal.daysUntilTarget() != nil ? 0.22 : 0.04))
                    .stroke(
                        AngularGradient(
                            colors: ringGradientColors,
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(270)
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: accentTint.opacity(0.45), radius: 5)

                VStack(spacing: -1) {
                    Text(countdownCenter)
                        .font(.system(goal.isCompleted ? .body : .subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(goal.isCompleted ? AppColors.emerald : Color.primary)
                    if let countdownSubtitle {
                        Text(countdownSubtitle)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 5) {
                Text(goal.title)
                    .font(.subheadline.weight(.bold))
                    .strikethrough(goal.isCompleted, color: AppColors.secondaryText)
                    .foregroundStyle(goal.isCompleted ? AppColors.secondaryText : Color.primary)
                    .lineLimit(1)

                if progress.total > 0 {
                    HStack(spacing: AppSpacing.sm) {
                        ProgressBar(
                            fraction: effectiveFraction,
                            tint: accentTint,
                            height: 5
                        )

                        Text("\(progress.done)/\(progress.total)")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                } else if let onLinkTasks {
                    Button {
                        onLinkTasks()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus.circle")
                                .font(.caption2)
                            Text("اربط مهام بالهدف")
                                .font(.caption2.weight(.medium))
                        }
                        .foregroundStyle(theme.colorIdentity.softTintText)
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle")
                            .font(.caption2)
                        Text("اربط مهام بالهدف")
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(theme.colorIdentity.softTintText)
                }

                if hasSmartExtras || healthLabel != nil {
                    HStack(spacing: 6) {
                        if let healthLabel {
                            smartChip(
                                icon: healthLabel.text == "متوقف" ? "pause.circle.fill" : "speedometer",
                                text: healthLabel.text,
                                tint: healthLabel.tint
                            )
                        }
                        if let target = extended.target, target.targetValue > 0 {
                            let unitLabel = target.unit.isEmpty ? "" : " \(target.unit)"
                            smartChip(
                                icon: "chart.bar.fill",
                                text: "\(Int(target.currentValue))/\(Int(target.targetValue))\(unitLabel)",
                                tint: AppColors.brightTeal
                            )
                        }
                        if !extended.milestones.isEmpty {
                            let doneCount = extended.milestones.filter(\.isCompleted).count
                            smartChip(
                                icon: "flag.fill",
                                text: "\(doneCount)/\(extended.milestones.count)",
                                tint: AppColors.luminousAmber
                            )
                        }
                        if !extended.linkedHabitIDs.isEmpty {
                            smartChip(
                                icon: "repeat",
                                text: "\(extended.linkedHabitIDs.count) عادات",
                                tint: AppColors.emerald
                            )
                        }
                    }
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                if let badge = deadlineBadge {
                    DeadlinePill(text: badge.text, systemImage: nil, tone: badge.tone)
                }

                if showsChevron {
                    Image(systemName: "chevron.backward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText.opacity(0.7))
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .listRowBackground(
            isSelected
                ? theme.colorIdentity.accent.opacity(0.10)
                : AppColors.cardBackground
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private func smartChip(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(tint.opacity(0.14), in: Capsule())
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
