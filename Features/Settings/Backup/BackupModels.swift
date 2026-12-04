import Foundation

/// شكل ملف النسخة الاحتياطية (JSON). منفصل عن نماذج SwiftData عمداً حتى
/// يبقى الملف مقروءاً مهما تغيّر المخطط لاحقاً.
nonisolated struct BackupFile: Codable, Sendable {
    static let formatName = "personal-os-backup"
    static let currentVersion = 4

    var format: String
    var version: Int
    var exportedAt: Date
    var groups: [BackupGroup]
    var habits: [BackupHabit]
    var tasks: [BackupTask]
    var goals: [BackupGoal]
    var goalLinks: [BackupGoalLink]
    /// الإصدار 3: الروتين، معالم الأهداف، وسجل المكافآت. اختيارية للتوافق مع v1/v2.
    var routines: [Routine]?
    var routineLogs: [String: RoutineDayLog]?
    var goalExtended: [String: GoalExtendedData]?
    var rewardState: RewardStoreState?
    /// الإصدار 4: سجلات النوم، جدول النوم، وربط العادات بالنوم. اختيارية للتوافق مع v1/v2/v3.
    var sleepLogs: [BackupSleepLog]?
    var sleepSchedules: [BackupSleepSchedule]?
    var sleepHabitLinks: [BackupSleepHabitLink]?
}

nonisolated struct BackupGroup: Codable, Sendable {
    var id: UUID
    var name: String
    var icon: String
    var colorName: String
    var sortOrder: Int
    var createdAt: Date
}

nonisolated struct BackupPeriod: Codable, Sendable {
    var startDayKey: String
    var weekdays: [Int]
}

nonisolated struct BackupProgress: Codable, Sendable {
    var dayKey: String
    var count: Int
    var note: String
}

nonisolated struct BackupHabit: Codable, Sendable {
    var id: UUID
    var name: String
    var icon: String
    var colorName: String
    var createdAt: Date
    var createdDayKey: String
    var targetWeekdays: [Int]
    var reminderMinutes: Int?
    var identity: String
    var cue: String
    var minimumVersion: String
    var groupID: UUID?
    var schedulePeriods: [BackupPeriod]
    var logDays: [String]
    /// الإصدار 2: عادة بعدد (nil = عادة نعم/لا). الحقول اختيارية فتبقى ملفات الإصدار 1 قابلة للاستيراد.
    var countTarget: Int?
    var countUnit: String?
    var progress: [BackupProgress]?
    /// الإصدار 3: نوع العادة، الأرشفة، الهدف الأسبوعي المرن، أيام الراحة، والتذكيرات الإضافية.
    var kindRaw: Int?
    var isArchived: Bool?
    var weeklyTarget: Int?
    var plannedRestWeekdays: [Int]?
    var extraReminders: [Int]?
}

nonisolated struct BackupTask: Codable, Sendable {
    var id: UUID
    var title: String
    var day: Date
    var isDone: Bool
    var completedAt: Date?
    var groupID: UUID?
    var createdAt: Date
    /// الإصدار 2: أولوية المهمة (0–3).
    var priority: Int?
}

nonisolated struct BackupGoal: Codable, Sendable {
    var id: UUID
    var title: String
    var details: String
    var targetDate: Date?
    var createdAt: Date
    var statusRaw: String
    var completedAt: Date?
}

nonisolated struct BackupGoalLink: Codable, Sendable {
    var id: UUID
    var goalID: UUID
    var taskID: UUID
    var createdAt: Date
}

nonisolated struct BackupSleepLog: Codable, Sendable {
    var id: UUID
    var dayKey: String
    var bedtime: Date
    var wakeTime: Date
    var durationMinutes: Int
    var qualityRating: Int?
    var notes: String
    var sourceRaw: String
    var externalSourceName: String
    var healthKitUUID: String?
    var interruptions: [SleepInterruption]?
    var stagesSummary: [SleepStageSummary]?
    var createdAt: Date
    var updatedAt: Date
}

nonisolated struct BackupSleepSchedule: Codable, Sendable {
    var id: UUID
    var weekday: Int?
    var targetBedtimeMinutes: Int
    var targetWakeTimeMinutes: Int
    var targetDurationMinutes: Int
    var bedtimeReminderEnabled: Bool
    var bedtimeReminderLeadMinutes: Int
    var isEnabled: Bool
    var updatedAt: Date
}

nonisolated struct BackupSleepHabitLink: Codable, Sendable {
    var id: UUID
    var habitID: UUID
    var roleRaw: String
    var createdAt: Date
}
