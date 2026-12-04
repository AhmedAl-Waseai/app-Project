import Foundation

/// محرك ذكاء محلي حتمي (بدون نماذج خارجية) لتحليل أنماط العادات، كشف التعارضات،
/// واقتراح الخطوة الأهم الآن بناءً على البيانات الفعلية فقط.
enum HabitSmartEngine {

    struct HabitRiskItem: Identifiable, Equatable {
        let id: UUID
        let name: String
        let icon: String
        let colorName: String
        let currentStreak: Int
        let rate7Days: Double
        let reason: String
    }

    struct ReminderConflict: Identifiable, Equatable {
        var id: String { "\(firstHabitID.uuidString)-\(secondHabitID.uuidString)" }
        let firstHabitID: UUID
        let firstHabitName: String
        let secondHabitID: UUID
        let secondHabitName: String
        let gapMinutes: Int
    }

    struct NextBestAction: Equatable {
        enum Kind: Equatable {
            case atRiskHabit(UUID)
            case overdueTasks(Int)
            case activeRoutine(UUID)
            case allDone
            case pendingToday(Int)
        }

        let kind: Kind
        let title: String
        let subtitle: String
        let systemImage: String
        let tintName: String
    }

    /// درجة الزخم (0–100): تجمع التزام آخر 7 أيام (60%) وآخر 30 يوماً (40%).
    static func momentumScore(for habit: Habit, endingOn day: DayKey = DayKey.today(calendar: .gregorian())) -> Int {
        let p7 = habit.completion(lastDays: 7, endingOn: day)
        let p30 = habit.completion(lastDays: 30, endingOn: day)
        let f7 = p7.total > 0 ? p7.fraction : 0
        let f30 = p30.total > 0 ? p30.fraction : f7
        let weighted = (f7 * 0.6) + (f30 * 0.4)
        return min(max(Int((weighted * 100).rounded()), 0), 100)
    }

    /// العادات المعرّضة للخطر اليوم (قاعدة لا تفوّتها مرتين أو تراجع الالتزام تحت 50%).
    static func habitsAtRisk(
        from habits: [Habit],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard
    ) -> [HabitRiskItem] {
        habits.compactMap { habit in
            guard !HabitManagementPersistence.isArchived(habit.id, defaults: defaults),
                  habit.existed(on: today),
                  habit.isScheduled(on: today),
                  !habit.isPaused(on: today),
                  !habit.isCompleted(on: today) else { return nil }

            let streak = habit.currentStreak(today: today)
            let p7 = habit.completion(lastDays: 7, endingOn: today)

            if habit.isAtRisk(today: today) {
                return HabitRiskItem(
                    id: habit.id,
                    name: habit.name,
                    icon: habit.icon,
                    colorName: habit.colorName,
                    currentStreak: streak,
                    rate7Days: p7.fraction,
                    reason: "فاتت آخر مرة مجدولة — لا تفوّتها مرتين"
                )
            }

            if streak >= 3 {
                return HabitRiskItem(
                    id: habit.id,
                    name: habit.name,
                    icon: habit.icon,
                    colorName: habit.colorName,
                    currentStreak: streak,
                    rate7Days: p7.fraction,
                    reason: "سلسلة \(streak) أيام بانتظار الإنجاز اليوم"
                )
            }

            if p7.total >= 3 && p7.fraction < 0.5 {
                return HabitRiskItem(
                    id: habit.id,
                    name: habit.name,
                    icon: habit.icon,
                    colorName: habit.colorName,
                    currentStreak: streak,
                    rate7Days: p7.fraction,
                    reason: "التزام الأسبوع \(Int((p7.fraction * 100).rounded()))٪ — جرّب النسخة المصغّرة"
                )
            }

            return nil
        }
        .sorted { lhs, rhs in
            if lhs.currentStreak != rhs.currentStreak { return lhs.currentStreak > rhs.currentStreak }
            return lhs.rate7Days < rhs.rate7Days
        }
    }

