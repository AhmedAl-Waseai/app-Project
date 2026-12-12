import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension Notification.Name {
    static let plannerScheduleDidChange = Notification.Name("personalos.planner.scheduleDidChange")
}

/// حمولة السحب والإفلات الموحّدة بين المخطط اليومي وقائمة المهام والعادات على macOS.
nonisolated struct PlannerDragPayload: Codable, Hashable, Sendable, Transferable {
    static let wirePrefix = "POS2_PLANNER_DRAG:"

    let entityID: UUID
    let kind: PlannerBlockKind
    let title: String
    /// المدة المعروفة فقط (تبقى `nil` إن لم تكن محددة مسبقاً حتى لا نخترع مدة).
    let knownDurationMinutes: Int?
    let currentStartMinute: Int?
    let isDone: Bool

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .utf8PlainText) { payload in
            let data = try JSONEncoder().encode(payload)
            let string = wirePrefix + data.base64EncodedString()
            return Data(string.utf8)
        } importing: { data in
            guard let raw = String(data: data, encoding: .utf8),
                  let decoded = PlannerDragPayload.decode(from: raw) else {
                throw CocoaError(.coderReadCorrupt)
            }
            return decoded
        }
    }

    var encodedString: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return Self.wirePrefix + data.base64EncodedString()
    }

    static func decode(from string: String) -> PlannerDragPayload? {
        guard string.hasPrefix(wirePrefix) else { return nil }
        let base64 = String(string.dropFirst(wirePrefix.count))
        guard let data = Data(base64Encoded: base64) else { return nil }
        return try? JSONDecoder().decode(PlannerDragPayload.self, from: data)
    }
}

