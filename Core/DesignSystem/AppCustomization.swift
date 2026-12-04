import Foundation

/// بطاقات الشاشة الرئيسية القابلة لإعادة الترتيب والإظهار/الإخفاء.
/// الترتيب الافتراضي يضع بطاقة النوم في آخر الشاشة الرئيسية كما طُلب.
enum DashboardCardID: String, CaseIterable, Identifiable, Hashable, Codable, Sendable {
    case dayDeck
    case priorities
    case execution
    case finance
    case goalRunway
    case insights
    case sleep

    var id: String { rawValue }

    /// الترتيب الافتراضي: الملخص، الأولويات، خطة اليوم، المالية، مسار الهدف، الإحصاءات، ثم النوم في الأخير.
    static let defaultOrder: [DashboardCardID] = [
        .dayDeck,
        .priorities,
        .execution,
        .finance,
        .goalRunway,
        .insights,
        .sleep
    ]

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .dayDeck:    return isEnglish ? "Day Summary" : "ملخص اليوم"
        case .priorities: return isEnglish ? "Today's Priorities" : "أولويات اليوم"
        case .execution:  return isEnglish ? "Today's Plan" : "خطة اليوم (المهام والعادات)"
        case .finance:    return isEnglish ? "Finance & Cash Flow" : "المالية والدخل"
        case .goalRunway: return isEnglish ? "Goal Runway" : "مسار الهدف"
        case .insights:   return isEnglish ? "Weekly Rhythm & Deadlines" : "إيقاع الأسبوع والمواعيد"
        case .sleep:      return isEnglish ? "Sleep & Recovery" : "النوم والتعافي"
        }
    }

    var subtitle: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .dayDeck:    return isEnglish ? "Progress ring and next best action" : "حلقة التقدم والإجراء التالي"
        case .priorities: return isEnglish ? "Pinned tasks and habits" : "المهام والعادات المعلّمة كأولوية"
        case .execution:  return isEnglish ? "Today's tasks and scheduled habits" : "قائمة مهام وعادات اليوم"
        case .finance:    return isEnglish ? "Monthly income, expenses, and quick entry" : "الدخل والمصروفات والإضافة السريعة"
        case .goalRunway: return isEnglish ? "Nearest goal and linked task" : "أقرب هدف والمهمة المرتبطة به"
        case .insights:   return isEnglish ? "7-day rhythm and upcoming deadlines" : "الإيقاع الأسبوعي والمواعيد القادمة"
        case .sleep:      return isEnglish ? "Last night's sleep and target" : "نوم الليلة الماضية والهدف"
        }
    }

    var systemImage: String {
        switch self {
        case .dayDeck:    "sun.max.fill"
        case .priorities: "flag.fill"
        case .execution:  "checklist"
        case .finance:    "banknote.fill"
        case .goalRunway: "target"
        case .insights:   "chart.bar.fill"
        case .sleep:      "moon.stars.fill"
        }
    }
}

/// خيارات أيقونة التطبيق المتوفرة في حزمة الموارد (`Assets.xcassets`).
enum AppIconOption: String, CaseIterable, Identifiable, Hashable, Sendable {
    case primary = ""
    case pine = "AppIconPine"
    case midnight = "AppIconMidnight"
    case amber = "AppIconAmber"
    case plum = "AppIconPlum"

    var id: String { rawValue }

    /// الاسم المُمرر إلى `UIApplication.shared.setAlternateIconName`. (`nil` = الأيقونة الأساسية)
    var alternateIconName: String? {
        rawValue.isEmpty ? nil : rawValue
    }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .primary:  return isEnglish ? "Default Indigo" : "نيلي (افتراضي)"
        case .pine:     return isEnglish ? "Deep Pine" : "صنوبر عميق"
        case .midnight: return isEnglish ? "Midnight" : "ليلي داكن"
        case .amber:    return isEnglish ? "Warm Sunrise" : "شروق دافئ"
        case .plum:     return isEnglish ? "Calm Plum" : "بنفسجي هادئ"
        }
    }

    var subtitle: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .primary:  return isEnglish ? "Original app icon" : "الأيقونة الأساسية"
        case .pine:     return isEnglish ? "Oasis Mist & Deep Pine" : "هوية الصنوبر"
        case .midnight: return isEnglish ? "Dark slate with mint ring" : "داكن بحلقة نعناعية"
        case .amber:    return isEnglish ? "Warm saffron gradient" : "تدرج دافئ"
        case .plum:     return isEnglish ? "Soft recovery plum" : "تدرج هادئ للنوم"
        }
    }
}

