import Foundation

nonisolated enum SleepInsightTone: Equatable, Sendable {
    case positive
    case neutral
    case attention
}

nonisolated struct SleepInsight: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let systemImage: String
    let tone: SleepInsightTone
}

/// محرك استنتاجات وصفية مبنية حصراً على سجلات النوم الفعلية.
///
/// لا يقدم أي تشخيصات طبية أو استنتاجات صحية غير مثبتة.
nonisolated enum SleepInsightsEngine {

    static func generate(
        logs: [SleepLogSnapshot],
        schedules: [SleepScheduleSnapshot],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        isEnglish: Bool = AppLanguage.current() == .english
    ) -> [SleepInsight] {
        let today = DayKey(date: now, timeZone: calendar.timeZone)
        let logs30 = SleepAnalyticsService.logsInWindow(logs: logs, days: 30, endingOn: today)
            .sorted { $0.wakeTime < $1.wakeTime }

        guard logs30.count >= 3 else {
            return [
                SleepInsight(
                    id: "insufficient-data",
                    title: isEnglish ? "Keep logging to unlock trends" : "أضف مزيداً من السجلات لعرض الاتجاهات",
                    detail: isEnglish
                        ? "Descriptive sleep patterns appear automatically once you have at least 3 logged nights."
                        : "تظهر التحليلات الوصفية لاتجاهات النوم تلقائياً بعد تسجيل 3 ليالٍ على الأقل.",
                    systemImage: "moon.stars",
                    tone: .neutral
                )
            ]
        }

        var insights: [SleepInsight] = []

        // 1. انتظام موعد النوم (مقارنة النصف الأول بالنصف الثاني من آخر 30 يوماً)
        if logs30.count >= 6 {
            let mid = logs30.count / 2
            let earlier = Array(logs30.prefix(mid))
            let recent = Array(logs30.suffix(logs30.count - mid))

            let earlierScore = SleepAnalyticsService.consistencyScore(
                minutes: earlier.map { SleepCalculationService.minutesFromMidnight($0.bedtime, calendar: calendar) }
            )
            let recentScore = SleepAnalyticsService.consistencyScore(
                minutes: recent.map { SleepCalculationService.minutesFromMidnight($0.bedtime, calendar: calendar) }
            )

            if let e = earlierScore, let r = recentScore {
                let diff = r - e
                if diff >= 8 {
                    insights.append(SleepInsight(
                        id: "bedtime-more-consistent",
                        title: isEnglish ? "Bedtime is becoming more consistent" : "موعد نومك أصبح أكثر انتظاماً",
                        detail: isEnglish
                            ? "Bedtime consistency rose from \(e)% to \(r)% in recent nights."
                            : "ارتفع انتظام موعد النوم من \(e)٪ إلى \(r)٪ في الليالي الأخيرة.",
                        systemImage: "sparkles",
                        tone: .positive
                    ))
                } else if diff <= -8 {
                    insights.append(SleepInsight(
                        id: "bedtime-less-consistent",
                        title: isEnglish ? "Bedtime timing varied more recently" : "تفاوت موعد النوم زاد مؤخراً",
                        detail: isEnglish
                            ? "Bedtime consistency shifted from \(e)% to \(r)% compared with earlier logs."
                            : "تغيّر انتظام موعد النوم من \(e)٪ إلى \(r)٪ مقارنة بالسجلات السابقة.",
                        systemImage: "clock.arrow.2.circlepath",
                        tone: .attention
                    ))
                } else {
                    insights.append(SleepInsight(
                        id: "bedtime-steady",
                        title: isEnglish ? "Steady bedtime rhythm" : "إيقاع نوم مستقر",
                        detail: isEnglish
                            ? "Your bedtime consistency held steady around \(r)%."
                            : "حافظ موعد نومك على انتظام مستقر يقارب \(r)٪.",
                        systemImage: "metronome.fill",
                        tone: .neutral
                    ))
                }
            }
        }

        // 2. مقارنة أيام الأسبوع بعطلة نهاية الأسبوع (الجمعة والسبت أو السبت والأحد حسب السجلات المتاحة)
        let weekendWeekdays: Set<Int> = [6, 7] // الجمعة والسبت (النظام الشائع محلياً)
        let weekdayLogs = logs30.filter { guard let w = $0.day?.weekday else { return false }; return !weekendWeekdays.contains(w) }
        let weekendLogs = logs30.filter { guard let w = $0.day?.weekday else { return false }; return weekendWeekdays.contains(w) }

        if let wdAvg = SleepAnalyticsService.averageDuration(of: weekdayLogs),
           let weAvg = SleepAnalyticsService.averageDuration(of: weekendLogs),
           weekdayLogs.count >= 2, weekendLogs.count >= 1 {
            let diff = weAvg - wdAvg
            let wdText = SleepCalculationService.formattedDuration(wdAvg, isEnglish: isEnglish)
            let weText = SleepCalculationService.formattedDuration(weAvg, isEnglish: isEnglish)

            if abs(diff) >= 20 {
                let longerOnWeekend = diff > 0
                insights.append(SleepInsight(
                    id: "weekday-vs-weekend",
                    title: isEnglish
                        ? (longerOnWeekend ? "Longer sleep on weekends" : "Longer sleep on weekdays")
                        : (longerOnWeekend ? "نوم أطول في عطلة نهاية الأسبوع" : "نوم أطول في أيام الأسبوع"),
                    detail: isEnglish
                        ? "Average duration is \(wdText) on weekdays vs \(weText) on weekends."
                        : "متوسط النوم \(wdText) في أيام الأسبوع مقابل \(weText) في نهاية الأسبوع.",
                    systemImage: "calendar",
                    tone: .neutral
                ))
            } else {
                insights.append(SleepInsight(
                    id: "weekday-weekend-balanced",
                    title: isEnglish ? "Balanced weekday & weekend duration" : "توازن بين أيام الأسبوع ونهايته",
                    detail: isEnglish
                        ? "Weekday (\(wdText)) and weekend (\(weText)) averages are closely aligned."
                        : "متوسط أيام الأسبوع (\(wdText)) ونهاية الأسبوع (\(weText)) متقاربان.",
                    systemImage: "equal.circle.fill",
                    tone: .positive
                ))
            }
        }

        // 3. تحقيق هدف مدة النوم
        let metCount = logs30.filter { log in
            let weekday = log.day?.weekday ?? today.weekday
            let target = SleepCalculationService.effectiveSchedule(forWeekday: weekday, from: schedules)
            return log.durationMinutes >= target.targetDurationMinutes
        }.count
        let achievementRate = Int((Double(metCount) / Double(logs30.count) * 100.0).rounded())

        insights.append(SleepInsight(
            id: "goal-achievement",
            title: isEnglish
                ? "Sleep duration goal met \(achievementRate)% of nights"
                : "تحقيق هدف مدة النوم في \(achievementRate)٪ من الليالي",
            detail: isEnglish
                ? "You met your target duration in \(metCount) out of \(logs30.count) logged nights."
                : "وصلت إلى مدة النوم المستهدفة في \(metCount) من أصل \(logs30.count) ليلة مسجلة.",
            systemImage: achievementRate >= 70 ? "checkmark.seal.fill" : "target",
            tone: achievementRate >= 70 ? .positive : (achievementRate >= 45 ? .neutral : .attention)
        ))

        // 4. تغيّر متوسط النوم خلال الشهر (أول 15 يوماً مقابل آخر 15 يوماً)
        let midDay = today.adding(days: -14)
        let prior15 = logs30.filter { ($0.day ?? today) < midDay }
        let recent15 = logs30.filter { ($0.day ?? today) >= midDay }
        if let pAvg = SleepAnalyticsService.averageDuration(of: prior15),
           let rAvg = SleepAnalyticsService.averageDuration(of: recent15),
           prior15.count >= 2, recent15.count >= 2 {
            let delta = rAvg - pAvg
            let deltaText = SleepCalculationService.formattedDelta(delta, isEnglish: isEnglish)
            let rText = SleepCalculationService.formattedDuration(rAvg, isEnglish: isEnglish)
            insights.append(SleepInsight(
                id: "monthly-trend",
                title: isEnglish ? "Monthly sleep average shift" : "تغيّر متوسط النوم خلال الشهر",
                detail: isEnglish
                    ? "Recent 15-day average is \(rText) (\(deltaText) vs the prior 15 days)."
                    : "متوسط آخر 15 يوماً هو \(rText) (\(deltaText) مقارنة بالنصف الأول من الشهر).",
                systemImage: delta >= 0 ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill",
                tone: abs(delta) < 15 ? .neutral : (delta > 0 ? .positive : .attention)
            ))
        }

        return insights
    }
}
