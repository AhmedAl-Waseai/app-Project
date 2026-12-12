import Foundation

struct DailyProgress {
    let done: Int
    let total: Int

    var fraction: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }

    var isComplete: Bool {
        total > 0 && done == total
    }
}

/// ملخص إنجاز عادة خلال نافذة أيام.
struct HabitCompletionSummary {
    /// الأيام المجدولة المنجزة داخل النافذة.
    let done: Int
    /// كل الأيام المجدولة داخل النافذة، بما فيها اليوم الحالي إن كان مجدولاً.
    let total: Int
    /// الأيام المجدولة قبل اليوم الحالي التي لم تُنجز.
    let missed: Int
    /// هل اليوم الحالي مجدول ولم يُنجز بعد؟
    let isTodayPending: Bool

    var fraction: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }

    var isComplete: Bool {
        total > 0 && done == total
    }
}

extension Sequence where Element == Habit {
    /// تقدّم عادات يوم منطقي معيّن (المجدولة والموجودة في ذلك اليوم فقط)
    func dailyProgress(on day: DayKey, defaults: UserDefaults = .standard) -> DailyProgress {
        let scheduled = filter {
            !HabitManagementPersistence.isArchived($0.id, defaults: defaults)
                && $0.existed(on: day)
                && $0.isScheduled(on: day)
        }
        let done = scheduled.filter {
            $0.isCompleted(on: day)
        }.count
        return DailyProgress(done: done, total: scheduled.count)
    }

    func dailyProgress(on date: Date = .now, calendar: Calendar = .gregorian()) -> DailyProgress {
        dailyProgress(on: DayKey(date: date, calendar: calendar))
    }
}