/// منطق خالص لتطبيع وتعديل ترتيب الأقسام وبطاقات الرئيسية بأمان.
enum AppCustomizationLogic {
    /// يُرجع قائمة أقسام صالحة ومكتملة دون تكرار مع الحفاظ على ترتيب المستخدم.
    static func normalizeSections(_ rawValues: [String]) -> [AppSection] {
        var seen = Set<AppSection>()
        var result: [AppSection] = []
        for raw in rawValues {
            if let section = AppSection(rawValue: raw), seen.insert(section).inserted {
                result.append(section)
            }
        }
        for section in AppSection.allCases where seen.insert(section).inserted {
            result.append(section)
        }
        return result
    }

    /// يُرجع قائمة بطاقات صالحة ومكتملة دون تكرار؛ الترتيب الافتراضي يضع النوم أخيراً.
    static func normalizeDashboardCards(_ rawValues: [String]) -> [DashboardCardID] {
        var seen = Set<DashboardCardID>()
        var result: [DashboardCardID] = []
        for raw in rawValues {
            if let card = DashboardCardID(rawValue: raw), seen.insert(card).inserted {
                result.append(card)
            }
        }
        for card in DashboardCardID.defaultOrder where seen.insert(card).inserted {
            result.append(card)
        }
        return result
    }

    /// تقسيم أقسام iPhone: أول 3 في الشريط السفلي والباقي في قائمة «المزيد».
    static func splitIOSSections(_ ordered: [AppSection], primaryCount: Int = 3) -> (primary: [AppSection], overflow: [AppSection]) {
        let clamped = max(1, min(primaryCount, ordered.count))
        return (Array(ordered.prefix(clamped)), Array(ordered.dropFirst(clamped)))
    }

    /// تحريك عنصر داخل مصفوفة بمقدار خطوة للأعلى (-1) أو للأسفل (+1).
    static func moveElement<T>(in array: [T], at index: Int, direction: Int) -> [T] {
        let target = index + direction
        guard array.indices.contains(index), array.indices.contains(target), index != target else {
            return array
        }
        var copy = array
        copy.swapAt(index, target)
        return copy
    }

    /// تحريك مجموعة مؤشرات (متوافق مع `IndexSet` في SwiftUI `.onMove`).
    static func moveElements<T>(in array: [T], from source: IndexSet, to destination: Int) -> [T] {
        guard !source.isEmpty else { return array }
        var copy = array
        let moving = source.sorted().map { copy[$0] }
        for idx in source.sorted(by: >) {
            copy.remove(at: idx)
        }
        let adjustedDestination = destination - source.filter { $0 < destination }.count
        let safeIndex = max(0, min(adjustedDestination, copy.count))
        copy.insert(contentsOf: moving, at: safeIndex)
        return copy
    }

    /// يمنع إخفاء جميع البطاقات في الرئيسية — يُبقي بطاقة واحدة مرئية على الأقل.
    static func updatedHiddenCards(
        currentHidden: Set<DashboardCardID>,
        toggling card: DashboardCardID,
        allCards: [DashboardCardID] = DashboardCardID.defaultOrder
    ) -> Set<DashboardCardID> {
        var next = currentHidden
        if next.contains(card) {
            next.remove(card)
        } else {
            let remainingVisible = allCards.filter { $0 != card && !next.contains($0) }
            if !remainingVisible.isEmpty {
                next.insert(card)
            }
        }
        return next
    }
}
