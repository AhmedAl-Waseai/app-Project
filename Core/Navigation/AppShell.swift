import Foundation
import Observation

enum QuickAddTarget: String, Identifiable {
    case habit
    case task
    case finance
    case sleep
    case goal

    var id: String { rawValue }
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

    /// Habit ID requested by a tapped local notification.
    var pendingTappedHabitID: UUID?
}
