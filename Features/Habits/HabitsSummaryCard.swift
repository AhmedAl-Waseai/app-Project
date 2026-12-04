import SwiftUI
import SwiftData

/// بطاقة وحدة العادات داخل الصفحة الرئيسية
struct HabitsSummaryCard: View {
    @Environment(AppRouter.self) private var router
    @Query private var habits: [Habit]

    var body: some View {
        let progress = habits.dailyProgress()
        SummaryCard(
            title: AppSection.habits.title,
            systemImage: AppSection.habits.systemImage,
            tint: AppPalette.orange.color,
            done: progress.done,
            total: progress.total,
            caption: caption(for: progress)
        ) {
            router.select(.habits)
        }
    }

    private func caption(for progress: DailyProgress) -> String {
        if progress.total == 0 { return "لا توجد عادات مجدولة اليوم" }
        if progress.isComplete { return "أنجزت كل عادات اليوم" }
        return ArabicCount.remainingHabits(progress.total - progress.done)
    }
}

#Preview {
    HabitsSummaryCard()
        .environment(AppRouter())
        .padding()
        .modelContainer(AppModelContainer.make(inMemory: true))
}
