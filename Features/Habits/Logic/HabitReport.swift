import Foundation

/// كل أرقام "تقرير الإنجاز" في مكان واحد.
/// التقرير مبني بشكل هرمي: ملخص عام ← مجموعات ← عادات ← أيام.
struct HabitReport {
    let today: DailyProgress
    let last7: DailyProgress
    let previous7: DailyProgress
    let squares: [ActivitySquare]
    let last7Days: [ReportDay]
    let weeks: [WeekProgress]
    let groups: [HabitGroupReport]
    let weekdayAverages: [WeekdayAverage]
    let totalHabits: Int
    let insights: [String]

    var allItems: [HabitReportItem] {
        groups.flatMap(\.items)
    }

    var bestStreak: Int {
        allItems.map(\.streak).max() ?? 0
    }

    /// فرق نسبة الإنجاز بين آخر ٧ أيام والـ٧ التي قبلها.
    var weeklyDelta: Double? {
        guard previous7.total > 0, last7.total > 0 else { return nil }
        return last7.fraction - previous7.fraction
    }

    var bestWeekday: WeekdayAverage? {
        weekdayAverages
            .filter { $0.sampleCount > 0 && $0.average > 0 }
            .max { $0.average < $1.average }
    }

    var topHabit: HabitReportItem? {
        allItems
            .filter { $0.last30.total > 0 }
            .max { $0.rate30 < $1.rate30 }
    }

    var habitNeedingAttention: HabitReportItem? {
        allItems
            .filter { $0.last30.total >= 3 && $0.rate30 < 0.7 }
            .min { $0.rate30 < $1.rate30 }
    }
}

// MARK: - العناصر الهرمية

/// يوم داخل الشريط الأسبوعي العام.
struct ReportDay: Identifiable {
    let date: Date
    let weekday: Int
    let done: Int
    let total: Int
    let isToday: Bool

    var id: Date { date }

    var fraction: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }

    var isComplete: Bool {
        total > 0 && done == total
    }
}

/// يوم داخل عادة واحدة.
struct HabitDay: Identifiable {
    enum State {
        case done
        case missed
        case pending
        case off
    }

    let date: Date
    let state: State

    var id: Date { date }
}

struct HabitReportItem: Identifiable {
    let id: UUID
    let name: String
    let icon: String
    let colorName: String
    let last7: DailyProgress
    let last30: DailyProgress
    let streak: Int
    let days: [HabitDay]

    var rate30: Double {
        last30.fraction
    }
}

struct HabitGroupReport: Identifiable {
    let id: String
    let name: String
    let icon: String
    let colorName: String
    let progress: DailyProgress
    let items: [HabitReportItem]

    var fraction: Double {
        progress.fraction
    }
}

struct WeekProgress: Identifiable {
    let start: Date
    let end: Date
    let weeksAgo: Int
    let progress: DailyProgress

    var id: Date { start }

    var fraction: Double {
        progress.fraction
    }

    var label: String {
        switch weeksAgo {
        case 0: "آخر ٧ أيام"
        case 1: "السبعة السابقة"
        case 2: "قبل أسبوعين"
        default: "قبل \(weeksAgo) أسابيع"
        }
    }
}

struct WeekdayAverage: Identifiable {
    let weekday: Int
    let average: Double
    let sampleCount: Int

    var id: Int { weekday }
}

// MARK: - الحساب

extension Sequence where Element == Habit {

