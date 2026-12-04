import Foundation
import SwiftData

/// عمليات الحفظ والتعديل والدمج الآمن لسجلات وجداول النوم.
@MainActor
enum SleepStoreService {

    struct ImportSummary: Equatable {
        var added = 0
        var updated = 0
        var skippedOverlaps = 0
    }

    // MARK: - Sleep Logs

    @discardableResult
    static func createLog(
        bedtime: Date,
        wakeTime: Date,
        qualityRating: Int? = nil,
        notes: String = "",
        source: SleepSource = .manual,
        externalSourceName: String = "",
        healthKitUUID: String? = nil,
        interruptions: [SleepInterruption] = [],
        stagesSummary: [SleepStageSummary]? = nil,
        timeZone: TimeZone = .current,
        in context: ModelContext
    ) throws -> SleepLog {
        let existing = try context.fetch(FetchDescriptor<SleepLog>()).map(\.snapshot)
        let duration = try SleepCalculationService.validateAndComputeDuration(
            bedtime: bedtime,
            wakeTime: wakeTime,
            interruptions: interruptions,
            existingLogs: existing,
            editingLogID: nil
        )
        let dayKey = SleepCalculationService.logicalWakeDayKey(wakeTime: wakeTime, timeZone: timeZone).rawValue
        let clampedQuality = qualityRating.map { min(max($0, 1), 5) }

        let log = SleepLog(
            dayKey: dayKey,
            bedtime: bedtime,
            wakeTime: wakeTime,
            durationMinutes: duration,
            qualityRating: clampedQuality,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            source: source,
            externalSourceName: externalSourceName,
            healthKitUUID: healthKitUUID,
            interruptions: interruptions,
            stagesSummary: stagesSummary
        )
        context.insert(log)
        try context.save()
        return log
    }

    static func updateLog(
        _ log: SleepLog,
        bedtime: Date,
        wakeTime: Date,
        qualityRating: Int?,
        notes: String,
        interruptions: [SleepInterruption],
        timeZone: TimeZone = .current,
        in context: ModelContext
    ) throws {
        let existing = try context.fetch(FetchDescriptor<SleepLog>()).map(\.snapshot)
        let duration = try SleepCalculationService.validateAndComputeDuration(
            bedtime: bedtime,
            wakeTime: wakeTime,
            interruptions: interruptions,
            existingLogs: existing,
            editingLogID: log.id
        )

        log.bedtime = bedtime
        log.wakeTime = wakeTime
        log.durationMinutes = duration
        log.dayKey = SleepCalculationService.logicalWakeDayKey(wakeTime: wakeTime, timeZone: timeZone).rawValue
        log.qualityRating = qualityRating.map { min(max($0, 1), 5) }
        log.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        log.interruptions = interruptions
        log.updatedAt = .now
        try context.save()
    }

    static func deleteLog(_ log: SleepLog, in context: ModelContext) throws {
        context.delete(log)
        try context.save()
    }

    // MARK: - Deduplicated HealthKit Import

