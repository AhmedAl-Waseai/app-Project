import Foundation
import Observation

enum QuickAddTarget: String, Identifiable, Sendable, Equatable {
    case habit
    case task
    case finance
    case sleep
    case goal
    case knowledge

    var id: String { rawValue }
}

/// التبويب الفرعي النشط داخل تبويب «التخطيط» على iPhone.
enum PlanWorkspaceTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case timeline
    case tasks
    case intentions
    case calendar

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .timeline:   return isEnglish ? "Planner" : "المخطط"
        case .tasks:      return isEnglish ? "Tasks" : "المهام"
        case .intentions: return isEnglish ? "Intentions" : "النوايا"
        case .calendar:   return isEnglish ? "Calendar" : "التقويم"
        }
    }
}

/// حالة واجهة عامة تُعرض من الجذر، حتى تبقى الأوراق (مثل الإعدادات والإضافة السريعة)
/// مستقلة عن إعادة بناء المحتوى عند تغيير السمة.
@MainActor
@Observable
final class AppShell {
    var showsSettings = false
    var quickAddTarget: QuickAddTarget?
    /// عنوان مكتوب مسبقاً من نافذة الإضافة الزجاجية، يُعبّأ في شاشة التفاصيل.
    var quickAddTitle = ""

    /// Habit ID requested by a tapped local notification or deep link.
    var pendingTappedHabitID: UUID?

    /// Task ID requested by a widget deep link.
    var pendingTappedTaskID: UUID?

    /// Goal ID requested by a widget deep link.
    var pendingTappedGoalID: UUID?

    /// Book-mode habit ID requested by a widget deep link.
    var pendingTappedBookHabitID: UUID?

    /// Opens the Sleep Challenge Alarm sheet when triggered from AlarmKit or a notification.
    var pendingSleepChallengeAlarm = false

    /// Opens AdhkarView directly when tapping a morning/evening Adhkar notification or shortcut.
    var activeAdhkarPeriod: AdhkarPeriod?

    /// Opens the Smart Quick Capture composer across iPhone, iPad, and macOS (⌘N).
    var showsQuickComposer = false

    /// macOS Command Palette (⌘K).
    var showsCommandPalette = false

    /// macOS global quick find (⌘F): tasks, habits, goals, and modules.
    var showsQuickFind = false

    /// Active sub-tab inside the iPhone `Plan` workspace tab.
    var selectedPlanTab: PlanWorkspaceTab = .timeline

    /// Opens the matching creation sheet for the current module, falling back to
    /// Quick Capture when the module has no dedicated quick-create surface.
    func handleNewItemCommand(section: AppSection) {
        showsCommandPalette = false
        showsQuickFind = false
        showsQuickComposer = false

        switch section {
        case .tasks:
            quickAddTitle = ""
            quickAddTarget = .task
        case .habits:
            quickAddTitle = ""
            quickAddTarget = .habit
        case .goals:
            quickAddTitle = ""
            quickAddTarget = .goal
        case .finance:
            quickAddTitle = ""
            quickAddTarget = .finance
        case .sleep:
            quickAddTitle = ""
            quickAddTarget = .sleep
        case .library, .wellbeing, .collections:
            quickAddTitle = ""
            quickAddTarget = .knowledge
        case .dashboard, .planner, .analytics:
            showsQuickComposer = true
        }
    }

    func presentQuickAdd(_ target: QuickAddTarget, title: String = "") {
        showsQuickComposer = false
        quickAddTitle = title
        quickAddTarget = target
    }

    @discardableResult
    func dismissTransientOverlays() -> Bool {
        let hadOverlay = showsCommandPalette || showsQuickFind || showsQuickComposer || quickAddTarget != nil || showsSettings
        showsCommandPalette = false
        showsQuickFind = false
        showsQuickComposer = false
        quickAddTarget = nil
        showsSettings = false
        return hadOverlay
    }
}
