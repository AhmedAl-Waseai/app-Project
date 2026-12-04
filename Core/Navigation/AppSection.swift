/// A user-visible Personal OS module.
///
/// `AppSection` owns module identity, stable raw values, display metadata, and
/// order (`allCases`). It deliberately does not build views: the App layer maps
/// each case to a feature entry view in `AppSectionView`, so `Core/Navigation`
/// stays independent of feature implementations.
enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case tasks
    case habits
    case finance
    case sleep
    case goals

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .dashboard: return isEnglish ? "Dashboard" : "الرئيسية"
        case .tasks:     return isEnglish ? "Tasks" : "المهام"
        case .habits:    return isEnglish ? "Habits" : "العادات"
        case .finance:   return isEnglish ? "Finance" : "المالية"
        case .sleep:     return isEnglish ? "Sleep" : "النوم"
        case .goals:     return isEnglish ? "Goals" : "الأهداف"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "square.grid.2x2.fill"
        case .tasks:     "checklist"
        case .habits:    "checkmark.circle.fill"
        case .finance:   "banknote.fill"
        case .sleep:     "moon.stars.fill"
        case .goals:     "target"
        }
    }

    var subtitle: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .dashboard: return isEnglish ? "A quick look at your day" : "نظرة سريعة على يومك"
        case .tasks:     return isEnglish ? "Everything to get done today" : "كل ما تريد إنجازه اليوم"
        case .habits:    return isEnglish ? "Build your habits day by day" : "ابنِ عاداتك يوماً بيوم"
        case .finance:   return isEnglish ? "Variable income, smart tracking & monthly intelligence" : "الدخل المتغير، التصنيف الذكي، والملخص الشهري"
        case .sleep:     return isEnglish ? "Sleep rhythm, schedule, and recovery" : "إيقاع النوم وجدوله والتعافي"
        case .goals:     return isEnglish ? "Your timelines and goals" : "خطوطك الزمنية وأهدافك"
        }
    }
}