    func report(
        groups: [ItemGroup] = [],
        weeks: Int = 12,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> HabitReport {
        let habits = self.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        let today = DayKey(date: now, calendar: calendar)

        let todayProgress = habits.dailyProgress(on: today)
        let last7 = habits.completion(lastDays: 7, endingOn: today)
        let previous7 = habits.completion(lastDays: 7, endingOn: today.adding(days: -7))

        let last7Days = makeLast7Days(habits: habits, today: today, calendar: calendar)
        let weekList = makeWeeks(habits: habits, today: today, count: 6, calendar: calendar)
        let groupReports = makeGroups(habits, groups: groups, today: today, calendar: calendar)
        let weekdayAverages = makeWeekdayAverages(habits: habits, today: today, weeks: 8)
        let insights = makeInsights(
            habits: habits,
            today: todayProgress,
            last7: last7,
            previous7: previous7,
            groups: groupReports,
            weekdayAverages: weekdayAverages,
            calendar: calendar
        )

        return HabitReport(
            today: todayProgress,
            last7: last7,
            previous7: previous7,
            squares: habits.activitySquares(weeks: weeks, endingOn: today, calendar: calendar),
            last7Days: last7Days,
            weeks: weekList,
            groups: groupReports,
            weekdayAverages: weekdayAverages,
            totalHabits: habits.count,
            insights: insights
        )
    }

    /// مجموع إنجاز كل العادات في آخر N يوماً
    func completion(lastDays: Int, endingOn day: DayKey) -> DailyProgress {
        var done = 0
        var total = 0
        for habit in self {
            let progress = habit.completion(lastDays: lastDays, endingOn: day)
            done += progress.done
            total += progress.total
        }
        return DailyProgress(done: done, total: total)
    }

    func completion(
        lastDays: Int,
        endingOn date: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> DailyProgress {
        completion(lastDays: lastDays, endingOn: DayKey(date: date, calendar: calendar))
    }

    /// مربعات آخر N أسبوعاً، تنتهي بأسبوع اليوم (الأيام القادمة فارغة)
    func activitySquares(
        weeks: Int = 12,
        endingOn day: DayKey,
        calendar: Calendar = .gregorian()
    ) -> [ActivitySquare] {
        let habits = Array(self)
        let todayDate = day.date(in: calendar.timeZone)

        guard
            let thisWeekStart = calendar.dateInterval(of: .weekOfYear, for: todayDate)?.start,
            let startDate = calendar.date(byAdding: .weekOfYear, value: -(weeks - 1), to: thisWeekStart)
        else { return [] }

        let startDay = DayKey(date: startDate, calendar: calendar)

        return (0..<(weeks * 7)).compactMap { offset in
            let cursor = startDay.adding(days: offset)
            let displayDate = cursor.date(in: calendar.timeZone)

            if cursor > day {
                return ActivitySquare(date: displayDate, intensity: nil)
            }

            let progress = habits.dailyProgress(on: cursor)
            return ActivitySquare(
                date: displayDate,
                intensity: progress.total == 0 ? 0 : progress.fraction
            )
        }
    }

    func activitySquares(
        weeks: Int = 12,
        endingOn date: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [ActivitySquare] {
        activitySquares(weeks: weeks, endingOn: DayKey(date: date, calendar: calendar), calendar: calendar)
    }
}

// MARK: - بناء الأجزاء

private extension Sequence where Element == Habit {

    func makeLast7Days(habits: [Habit], today: DayKey, calendar: Calendar) -> [ReportDay] {
        (0..<7).reversed().compactMap { offset in
            let day = today.adding(days: -offset)
            let progress = habits.dailyProgress(on: day)
            return ReportDay(
                date: day.date(in: calendar.timeZone),
                weekday: day.weekday,
                done: progress.done,
                total: progress.total,
                isToday: day == today
            )
        }
    }

    func makeWeeks(habits: [Habit], today: DayKey, count: Int, calendar: Calendar) -> [WeekProgress] {
        (0..<count).reversed().map { weeksAgo in
            let end = today.adding(days: -(weeksAgo * 7))
            let start = end.adding(days: -6)
            let progress = habits.completion(lastDays: 7, endingOn: end)
            return WeekProgress(
                start: start.date(in: calendar.timeZone),
                end: end.date(in: calendar.timeZone),
                weeksAgo: weeksAgo,
                progress: progress
            )
        }
    }

    func makeGroups(
        _ habits: [Habit],
        groups: [ItemGroup],
        today: DayKey,
        calendar: Calendar
    ) -> [HabitGroupReport] {
        let buckets = GroupBucketing.buckets(habits, groups: groups) { $0.groupID }

        return buckets.map { bucket in
            let items = bucket.items.map { makeItem(for: $0, today: today, calendar: calendar) }
            let done = items.reduce(0) { $0 + $1.last7.done }
            let total = items.reduce(0) { $0 + $1.last7.total }

            return HabitGroupReport(
                id: bucket.id,
                name: bucket.group?.name ?? "بدون مجموعة",
                icon: bucket.group?.icon ?? "tray.fill",
                colorName: bucket.group?.colorName ?? "blue",
                progress: DailyProgress(done: done, total: total),
                items: items
            )
        }
    }

    func makeItem(for habit: Habit, today: DayKey, calendar: Calendar) -> HabitReportItem {
        let days: [HabitDay] = (0..<7).reversed().compactMap { offset in
            let day = today.adding(days: -offset)

            let state: HabitDay.State
            if !habit.existed(on: day) || !habit.isScheduled(on: day) {
                state = .off
            } else if habit.isCompleted(on: day) {
                state = .done
            } else if day == today {
                state = .pending
            } else {
                state = .missed
            }

            return HabitDay(date: day.date(in: calendar.timeZone), state: state)
        }

        return HabitReportItem(
            id: habit.id,
            name: habit.name,
            icon: habit.icon,
            colorName: habit.colorName,
            last7: habit.completion(lastDays: 7, endingOn: today),
            last30: habit.completion(lastDays: 30, endingOn: today),
            streak: habit.currentStreak(today: today),
            days: days
        )
    }

    func makeWeekdayAverages(
        habits: [Habit],
        today: DayKey,
        weeks: Int
    ) -> [WeekdayAverage] {
        var totals: [Int: (sum: Double, count: Int)] = [:]

        for offset in 0..<(weeks * 7) {
            let day = today.adding(days: -offset)
            let progress = habits.dailyProgress(on: day)
            guard progress.total > 0 else { continue }

            let weekday = day.weekday
            var entry = totals[weekday] ?? (sum: 0, count: 0)
            entry.sum += progress.fraction
            entry.count += 1
            totals[weekday] = entry
        }

        return Weekday.ordered().map { weekday in
            let entry = totals[weekday] ?? (sum: 0, count: 0)
            return WeekdayAverage(
                weekday: weekday,
                average: entry.count == 0 ? 0 : entry.sum / Double(entry.count),
                sampleCount: entry.count
            )
        }
    }

    func makeInsights(
        habits: [Habit],
        today: DailyProgress,
        last7: DailyProgress,
        previous7: DailyProgress,
        groups: [HabitGroupReport],
        weekdayAverages: [WeekdayAverage],
        calendar: Calendar
    ) -> [String] {
        guard !habits.isEmpty else {
            return ["أضف أول عادة، وستظهر هنا تحليلات الالتزام والاتجاه الأسبوعي تلقائياً."]
        }

        var insights: [String] = []
        let items = groups.flatMap(\.items)

        if previous7.total > 0, last7.total > 0 {
            let difference = (last7.fraction - previous7.fraction) * 100
            let percent = Int(abs(difference).rounded())
            if percent >= 3 {
                if difference > 0 {
                    insights.append("تحسّن إنجازك بنسبة \(percent)٪ عن السبعة أيام الماضية.")
                } else {
                    insights.append("انخفض إنجازك بنسبة \(percent)٪ عن السبعة أيام الماضية. ابدأ بعادة واحدة اليوم.")
                }
            }
        }

        let bestWeekday = weekdayAverages
            .filter { $0.sampleCount > 0 && $0.average > 0 }
            .max { $0.average < $1.average }

        if let bestWeekday {
            insights.append("أقوى أيامك \(Weekday.fullName(bestWeekday.weekday, calendar: calendar)) بمتوسط \(Int((bestWeekday.average * 100).rounded()))٪.")
        }

        let bestStreak = items.map(\.streak).max() ?? 0
        if bestStreak >= 3 {
            insights.append("أطول سلسلة حالية: \(ArabicCount.streakDays(bestStreak)). حافظ عليها.")
        }

        let trackedItems = items.filter { $0.last30.total > 0 }
        let top = trackedItems.max(by: { $0.rate30 < $1.rate30 })

        if let top, top.rate30 >= 0.6, trackedItems.count > 1 {
            insights.append("أكثر عادة التزاماً: «\(top.name)» بنسبة \(Int((top.rate30 * 100).rounded()))٪ خلال ٣٠ يوماً.")
        }

        if trackedItems.count > 1,
           let weak = trackedItems
            .filter({ $0.last30.total >= 3 && $0.rate30 < 0.6 })
            .min(by: { $0.rate30 < $1.rate30 }),
           weak.id != top?.id {
            insights.append("عادة تحتاج دفعة: «\(weak.name)». جرّب ربطها بروتينك اليومي.")
        }

        if today.isComplete {
            insights.append("أنجزت كل عادات اليوم. هذا هو الوقت المثالي لتثبيت العادة.")
        } else if today.total > 0 {
            let remaining = today.total - today.done
            insights.append("متبقٍ \(ArabicCount.habits(remaining)) اليوم لإكمال حلقة الإنجاز.")
        }

        return Array(insights.prefix(5))
    }
}
