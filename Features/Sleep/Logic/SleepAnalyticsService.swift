import Foundation

/// نقطة بيانات يومية للرسوم البيانية.
nonisolated struct SleepDailyPoint: Identifiable, Equatable, Sendable {
    var id: String { day.rawValue }
    let day: DayKey
    let durationMinutes: Int
    let targetMinutes: Int
    let bedtimeMinutes: Int?
    let wakeMinutes: Int?
    let qualityRating: Int?
    let source: SleepSource?
    let hasLog: Bool

    var metGoal: Bool {
        hasLog && durationMinutes >= targetMinutes
    }
}

/// عنصر في عرض التقويم الشهري للنوم.
nonisolated struct SleepCalendarDay: Identifiable, Equatable, Sendable {
    var id: String { day.rawValue }
    let day: DayKey
    let durationMinutes: Int?
    let targetMinutes: Int
    let metGoal: Bool
    let source: SleepSource?
}

/// ملخص شامل للوحة النوم والتحليلات.
nonisolated struct SleepAnalyticsSummary: Equatable, Sendable {
    let lastNight: SleepLogSnapshot?
    let targetForLastNight: SleepScheduleSnapshot
    let targetForTonight: SleepScheduleSnapshot
    let bedtimeDeltaMinutes: Int?
    let wakeDeltaMinutes: Int?
    let durationDeltaMinutes: Int?
    let weeklyAverageMinutes: Int?
    let monthlyAverageMinutes: Int?
    let bedtimeConsistencyPercent: Int?
    let wakeConsistencyPercent: Int?
    let overallConsistencyPercent: Int?
    let goalAchievementPercent: Int?
    let averageQuality: Double?
    let loggedDaysLast7: Int
    let loggedDaysLast30: Int
}

