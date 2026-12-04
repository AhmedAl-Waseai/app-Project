import Foundation

/// أخطاء التحقق المنطقي من سجلات النوم لمنع السجلات غير المنطقية أو المتداخلة.
nonisolated enum SleepValidationError: LocalizedError, Equatable, Sendable {
    case wakeBeforeBedtime
    case durationTooShort(minutes: Int)
    case durationTooLong(minutes: Int)
    case invalidInterruption
    case overlappingLog(existingDayKey: String, existingBedtime: Date, existingWakeTime: Date)

    var errorDescription: String? {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .wakeBeforeBedtime:
            return isEnglish
                ? "Wake-up time must be after bedtime."
                : "يجب أن يكون وقت الاستيقاظ بعد وقت النوم."
        case .durationTooShort(let minutes):
            return isEnglish
                ? "Sleep duration (\(minutes)m) is too short. Minimum is 10 minutes."
                : "مدة النوم (\(minutes) د) قصيرة جداً. الحد الأدنى 10 دقائق."
        case .durationTooLong:
            return isEnglish
                ? "Sleep duration cannot exceed 24 hours in a single log."
                : "لا يمكن أن تتجاوز مدة النوم 24 ساعة في سجل واحد."
        case .invalidInterruption:
            return isEnglish
                ? "Night awakenings must fall within the bedtime and wake-up window."
                : "يجب أن تقع فترات الاستيقاظ الليلي ضمن فترة النوم بين البداية والنهاية."
        case .overlappingLog(let dayKey, _, _):
            return isEnglish
                ? "This sleep window overlaps an existing log (\(dayKey))."
                : "يتداخل هذا السجل مع سجل نوم موجود بالفعل (\(dayKey))."
        }
    }
}

/// لقطة خفيفة لسجل نوم لاستخدامها في الحسابات والتحليلات والاختبارات بدون اقتران بـ SwiftData.
nonisolated struct SleepLogSnapshot: Identifiable, Equatable, Sendable {
    let id: UUID
    let dayKey: String
    let bedtime: Date
    let wakeTime: Date
    let durationMinutes: Int
    let qualityRating: Int?
    let notes: String
    let source: SleepSource
    let externalSourceName: String
    let healthKitUUID: String?
    let interruptions: [SleepInterruption]
    let stagesSummary: [SleepStageSummary]?

    var day: DayKey? { DayKey(rawValue: dayKey) }
}

/// لقطة خفيفة لجدول النوم المستهدف.
nonisolated struct SleepScheduleSnapshot: Equatable, Sendable {
    let weekday: Int?
    let targetBedtimeMinutes: Int
    let targetWakeTimeMinutes: Int
    let targetDurationMinutes: Int
    let bedtimeReminderEnabled: Bool
    let bedtimeReminderLeadMinutes: Int
    let isEnabled: Bool

    static let defaultTarget = SleepScheduleSnapshot(
        weekday: nil,
        targetBedtimeMinutes: 23 * 60,
        targetWakeTimeMinutes: 7 * 60,
        targetDurationMinutes: 8 * 60,
        bedtimeReminderEnabled: true,
        bedtimeReminderLeadMinutes: 30,
        isEnabled: true
    )
}

