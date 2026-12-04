import SwiftUI
import SwiftData

/// بطاقة مختصرة للأهداف داخل الصفحة الرئيسية.
///
/// تعرض الهدف النشط الأقرب موعداً وتقدّمه المشتق من المهام المرتبطة،
/// دون تكرار منطق التقدّم أو إضافة قيمة يدوية ثانية.
struct GoalsSummaryCard: View {
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query private var links: [GoalTaskLink]

    let action: () -> Void

    private var activeGoals: [Goal] {
        goals
            .filter { !$0.isCompleted }
            .sorted { lhs, rhs in
                switch (lhs.targetDate, rhs.targetDate) {
                case let (left?, right?):
                    if left != right { return left < right }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    break
                }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var topGoal: Goal? { activeGoals.first }

    private var topProgress: GoalProgress {
        guard let topGoal else { return GoalProgress(done: 0, total: 0) }
        return topGoal.progress(tasks: tasks, links: links)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.sm) {
                    IconTile(systemImage: "target", tint: AppColors.accent)

                    Text("الأهداف")
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(.primary)

                    Spacer(minLength: AppSpacing.xs)

                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }

                if let topGoal {
                    Text(topGoal.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: AppSpacing.sm) {
                        ProgressBar(
                            fraction: topProgress.fraction,
                            tint: topProgress.isComplete ? AppColors.success : AppColors.accent,
                            height: 6
                        )

                        if topProgress.total > 0 {
                            Text("\(topProgress.done)/\(topProgress.total)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                } else {
                    Text(goals.isEmpty ? "لا أهداف بعد" : "كل الأهداف مكتملة")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                }

                Text(caption)
                    .font(.footnote)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(2)
            }
            .appCard()
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("افتح الأهداف")
        .accessibilityAddTraits(.isButton)
    }

    private var caption: String {
        guard !goals.isEmpty else {
            return "حدّد هدفاً واربط به مهامك اليومية."
        }
        if activeGoals.isEmpty {
            return "أنجزت كل أهدافك النشطة."
        }
        if topProgress.total == 0 {
            return "لا مهام مرتبطة بالهدف بعد."
        }
        if topProgress.isComplete {
            return "مهام هذا الهدف منجزة."
        }
        return "\(activeGoals.count) هدف نشط."
    }

    private var accessibilityText: String {
        var parts = ["الأهداف"]

        if let topGoal {
            parts.append("الهدف النشط: \(topGoal.title)")
            if topProgress.total > 0 {
                parts.append("\(topProgress.done) من \(topProgress.total) مهام منجزة")
            } else {
                parts.append("لا مهام مرتبطة")
            }
        } else {
            parts.append(goals.isEmpty ? "لا أهداف بعد" : "كل الأهداف مكتملة")
        }

        return parts.joined(separator: ". ")
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    let context = container.mainContext
    let goal = Goal(title: "إتقان التصميم")
    context.insert(goal)
    let task = DailyTask(title: "إنهاء الدرس الأول")
    context.insert(task)
    context.insert(GoalTaskLink(goalID: goal.id, taskID: task.id))

    return GoalsSummaryCard(action: {})
        .padding()
        .modelContainer(container)
}
