import Foundation
import SwiftData

/// قيمة خاصة تُخزَّن في فترة الجدول وتعني «العادة متوقفة».
///
/// لا يوجد يوم أسبوع رقمه 0، فلا تُجدوَل العادة في أي يوم طالما هذه الفترة
/// هي السارية. نستخدم نظام الفترات الموجود أصلاً (`HabitSchedulePeriod`) بدل
/// إضافة حقول جديدة، فلا يتغيّر مخطط SwiftData ولا يُمس التاريخ السابق.
enum HabitPause {
    nonisolated static let sentinel: [Int] = [0]
}

extension Habit {

    // MARK: - الحالة

    func isPaused(on day: DayKey) -> Bool {
        scheduleWeekdays(on: day) == HabitPause.sentinel
    }

    func isPaused(on date: Date = .now, calendar: Calendar = .gregorian()) -> Bool {
        isPaused(on: DayKey(date: date, calendar: calendar))
    }

    // MARK: - الإجراءات

    /// يوقف العادة ابتداءً من يوم معيّن حتى تستأنفها. السجل السابق لا يتغيّر،
    /// والأيام الموقوفة لا تُحسب فائتة ولا تكسر السلسلة.
    func pause(from day: DayKey, in context: ModelContext) {
        if schedulePeriods.isEmpty {
            seedInitialSchedulePeriod(in: context)
        }
        setPeriodWeekdays(HabitPause.sentinel, startingOn: day, in: context)
    }

    /// يستأنف العادة ابتداءً من يوم معيّن بأيام جدولها الأصلية.
    func resume(on day: DayKey, in context: ModelContext) {
        guard isPaused(on: day) else { return }
        setPeriodWeekdays(targetWeekdays, startingOn: day, in: context)
    }

    /// يتخطى يوماً واحداً (مرض، سفر، ظرف طارئ) دون كسر السلسلة.
    /// لا يفعل شيئاً إن كان اليوم غير مجدول أو العادة منجزة فيه.
    func skip(day: DayKey, in context: ModelContext) {
        guard isScheduled(on: day), !isCompleted(on: day) else { return }
        if schedulePeriods.isEmpty {
            seedInitialSchedulePeriod(in: context)
        }

        let next = day.adding(days: 1)
        let weekdaysAfter = scheduleWeekdays(on: next)
        let hasPeriodOnNext = schedulePeriods.contains { $0.startDay == next }

        setPeriodWeekdays(HabitPause.sentinel, startingOn: day, in: context)
        if !hasPeriodOnNext {
            setPeriodWeekdays(weekdaysAfter, startingOn: next, in: context)
        }
    }

    /// هل اليوم متخطى؟ (موقوف في هذا اليوم فقط وتعود العادة في اليوم التالي)
    func isSkipped(on day: DayKey) -> Bool {
        isPaused(on: day) && !isPaused(on: day.adding(days: 1))
    }

    // MARK: - داخلي

    private func setPeriodWeekdays(
        _ weekdays: [Int],
        startingOn day: DayKey,
        in context: ModelContext
    ) {
        if let existing = schedulePeriods.first(where: { $0.startDay == day }) {
            existing.weekdays = weekdays
        } else {
            let period = HabitSchedulePeriod(startDayKey: day, weekdays: weekdays)
            context.insert(period)
            period.habit = self
        }
    }
}