    /// يدمج الجلسات المستوردة من HealthKit بأمان:
    /// - يمنع التكرار عبر `healthKitUUID`.
    /// - يحترم السجلات اليدوية ولا يستبدلها أو يتداخل معها.
    @discardableResult
    static func mergeHealthKitSessions(
        _ sessions: [HealthKitSleepSession],
        timeZone: TimeZone = .current,
        in context: ModelContext
    ) throws -> ImportSummary {
        var existingLogs = try context.fetch(FetchDescriptor<SleepLog>())
        var summary = ImportSummary()

        for session in sessions {
            // 1. مطابقة المعرّف الفريد للجلسة المستوردة مسبقاً
            if let existing = existingLogs.first(where: { $0.healthKitUUID == session.sessionKey }) {
                let netMinutes = max(
                    SleepCalculationService.minimumDurationMinutes,
                    session.netSleepMinutes
                )
                if existing.bedtime != session.bedtime
                    || existing.wakeTime != session.wakeTime
                    || existing.durationMinutes != netMinutes
                    || existing.stagesSummary != session.stagesSummary {
                    existing.bedtime = session.bedtime
                    existing.wakeTime = session.wakeTime
                    existing.durationMinutes = netMinutes
                    existing.dayKey = SleepCalculationService.logicalWakeDayKey(wakeTime: session.wakeTime, timeZone: timeZone).rawValue
                    existing.externalSourceName = session.sourceName
                    existing.interruptions = session.interruptions
                    existing.stagesSummary = session.stagesSummary
                    existing.updatedAt = .now
                    summary.updated += 1
                }
                continue
            }

            // 2. منع التداخل مع السجلات اليدوية أو المستوردة الأخرى
            let hasOverlap = existingLogs.contains {
                SleepCalculationService.rangesOverlap(
                    startA: session.bedtime,
                    endA: session.wakeTime,
                    startB: $0.bedtime,
                    endB: $0.wakeTime
                )
            }
            if hasOverlap {
                summary.skippedOverlaps += 1
                continue
            }

            let dayKey = SleepCalculationService.logicalWakeDayKey(wakeTime: session.wakeTime, timeZone: timeZone).rawValue
            let newLog = SleepLog(
                dayKey: dayKey,
                bedtime: session.bedtime,
                wakeTime: session.wakeTime,
                durationMinutes: session.netSleepMinutes,
                qualityRating: nil,
                notes: "",
                source: .appleHealth,
                externalSourceName: session.sourceName,
                healthKitUUID: session.sessionKey,
                interruptions: session.interruptions,
                stagesSummary: session.stagesSummary
            )
            context.insert(newLog)
            existingLogs.append(newLog)
            summary.added += 1
        }

        if summary.added > 0 || summary.updated > 0 {
            try context.save()
        }
        return summary
    }

    // MARK: - Sleep Schedule

    @discardableResult
    static func ensureDefaultSchedule(in context: ModelContext) -> SleepSchedule {
        let existing = (try? context.fetch(FetchDescriptor<SleepSchedule>())) ?? []
        if let defaultSched = existing.first(where: { $0.weekday == nil }) {
            return defaultSched
        }
        let created = SleepSchedule(weekday: nil)
        context.insert(created)
        try? context.save()
        return created
    }

    static func upsertSchedule(
        weekday: Int?,
        bedtimeMinutes: Int,
        wakeTimeMinutes: Int,
        reminderEnabled: Bool,
        reminderLeadMinutes: Int,
        isEnabled: Bool,
        in context: ModelContext
    ) throws -> SleepSchedule {
        let existing = try context.fetch(FetchDescriptor<SleepSchedule>())
        let duration = SleepCalculationService.durationBetween(
            bedtimeMinutes: bedtimeMinutes,
            wakeMinutes: wakeTimeMinutes
        )

        if let target = existing.first(where: { $0.weekday == weekday }) {
            target.targetBedtimeMinutes = SleepSchedule.normalizeMinutes(bedtimeMinutes)
            target.targetWakeTimeMinutes = SleepSchedule.normalizeMinutes(wakeTimeMinutes)
            target.targetDurationMinutes = duration
            target.bedtimeReminderEnabled = reminderEnabled
            target.bedtimeReminderLeadMinutes = max(0, min(180, reminderLeadMinutes))
            target.isEnabled = isEnabled
            target.updatedAt = .now
            try context.save()
            return target
        }

        let created = SleepSchedule(
            weekday: weekday,
            targetBedtimeMinutes: bedtimeMinutes,
            targetWakeTimeMinutes: wakeTimeMinutes,
            targetDurationMinutes: duration,
            bedtimeReminderEnabled: reminderEnabled,
            bedtimeReminderLeadMinutes: reminderLeadMinutes,
            isEnabled: isEnabled
        )
        context.insert(created)
        try context.save()
        return created
    }

    // MARK: - Habit Links

    static func setHabitLink(habitID: UUID, role: SleepHabitRole?, in context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<SleepHabitLink>())
        if let current = existing.first(where: { $0.habitID == habitID }) {
            if let role {
                current.role = role
            } else {
                context.delete(current)
            }
        } else if let role {
            context.insert(SleepHabitLink(habitID: habitID, role: role))
        }
        try context.save()
    }
}
