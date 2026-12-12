import SwiftUI

/// مفاتيح الإعدادات المشتركة، حتى تقرأها `AppColors` وواجهة الإعدادات.
nonisolated enum AppSettingsKeys {
    static let accent = "appAccent"
    static let visualTheme = "appVisualTheme"
    static let colorIdentity = "appColorIdentity"
    static let appearance = "appAppearance"
    static let textSize = "appTextSize"
    static let language = "appLanguage"
    static let userDisplayName = "userDisplayName"
    static let onboarding = "hasCompletedOnboarding"
    /// بداية اليوم (بالثواني) الذي فُعّل فيه «يوم مزدحم»، فيُلغى تلقائياً في اليوم التالي.
    static let busyDayStamp = "busyDayStamp"
    /// اليوم المنطقي (`yyyy-MM-dd`) الذي فُعّل فيه «يوم مزدحم». أدق من الطابع الزمني.
    static let busyDayKey = "busyDayKey"
    /// تفعيل نظام النقاط والإنجازات (اختياري).
    static let gamificationEnabled = "gamificationEnabled"
    /// تفعيل الحديقة الافتراضية (اختياري).
    static let virtualGardenEnabled = "virtualGardenEnabled"
    /// ساعات الهدوء للتذكيرات.
    static let quietHoursEnabled = "quietHoursEnabled"
    static let quietStartMinutes = "quietStartMinutes"
    static let quietEndMinutes = "quietEndMinutes"
    /// تخصيص الترتيب والمظهر وأيقونة التطبيق.
    static let sectionOrder = "appSectionOrder"
    static let pinnedWorkspaces = "appPinnedWorkspaces"
    static let dashboardCardOrder = "appDashboardCardOrder"
    static let hiddenDashboardCards = "appHiddenDashboardCards"
    static let selectedAppIcon = "appSelectedIconName"
    /// إعدادات وحدة المالية المتقدمة.
    static let financeIncomePattern = "financeIncomePattern"
    static let financeCurrencyCode = "financeCurrencyCode"
    static let financeEmergencyTarget = "financeEmergencyTarget"
    static let financeHasCompletedSetup = "financeHasCompletedSetup"
    /// خصوصية المالية والودجت والمراجعة الأسبوعية.
    static let financePrivacyLockEnabled = "financePrivacyLockEnabled"
    static let financeHideAmounts = "financeHideAmounts"
    /// F3: تذكيرات الالتزامات المالية.
    static let financeObligationRemindersEnabled = "financeObligationRemindersEnabled"
    static let financeObligationReminderDaysBefore = "financeObligationReminderDaysBefore"
    static let financeObligationReminderMinutes = "financeObligationReminderMinutes"
    static let financeObligationReminderIncludeAmount = "financeObligationReminderIncludeAmount"
    static let widgetHideTitles = "widgetHideTitles"
    static let weeklyReviewDismissedWeek = "weeklyReviewDismissedWeek"
    static let weeklyReviewRestWeekday = "weeklyReviewRestWeekday"
    /// حالة مساحة عمل macOS: المفضلة، طي المجموعات، وآخر قسم مفتوح.
    static let macSidebarPinnedSections = "macSidebarPinnedSections"
    static let macSidebarCollapsedGroups = "macSidebarCollapsedGroups"
    static let macSidebarVisible = "macSidebarVisible"
    static let macLastSection = "macLastSection"
    /// إظهار/إخفاء Inspector لكل وحدة على macOS (يُحفظ بين الجلسات).
    static let macTasksInspectorVisible = "macTasksInspectorVisible"
    static let macHabitsInspectorVisible = "macHabitsInspectorVisible"
    static let macGoalsInspectorVisible = "macGoalsInspectorVisible"
    static let macLibraryInspectorVisible = "macLibraryInspectorVisible"
    static let macCollectionsInspectorVisible = "macCollectionsInspectorVisible"
    static let macPlannerInspectorVisible = "macPlannerInspectorVisible"
    /// تفضيلات الجداول والعرض على macOS (D3-B).
    static let macTasksViewMode = "macTasksViewMode"
    static let macGoalsViewMode = "macGoalsViewMode"
    static let macHabitsViewMode = "macHabitsViewMode"
    static let macTasksTableColumns = "macTasksTableColumns"
    static let macGoalsTableColumns = "macGoalsTableColumns"
    static let macHabitsTableColumns = "macHabitsTableColumns"
    /// أصوات الإشعارات وأذكار الصباح والمساء.
    static let notificationSoundID = "appNotificationSoundID"
    static let adhkarNotificationSoundID = "appAdhkarNotificationSoundID"
    static let adhkarMorningEnabled = "adhkarMorningEnabled"
    static let adhkarMorningMinutes = "adhkarMorningMinutes"
    static let adhkarEveningEnabled = "adhkarEveningEnabled"
    static let adhkarEveningMinutes = "adhkarEveningMinutes"
    /// Phase 5B–5C: الهدف الرئيسي المثبت، تفضيلات طي فترات اليوم، وبداية الأسبوع.
    static let pinnedMainGoalID = "appPinnedMainGoalID"
    static let dashboardCollapsedTimelinePeriods = "dashboardCollapsedTimelinePeriods"
    static let weekStartWeekdayOverride = "appWeekStartWeekdayOverride"
}

