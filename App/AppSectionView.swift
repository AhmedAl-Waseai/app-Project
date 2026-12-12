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
        case .dashboard:   DashboardView()
        case .planner:     DailyPlannerView()
        case .tasks:       DailyTasksView()
        case .habits:      HabitsView()
        case .goals:       GoalsView()
        case .analytics:   AnalyticsCenterView()
        case .sleep:       SleepView()
        case .finance:     FinanceView()
        case .library:     MyLibraryView()
        case .wellbeing:   WellbeingCenterView()
        case .collections: CollectionsView()
        }
    }
}
