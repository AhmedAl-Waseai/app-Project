import Foundation

/// سجل جلسة تركيز مكتملة في مركز التركيز.
nonisolated struct FocusSessionRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var durationMinutes: Int
    var dayKey: String
    var completedAt: Date = .now
    var linkedTaskID: UUID? = nil
    var linkedHabitID: UUID? = nil
}

/// نمط ارتباط النوم بعادة محددة مبني على السجلات الفعلية.
nonisolated struct SleepHabitPattern: Identifiable, Equatable, Sendable {
    var id: UUID { habitID }
    let habitID: UUID
    let habitName: String
    let avgSleepWhenDoneMinutes: Int
    let avgSleepWhenMissedMinutes: Int
    let deltaMinutes: Int
    let sampleNightsCount: Int
}

/// استنتاج رفاهية مدعوم بأدلة رقمية فعلية (غير تشخيصي).
nonisolated struct WellbeingInsight: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let systemImage: String
    let isPositive: Bool
}

/// مخزن ومحرك ذكاء الرفاهية والتركيز والتعافي (المرحلة 8).
nonisolated enum WellbeingIntelligenceEngine {
    static let focusSessionsKey = "personalos.wellbeing.focus_sessions.v1"

    static func loadFocusSessions(defaults: UserDefaults = .standard) -> [FocusSessionRecord] {
        guard let data = defaults.data(forKey: focusSessionsKey),
              let decoded = try? JSONDecoder().decode([FocusSessionRecord].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.completedAt > $1.completedAt }
    }

    static func recordFocusSession(
        title: String,
        durationMinutes: Int,
        linkedTaskID: UUID? = nil,
        linkedHabitID: UUID? = nil,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> FocusSessionRecord {
        let dayKey = DayKey(date: now, timeZone: calendar.timeZone).rawValue
        let record = FocusSessionRecord(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "جلسة تركيز" : title,
            durationMinutes: max(1, durationMinutes),
            dayKey: dayKey,
            completedAt: now,
            linkedTaskID: linkedTaskID,
            linkedHabitID: linkedHabitID
        )
        var list = loadFocusSessions(defaults: defaults)
        list.insert(record, at: 0)
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: focusSessionsKey)
        }
        return record
    }

    static func totalFocusMinutes(lastDays: Int = 7, endingOn today: DayKey = DayKey.today(calendar: .gregorian()), defaults: UserDefaults = .standard) -> Int {
        let start = today.adding(days: -(max(1, lastDays) - 1))
        let validKeys = Set(DayKey.sequence(from: start, to: today).map(\.rawValue))
        return loadFocusSessions(defaults: defaults)
            .filter { validKeys.contains($0.dayKey) }
            .reduce(0) { $0 + $1.durationMinutes }
    }

    @discardableResult
    static func unlinkTask(id taskID: UUID, defaults: UserDefaults = .standard) -> Int {
        var list = loadFocusSessions(defaults: defaults)
        var count = 0
        for idx in list.indices where list[idx].linkedTaskID == taskID {
            list[idx].linkedTaskID = nil
            count += 1
        }
        if count > 0, let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: focusSessionsKey)
        }
        return count
    }

    @discardableResult
    static func unlinkHabit(id habitID: UUID, defaults: UserDefaults = .standard) -> Int {
        var list = loadFocusSessions(defaults: defaults)
        var count = 0
        for idx in list.indices where list[idx].linkedHabitID == habitID {
            list[idx].linkedHabitID = nil
            count += 1
        }
        if count > 0, let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: focusSessionsKey)
        }
        return count
    }

    /// يحلل ارتباط مدة النوم بإنجاز العادات الفعلية دون افتراضات طبية.
    @MainActor
    static func sleepHabitPatterns(
        habits: [Habit],
        sleepLogs: [SleepLog],
        minSampleNights: Int = 4,
        defaults: UserDefaults = .standard
    ) -> [SleepHabitPattern] {
        guard sleepLogs.count >= minSampleNights else { return [] }
        let sleepByDay = Dictionary(sleepLogs.map { ($0.dayKey, $0.durationMinutes) }, uniquingKeysWith: { first, _ in first })
        var results: [SleepHabitPattern] = []

        for habit in habits where !HabitManagementPersistence.isArchived(habit.id, defaults: defaults) {
            var doneDurations: [Int] = []
            var missedDurations: [Int] = []

            for (dayKeyRaw, duration) in sleepByDay {
                guard let dk = DayKey(rawValue: dayKeyRaw), habit.isScheduled(on: dk) else { continue }
                if habit.isCompleted(on: dk) {
                    doneDurations.append(duration)
                } else {
                    missedDurations.append(duration)
                }
            }

            guard doneDurations.count >= 2, missedDurations.count >= 2 else { continue }
            let doneAvg = Int((Double(doneDurations.reduce(0, +)) / Double(doneDurations.count)).rounded())
            let missedAvg = Int((Double(missedDurations.reduce(0, +)) / Double(missedDurations.count)).rounded())
            let delta = doneAvg - missedAvg

            if abs(delta) >= 15 {
                results.append(SleepHabitPattern(
                    habitID: habit.id,
                    habitName: habit.name,
                    avgSleepWhenDoneMinutes: doneAvg,
                    avgSleepWhenMissedMinutes: missedAvg,
                    deltaMinutes: delta,
                    sampleNightsCount: doneDurations.count + missedDurations.count
                ))
            }
        }

        return results.sorted { abs($0.deltaMinutes) > abs($1.deltaMinutes) }
    }

    /// يولّد استنتاجات رفاهية مدعومة بالبيانات الفعلية (تركيز + نوم + أذكار + تعافٍ غير عقابي).
    @MainActor
    static func generateInsights(
        habits: [Habit],
        sleepLogs: [SleepLog],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard
    ) -> [WellbeingInsight] {
        var insights: [WellbeingInsight] = []

        let focus7 = totalFocusMinutes(lastDays: 7, endingOn: today, defaults: defaults)
        if focus7 > 0 {
            insights.append(WellbeingInsight(
                id: "focus-7d",
                title: "رصيد التركيز الأسبوعي: \(focus7) دقيقة",
                detail: "أتممت جلسات تركيز عميق خلال آخر 7 أيام.",
                systemImage: "timer",
                isPositive: true
            ))
        }

        let patterns = sleepHabitPatterns(habits: habits, sleepLogs: sleepLogs)
        if let top = patterns.first {
            let sign = top.deltaMinutes >= 0 ? "+" : "-"
            insights.append(WellbeingInsight(
                id: "sleep-habit-\(top.habitID.uuidString)",
                title: "ارتباط النوم مع «\(top.habitName)»",
                detail: "متوسط النوم في أيام إنجازها \(top.avgSleepWhenDoneMinutes / 60)س \(top.avgSleepWhenDoneMinutes % 60)د (فارق \(sign)\(abs(top.deltaMinutes)) د).",
                systemImage: "moon.stars.fill",
                isPositive: top.deltaMinutes >= 0
            ))
        }

        let adhkar7 = AdhkarHistoryStore.loadAll(defaults: defaults).filter { entry in
            guard let dk = DayKey(rawValue: entry.dayKey) else { return false }
            return dk >= today.adding(days: -6) && dk <= today
        }
        if !adhkar7.isEmpty {
            insights.append(WellbeingInsight(
                id: "adhkar-7d",
                title: "حضور الأذكار: \(adhkar7.count) جلسات",
                detail: "سجل أذكار الصباح والمساء خلال آخر 7 أيام.",
                systemImage: "sun.and.horizon.fill",
                isPositive: true
            ))
        }

        if insights.isEmpty {
            insights.append(WellbeingInsight(
                id: "wellbeing-start",
                title: "ابدأ بتسجيل جلسة تركيز أو نوم",
                detail: "تظهر الأنماط والاستنتاجات المدعومة بالبيانات تلقائياً فور توفر سجلات كافية.",
                systemImage: "heart.text.square.fill",
                isPositive: true
            ))
        }

        return insights
    }
}
