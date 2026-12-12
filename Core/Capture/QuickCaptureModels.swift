import Foundation
import SwiftUI

/// أنواع الإدخال المدعومة في الإضافة السريعة.
enum QuickComposerChoice: String, CaseIterable, Identifiable, Sendable {
    case task, intention, habit, finance, sleep, goal, knowledge

    var id: Self { self }

    var target: QuickAddTarget {
        switch self {
        case .task: .task
        case .habit: .habit
        case .finance: .finance
        case .sleep: .sleep
        case .goal: .goal
        case .intention: .task
        case .knowledge: .knowledge
        }
    }

    var systemImage: String {
        switch self {
        case .task: "checklist"
        case .habit: "repeat"
        case .finance: "banknote.fill"
        case .sleep: "moon.stars.fill"
        case .goal: "target"
        case .intention: "lightbulb.fill"
        case .knowledge: "quote.bubble.fill"
        }
    }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .task:      return isEnglish ? "Task" : "مهمة"
        case .habit:     return isEnglish ? "Habit" : "عادة"
        case .finance:   return isEnglish ? "Finance" : "مالية"
        case .sleep:     return isEnglish ? "Sleep" : "نوم"
        case .goal:      return isEnglish ? "Goal" : "هدف"
        case .intention: return isEnglish ? "Intention" : "نية"
        case .knowledge: return isEnglish ? "Note" : "معرفة"
        }
    }

    var tint: Color {
        switch self {
        case .task: AppColors.electricIndigo
        case .habit: AppColors.brightTeal
        case .finance: AppColors.financeSage
        case .sleep: AppColors.sleepIndigo
        case .goal: AppColors.goalPlum
        case .intention: AppColors.emerald
        case .knowledge: AppColors.luminousAmber
        }
    }

    init(section: AppSection) {
        switch section {
        case .dashboard, .planner, .tasks: self = .task
        case .habits, .wellbeing: self = .habit
        case .finance: self = .finance
        case .sleep: self = .sleep
        case .goals, .analytics, .collections: self = .goal
        case .library: self = .knowledge
        }
    }

    init(captureKind: CaptureKind) {
        switch captureKind {
        case .task: self = .task
        case .habit: self = .habit
        case .finance: self = .finance
        case .sleep: self = .sleep
        case .goal: self = .goal
        }
    }

    var captureKind: CaptureKind {
        switch self {
        case .task: .task
        case .habit: .habit
        case .finance: .finance
        case .sleep: .sleep
        case .goal: .goal
        case .intention: .task
        case .knowledge: .task
        }
    }
}

/// تمييز واضح بين إنشاء عادة جديدة وتسجيل جلسة/تقدم لعادة حالية.
enum QuickHabitCaptureAction: Equatable, Sendable {
    case createNew
    case logSession(
        habitID: UUID,
        habitName: String,
        durationMinutes: Int?,
        quantity: Int?,
        unit: String
    )
}

/// نموذج الحمولة النهائية للحفظ من الإضافة السريعة.
struct QuickComposerPayload: Identifiable {
    var id: UUID = UUID()
    /// مفتاح عدم التكرار عند إعادة المحاولة بعد فشل الحفظ.
    var saveAttemptID: UUID = UUID()
    var type: QuickComposerChoice
    var title: String
    var rawText: String = ""
    var notes: String
    var dayOffset: Int
    var weekday: Int? = nil
    var timeMinutes: Int? = nil
    var priorityRaw: Int? = nil
    var estimatedMinutes: Int? = nil
    var isIncome: Bool
    var isTransfer: Bool = false
    var amount: Double?
    var habitAction: QuickHabitCaptureAction = .createNew
    var habitWeekdaysOnly: Bool
    var habitKindRaw: Int? = nil
    var habitTarget: Int? = nil
    var habitUnit: String = ""
    var habitCue: String? = nil
    var habitWeekdays: [Int]? = nil
    var sleepHours: Int
    var sleepQuality: Int
    var sleepDurationMinutes: Int? = nil
    var sleepBedHour: Int? = nil
    var sleepBedMinute: Int? = nil
    var sleepWakeHour: Int? = nil
    var sleepWakeMinute: Int? = nil
    var goalMonths: Int
    var goalDeadlineKindRaw: Int? = nil
    var intentionCategory: IntentionCategory = .general
    var multiItems: [QuickComposerPayload] = []
}

