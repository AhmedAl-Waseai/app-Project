import Foundation
import SwiftData

/// النسخة 1 من قاعدة البيانات: الشكل القديم قبل إدخال اليوم المنطقي وفترات الجدول.
///
/// نُبقي نسخة مجمّدة من النماذج هنا حتى تستطيع SwiftData مطابقة المخازن
/// الموجودة وترحيلها إلى V2 دون فقدان بيانات.
enum AppSchemaV1: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(1, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [Habit.self, HabitLog.self, ItemGroup.self, DailyTask.self]
    }

    @Model
    final class Habit {
        var id: UUID = UUID()
        var name: String = ""
        var icon: String = "star.fill"
        var colorName: String = "blue"
        var createdAt: Date = Date.now
        var targetWeekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
        var reminderMinutes: Int? = nil
        var identity: String = ""
        var cue: String = ""
        var minimumVersion: String = ""
        var groupID: UUID? = nil

        @Relationship(deleteRule: .cascade, inverse: \HabitLog.habit)
        var logs: [HabitLog] = []

        init() {}
    }

    @Model
    final class HabitLog {
        var id: UUID = UUID()
        var date: Date = Date.now
        var habit: Habit?

        init() {}
    }
}

/// النسخة 2: اليوم المنطقي `DayKey` وفترات الجدول التاريخية.
///
/// مُجمّدة عمداً: نُبقي قائمة النماذج كما كانت لحظة V2 حتى لا تتغيّر
/// بصمة المخطط عند إضافة الأهداف في V3، فتبقى المخازن القديمة قابلة للفتح.
enum AppSchemaV2: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(2, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self, DailyTask.self]
    }
}

/// النسخة 3: إضافة الأهداف وروابطها بالمهام.
///
/// مُجمّدة عمداً بقائمة صريحة: V4 أضافت كيانات جديدة إلى `AppSchema.models`،
/// ولو بقيت V3 تشير إليها لتغيّرت بصمتها ولم تعد المخازن القديمة قابلة للفتح.
enum AppSchemaV3: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(3, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [
            Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self,
            DailyTask.self, Goal.self, GoalTaskLink.self
        ]
    }
}

/// النسخة 4: العادات بعدد، ملاحظات الأيام، وأولوية المهام.
///
/// مُجمّدة عمداً بقائمة صريحة: V5 أضافت كيانات تتبع النوم إلى `AppSchema.models`،
/// ولو بقيت V4 تشير إليها لتغيّرت بصمتها ولم تعد المخازن القديمة قابلة للفتح.
enum AppSchemaV4: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(4, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [
            Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self,
            DailyTask.self, Goal.self, GoalTaskLink.self,
            HabitConfig.self, HabitProgressEntry.self, TaskMeta.self
        ]
    }
}

/// النسخة 5: وحدة تتبع النوم (`SleepLog`, `SleepSchedule`, `SleepHabitLink`).
///
/// مُجمّدة عمداً بقائمة صريحة: V6 أضافت كيانات المالية إلى `AppSchema.models`.
enum AppSchemaV5: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(5, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [
            Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self,
            DailyTask.self, Goal.self, GoalTaskLink.self,
            HabitConfig.self, HabitProgressEntry.self, TaskMeta.self,
            SleepLog.self, SleepSchedule.self, SleepHabitLink.self
        ]
    }
}

/// النسخة 6: محرك المالية المتقدم (الحسابات، التصنيفات، المعاملات، حالة اليوم، القواعد الذكية، الميزانيات، والالتزامات).
///
/// مُجمّدة عمداً: V7 أضافت حقول الالتزام الذكية، فبقيت نسخة V6 من
/// `FinanceObligation` هنا بالشكل القديم حتى تبقى المخازن القديمة قابلة للفتح.
enum AppSchemaV6: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(6, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [
            Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self,
            DailyTask.self, Goal.self, GoalTaskLink.self,
            HabitConfig.self, HabitProgressEntry.self, TaskMeta.self,
            SleepLog.self, SleepSchedule.self, SleepHabitLink.self,
            FinanceAccount.self, FinanceCategory.self, AppSchemaV7.FinanceTransaction.self,
            FinanceDayStatus.self, FinanceCategorizationRule.self, FinanceBudget.self,
            AppSchemaV6.FinanceObligation.self
        ]
    }

    /// نسخة مجمّدة من نموذج الالتزام كما كان في V6 (قبل حقول F3).
    @Model
    final class FinanceObligation {
        var id: UUID = UUID()
        var title: String = ""
        var amount: Double = 0
        var dueDate: Date = Date.now
        var categoryID: UUID? = nil
        var isPaid: Bool = false
        var createdAt: Date = Date.now

        init(
            id: UUID = UUID(),
            title: String,
            amount: Double,
            dueDate: Date = .now,
            categoryID: UUID? = nil,
            isPaid: Bool = false,
            createdAt: Date = .now
        ) {
            self.id = id
            self.title = title
            self.amount = max(0, amount)
            self.dueDate = dueDate
            self.categoryID = categoryID
            self.isPaid = isPaid
            self.createdAt = createdAt
        }
    }
}

