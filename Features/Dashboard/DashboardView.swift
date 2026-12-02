import SwiftUI
import SwiftData

struct DashboardView: View {
    private let columns = [GridItem(.adaptive(minimum: 220), spacing: AppSpacing.md)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                header

                LazyVGrid(columns: columns, spacing: AppSpacing.md) {
                    // كل وحدة جديدة تضيف بطاقتها هنا
                    HabitsSummaryCard()
                }
            }
            .padding(AppSpacing.md)
        }
        .background(AppColors.screenBackground)
        .navigationTitle(AppSection.dashboard.title)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("اليوم")
                .font(.largeTitle.bold())
            Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                .foregroundStyle(AppColors.secondaryText)
        }
    }
}

#Preview {
    NavigationStack { DashboardView() }
        .modelContainer(AppModelContainer.make(inMemory: true))
}