    /// كشف تداخل أوقات التذكير (فارق 15 دقيقة أو أقل بين عادتين نشطتين).
    static func reminderConflicts(
        in habits: [Habit],
        thresholdMinutes: Int = 15,
        defaults: UserDefaults = .standard
    ) -> [ReminderConflict] {
        let activeWithReminders = habits.compactMap { habit -> (Habit, Int)? in
            guard !HabitManagementPersistence.isArchived(habit.id, defaults: defaults),
                  let mins = habit.reminderMinutes else { return nil }
            return (habit, mins)
        }
        .sorted { $0.1 < $1.1 }

        guard activeWithReminders.count >= 2 else { return [] }

        var conflicts: [ReminderConflict] = []
        for idx in 0..<(activeWithReminders.count - 1) {
            let first = activeWithReminders[idx]
            let second = activeWithReminders[idx + 1]
            let gap = abs(second.1 - first.1)
            if gap <= thresholdMinutes {
                conflicts.append(
                    ReminderConflict(
                        firstHabitID: first.0.id,
                        firstHabitName: first.0.name,
                        secondHabitID: second.0.id,
                        secondHabitName: second.0.name,
                        gapMinutes: gap
                    )
                )
            }
        }
        return conflicts
    }

    /// اقتراح الخطوة الأهم الآن في لوحة التحكم بناءً على الوقت الحالي والبيانات الفعلية.
    static func nextBestAction(
        habits: [Habit],
        tasks: [DailyTask],
        routines: [Routine] = GoalRoutinePersistence.load().routines,
        routineLogs: [String: RoutineDayLog] = GoalRoutinePersistence.load().routineLogs,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> NextBestAction {
        let today = DayKey(date: now, calendar: calendar)
        let hour = calendar.component(.hour, from: now)

        // 1. روتين الصباح (قبل 12 ظهراً) أو المساء (بعد 5 مساءً) إذا كان مجدولاً ولم يكتمل.
        let targetKind: RoutineKind? = hour < 12 ? .morning : (hour >= 17 ? .evening : nil)
        if let targetKind,
           let routine = routines.first(where: { !$0.isTemplate && $0.kind == targetKind && $0.isScheduled(on: today) }) {
            let logKey = GoalRoutinePersistence.logKey(routineID: routine.id, day: today)
            let log = routineLogs[logKey] ?? RoutineDayLog()
            if !log.isComplete(for: routine) {
                return NextBestAction(
                    kind: .activeRoutine(routine.id),
                    title: "وقت \(routine.title)",
                    subtitle: "\(routine.steps.count) خطوات · \(routine.totalDurationMinutes) دقيقة",
                    systemImage: routine.kind.systemImage,
                    tintName: "indigo"
                )
            }
        }

        // 2. عادة مهددة بكسر السلسلة أو قاعدة لا تفوتها مرتين.
        if let topRisk = habitsAtRisk(from: habits, today: today, defaults: defaults).first {
            return NextBestAction(
                kind: .atRiskHabit(topRisk.id),
                title: "ركّز على «\(topRisk.name)»",
                subtitle: topRisk.reason,
                systemImage: topRisk.icon,
                tintName: "orange"
            )
        }

        // 3. مهام متأخرة.
        let overdueCount = tasks.filter { $0.isOverdue(asOf: now, calendar: calendar) }.count
        if overdueCount > 0 {
            return NextBestAction(
                kind: .overdueTasks(overdueCount),
                title: "معالجة المهام المتأخرة (\(overdueCount))",
                subtitle: "ترحيلها لليوم أو إنجاز أهمها لتصفية ذهنك",
                systemImage: "exclamationmark.circle.fill",
                tintName: "red"
            )
        }

        // 4. المتبقي اليوم.
        let pendingHabits = habits.filter {
            !HabitManagementPersistence.isArchived($0.id, defaults: defaults)
                && $0.isScheduled(on: today)
                && !$0.isPaused(on: today)
                && !$0.isCompleted(on: today)
        }.count
        let pendingTasks = tasks.filter { !$0.isDone && $0.isDue(on: now, calendar: calendar) }.count
        let totalPending = pendingHabits + pendingTasks

        if totalPending > 0 {
            return NextBestAction(
                kind: .pendingToday(totalPending),
                title: "متبقٍ \(totalPending) عناصر ليومك",
                subtitle: "خطوة واحدة الآن تحافظ على إيقاعك اليومي",
                systemImage: "sparkles",
                tintName: "teal"
            )
        }

        return NextBestAction(
            kind: .allDone,
            title: "أنجزت كل التزامات اليوم!",
            subtitle: "يوم متوازن ومكتمل — استمتع بوقتك",
            systemImage: "checkmark.seal.fill",
            tintName: "green"
        )
    }
}
