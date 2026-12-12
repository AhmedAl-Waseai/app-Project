import Foundation

nonisolated struct BackupIntegrityMetadata: Codable, Equatable, Sendable {
    var algorithm: String = "SHA256"
    var checksumSHA256: String
    var recordCounts: [String: Int]
}

/// شكل ملف النسخة الاحتياطية (JSON). منفصل عن نماذج SwiftData عمداً حتى
/// يبقى الملف مقروءاً مهما تغيّر المخطط لاحقاً.
nonisolated struct BackupFile: Codable, Sendable {
    static let formatName = "personal-os-backup"
    static let currentVersion = 10

    var format: String
    var version: Int
    var exportedAt: Date
    /// الإصدار 10: بيانات الميتاداتا والتحقق من السلامة (اختيارية للتوافق الكامل مع v1–v9).
    var schemaVersion: Int?
    var appVersion: String?
    var sections: [String]?
    var integrity: BackupIntegrityMetadata?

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
    /// الإصدار 5: النماذج المالية السبعة وإعداداتها. اختيارية للتوافق مع v1-v4.
    var financeAccounts: [BackupFinanceAccount]?
    var financeCategories: [BackupFinanceCategory]?
    var financeTransactions: [BackupFinanceTransaction]?
    var financeDayStatuses: [BackupFinanceDayStatus]?
    var financeCategorizationRules: [BackupFinanceCategorizationRule]?
    var financeBudgets: [BackupFinanceBudget]?
    var financeObligations: [BackupFinanceObligation]?
    /// الإصدار 8: المعاملات المتكررة والديون وأهداف الادخار. اختيارية للتوافق مع v1-v7.
    var financeRecurringRules: [BackupFinanceRecurringRule]?
    var financeDebts: [BackupFinanceDebt]?
    var financeDebtPayments: [BackupFinanceDebtPayment]?
    var financeSavingsGoals: [BackupFinanceSavingsGoal]?
    /// الإصدار 6: الإعدادات الذكية للعادات، الجلسات المنفصلة، المكتبة الشخصية، الأذكار، التعافي، السجل الموحد، ومعاملات المكافآت.
    var smartHabitProfiles: [String: SmartHabitProfile]?
    var habitSessionLogs: [String: [String: DailyHabitSessionLog]]?
    var habitSessionRecords: [HabitSessionRecord]?
    var libraryBooks: [LibraryBook]?
    var readingSessions: [ReadingSessionRecord]?
    var adhkarSessions: [AdhkarSessionRecord]?
    var recoveryProfiles: [String: BadHabitRecoveryProfile]?
    var recoveryEvents: [String: [BadHabitRecoveryEvent]]?
    var activityEvents: [ActivityEvent]?
    var rewardTransactions: [RewardTransaction]?
    /// إعدادات التطبيق الأساسية (اللغة، المظهر، ساعات الهدوء، الخصوصية، التذكيرات).
    var appSettings: BackupAppSettings?
    /// الإصدار 9 (جاهزية 2.0): التعلّم والمعرفة، المراجعات، التركيز، توسعات المالية، والمجموعات.
    var learningCourses: [LearningCourse]?
    var knowledgeEntries: [KnowledgeEntry]?
    var analyticsReviews: [WeeklyReviewEntry]?
    var focusSessions: [FocusSessionRecord]?
    var financeSavingsGoalLinks: [String: String]?
    var financeCurrencyRates: [CurrencyExchangeRate]?
    var collections: [PersonalCollection]?
    /// الإصدار 10: ذكاء المهام (المهام الفرعية/التكرار/الاعتماديات)، أوزان الأهداف، وتفضيلات التخطيط اليومي.
    var taskIntelligence: [String: TaskIntelligenceMeta]?
    var goalSignalWeights: [String: GoalSignalWeights]?
    var planningPreferences: PlanningPreferences?
    /// المرحلة 5B–5C: صندوق النوايا، أسباب التعثر، ملخصات المساء، ومسودات التخطيط الأسبوعي.
    var intentionsInbox: [IntentionItem]?
    var executionReflections: [ExecutionReflectionEntry]?
    var eveningReviews: [EveningReviewSnapshot]?
    var weeklyPlanDrafts: [WeeklyPlanDraft]?
}

