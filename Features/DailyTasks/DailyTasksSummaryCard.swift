import SwiftUI
import SwiftData

/// بطاقة وحدة المهام داخل الصفحة الرئيسية
struct DailyTasksSummaryCard: View {
    @Environment(AppRouter.self) private var router
    @Query private var tasks: [DailyTask]

    var body: some View {
        let progress = tasks.progress()
        let overdue = tasks.overdueCount()
        SummaryCard(
            title: AppSection.tasks.title,
            systemImage: AppSection.tasks.systemImage,
            tint: AppColors.accent,
            done: progress.done,
            total: progress.total,
            caption: caption(progress: progress, overdue: overdue),
            captionTint: overdue > 0 ? AppColors.warning : AppColors.secondaryText
        ) {
            router.select(.tasks)
        }
    }

    private func caption(progress: TaskProgress, overdue: Int) -> String {
        if overdue > 0 { return ArabicCount.overdueTasks(overdue) }
        if progress.total == 0 { return "لا مهام لليوم" }
        if progress.isComplete { return "أنجزت كل مهام اليوم" }
        return ArabicCount.remainingTasks(progress.total - progress.done)
    }
}

#Preview {
    DailyTasksSummaryCard()
        .environment(AppRouter())
        .padding()
        .modelContainer(AppModelContainer.make(inMemory: true))
}