/// خدمات الحساب والتحقق ومنع التداخل لسجلات النوم.
nonisolated enum SleepCalculationService {

    static let minimumDurationMinutes = 10
    static let maximumDurationMinutes = 24 * 60

    /// يحسب اليوم المنطقي للاستيقاظ (`yyyy-MM-dd`)، بحيث يُنسب النوم عبر منتصف الليل إلى يوم الاستيقاظ.
    static func logicalWakeDayKey(wakeTime: Date, timeZone: TimeZone = .current) -> DayKey {
        DayKey(date: wakeTime, timeZone: timeZone)
    }

    /// المدة المستهدفة بين وقت النوم ووقت الاستيقاظ، مع عبور منتصف الليل.
    static func durationBetween(bedtimeMinutes: Int, wakeMinutes: Int) -> Int {
        let bedtime = ((bedtimeMinutes % 1440) + 1440) % 1440
        let wake = ((wakeMinutes % 1440) + 1440) % 1440
        let delta = (wake - bedtime + 1440) % 1440
        return delta == 0 ? 1440 : delta
    }

    /// يحسب المدة الصافية للنوم بالدقائق بعد التحقق من المنطقية وعدم التداخل.
    static func validateAndComputeDuration(
        bedtime: Date,
        wakeTime: Date,
        interruptions: [SleepInterruption] = [],
        existingLogs: [SleepLogSnapshot] = [],
        editingLogID: UUID? = nil
    ) throws -> Int {
        guard wakeTime > bedtime else {
            throw SleepValidationError.wakeBeforeBedtime
        }

        let grossMinutes = Int((wakeTime.timeIntervalSince(bedtime) / 60.0).rounded())
        guard grossMinutes >= minimumDurationMinutes else {
            throw SleepValidationError.durationTooShort(minutes: grossMinutes)
        }
        guard grossMinutes <= maximumDurationMinutes else {
            throw SleepValidationError.durationTooLong(minutes: grossMinutes)
        }

        for item in interruptions {
            guard item.endTime > item.startTime,
                  item.startTime >= bedtime,
                  item.endTime <= wakeTime else {
                throw SleepValidationError.invalidInterruption
            }
        }

        let interruptionMinutes = mergedInterruptionMinutes(interruptions)
        let netMinutes = max(0, grossMinutes - interruptionMinutes)
        guard netMinutes >= minimumDurationMinutes else {
            throw SleepValidationError.durationTooShort(minutes: netMinutes)
        }

        for existing in existingLogs {
            if let editingLogID, existing.id == editingLogID { continue }
            if rangesOverlap(startA: bedtime, endA: wakeTime, startB: existing.bedtime, endB: existing.wakeTime) {
                throw SleepValidationError.overlappingLog(
                    existingDayKey: existing.dayKey,
                    existingBedtime: existing.bedtime,
                    existingWakeTime: existing.wakeTime
                )
            }
        }

        return netMinutes
    }

    /// يدمج فترات الاستيقاظ المتداخلة حتى لا يُخصم الوقت مرتين.
    static func mergedInterruptionMinutes(_ interruptions: [SleepInterruption]) -> Int {
        let valid = interruptions
            .filter { $0.endTime > $0.startTime }
            .sorted { $0.startTime < $1.startTime }
        guard !valid.isEmpty else { return 0 }

        var merged: [(Date, Date)] = []
        for item in valid {
            if let last = merged.last, item.startTime <= last.1 {
                merged[merged.count - 1].1 = max(last.1, item.endTime)
            } else {
                merged.append((item.startTime, item.endTime))
            }
        }

        return merged.reduce(0) { sum, interval in
            sum + max(0, Int((interval.1.timeIntervalSince(interval.0) / 60.0).rounded()))
        }
    }

    static func rangesOverlap(startA: Date, endA: Date, startB: Date, endB: Date) -> Bool {
        startA < endB && endA > startB
    }

    /// يبني تاريخاً من اليوم المنطقي ودقائق منتصف الليل بأمان عبر تغييرات التوقيت الصيفي (DST).
    static func wallClockDate(on day: DayKey, minutes: Int, calendar: Calendar = .gregorian()) -> Date {
        let normalized = ((minutes % 1440) + 1440) % 1440
        let noon = day.date(in: calendar.timeZone)
        return calendar.date(
            bySettingHour: normalized / 60,
            minute: normalized % 60,
            second: 0,
            of: noon
        ) ?? noon
    }

    /// يستخرج الدقائق من منتصف الليل (0..<1440) في التقويم المحدد.
    static func minutesFromMidnight(_ date: Date, calendar: Calendar = .gregorian()) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return ((parts.hour ?? 0) * 60 + (parts.minute ?? 0) + 1440) % 1440
    }

    /// يحسب الفارق الدائري بين وقتين في اليوم ضمن النطاق `[-720, +720]` دقيقة.
    /// موجب = متأخر عن الهدف، سالب = أبكر من الهدف.
    static func circularMinuteDelta(actualMinutes: Int, targetMinutes: Int) -> Int {
        let actual = ((actualMinutes % 1440) + 1440) % 1440
        let target = ((targetMinutes % 1440) + 1440) % 1440
        var diff = actual - target
        if diff > 720 { diff -= 1440 }
        if diff < -720 { diff += 1440 }
        return diff
    }

    /// تنسيق مدة النوم (مثلاً: 7 س 30 د أو 7h 30m).
    static func formattedDuration(_ minutes: Int, isEnglish: Bool = AppLanguage.current() == .english) -> String {
        let clamped = max(0, minutes)
        let h = clamped / 60
        let m = clamped % 60
        if isEnglish {
            if h == 0 { return "\(m)m" }
            if m == 0 { return "\(h)h" }
            return "\(h)h \(m)m"
        } else {
            if h == 0 { return "\(m) د" }
            if m == 0 { return "\(h) س" }
            return "\(h) س \(m) د"
        }
    }

    /// تنسيق الفارق عن الهدف (مثلاً: +25 د أو -15 د أو مطابق).
    static func formattedDelta(_ deltaMinutes: Int, isEnglish: Bool = AppLanguage.current() == .english) -> String {
        if deltaMinutes == 0 {
            return isEnglish ? "On target" : "مطابق"
        }
        let sign = deltaMinutes > 0 ? "+" : "-"
        let absVal = abs(deltaMinutes)
        if absVal >= 60 {
            let h = absVal / 60
            let m = absVal % 60
            if isEnglish {
                return m == 0 ? "\(sign)\(h)h" : "\(sign)\(h)h \(m)m"
            } else {
                return m == 0 ? "\(sign)\(h) س" : "\(sign)\(h) س \(m) د"
            }
        }
        return isEnglish ? "\(sign)\(absVal)m" : "\(sign)\(absVal) د"
    }

    /// تنسيق دقائق اليوم كوقت مقروء (مثلاً 11:00 م / 11:00 PM).
    static func formattedClock(minutes: Int, calendar: Calendar = .gregorian(), locale: Locale = AppLocale.current) -> String {
        let date = wallClockDate(on: DayKey.today(calendar: calendar), minutes: minutes, calendar: calendar)
        return date.formatted(.dateTime.hour().minute().locale(locale))
    }

    /// يختار جدول النوم الفعّال ليوم أسبوع محدد (1 = الأحد ... 7 = السبت).
    static func effectiveSchedule(
        forWeekday weekday: Int,
        from schedules: [SleepScheduleSnapshot]
    ) -> SleepScheduleSnapshot {
        if let custom = schedules.first(where: { $0.weekday == weekday && $0.isEnabled }) {
            return custom
        }
        if let fallback = schedules.first(where: { $0.weekday == nil }) {
            return fallback
        }
        return .defaultTarget
    }
}

extension SleepLog {
    var snapshot: SleepLogSnapshot {
        SleepLogSnapshot(
            id: id,
            dayKey: dayKey,
            bedtime: bedtime,
            wakeTime: wakeTime,
            durationMinutes: durationMinutes,
            qualityRating: qualityRating,
            notes: notes,
            source: source,
            externalSourceName: externalSourceName,
            healthKitUUID: healthKitUUID,
            interruptions: interruptions,
            stagesSummary: stagesSummary
        )
    }
}

extension SleepSchedule {
    var snapshot: SleepScheduleSnapshot {
        SleepScheduleSnapshot(
            weekday: weekday,
            targetBedtimeMinutes: targetBedtimeMinutes,
            targetWakeTimeMinutes: targetWakeTimeMinutes,
            targetDurationMinutes: targetDurationMinutes,
            bedtimeReminderEnabled: bedtimeReminderEnabled,
            bedtimeReminderLeadMinutes: bedtimeReminderLeadMinutes,
            isEnabled: isEnabled
        )
    }
}
