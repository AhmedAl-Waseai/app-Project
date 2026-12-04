import Foundation
import SwiftData

@Model
final class Habit {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "star.fill"
    var colorName: String = "blue"
    var createdAt: Date = Date.now

    /// يوم الإنشاء المنطقي بنص `yyyy-MM-dd`، حتى لا يتغير يوم البداية
    /// إذا تغيّرت منطقة الجهاز الزمنية لاحقاً.
    var createdDayKey: String = ""

    /// أيام الأسبوع المستهدفة بنظام Calendar: 1 = الأحد ... 7 = السبت.
    /// هذا هو الجدول الحالي للعرض والتحرير؛ التاريخ الفعلي يُحل من الفترات.
    var targetWeekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]

    /// وقت التذكير اليومي بالدقائق من منتصف الليل. nil = بلا تذكير.
    var reminderMinutes: Int? = nil

    /// الهوية: «أنا شخص ...» — كل إنجاز يُعدّ تصويتاً لهذه الهوية (العادات الذرية).
    var identity: String = ""

    /// الإشارة: «بعد ما ... أسوّي ...» — ربط العادة بعادة موجودة أو وقت/مكان محدد.
    var cue: String = ""

    /// النسخة الصغيرة (قاعدة الدقيقتين) — تُستخدم في الأيام المزدحمة.
    var minimumVersion: String = ""

    /// مجموعة العادة (اختيارية). مرجع بالمعرّف وليس علاقة، لتبقى الوحدات مستقلة
    var groupID: UUID? = nil

    @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
    var logs: [HabitLog] = []

    /// فترات الجدول التاريخية. كل تعديل يضيف فترة بدلاً من مسح الماضي.
    @Relationship(deleteRule: .cascade, inverse: \HabitSchedulePeriod.habit)
    var schedulePeriods: [HabitSchedulePeriod] = []

    init(
        name: String,
        icon: String = "star.fill",
        colorName: String = "blue",
        targetWeekdays: [Int] = [1, 2, 3, 4, 5, 6, 7],
        groupID: UUID? = nil,
        createdAt: Date = .now,
        reminderMinutes: Int? = nil,
        identity: String = "",
        cue: String = "",
        minimumVersion: String = ""
    ) {
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.targetWeekdays = targetWeekdays
        self.groupID = groupID
        self.createdAt = createdAt
        self.createdDayKey = DayKey(date: createdAt).rawValue
        self.reminderMinutes = reminderMinutes
        self.identity = identity
        self.cue = cue
        self.minimumVersion = minimumVersion
    }
}
