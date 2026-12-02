import SwiftUI

/// قلب نظام التنقل.
/// لإضافة قسم جديد: (1) أضف case  (2) أضف title و systemImage  (3) اربطه بواجهته في destination.
enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case habits

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "الرئيسية"
        case .habits:    "العادات"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "house"
        case .habits:    "checkmark.circle"
        }
    }

    @ViewBuilder
    var destination: some View {
        switch self {
        case .dashboard: DashboardView()
        case .habits:    HabitsView()
        }
    }
}