/// نتيجة فحص صلاحية الإفلات والتعارضات وساعات الهدوء/النوم قبل الحفظ.
nonisolated struct PlannerDropEvaluation: Equatable, Sendable {
    let isValid: Bool
    let targetStartMinute: Int
    let effectiveCheckDurationMinutes: Int
    let conflicts: [PlannerConflict]
    let overlapsQuietOrSleep: Bool
    let quietWindowDescription: String?
    let validationError: String?

    var requiresConfirmation: Bool {
        isValid && (!conflicts.isEmpty || overlapsQuietOrSleep)
    }

    var warningSummary: String? {
        guard isValid else { return validationError }
        var parts: [String] = []
        if !conflicts.isEmpty {
            let names = conflicts.map { "«\($0.secondTitle)» (\($0.overlapMinutes) د)" }.joined(separator: "، ")
            parts.append("يتعارض الموعد المقترح مع: \(names)")
        }
        if overlapsQuietOrSleep {
            let desc = quietWindowDescription ?? "ساعات الهدوء والنوم"
            parts.append("يقع الموعد ضمن \(desc)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// محرك التحقق من صلاحية السحب والإفلات والتعارضات الزمنية دون تعديل بيانات المستخدم تلقائياً.
enum PlannerDropValidator {

    static func evaluateDrop(
        payload: PlannerDragPayload,
        targetStartMinute: Int,
        forDay day: DayKey,
        existingBlocks: [PlannerTimeBlock],
        preferences: PlanningPreferences = .default,
        sleepLogs: [SleepLog] = [],
        defaults: UserDefaults = .standard
    ) -> PlannerDropEvaluation {
        guard (0..<1440).contains(targetStartMinute) else {
            return PlannerDropEvaluation(
                isValid: false,
                targetStartMinute: targetStartMinute,
                effectiveCheckDurationMinutes: 0,
                conflicts: [],
                overlapsQuietOrSleep: false,
                quietWindowDescription: nil,
                validationError: "الوقت المحدد خارج نطاق اليوم (00:00 – 23:59)."
            )
        }

        let clampedStart = min(max(targetStartMinute, 0), 1425)
        let defaultDuration = payload.kind == .habit
            ? DailyPlannerEngine.defaultHabitDurationMinutes
            : DailyPlannerEngine.defaultTaskDurationMinutes
        let checkDuration = DailyPlannerEngine.clampDuration(payload.knownDurationMinutes ?? defaultDuration)
        let targetEnd = min(1440, clampedStart + checkDuration)

        // فحص التداخل مع الكتل الأخرى (باستثناء العنصر المسحوب نفسه)
        var conflicts: [PlannerConflict] = []
        for block in existingBlocks where block.entityID != payload.entityID {
            let overlapStart = max(clampedStart, block.startMinute)
            let overlapEnd = min(targetEnd, block.endMinute)
            let overlap = overlapEnd - overlapStart
            if overlap > 0 {
                conflicts.append(
                    PlannerConflict(
                        id: "drop-\(payload.entityID.uuidString)::\(block.id)",
                        firstTitle: payload.title,
                        secondTitle: block.title,
                        overlapMinutes: overlap,
                        startMinute: overlapStart,
                        endMinute: overlapEnd
                    )
                )
            }
        }

        // فحص ساعات الهدوء والنوم
        let quietCheck = checkQuietOrSleepOverlap(
            startMinute: clampedStart,
            endMinute: targetEnd,
            day: day,
            sleepLogs: sleepLogs,
            preferences: preferences,
            defaults: defaults
        )

        return PlannerDropEvaluation(
            isValid: true,
            targetStartMinute: clampedStart,
            effectiveCheckDurationMinutes: checkDuration,
            conflicts: conflicts,
            overlapsQuietOrSleep: quietCheck.overlaps,
            quietWindowDescription: quietCheck.description,
            validationError: nil
        )
    }

    static func checkQuietOrSleepOverlap(
        startMinute: Int,
        endMinute: Int,
        day: DayKey,
        sleepLogs: [SleepLog],
        preferences: PlanningPreferences,
        defaults: UserDefaults
    ) -> (overlaps: Bool, description: String?) {
        guard preferences.respectQuietHours else { return (false, nil) }

        let quietWindow: (start: Int, end: Int, label: String)? = {
            if defaults.bool(forKey: AppSettingsKeys.quietHoursEnabled) {
                let start = defaults.integer(forKey: AppSettingsKeys.quietStartMinutes)
                let end = defaults.integer(forKey: AppSettingsKeys.quietEndMinutes)
                if start != end {
                    return (
                        start,
                        end,
                        "ساعات الهدوء (\(DailyPlannerEngine.formattedTime(start)) – \(DailyPlannerEngine.formattedTime(end)))"
                    )
                }
            }
            if sleepLogs.first(where: { $0.dayKey == day.rawValue }) != nil {
                return (22 * 60 + 30, 6 * 60, "فترة النوم المعتادة")
            }
            return nil
        }()

        guard let window = quietWindow else { return (false, nil) }

        let overlaps: Bool
        if window.start < window.end {
            // نافذة نهارية/مسائية لا تعبر منتصف الليل
            overlaps = max(startMinute, window.start) < min(endMinute, window.end)
        } else {
            // نافذة تعبر منتصف الليل (مثل 22:30 إلى 06:00)
            let overlapsLate = max(startMinute, window.start) < min(endMinute, 1440)
            let overlapsEarly = max(startMinute, 0) < min(endMinute, window.end)
            overlaps = overlapsLate || overlapsEarly
        }

        return (overlaps, overlaps ? window.label : nil)
    }
}

/// خدمة حفظ إعادة الجدولة عبر مصادر البيانات الأصلية فقط —
/// لا تسجل `ActivityEvent` ولا تمنح XP ولا تغيّر الموعد النهائي أو تخترع مدة غير موجودة.
enum PlannerScheduleService {

    static func rescheduleTask(
        _ taskID: UUID,
        toStartMinute startMinute: Int,
        defaults: UserDefaults = .standard
    ) {
        DailyPlannerEngine.rescheduleTaskPreservingDuration(
            taskID,
            startMinute: startMinute,
            defaults: defaults
        )
        NotificationCenter.default.post(name: .plannerScheduleDidChange, object: taskID)
    }

    static func unscheduleTask(
        _ taskID: UUID,
        defaults: UserDefaults = .standard
    ) {
        DailyPlannerEngine.unscheduleTask(taskID, defaults: defaults)
        NotificationCenter.default.post(name: .plannerScheduleDidChange, object: taskID)
    }

    @MainActor
    static func rescheduleHabit(
        _ habit: Habit,
        toStartMinute startMinute: Int
    ) {
        let clamped = min(max(startMinute, 0), 1425)
        habit.reminderMinutes = clamped
        NotificationCenter.default.post(name: .plannerScheduleDidChange, object: habit.id)
    }

    @MainActor
    static func unscheduleHabit(_ habit: Habit) {
        habit.reminderMinutes = nil
        NotificationCenter.default.post(name: .plannerScheduleDidChange, object: habit.id)
    }
}
