import Foundation
import SwiftData

/// فترة جدول واحدة لعادة. كل تعديل على أيام التكرار يضيف فترة جديدة
/// بدلاً من إعادة كتابة الماضي، فتبقى التقارير والسلاسل التاريخية صحيحة.
@Model
final class HabitSchedulePeriod {
    var id: UUID = UUID()

    /// أول يوم منطقي تسري منه هذه الفترة، بنص `yyyy-MM-dd`.
    var startDayKey: String = ""

    /// أيام الأسبوع: 1 = الأحد ... 7 = السبت. فارغة = كل يوم.
    var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]

    var createdAt: Date = Date.now

    var habit: Habit?

    init(startDayKey: DayKey, weekdays: [Int], createdAt: Date = .now) {
        self.startDayKey = startDayKey.rawValue
        self.weekdays = weekdays
        self.createdAt = createdAt
    }

    var startDay: DayKey? {
        DayKey(rawValue: startDayKey)
    }
}
