import Foundation
import SwiftData

/// لقطة كاملة عن العادة قبل حذفها، لاستعادتها مع سجلها دون فقدان بيانات.
struct DeletedHabitSnapshot {
    let name: String
    let icon: String
    let colorName: String
    let createdAt: Date
    let createdDayKey: String
    let targetWeekdays: [Int]
    let schedulePeriods: [(startDayKey: String, weekdays: [Int])]
    let groupID: UUID?
    let reminderMinutes: Int?
    let identity: String
    let cue: String
    let minimumVersion: String
    let logDays: [DayKey]
    /// إعداد العادة بعدد (إن وُجد) وتقدّمها اليومي وملاحظاتها.
    let config: (kindRaw: Int, targetCount: Int, unit: String)?
    let progress: [(dayKey: String, count: Int, note: String)]

    init(_ habit: Habit, context: ModelContext? = nil) {
        name = habit.name
        icon = habit.icon
        colorName = habit.colorName
        createdAt = habit.createdAt
        createdDayKey = habit.createdDay.rawValue
        targetWeekdays = habit.targetWeekdays
        schedulePeriods = habit.schedulePeriods.compactMap { period in
            guard let start = period.startDay else { return nil }
            return (start.rawValue, period.weekdays)
        }
        groupID = habit.groupID
        reminderMinutes = habit.reminderMinutes
        identity = habit.identity
        cue = habit.cue
        minimumVersion = habit.minimumVersion
        logDays = habit.logs.compactMap(\.day)

        if let context {
            let id = habit.id
            if let stored = HabitProgressService.config(for: id, in: context) {
                config = (stored.kindRaw, stored.targetCount, stored.unit)
            } else {
                config = nil
            }
            let entries = (try? context.fetch(
                FetchDescriptor<HabitProgressEntry>(predicate: #Predicate { $0.habitID == id })
            )) ?? []
            progress = entries.map { ($0.dayKey, $0.count, $0.note) }
        } else {
            config = nil
            progress = []
        }
    }

    /// يعيد إنشاء العادة بمعرّف جديد ويعيد ربط سجلاتها وفترات جدولها.
    @discardableResult
    func restore(in context: ModelContext) -> Habit {
        let habit = Habit(
            name: name,
            icon: icon,
            colorName: colorName,
            targetWeekdays: targetWeekdays,
            groupID: groupID,
            createdAt: createdAt,
            reminderMinutes: reminderMinutes,
            identity: identity,
            cue: cue,
            minimumVersion: minimumVersion
        )
        habit.createdDayKey = createdDayKey
        context.insert(habit)

        for entry in schedulePeriods {
            guard let start = DayKey(rawValue: entry.startDayKey) else { continue }
            let period = HabitSchedulePeriod(startDayKey: start, weekdays: entry.weekdays)
            context.insert(period)
            period.habit = habit
        }

        for day in logDays {
            HabitLogService.insertLog(for: habit, on: day, in: context)
        }

        if let config {
            context.insert(
                HabitConfig(
                    habitID: habit.id,
                    kindRaw: config.kindRaw,
                    targetCount: config.targetCount,
                    unit: config.unit
                )
            )
        }
        for entry in progress {
            context.insert(
                HabitProgressEntry(habitID: habit.id, dayKey: entry.dayKey, count: entry.count, note: entry.note)
            )
        }

        return habit
    }
}