/// النسخة 7: الالتزامات الذكية (الدفع، الحساب، التكرار، ومنع التوليد المزدوج).
///
/// مُجمّدة عمداً بقائمة صريحة: V8 أضافت حقلي التكرار على `FinanceTransaction` ونموذج `FinanceRecurringRule`.
enum AppSchemaV7: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(7, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [
            Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self,
            DailyTask.self, Goal.self, GoalTaskLink.self,
            HabitConfig.self, HabitProgressEntry.self, TaskMeta.self,
            SleepLog.self, SleepSchedule.self, SleepHabitLink.self,
            FinanceAccount.self, FinanceCategory.self, AppSchemaV7.FinanceTransaction.self,
            FinanceDayStatus.self, FinanceCategorizationRule.self, FinanceBudget.self,
            FinanceObligation.self
        ]
    }

    /// نسخة مجمّدة من نموذج المعاملة كما كان في V6–V7 (قبل حقول F4 `recurringRuleID` و`generatedKey`).
    @Model
    final class FinanceTransaction {
        var id: UUID = UUID()
        var typeRaw: String = FinanceTransactionType.expense.rawValue
        var statusRaw: String = FinanceConfirmationStatus.confirmed.rawValue
        var amount: Double = 0
        var date: Date = Date.now
        var dayKey: String = ""
        var title: String = ""
        var notes: String = ""
        var categoryID: UUID? = nil
        var subcategoryName: String = ""
        var accountID: UUID? = nil
        var targetAccountID: UUID? = nil
        var workType: String = ""
        var jobsCount: Int? = nil
        var hoursWorked: Double? = nil
        var wasAutoCategorized: Bool = false
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        init(
            id: UUID = UUID(),
            type: FinanceTransactionType,
            status: FinanceConfirmationStatus = .confirmed,
            amount: Double,
            date: Date = .now,
            dayKey: String? = nil,
            title: String,
            notes: String = "",
            categoryID: UUID? = nil,
            subcategoryName: String = "",
            accountID: UUID? = nil,
            targetAccountID: UUID? = nil,
            workType: String = "",
            jobsCount: Int? = nil,
            hoursWorked: Double? = nil,
            wasAutoCategorized: Bool = false,
            createdAt: Date = .now,
            updatedAt: Date = .now
        ) {
            self.id = id
            self.typeRaw = type.rawValue
            self.statusRaw = status.rawValue
            self.amount = max(0, amount)
            self.date = date
            self.dayKey = dayKey ?? DayKey(date: date, timeZone: Calendar.gregorian().timeZone).rawValue
            self.title = title
            self.notes = notes
            self.categoryID = categoryID
            self.subcategoryName = subcategoryName
            self.accountID = accountID
            self.targetAccountID = targetAccountID
            self.workType = workType
            self.jobsCount = jobsCount
            self.hoursWorked = hoursWorked
            self.wasAutoCategorized = wasAutoCategorized
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }
    }
}

/// النسخة 8 (F4): المعاملات المتكررة (`FinanceRecurringRule` وحقول التوليد في `FinanceTransaction`).
///
/// مُجمّدة عمداً بقائمة صريحة: V9 أضافت كيانات الديون والسلف.
enum AppSchemaV8: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(8, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [
            Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self,
            DailyTask.self, Goal.self, GoalTaskLink.self,
            HabitConfig.self, HabitProgressEntry.self, TaskMeta.self,
            SleepLog.self, SleepSchedule.self, SleepHabitLink.self,
            FinanceAccount.self, FinanceCategory.self, FinanceTransaction.self,
            FinanceDayStatus.self, FinanceCategorizationRule.self, FinanceBudget.self,
            FinanceObligation.self, FinanceRecurringRule.self
        ]
    }
}