/// خدمة التحليلات والإحصاءات الحتمية لسجلات النوم.
nonisolated enum SleepAnalyticsService {

    /// يبني ملخص لوحة النوم بناءً على السجلات الفعلية فقط.
    static func summarize(
        logs: [SleepLogSnapshot],
        schedules: [SleepScheduleSnapshot],
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> SleepAnalyticsSummary {
        let today = DayKey(date: now, timeZone: calendar.timeZone)
        let sortedLogs = logs.sorted { $0.wakeTime > $1.wakeTime }

        // سجل الليلة الماضية: إما سجل اليوم أو أحدث سجل خلال آخر 36 ساعة، وإلا أحدث سجل متاح.
        let lastNight = sortedLogs.first(where: { $0.day == today }) ?? sortedLogs.first

        let lastNightWeekday = lastNight?.day?.weekday ?? today.weekday
        let targetForLastNight = SleepCalculationService.effectiveSchedule(
            forWeekday: lastNightWeekday,
            from: schedules
        )
        let tomorrowWeekday = today.adding(days: 1).weekday
        let targetForTonight = SleepCalculationService.effectiveSchedule(
            forWeekday: tomorrowWeekday,
            from: schedules
        )

        var bedtimeDelta: Int? = nil
        var wakeDelta: Int? = nil
        var durationDelta: Int? = nil
        if let lastNight {
            let actualBed = SleepCalculationService.minutesFromMidnight(lastNight.bedtime, calendar: calendar)
            let actualWake = SleepCalculationService.minutesFromMidnight(lastNight.wakeTime, calendar: calendar)
            bedtimeDelta = SleepCalculationService.circularMinuteDelta(
                actualMinutes: actualBed,
                targetMinutes: targetForLastNight.targetBedtimeMinutes
            )
            wakeDelta = SleepCalculationService.circularMinuteDelta(
                actualMinutes: actualWake,
                targetMinutes: targetForLastNight.targetWakeTimeMinutes
            )
            durationDelta = lastNight.durationMinutes - targetForLastNight.targetDurationMinutes
        }

        let logs7 = logsInWindow(logs: sortedLogs, days: 7, endingOn: today)
        let logs30 = logsInWindow(logs: sortedLogs, days: 30, endingOn: today)

        let weeklyAvg = averageDuration(of: logs7)
        let monthlyAvg = averageDuration(of: logs30)

        let bedConsistency = consistencyScore(
            minutes: logs30.map { SleepCalculationService.minutesFromMidnight($0.bedtime, calendar: calendar) }
        )
        let wakeConsistency = consistencyScore(
            minutes: logs30.map { SleepCalculationService.minutesFromMidnight($0.wakeTime, calendar: calendar) }
        )
        let overallConsistency: Int? = {
            switch (bedConsistency, wakeConsistency) {
            case let (b?, w?): return Int((Double(b + w) / 2.0).rounded())
            case let (b?, nil): return b
            case let (nil, w?): return w
            case (nil, nil): return nil
            }
        }()

        let goalAchievement: Int? = {
            guard !logs30.isEmpty else { return nil }
            let metCount = logs30.filter { log in
                let weekday = log.day?.weekday ?? today.weekday
                let target = SleepCalculationService.effectiveSchedule(forWeekday: weekday, from: schedules)
                return log.durationMinutes >= target.targetDurationMinutes
            }.count
            return Int((Double(metCount) / Double(logs30.count) * 100.0).rounded())
        }()

        let rated = logs30.compactMap(\.qualityRating)
        let avgQuality: Double? = rated.isEmpty
            ? nil
            : Double(rated.reduce(0, +)) / Double(rated.count)

        return SleepAnalyticsSummary(
            lastNight: lastNight,
            targetForLastNight: targetForLastNight,
            targetForTonight: targetForTonight,
            bedtimeDeltaMinutes: bedtimeDelta,
            wakeDeltaMinutes: wakeDelta,
            durationDeltaMinutes: durationDelta,
            weeklyAverageMinutes: weeklyAvg,
            monthlyAverageMinutes: monthlyAvg,
            bedtimeConsistencyPercent: bedConsistency,
            wakeConsistencyPercent: wakeConsistency,
            overallConsistencyPercent: overallConsistency,
            goalAchievementPercent: goalAchievement,
            averageQuality: avgQuality,
            loggedDaysLast7: Set(logs7.map(\.dayKey)).count,
            loggedDaysLast30: Set(logs30.map(\.dayKey)).count
        )
    }

    /// يبني سلسلة يومية لآخر N يوماً (للرسوم البيانية).
    static func dailySeries(
        logs: [SleepLogSnapshot],
        schedules: [SleepScheduleSnapshot],
        days: Int = 7,
        endingOn endDay: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian()
    ) -> [SleepDailyPoint] {
        guard days > 0 else { return [] }
        let byDay = Dictionary(grouping: logs, by: \.dayKey)

        return (0..<days).reversed().map { offset in
            let day = endDay.adding(days: -offset)
            let target = SleepCalculationService.effectiveSchedule(forWeekday: day.weekday, from: schedules)
            let dayLogs = byDay[day.rawValue] ?? []
            if dayLogs.isEmpty {
                return SleepDailyPoint(
                    day: day,
                    durationMinutes: 0,
                    targetMinutes: target.targetDurationMinutes,
                    bedtimeMinutes: nil,
                    wakeMinutes: nil,
                    qualityRating: nil,
                    source: nil,
                    hasLog: false
                )
            }
            let totalDuration = dayLogs.reduce(0) { $0 + $1.durationMinutes }
            let primary = dayLogs.max { $0.durationMinutes < $1.durationMinutes }
            return SleepDailyPoint(
                day: day,
                durationMinutes: totalDuration,
                targetMinutes: target.targetDurationMinutes,
                bedtimeMinutes: primary.map { SleepCalculationService.minutesFromMidnight($0.bedtime, calendar: calendar) },
                wakeMinutes: primary.map { SleepCalculationService.minutesFromMidnight($0.wakeTime, calendar: calendar) },
                qualityRating: primary?.qualityRating,
                source: primary?.source,
                hasLog: true
            )
        }
    }

    /// يبني شبكة تقويم شهرية (آخر 30 أو 35 يوماً أو شهر ميلادي محدد).
    static func calendarGrid(
        logs: [SleepLogSnapshot],
        schedules: [SleepScheduleSnapshot],
        days: Int = 35,
        endingOn endDay: DayKey = DayKey.today(calendar: .gregorian())
    ) -> [SleepCalendarDay] {
        let byDay = Dictionary(grouping: logs, by: \.dayKey)
        return (0..<days).reversed().map { offset in
            let day = endDay.adding(days: -offset)
            let target = SleepCalculationService.effectiveSchedule(forWeekday: day.weekday, from: schedules)
            let dayLogs = byDay[day.rawValue] ?? []
            if dayLogs.isEmpty {
                return SleepCalendarDay(
                    day: day,
                    durationMinutes: nil,
                    targetMinutes: target.targetDurationMinutes,
                    metGoal: false,
                    source: nil
                )
            }
            let total = dayLogs.reduce(0) { $0 + $1.durationMinutes }
            return SleepCalendarDay(
                day: day,
                durationMinutes: total,
                targetMinutes: target.targetDurationMinutes,
                metGoal: total >= target.targetDurationMinutes,
                source: dayLogs.first?.source
            )
        }
    }

    static func logsInWindow(logs: [SleepLogSnapshot], days: Int, endingOn endDay: DayKey) -> [SleepLogSnapshot] {
        let startDay = endDay.adding(days: -(days - 1))
        return logs.filter { log in
            guard let day = log.day else { return false }
            return day >= startDay && day <= endDay
        }
    }

    static func averageDuration(of logs: [SleepLogSnapshot]) -> Int? {
        guard !logs.isEmpty else { return nil }
        let total = logs.reduce(0) { $0 + $1.durationMinutes }
        return Int((Double(total) / Double(logs.count)).rounded())
    }

    /// يحسب درجة الانتظام (0–100%) باستخدام الانحراف الدائري حول منتصف الليل.
    /// انحراف 0 دقيقة = 100%، انحراف >= 120 دقيقة = 0%.
    static func consistencyScore(minutes: [Int]) -> Int? {
        guard minutes.count >= 2 else { return nil }
        // تحويل الدقائق إلى زوايا دائرية لحساب المتوسط الدائري بدقة (23:50 و00:10 متقاربان).
        let angles = minutes.map { Double($0) / 1440.0 * 2.0 * Double.pi }
        let sinSum = angles.reduce(0.0) { $0 + sin($1) }
        let cosSum = angles.reduce(0.0) { $0 + cos($1) }
        var meanAngle = atan2(sinSum / Double(minutes.count), cosSum / Double(minutes.count))
        if meanAngle < 0 { meanAngle += 2.0 * Double.pi }
        let meanMinutes = Int((meanAngle / (2.0 * Double.pi) * 1440.0).rounded())

        let deviations = minutes.map {
            Double(abs(SleepCalculationService.circularMinuteDelta(actualMinutes: $0, targetMinutes: meanMinutes)))
        }
        let meanAbsDeviation = deviations.reduce(0.0, +) / Double(deviations.count)
        let score = max(0.0, min(100.0, (1.0 - meanAbsDeviation / 120.0) * 100.0))
        return Int(score.rounded())
    }
}
