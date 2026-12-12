import SwiftUI
import SwiftData

/// صف مهمة مضغوط وعالي الوضوح: أيقونة مهمة، زر إكمال بلمسة واحدة، موعد،
/// ووسم الهدف المرتبط.
struct TaskRow: View {
    @Environment(\.modelContext) private var context

    let task: DailyTask
    var showsDate: Bool = false
    var goalTitle: String? = nil
    var priority: TaskPriority = .none
    var isSelected: Bool = false

    private var tintColor: Color {
        if task.isDone { return AppColors.emerald }
        if task.isOverdue() { return AppColors.crimson }
        if goalTitle != nil { return AppColors.electricIndigo }
        return AppColors.brightTeal
    }

    var body: some View {
        let visual = TaskVisualResolver.visual(for: task)
        let intel = TaskIntelligencePersistence.load(for: task.id)
        let hasSmartBadges = !intel.subtasks.isEmpty || intel.recurrence.isActive || (!intel.blockedByTaskIDs.isEmpty && !task.isDone)

        HStack(spacing: AppSpacing.sm) {
            TaskIconBubble(visual: visual, size: 34, isDone: task.isDone)

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(task.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(task.isDone ? AppColors.secondaryText : Color.primary)
                    .lineLimit(2)

                if showsDate || task.isOverdue() || goalTitle != nil || hasSmartBadges {
                    HStack(spacing: 6) {
                        if showsDate || task.isOverdue() {
                            DeadlinePill(
                                text: task.day.formatted(.relative(presentation: .named)),
                                systemImage: "calendar",
                                tone: task.isDone ? .completed : (task.isOverdue() ? .overdue : .normal)
                            )
                        }

                        if let goalTitle {
                            HStack(spacing: 3) {
                                Image(systemName: "target")
                                    .font(.caption2.weight(.semibold))
                                Text(goalTitle)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(AppColors.electricIndigo)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(AppColors.electricIndigo.opacity(0.11), in: Capsule())
                        }

                        if !intel.subtasks.isEmpty {
                            HStack(spacing: 3) {
                                Image(systemName: "checklist")
                                    .font(.system(size: 9, weight: .semibold))
                                Text("\(intel.subtaskDoneCount)/\(intel.subtasks.count)")
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                            }
                            .foregroundStyle(intel.subtaskDoneCount == intel.subtasks.count ? AppColors.emerald : AppColors.brightTeal)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppColors.brightTeal.opacity(0.11), in: Capsule())
                        }

                        if intel.recurrence.isActive {
                            HStack(spacing: 3) {
                                Image(systemName: "repeat")
                                    .font(.system(size: 9, weight: .semibold))
                                Text(intel.recurrence.frequency.shortTitle)
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(AppColors.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppColors.accent.opacity(0.11), in: Capsule())
                        }

                        if !intel.blockedByTaskIDs.isEmpty && !task.isDone {
                            HStack(spacing: 3) {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9, weight: .semibold))
                                Text("معتمدة (\(intel.blockedByTaskIDs.count))")
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(AppColors.luminousAmber)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            if priority != .none && !task.isDone {
                Image(systemName: priority.systemImage)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(priority.color)
                    .accessibilityLabel("أولوية \(priority.title)")
            }

            CompletionButton(isDone: task.isDone, tint: tintColor, size: 24) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                    _ = ActivityProgressEngine.toggleTask(task, in: context)
                }
                try? context.save()
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .listRowBackground(
            isSelected
                ? AppColors.accent.opacity(0.10)
                : AppColors.cardBackground
        )
        .sensoryFeedback(.selection, trigger: task.isDone)
    }
}
