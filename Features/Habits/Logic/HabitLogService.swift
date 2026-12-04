import Foundation
import SwiftData

/// نقطة واحدة لتعديل سجلات العادات.
///
/// SwiftData لا يدعم قيداً مركّباً (habit + day)، لذلك نمنع التكرار على
/// مستوى التطبيق: كل عمليات الإضافة/الحذف تمر من هنا، و`toggle` ينظّف
/// أي نسخ مكررة موجودة مسبقاً بدلاً من تركها.
enum HabitLogService {

    /// كل سجلات عادة في يوم منطقي واحد.
    static func logs(for habit: Habit, on day: DayKey) -> [HabitLog] {
        habit.logs.filter { !$0.isDeleted && $0.day == day }
    }

    /// كل السجلات الحالية (المنجزة فعلاً) لعادة في يوم منطقي.
    ///
    /// نجمع بين علاقة `habit.logs` والاستعلام من السياق لأن SwiftData قد
    /// يؤخر تحديث الطرف المقابل للعلاقة قبل الحفظ، بينما الاستعلام يرى
    /// الإضافات المعلّقة. ونستبعد أي كائن محذوف لم يُحفظ بعد، وإلا أعاد
    /// `toggle` الكائن المحذوف نفسه بدل إنشاء سجل جديد.
    private static func fetchedLogs(
        for habit: Habit,
        on day: DayKey,
        in context: ModelContext
    ) -> [HabitLog] {
        let dayString = day.rawValue
        let descriptor = FetchDescriptor<HabitLog>(
            predicate: #Predicate { log in
                log.dayKey == dayString
            }
        )

        let deletedIDs = Set(context.deletedModelsArray.compactMap { ($0 as? HabitLog)?.id })
        var byID: [UUID: HabitLog] = [:]

        for log in habit.logs where log.day == day {
            byID[log.id] = log
        }
        for log in (try? context.fetch(descriptor)) ?? [] where log.habit?.id == habit.id {
            byID[log.id] = log
        }

        return byID.values.filter { !deletedIDs.contains($0.id) }
    }

    static func isCompleted(_ habit: Habit, on day: DayKey) -> Bool {
        !logs(for: habit, on: day).isEmpty
    }

    /// يبدّل إنجاز اليوم. يعيد الحالة الجديدة (true = منجز).
    /// يحذف كل النسخ المكررة إن وُجدت، ويضيف سجلاً واحداً فقط عند الإنجاز.
    @discardableResult
    static func toggle(_ habit: Habit, on day: DayKey, in context: ModelContext) -> Bool {
        let matches = fetchedLogs(for: habit, on: day, in: context)
        if matches.isEmpty {
            insertLog(for: habit, on: day, in: context)
            HabitProgressService.didComplete(habit, on: day, in: context)
            return true
        }

        for log in matches {
            log.habit = nil
            context.delete(log)
        }
        HabitProgressService.didUncomplete(habit, on: day, in: context)
        return false
    }

    /// يضيف سجلاً واحداً إن لم يكن موجوداً. لا يضيف نسخة ثانية أبداً.
    @discardableResult
    static func insertLog(for habit: Habit, on day: DayKey, in context: ModelContext) -> HabitLog {
        if let existing = fetchedLogs(for: habit, on: day, in: context).first {
            return existing
        }
        let log = HabitLog(dayKey: day)
        context.insert(log)
        log.habit = habit
        return log
    }

    /// يحذف كل سجلات عادة في يوم منطقي.
    static func removeLogs(for habit: Habit, on day: DayKey, in context: ModelContext) {
        for log in fetchedLogs(for: habit, on: day, in: context) {
            log.habit = nil
            context.delete(log)
        }
    }

    /// يزيل التكرار داخل عادة واحدة ويبقي أقدم سجل لكل يوم.
    /// يعيد عدد السجلات المحذوفة.
    @discardableResult
    static func dedupe(_ habit: Habit, in context: ModelContext) -> Int {
        var byDay: [String: [HabitLog]] = [:]
        for log in habit.logs {
            guard let key = log.day?.rawValue else { continue }
            byDay[key, default: []].append(log)
        }

        var removed = 0
        for (_, logs) in byDay where logs.count > 1 {
            let ordered = logs.sorted { $0.date < $1.date }
            for duplicate in ordered.dropFirst() {
                context.delete(duplicate)
                removed += 1
            }
        }
        return removed
    }

    /// يزيل التكرار من كل العادات. يُستخدم بعد الهجرة وعند الإقلاع.
    @discardableResult
    static func dedupeAll(in context: ModelContext) -> Int {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        return habits.reduce(0) { $0 + dedupe($1, in: context) }
    }
}
