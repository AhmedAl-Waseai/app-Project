import Foundation
import SwiftData

@Model
final class HabitLog {
    var id: UUID = UUID()

    /// حقل قديم للتوافق والعرض. لم يعد مصدر الحقيقة.
    /// يُضبط على منتصف نهار محلي آمن عبر التحولات الصيفية.
    var date: Date = Date.now

    /// اليوم المنطقي بنص `yyyy-MM-dd`. هذا هو المصدر الوحيد للحقيقة.
    var dayKey: String = ""

    var habit: Habit?

    init(date: Date, calendar: Calendar = .gregorian()) {
        self.date = calendar.startOfDay(for: date)
        self.dayKey = DayKey(date: date, timeZone: calendar.timeZone).rawValue
    }

    init(dayKey: DayKey, timeZone: TimeZone = .current) {
        self.dayKey = dayKey.rawValue
        self.date = dayKey.date(in: timeZone)
    }

    /// اليوم المنطقي، مع رجوع احتياطي للسجلات القديمة التي لا تحمل مفتاحاً.
    var day: DayKey? {
        if let key = DayKey(rawValue: dayKey) {
            return key
        }
        return DayKey(date: date)
    }
}
