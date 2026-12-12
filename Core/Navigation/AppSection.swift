import SwiftUI

/// مجموعات الشريط الجانبي على macOS وتصنيف المساحات على iPhone.
enum AppSectionGroup: String, CaseIterable, Identifiable, Hashable, Sendable {
    case core
    case direction
    case workspaces

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .core:       return isEnglish ? "Core" : "أساسي"
        case .direction:  return isEnglish ? "Direction & Progress" : "التوجيه والتقدم"
        case .workspaces: return isEnglish ? "Workspaces" : "مساحات متخصصة"
        }
    }

    var sections: [AppSection] {
        AppSection.allCases.filter { $0.group == self }
    }
}

/// التبويب المضيف على iPhone لكل قسم في النظام (4 تبويبات ثابتة دون قائمة More).
enum IOSTabHost: String, CaseIterable, Identifiable, Hashable, Sendable {
    case today
    case plan
    case habits
    case workspaces

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .today:      return isEnglish ? "Today" : "اليوم"
        case .plan:       return isEnglish ? "Plan" : "التخطيط"
        case .habits:     return isEnglish ? "Habits" : "العادات"
        case .workspaces: return isEnglish ? "Workspaces" : "المساحات"
        }
    }

    var systemImage: String {
        switch self {
        case .today:      "sun.max.fill"
        case .plan:       "calendar.day.timeline.left"
        case .habits:     "checkmark.circle.fill"
        case .workspaces: "square.grid.2x2.fill"
        }
    }
}

/// A user-visible Personal OS module.
///
/// `AppSection` owns module identity, stable raw values, display metadata,
/// group classification, and semantic domain tint. Views are wired in `AppSectionView`.
enum AppSection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dashboard
    case planner
    case tasks
    case habits
    case goals
    case analytics
    case sleep
    case finance
    case library
    case wellbeing
    case collections

    var id: String { rawValue }

    var group: AppSectionGroup {
        switch self {
        case .dashboard, .planner, .tasks, .habits:
            return .core
        case .goals, .analytics:
            return .direction
        case .sleep, .finance, .library, .wellbeing, .collections:
            return .workspaces
        }
    }

    var iosTabHost: IOSTabHost {
        switch self {
        case .dashboard:
            return .today
        case .planner, .tasks:
            return .plan
        case .habits:
            return .habits
        case .goals, .analytics, .sleep, .finance, .library, .wellbeing, .collections:
            return .workspaces
        }
    }

    /// هل يظهر هذا القسم كوجهة مستقلة داخل بوابة «المساحات» على iPhone؟
    var isWorkspaceDestination: Bool {
        iosTabHost == .workspaces
    }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .dashboard:   return isEnglish ? "Today" : "اليوم"
        case .planner:     return isEnglish ? "Planner & Calendar" : "المخطط والتقويم"
        case .tasks:       return isEnglish ? "Tasks" : "المهام"
        case .habits:      return isEnglish ? "Habits" : "العادات"
        case .goals:       return isEnglish ? "Goals" : "الأهداف"
        case .analytics:   return isEnglish ? "Analytics & Review" : "التحليلات والمراجعة"
        case .sleep:       return isEnglish ? "Sleep & Recovery" : "النوم والتعافي"
        case .finance:     return isEnglish ? "Finance" : "المالية"
        case .library:     return isEnglish ? "My Library" : "مكتبتي والمعرفة"
        case .wellbeing:   return isEnglish ? "Wellbeing & Focus" : "التركيز والرفاهية"
        case .collections: return isEnglish ? "Collections" : "المجموعات والأصول"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard:   "sun.max.fill"
        case .planner:     "calendar.day.timeline.left"
        case .tasks:       "checklist"
        case .habits:      "checkmark.circle.fill"
        case .goals:       "target"
        case .analytics:   "chart.xyaxis.line"
        case .sleep:       "moon.stars.fill"
        case .finance:     "banknote.fill"
        case .library:     "books.vertical.fill"
        case .wellbeing:   "brain.head.profile"
        case .collections: "folder.fill"
        }
    }

    var subtitle: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .dashboard:   return isEnglish ? "Your daily command center" : "مركز القيادة اليومي"
        case .planner:     return isEnglish ? "Time blocks and unified calendar" : "الكتل الزمنية والتقويم الموحد"
        case .tasks:       return isEnglish ? "Everything to get done today" : "كل ما تريد إنجازه اليوم"
        case .habits:      return isEnglish ? "Habits, routines, and gentle recovery" : "العادات والروتين والتعافي اللطيف"
        case .goals:       return isEnglish ? "Long-term horizons and milestones" : "خطوطك الزمنية ومعالم أهدافك"
        case .analytics:   return isEnglish ? "Cross-domain insights and weekly review" : "تحليلات الأداء والمراجعة الأسبوعية"
        case .sleep:       return isEnglish ? "Sleep rhythm, schedule, and recovery" : "إيقاع النوم وجدوله والتعافي"
        case .finance:     return isEnglish ? "Cash flow, obligations, and savings" : "التدفق المالي والالتزامات والادخار"
        case .library:     return isEnglish ? "Books, courses, and knowledge notes" : "الكتب والدورات وبطاقات المعرفة"
        case .wellbeing:   return isEnglish ? "Focus sessions, Adhkar, and balance" : "جلسات التركيز والأذكار والتوازن"
        case .collections: return isEnglish ? "Links, templates, and goal assets" : "الروابط والأصول المرتبطة بأهدافك"
        }
    }

    var domainColor: Color {
        switch self {
        case .dashboard:   DesignTokens.DomainColor.today.color
        case .planner:     DesignTokens.DomainColor.planner.color
        case .tasks:       DesignTokens.DomainColor.tasks.color
        case .habits:      DesignTokens.DomainColor.habits.color
        case .goals:       DesignTokens.DomainColor.goals.color
        case .analytics:   DesignTokens.DomainColor.analytics.color
        case .sleep:       DesignTokens.DomainColor.sleep.color
        case .finance:     DesignTokens.DomainColor.finance.color
        case .library:     DesignTokens.DomainColor.library.color
        case .wellbeing:   DesignTokens.DomainColor.wellbeing.color
        case .collections: DesignTokens.DomainColor.collections.color
        }
    }
}