enum QuickAddActionSlot: String, CaseIterable, Identifiable, Sendable {
    case type
    case schedule
    case context
    case fullEditor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .type: "نوع الإدخال"
        case .schedule: "التاريخ / التكرار"
        case .context: "خيارات ذكية (المبلغ / المدة)"
        case .fullEditor: "فتح المحرر الكامل"
        }
    }

    var systemImage: String {
        switch self {
        case .type: "sparkles"
        case .schedule: "calendar"
        case .context: "slider.horizontal.3"
        case .fullEditor: "arrow.up.right.square"
        }
    }
}

/// نتيجة عملية الحفظ من الإضافة السريعة.
enum QuickCaptureSaveResult {
    case saved(summary: String)
    case failed(message: String)
}

/// تفضيلات وتخصيصات الإضافة السريعة المشتركة بين iPhone وiPad وmacOS.
enum QuickCaptureKeys {
    static let showLabels = "quickAddShowLabels"
    static let showDescription = "quickAddShowDescription"
    static let actionOrder = "quickAddActionOrder"
    static let visibleTypes = "quickAddVisibleTypes"
    static let typeOrder = "quickAddTypeOrder"
    static let defaultType = "quickAddDefaultType" // "auto" or QuickComposerChoice.rawValue
    static let autoFocus = "quickAddAutoFocus"
    static let closeAfterSave = "quickAddCloseAfterSave"

    static let defaultTypeOrderRaw = QuickComposerChoice.allCases.map(\.rawValue).joined(separator: ",")
    static let defaultVisibleTypesRaw = QuickComposerChoice.allCases.map(\.rawValue).joined(separator: ",")
    static let defaultActionOrderRaw = QuickAddActionSlot.allCases.map(\.rawValue).joined(separator: ",")

    static func orderedVisibleChoices(orderRaw: String, visibleRaw: String) -> [QuickComposerChoice] {
        let ordered = orderRaw
            .split(separator: ",")
            .compactMap { QuickComposerChoice(rawValue: String($0)) }
        let fullOrder = ordered.isEmpty ? QuickComposerChoice.allCases : ordered + QuickComposerChoice.allCases.filter { !ordered.contains($0) }
        let visibleSet = Set(
            visibleRaw
                .split(separator: ",")
                .compactMap { QuickComposerChoice(rawValue: String($0)) }
        )
        let filtered = fullOrder.filter { visibleSet.isEmpty || visibleSet.contains($0) }
        return filtered.isEmpty ? QuickComposerChoice.allCases : filtered
    }

    static func resetDefaults(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: showLabels)
        defaults.set(false, forKey: showDescription)
        defaults.set(defaultActionOrderRaw, forKey: actionOrder)
        defaults.set(defaultVisibleTypesRaw, forKey: visibleTypes)
        defaults.set(defaultTypeOrderRaw, forKey: typeOrder)
        defaults.set("auto", forKey: defaultType)
        defaults.set(true, forKey: autoFocus)
        defaults.set(true, forKey: closeAfterSave)
    }
}

/// حفظ المسودة مؤقتاً عند الانتقال للمحرر الكامل أو عند فشل الحفظ حتى لا يضيع نص المستخدم.
@MainActor
enum QuickCaptureDraftStore {
    static var text: String = ""
    static var notes: String = ""
    static var lockedType: QuickComposerChoice? = nil

    static func save(text: String, notes: String, lockedType: QuickComposerChoice?) {
        self.text = text
        self.notes = notes
        self.lockedType = lockedType
    }

    static func clear() {
        text = ""
        notes = ""
        lockedType = nil
    }
}

/// بيانات مبسطة لعادة حالية تُمرّر إلى الإضافة السريعة للبحث والمطابقة.
struct QuickCaptureHabitInfo: Identifiable, Equatable, Sendable {
    var id: UUID
    var name: String
    var unit: String
    var isDuration: Bool
    var isCounted: Bool
    var currentTodayCount: Int
    var targetTodayCount: Int?
    var isCompletedToday: Bool
}
