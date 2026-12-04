import SwiftUI

/// مفاتيح الإعدادات المشتركة، حتى تقرأها `AppColors` وواجهة الإعدادات.
nonisolated enum AppSettingsKeys {
    static let accent = "appAccent"
    static let appearance = "appAppearance"
    static let textSize = "appTextSize"
    static let language = "appLanguage"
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
    static let dashboardCardOrder = "appDashboardCardOrder"
    static let hiddenDashboardCards = "appHiddenDashboardCards"
    static let selectedAppIcon = "appSelectedIconName"
    /// إعدادات وحدة المالية المتقدمة.
    static let financeIncomePattern = "financeIncomePattern"
    static let financeCurrencyCode = "financeCurrencyCode"
    static let financeEmergencyTarget = "financeEmergencyTarget"
    static let financeHasCompletedSetup = "financeHasCompletedSetup"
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
