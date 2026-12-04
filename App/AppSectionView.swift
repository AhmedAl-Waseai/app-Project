import SwiftUI

/// App-level composition map from a module descriptor to its feature entry
/// view.
///
/// `Core/Navigation` only knows `AppSection`; concrete feature views are wired
/// here in the App layer so the dependency direction stays
/// App → Features → Core.
struct AppSectionView: View {
    let section: AppSection

    @ViewBuilder
    var body: some View {
        switch section {
        case .dashboard: DashboardView()
        case .tasks:     DailyTasksView()
        case .habits:    HabitsView()
        case .finance:   FinanceView()
        case .sleep:     SleepView()
        case .goals:     GoalsView()
        }
    }
}