nonisolated struct BackupAppSettings: Codable, Equatable, Sendable {
    var languageRaw: String?
    var visualThemeRaw: String?
    var appearanceRaw: String?
    var textSizeRaw: String?
    var gamificationEnabled: Bool?
    var virtualGardenEnabled: Bool?
    var quietHoursEnabled: Bool?
    var quietStartMinutes: Int?
    var quietEndMinutes: Int?
    var financePrivacyLockEnabled: Bool?
    var financeHideAmounts: Bool?
    var widgetHideTitles: Bool?
    var notificationSoundID: String?
    var adhkarNotificationSoundID: String?
    var adhkarMorningEnabled: Bool?
    var adhkarMorningMinutes: Int?
    var adhkarEveningEnabled: Bool?
    var adhkarEveningMinutes: Int?
    var weeklyReviewRestWeekday: Int?
    /// الإصدار 10: إعدادات إضافية للملف الشخصي، المالية، وتخطيط الواجهة.
    var userDisplayName: String?
    var busyDayKey: String?
    var dashboardCardOrder: String?
    var hiddenDashboardCards: String?
    var sectionOrder: String?
    var financeIncomePattern: String?
    var financeCurrencyCode: String?
    var financeEmergencyTarget: Double?
    var financeObligationRemindersEnabled: Bool?
    var financeObligationReminderDaysBefore: Int?
    var financeObligationReminderMinutes: Int?
    var financeObligationReminderIncludeAmount: Bool?
    var pinnedMainGoalID: String?
    var dashboardCollapsedTimelinePeriods: String?
    var weekStartWeekdayOverride: Int?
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
    /// الإصدار 5: تثبيت في أولويات اليوم.
    var isPriorityToday: Bool?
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
    /// الإصدار 5: بيانات التخطيط والأولوية والأيقونة من UserDefaults.
    var reminderMinutes: Int?
    var estimatedMinutes: Int?
    var isPriorityToday: Bool?
    var iconSymbol: String?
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

nonisolated struct BackupFinanceAccount: Codable, Sendable {
    var id: UUID
    var name: String
    var kindRaw: String
    var initialBalance: Double
    var isArchived: Bool
    var sortOrder: Int
    var createdAt: Date
}

nonisolated struct BackupFinanceCategory: Codable, Sendable {
    var id: UUID
    var key: String
    var nameAr: String
    var nameEn: String
    var kindRaw: String
    var icon: String
    var colorName: String
    var parentCategoryID: UUID?
    var keywordsRaw: String
    var isSystem: Bool
    var isUncategorized: Bool
    var sortOrder: Int
    var createdAt: Date
}

nonisolated struct BackupFinanceTransaction: Codable, Sendable {
    var id: UUID
    var typeRaw: String
    var statusRaw: String
    var amount: Double
    var date: Date
    var dayKey: String
    var title: String
    var notes: String
    var categoryID: UUID?
    var subcategoryName: String
    var accountID: UUID?
    var targetAccountID: UUID?
    var workType: String
    var jobsCount: Int?
    var hoursWorked: Double?
    var wasAutoCategorized: Bool
    /// الإصدار 8 (F4): اختيارية للتوافق مع النسخ السابقة.
    var recurringRuleID: UUID?
    var generatedKey: String?
    var createdAt: Date
    var updatedAt: Date
}

nonisolated struct BackupFinanceDayStatus: Codable, Sendable {
    var id: UUID
    var dayKey: String
    var statusRaw: String
    var notes: String
    var updatedAt: Date
}

nonisolated struct BackupFinanceCategorizationRule: Codable, Sendable {
    var id: UUID
    var normalizedKeyword: String
    var categoryID: UUID
    var transactionTypeRaw: String
    var hitCount: Int
    var updatedAt: Date
}

nonisolated struct BackupFinanceBudget: Codable, Sendable {
    var id: UUID
    var categoryID: UUID
    var monthlyLimit: Double
    var isEnabled: Bool
    var updatedAt: Date
}

nonisolated struct BackupFinanceObligation: Codable, Sendable {
    var id: UUID
    var title: String
    var amount: Double
    var dueDate: Date
    var categoryID: UUID?
    var isPaid: Bool
    var createdAt: Date
    /// الإصدار 7: حقول الالتزامات الذكية. اختيارية ليبقى استيراد v1-v6 سليماً.
    var paidTransactionID: UUID?
    var accountID: UUID?
    var recurrenceRaw: String?
    var recurrenceAnchorDay: Int?
    var generatedFromID: UUID?
}

nonisolated struct BackupFinanceRecurringRule: Codable, Sendable {
    var id: UUID
    var title: String
    var amount: Double
    var typeRaw: String
    var categoryID: UUID?
    var accountID: UUID?
    var targetAccountID: UUID?
    var frequencyRaw: String
    var anchorDay: Int
    var startDate: Date
    var endDate: Date?
    var lastGeneratedDayKey: String
    var requiresConfirmation: Bool
    var isEnabled: Bool
    var createdAt: Date
}

nonisolated struct BackupFinanceDebt: Codable, Sendable {
    var id: UUID
    var personName: String
    var directionRaw: String
    var principal: Double
    var dueDate: Date?
    var notes: String
    var isSettled: Bool
    var createdAt: Date
}

nonisolated struct BackupFinanceDebtPayment: Codable, Sendable {
    var id: UUID
    var debtID: UUID
    var amount: Double
    var date: Date
    var accountID: UUID?
    var transactionID: UUID?
    var notes: String
}

nonisolated struct BackupFinanceSavingsGoal: Codable, Sendable {
    var id: UUID
    var title: String
    var targetAmount: Double
    var targetDate: Date?
    var linkedAccountID: UUID?
    var manualSaved: Double
    var createdAt: Date
    var isCompleted: Bool
}
