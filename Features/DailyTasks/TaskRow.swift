import SwiftUI

/// صف مهمة مضغوط وعالي الوضوح: زر إكمال بلمسة واحدة، موعد، ووسم الهدف المرتبط.
struct TaskRow: View {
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
        HStack(spacing: AppSpacing.sm) {
            CompletionButton(isDone: task.isDone, tint: tintColor) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                    task.toggle()
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(task.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(task.isDone ? AppColors.secondaryText : Color.primary)
                    .lineLimit(2)

                if showsDate || task.isOverdue() || goalTitle != nil {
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
