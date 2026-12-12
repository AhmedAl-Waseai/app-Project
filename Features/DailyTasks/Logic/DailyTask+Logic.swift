import Foundation

extension DailyTask {

    func isDue(on date: Date = .now, calendar: Calendar = .current) -> Bool {
        calendar.isDate(day, inSameDayAs: date)
    }

    /// متأخرة: غير منجزة ويومها قبل اليوم
    func isOverdue(asOf date: Date = .now, calendar: Calendar = .current) -> Bool {
        !isDone && day < calendar.startOfDay(for: date)
    }

    func isUpcoming(asOf date: Date = .now, calendar: Calendar = .current) -> Bool {
        day > calendar.startOfDay(for: date)
    }

    func toggle(at date: Date = .now) {
        isDone.toggle()
        completedAt = isDone ? date : nil
    }

    /// ترحيل المهمة إلى اليوم (أو أي يوم آخر)
    func carryOver(to date: Date = .now, calendar: Calendar = .current) {
        day = calendar.startOfDay(for: date)
    }
}
