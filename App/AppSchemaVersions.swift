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
enum AppSchemaV6: VersionedSchema {
    nonisolated static let versionIdentifier = Schema.Version(6, 0, 0)

    nonisolated static var models: [any PersistentModel.Type] {
        AppSchema.models
    }
}

enum AppMigrationPlan: SchemaMigrationPlan {
    nonisolated static var schemas: [any VersionedSchema.Type] {
        [AppSchemaV1.self, AppSchemaV2.self, AppSchemaV3.self, AppSchemaV4.self, AppSchemaV5.self, AppSchemaV6.self]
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
