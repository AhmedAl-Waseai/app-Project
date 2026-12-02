import SwiftUI
import SwiftData

/// بطاقة تعرضها وحدة العادات داخل الـDashboard.
/// كل وحدة تقدّم بطاقتها بهذا الشكل.
struct HabitsSummaryCard: View {
    @Query private var habits: [Habit]

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label(AppSection.habits.title, systemImage: AppSection.habits.systemImage)
                .font(.headline)
            Text("\(habits.count)")
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Text("عادة مسجّلة")
                .font(.subheadline)
                .foregroundStyle(AppColors.secondaryText)
        }
        .appCard()
    }
}