nonisolated enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case arabic = "ar"
    case english = "en"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .arabic: "العربية"
        case .english: "English"
        }
    }

    var locale: Locale {
        switch self {
        case .arabic: AppLocale.arabic
        case .english: AppLocale.english
        }
    }

    var layoutDirection: LayoutDirection {
        switch self {
        case .arabic: .rightToLeft
        case .english: .leftToRight
        }
    }

    static func current(defaults: UserDefaults = .standard) -> AppLanguage {
        let raw = defaults.string(forKey: AppSettingsKeys.language) ?? AppLanguage.arabic.rawValue
        return AppLanguage(rawValue: raw) ?? .arabic
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .system: return isEnglish ? "System" : "النظام"
        case .light:  return isEnglish ? "Light" : "فاتح"
        case .dark:   return isEnglish ? "Dark" : "داكن"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light:  .light
        case .dark:   .dark
        }
    }
}

enum AppTextSize: String, CaseIterable, Identifiable {
    case small
    case standard
    case large
    case xlarge

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .small:    return isEnglish ? "Small" : "صغير"
        case .standard: return isEnglish ? "Default" : "افتراضي"
        case .large:    return isEnglish ? "Large" : "كبير"
        case .xlarge:   return isEnglish ? "Larger" : "أكبر"
        }
    }

    var dynamicTypeSize: DynamicTypeSize {
        switch self {
        case .small:    .small
        case .standard: .large
        case .large:    .xLarge
        case .xlarge:   .xxLarge
        }
    }
}

/// الثيم البصري للتطبيق (الشكل والسطوح والأيقونات)، منفصل عن الوضع الفاتح/الداكن.
enum AppVisualTheme: String, CaseIterable, Identifiable, Sendable {
    case classic
    case frost
    case aurora

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .classic: return isEnglish ? "Classic" : "كلاسيك"
        case .frost:   return isEnglish ? "Frost" : "صقيع"
        case .aurora:  return isEnglish ? "Aurora" : "أورورا"
        }
    }

    var subtitle: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .classic: return isEnglish ? "Original calm surface" : "المظهر الحالي الهادئ"
        case .frost:   return isEnglish ? "Bright frosted cards & pills" : "بطاقات صقيعية ناعمة وحواف مستديرة"
        case .aurora:  return isEnglish ? "Flowing aurora glass" : "زجاج متوهج فوق خلفية شفقية"
        }
    }

    var systemImage: String {
        switch self {
        case .classic: "square.grid.2x2"
        case .frost:   "snowflake"
        case .aurora:  "sparkles"
        }
    }
}
