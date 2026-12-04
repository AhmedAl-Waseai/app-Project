import Foundation
import SwiftData

/// جدول النوم المستهدف (افتراضي لكل الأيام أو مخصص ليوم أسبوع محدد 1...7).
///
/// `weekday == nil` يمثل الجدول الافتراضي العام.
/// `weekday == 1...7` (بنظام Calendar: 1 = الأحد ... 7 = السبت) يمثل تخصيصاً لذلك اليوم.
@Model
final class SleepSchedule {
    var id: UUID = UUID()
    /// `nil` للجدول الافتراضي، أو `1...7` ليوم أسبوع محدد (يوم الاستيقاظ).
    var weekday: Int? = nil
    /// وقت النوم المستهدف بالدقائق من منتصف الليل (0..<1440)، مثلاً 23:00 = 1380.
    var targetBedtimeMinutes: Int = 23 * 60
    /// وقت الاستيقاظ المستهدف بالدقائق من منتصف الليل (0..<1440)، مثلاً 07:00 = 420.
    var targetWakeTimeMinutes: Int = 7 * 60
    /// المدة المستهدفة بالدقائق، مثلاً 480 دقيقة = 8 ساعات.
    var targetDurationMinutes: Int = 8 * 60
    /// تفعيل تذكير ما قبل النوم.
    var bedtimeReminderEnabled: Bool = true
    /// عدد الدقائق قبل موعد النوم المستهدف لإرسال التذكير (مثلاً 30 دقيقة).
    var bedtimeReminderLeadMinutes: Int = 30
    /// هل هذا التخصيص مفعّل؟
    var isEnabled: Bool = true
    var updatedAt: Date = Date.now

    init(
        id: UUID = UUID(),
        weekday: Int? = nil,
        targetBedtimeMinutes: Int = 23 * 60,
        targetWakeTimeMinutes: Int = 7 * 60,
        targetDurationMinutes: Int? = nil,
        bedtimeReminderEnabled: Bool = true,
        bedtimeReminderLeadMinutes: Int = 30,
        isEnabled: Bool = true,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.weekday = weekday
        let bed = Self.normalizeMinutes(targetBedtimeMinutes)
        let wake = Self.normalizeMinutes(targetWakeTimeMinutes)
        self.targetBedtimeMinutes = bed
        self.targetWakeTimeMinutes = wake
        self.targetDurationMinutes = targetDurationMinutes ?? Self.durationBetween(bedtimeMinutes: bed, wakeMinutes: wake)
        self.bedtimeReminderEnabled = bedtimeReminderEnabled
        self.bedtimeReminderLeadMinutes = max(0, min(180, bedtimeReminderLeadMinutes))
        self.isEnabled = isEnabled
        self.updatedAt = updatedAt
    }

    nonisolated static func normalizeMinutes(_ minutes: Int) -> Int {
        ((minutes % 1440) + 1440) % 1440
    }

    /// يحسب المدة المستهدفة بالدقائق مع معالجة عبور منتصف الليل.
    nonisolated static func durationBetween(bedtimeMinutes: Int, wakeMinutes: Int) -> Int {
        let bed = normalizeMinutes(bedtimeMinutes)
        let wake = normalizeMinutes(wakeMinutes)
        let diff = wake - bed
        return diff > 0 ? diff : diff + 1440
    }
}