/// النسخة 9 (F5): الديون والسلف (`FinanceDebt`, `FinanceDebtPayment`).
///
/// مُجمّدة عمداً بقائمة صريحة: V10 أضافت أهداف الادخار.
enum AppSchemaV9: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(9, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        [
            Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self,
            DailyTask.self, Goal.self, GoalTaskLink.self,
            HabitConfig.self, HabitProgressEntry.self, TaskMeta.self,
            SleepLog.self, SleepSchedule.self, SleepHabitLink.self,
            FinanceAccount.self, FinanceCategory.self, FinanceTransaction.self,
            FinanceDayStatus.self, FinanceCategorizationRule.self, FinanceBudget.self,
            FinanceObligation.self, FinanceRecurringRule.self,
            FinanceDebt.self, FinanceDebtPayment.self
        ]
    }
}

/// النسخة 10 (F6): أهداف الادخار (`FinanceSavingsGoal`).
///
/// إضافية فقط: كل الحقول لها قيم افتراضية، والانتقال من V9 خفيف.
enum AppSchemaV10: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(10, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        AppSchema.models
    }
}

enum AppMigrationPlan: SchemaMigrationPlan {
    nonisolated static var schemas: [any VersionedSchema.Type] {
        [
            AppSchemaV1.self, AppSchemaV2.self, AppSchemaV3.self, AppSchemaV4.self,
            AppSchemaV5.self, AppSchemaV6.self, AppSchemaV7.self, AppSchemaV8.self,
            AppSchemaV9.self, AppSchemaV10.self
        ]
    }

    nonisolated static var stages: [MigrationStage] {
        [
            .custom(
                fromVersion: AppSchemaV1.self,
                toVersion: AppSchemaV2.self,
                willMigrate: nil,
                didMigrate: { context in
                    try backfillV2(context: context)
                }
            ),
            .lightweight(
                fromVersion: AppSchemaV2.self,
                toVersion: AppSchemaV3.self
            ),
            .lightweight(
                fromVersion: AppSchemaV3.self,
                toVersion: AppSchemaV4.self
            ),
            .lightweight(
                fromVersion: AppSchemaV4.self,
                toVersion: AppSchemaV5.self
            ),
            .lightweight(
                fromVersion: AppSchemaV5.self,
                toVersion: AppSchemaV6.self
            ),
            .lightweight(
                fromVersion: AppSchemaV6.self,
                toVersion: AppSchemaV7.self
            ),
            .lightweight(
                fromVersion: AppSchemaV7.self,
                toVersion: AppSchemaV8.self
            ),
            .lightweight(
                fromVersion: AppSchemaV8.self,
                toVersion: AppSchemaV9.self
            ),
            .lightweight(
                fromVersion: AppSchemaV9.self,
                toVersion: AppSchemaV10.self
            )
        ]
    }

    /// يملأ الحقول الجديدة للسجلات القديمة.
    ///
    /// حدود معروفة: السجل القديم خزّن لحظة منتصف ليل محلي بلا منطقة زمنية
    /// أصلية. لذلك نعيد تفسيره بالمنطقة الزمنية الحالية عند الترحيل. هذا
    /// أفضل ما يمكن فعله؛ الأيام التي سُجّلت قبل تغيير منطقة الجهاز قد تنزاح.
    nonisolated static func backfillV2(context: ModelContext) throws {
        let calendar = Calendar.gregorian(timeZone: .current)

        let habits = try context.fetch(FetchDescriptor<Habit>())
        for habit in habits {
            if habit.createdDayKey.isEmpty {
                habit.createdDayKey = DayKey(date: habit.createdAt, timeZone: calendar.timeZone).rawValue
            }

            if habit.schedulePeriods.isEmpty {
                let start = DayKey(rawValue: habit.createdDayKey)
                    ?? DayKey(date: habit.createdAt, timeZone: calendar.timeZone)
                let period = HabitSchedulePeriod(
                    startDayKey: start,
                    weekdays: habit.targetWeekdays,
                    createdAt: habit.createdAt
                )
                context.insert(period)
                period.habit = habit
            }
        }

        let logs = try context.fetch(FetchDescriptor<HabitLog>())
        for log in logs where log.dayKey.isEmpty {
            log.dayKey = DayKey(date: log.date, timeZone: calendar.timeZone).rawValue
        }

        // إزالة التكرار القديم: نُبقي أقدم سجل لكل (عادة، يوم).
        var groups: [String: [HabitLog]] = [:]
        for log in logs {
            guard let habitID = log.habit?.id, let day = log.day else { continue }
            groups["\(habitID.uuidString)|\(day.rawValue)", default: []].append(log)
        }

        for (_, duplicates) in groups where duplicates.count > 1 {
            let ordered = duplicates.sorted { $0.date < $1.date }
            for extra in ordered.dropFirst() {
                context.delete(extra)
            }
        }

        try context.save()
    }
}
