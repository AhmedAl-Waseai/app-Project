import Foundation
import SwiftData

/// العادات بعدد («8 أكواب ماء») أو بمدة («20 دقيقة») وملاحظات الأيام.
///
/// القاعدة الذهبية: **`HabitLog` يبقى مصدر الحقيقة لـ«أُنجزت هذا اليوم»**.
/// العدد يُخزَّن في `HabitProgressEntry`، وعندما يبلغ الهدف نُضيف `HabitLog`
/// وعندما ينزل عنه نحذفه. هكذا تعمل السلاسل والتقارير والودجت والتذكيرات
/// دون أي تغيير.
enum HabitProgressService {

    // MARK: - الإعداد

    static func config(for habitID: UUID, in context: ModelContext) -> HabitConfig? {
        let id = habitID
        var descriptor = FetchDescriptor<HabitConfig>(predicate: #Predicate { $0.habitID == id })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    /// الهدف العددي أو الزمني إن كانت العادة بعدد أو مدة، وإلا nil.
    static func target(for habitID: UUID, in context: ModelContext) -> Int? {
        guard let config = config(for: habitID, in: context), config.isCounted else { return nil }
        return max(config.targetCount, 1)
    }

    static func kind(for habitID: UUID, in context: ModelContext) -> HabitKind {
        config(for: habitID, in: context)?.kind ?? .done
    }

    /// يحفظ نوع العادة. «نعم/لا» تحذف الإعداد.
    static func setConfig(
        counted: Bool,
        target: Int,
        unit: String,
        for habit: Habit,
        in context: ModelContext
    ) {
        setConfig(
            kind: counted ? .counted : .done,
            target: target,
            unit: unit,
            for: habit,
            in: context
        )
    }

    static func setConfig(
        kind: HabitKind,
        target: Int,
        unit: String,
        for habit: Habit,
        in context: ModelContext
    ) {
        let existing = config(for: habit.id, in: context)
        if kind == .done {
            if let existing { context.delete(existing) }
            return
        }

        let safeTarget = (kind == .counted || kind == .duration) ? max(target, 1) : 1
        let trimmedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUnit = trimmedUnit.isEmpty ? kind.defaultUnit : trimmedUnit

        if let existing {
            existing.kindRaw = kind.rawValue
            existing.targetCount = safeTarget
            existing.unit = cleanUnit
        } else {
            context.insert(
                HabitConfig(
                    habitID: habit.id,
                    kindRaw: kind.rawValue,
                    targetCount: safeTarget,
                    unit: cleanUnit
                )
            )
        }

        if kind == .counted || kind == .duration {
            // لو غُيّر الهدف، نُعيد مزامنة اليوم الحالي فقط؛ التاريخ لا يُمس.
            let today = DayKey.today(calendar: .gregorian())
            let current = count(for: habit.id, on: today, in: context)
            if current > 0 {
                setCount(current, for: habit, on: today, in: context)
            }
        }
    }

    // MARK: - التقدّم

    static func entry(for habitID: UUID, on day: DayKey, in context: ModelContext) -> HabitProgressEntry? {
        let id = habitID
        let key = day.rawValue
        var descriptor = FetchDescriptor<HabitProgressEntry>(
            predicate: #Predicate { $0.habitID == id && $0.dayKey == key }
        )
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    static func count(for habitID: UUID, on day: DayKey, in context: ModelContext) -> Int {
        entry(for: habitID, on: day, in: context)?.count ?? 0
    }

    /// يضبط العدد (لا ينزل عن 0) ويزامن `HabitLog` مع الهدف.
    static func setCount(_ value: Int, for habit: Habit, on day: DayKey, in context: ModelContext) {
        let clamped = max(value, 0)
        write(count: clamped, habitID: habit.id, day: day, in: context)

        guard let target = target(for: habit.id, in: context) else { return }
        if clamped >= target {
            HabitLogService.insertLog(for: habit, on: day, in: context)
        } else {
            HabitLogService.removeLogs(for: habit, on: day, in: context)
        }
    }

    static func increment(by delta: Int = 1, for habit: Habit, on day: DayKey, in context: ModelContext) {
        let current = count(for: habit.id, on: day, in: context)
        setCount(current + delta, for: habit, on: day, in: context)
    }

    // MARK: - ملاحظات الأيام

    static func note(for habitID: UUID, on day: DayKey, in context: ModelContext) -> String {
        entry(for: habitID, on: day, in: context)?.note ?? ""
    }

    static func setNote(_ text: String, for habitID: UUID, on day: DayKey, in context: ModelContext) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = entry(for: habitID, on: day, in: context) {
            existing.note = clean
            existing.updatedAt = .now
            // صف فارغ تماماً لا فائدة منه.
            if clean.isEmpty && existing.count == 0 {
                context.delete(existing)
            }
        } else if !clean.isEmpty {
            context.insert(HabitProgressEntry(habitID: habitID, dayKey: day.rawValue, count: 0, note: clean))
        }
    }

    // MARK: - حالة اليوم وتصحيح السجل والأهداف الأسبوعية المرنة

    enum DayStatus: String, Sendable {
        case completed
        case skipped
        case plannedRest
        case missed
        case archived
        case pending
        case notScheduled
        case beforeCreation

        var title: String {
            switch self {
            case .completed: "منجزة"
            case .skipped: "تم التخطي"
            case .plannedRest: "يوم راحة"
            case .missed: "فائتة"
            case .archived: "مؤرشفة"
            case .pending: "قيد الانتظار"
            case .notScheduled: "غير مجدولة"
            case .beforeCreation: "قبل الإنشاء"
            }
        }
    }

    /// يميز بدقة بين: منجزة، متخطاة، يوم راحة مخطط، فائتة، مؤرشفة، أو قيد الانتظار.
    static func dayStatus(
        for habit: Habit,
        on day: DayKey,
        today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard
    ) -> DayStatus {
        if !habit.existed(on: day) { return .beforeCreation }
        if HabitManagementPersistence.isArchived(habit.id, defaults: defaults) { return .archived }
        if habit.isSkipped(on: day) { return .skipped }
        if HabitManagementPersistence.plannedRestWeekdays(for: habit.id, defaults: defaults).contains(day.weekday)
            || habit.isPaused(on: day) {
            return .plannedRest
        }
        if habit.isCompleted(on: day) { return .completed }
        if !habit.isScheduled(on: day) { return .notScheduled }
        return day < today ? .missed : .pending
    }

    /// التقدم نحو الهدف الأسبوعي المرن (إن وُجد).
    static func weeklyProgress(
        for habit: Habit,
        endingOn day: DayKey,
        defaults: UserDefaults = .standard
    ) -> (done: Int, target: Int)? {
        guard let target = HabitManagementPersistence.weeklyTarget(for: habit.id, defaults: defaults) else {
            return nil
        }
        let cal = Calendar.gregorian(firstWeekday: Calendar.current.firstWeekday)
        let date = day.date(in: cal.timeZone)
        let weekday = cal.component(.weekday, from: date)
        let offset = (weekday - cal.firstWeekday + 7) % 7
        let weekStart = day.adding(days: -offset)
        let done = (0..<7).reduce(0) { acc, i in
            let d = weekStart.adding(days: i)
            return acc + (habit.existed(on: d) && habit.isCompleted(on: d) ? 1 : 0)
        }
        return (done, target)
    }

    /// تصحيح إدخال سابق (العدد/المدة، الإنجاز، الملاحظة) مع الحفاظ على منع التكرار.
    static func correctEntry(
        for habit: Habit,
        on day: DayKey,
        completed: Bool? = nil,
        count: Int? = nil,
        note: String? = nil,
        in context: ModelContext
    ) {
        guard habit.existed(on: day) else { return }

        if let count {
            setCount(count, for: habit, on: day, in: context)
        }

        if let completed {
            if completed {
                HabitLogService.insertLog(for: habit, on: day, in: context)
                didComplete(habit, on: day, in: context)
            } else {
                HabitLogService.removeLogs(for: habit, on: day, in: context)
                if count == nil {
                    didUncomplete(habit, on: day, in: context)
                }
            }
        }

        if let note {
            setNote(note, for: habit.id, on: day, in: context)
        }

        HabitLogService.dedupe(habit, in: context)
    }

    // MARK: - ربط مع HabitLogService.toggle

    /// استُدعيت بعد إضافة سجل إنجاز مباشر (مثلاً من Siri أو زر الإكمال).
    /// للعادة العددية نرفع العدد إلى الهدف حتى لا يتناقض مع السجل.
    static func didComplete(_ habit: Habit, on day: DayKey, in context: ModelContext) {
        guard let target = target(for: habit.id, in: context) else { return }
        if count(for: habit.id, on: day, in: context) < target {
            write(count: target, habitID: habit.id, day: day, in: context)
        }
    }

    /// استُدعيت بعد حذف سجل الإنجاز: نصفّر العدد.
    static func didUncomplete(_ habit: Habit, on day: DayKey, in context: ModelContext) {
        guard target(for: habit.id, in: context) != nil else { return }
        write(count: 0, habitID: habit.id, day: day, in: context)
    }

    // MARK: - تنظيف

    /// يحذف إعداد العادة وكل تقدّمها (عند حذف العادة).
    static func deleteData(for habitID: UUID, in context: ModelContext) {
        let id = habitID
        if let configs = try? context.fetch(FetchDescriptor<HabitConfig>(predicate: #Predicate { $0.habitID == id })) {
            configs.forEach { context.delete($0) }
        }
        if let entries = try? context.fetch(FetchDescriptor<HabitProgressEntry>(predicate: #Predicate { $0.habitID == id })) {
            entries.forEach { context.delete($0) }
        }
        HabitManagementPersistence.deleteMeta(for: habitID)
    }

    // MARK: - داخلي

    private static func write(count: Int, habitID: UUID, day: DayKey, in context: ModelContext) {
        if let existing = entry(for: habitID, on: day, in: context) {
            existing.count = count
            existing.updatedAt = .now
            if count == 0 && existing.note.isEmpty {
                context.delete(existing)
            }
        } else if count > 0 {
            context.insert(HabitProgressEntry(habitID: habitID, dayKey: day.rawValue, count: count))
        }
    }
}
