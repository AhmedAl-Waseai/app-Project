import Foundation
import SwiftData
import SwiftUI

// MARK: - أوضاع العرض الموحّدة على macOS

nonisolated enum MacTasksDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case list = "list"
    case table = "table"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: return "القائمة"
        case .table: return "الجدول"
        }
    }

    var systemImage: String {
        switch self {
        case .list: return "list.bullet"
        case .table: return "tablecells"
        }
    }
}

nonisolated enum MacGoalsDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case timeline = "timeline"
    case table = "table"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .timeline: return "الخط الزمني"
        case .table: return "الجدول"
        }
    }

    var systemImage: String {
        switch self {
        case .timeline: return "calendar.day.timeline.leading"
        case .table: return "tablecells"
        }
    }
}

nonisolated enum MacHabitsDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case list = "list"
    case table = "table"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: return "القائمة"
        case .table: return "الجدول"
        }
    }

    var systemImage: String {
        switch self {
        case .list: return "list.bullet"
        case .table: return "tablecells"
        }
    }
}

// MARK: - أعمدة الجداول وحفظها

nonisolated enum TasksTableColumn: String, CaseIterable, Identifiable, Codable, Sendable {
    case title
    case status
    case priority
    case dueDate
    case linkedGoal
    case createdAt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .title: return "العنوان"
        case .status: return "الحالة"
        case .priority: return "الأولوية"
        case .dueDate: return "تاريخ الاستحقاق"
        case .linkedGoal: return "الهدف المرتبط"
        case .createdAt: return "تاريخ الإنشاء"
        }
    }

    var isRequired: Bool { self == .title }

    static let defaultVisible: Set<TasksTableColumn> = Set(allCases)
}

nonisolated enum GoalsTableColumn: String, CaseIterable, Identifiable, Codable, Sendable {
    case name
    case status
    case progress
    case targetValue
    case deadline
    case milestones

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return "اسم الهدف"
        case .status: return "الحالة"
        case .progress: return "التقدم الفعلي"
        case .targetValue: return "القيمة الحالية / المستهدفة"
        case .deadline: return "الموعد النهائي"
        case .milestones: return "المعالم"
        }
    }

    var isRequired: Bool { self == .name }

    static let defaultVisible: Set<GoalsTableColumn> = Set(allCases)
}

nonisolated enum HabitsTableColumn: String, CaseIterable, Identifiable, Codable, Sendable {
    case name
    case schedule
    case todayStatus
    case consistency
    case recovery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return "العادة"
        case .schedule: return "التكرار / الجدول"
        case .todayStatus: return "حالة اليوم"
        case .consistency: return "الالتزام (14 يوماً)"
        case .recovery: return "مؤشر التعافي"
        }
    }

    var isRequired: Bool { self == .name }

    static let defaultVisible: Set<HabitsTableColumn> = Set(allCases)
}

enum TableColumnPreferencesStore {
    static func load<Column: RawRepresentable & CaseIterable & Hashable>(
        forKey key: String,
        defaultColumns: Set<Column>,
        defaults: UserDefaults = .standard
    ) -> Set<Column> where Column.RawValue == String {
        guard let rawList = defaults.stringArray(forKey: key) else {
            return defaultColumns
        }
        let parsed = Set(rawList.compactMap { Column(rawValue: $0) })
        return parsed.isEmpty ? defaultColumns : parsed
    }

    static func save<Column: RawRepresentable>(
        _ columns: Set<Column>,
        forKey key: String,
        defaults: UserDefaults = .standard
    ) where Column.RawValue == String {
        let rawList = columns.map(\.rawValue).sorted()
        defaults.set(rawList, forKey: key)
    }
}

// MARK: - جدول المهام (Tasks Table Engine)

nonisolated enum TaskTableStatusFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "الكل"
    case pending = "قيد التنفيذ"
    case overdue = "متأخرة"
    case completed = "مكتملة"

    var id: String { rawValue }
}

nonisolated enum TaskTableDateFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "كل التواريخ"
    case today = "اليوم"
    case thisWeek = "هذا الأسبوع"
    case overdue = "متأخرة"

    var id: String { rawValue }
}

nonisolated struct TaskTableRowModel: Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    let isDone: Bool
    let isOverdue: Bool
    let statusTitle: String
    let statusRank: Int
    let priorityRaw: Int
    let priorityTitle: String
    let dueDate: Date
    let linkedGoalTitle: String
    let createdAt: Date
    let knownDurationMinutes: Int?
    let scheduledStartMinute: Int?
}

enum TasksTableEngine {

    static func buildRows(
        tasks: [DailyTask],
        goals: [Goal],
        links: [GoalTaskLink],
        priorities: [UUID: TaskPriority],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> [TaskTableRowModel] {
        let goalsByID = Dictionary(uniqueKeysWithValues: goals.map { ($0.id, $0) })
        let linksByTaskID = Dictionary(links.map { ($0.taskID, $0.goalID) }, uniquingKeysWith: { first, _ in first })

        return tasks.map { task in
            let isOverdue = task.isOverdue(asOf: now, calendar: calendar)
            let statusTitle: String
            let statusRank: Int
            if task.isDone {
                statusTitle = "مكتملة"
                statusRank = 2
            } else if isOverdue {
                statusTitle = "متأخرة"
                statusRank = 0
            } else {
                statusTitle = "قيد التنفيذ"
                statusRank = 1
            }

            let priority = priorities[task.id] ?? .none
            let goalTitle = linksByTaskID[task.id].flatMap { goalsByID[$0]?.title } ?? "—"
            let meta = TaskPlanMetaStore.load(for: task.id, defaults: defaults)

            return TaskTableRowModel(
                id: task.id,
                title: task.title,
                isDone: task.isDone,
                isOverdue: isOverdue,
                statusTitle: statusTitle,
                statusRank: statusRank,
                priorityRaw: priority.rawValue,
                priorityTitle: priority.title,
                dueDate: task.day,
                linkedGoalTitle: goalTitle,
                createdAt: task.createdAt,
                knownDurationMinutes: meta.estimatedMinutes,
                scheduledStartMinute: meta.reminderMinutes
            )
        }
    }

    static func filter(
        _ rows: [TaskTableRowModel],
        statusFilter: TaskTableStatusFilter = .all,
        priorityFilter: TaskPriority? = nil,
        dateFilter: TaskTableDateFilter = .all,
        searchQuery: String = "",
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [TaskTableRowModel] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let startOfToday = calendar.startOfDay(for: now)
        let endOfWeek = calendar.date(byAdding: .day, value: 7, to: startOfToday) ?? startOfToday

        return rows.filter { row in
            switch statusFilter {
            case .all: break
            case .pending: if row.isDone || row.isOverdue { return false }
            case .overdue: if !row.isOverdue { return false }
            case .completed: if !row.isDone { return false }
            }

            if let priorityFilter, row.priorityRaw != priorityFilter.rawValue {
                return false
            }

            switch dateFilter {
            case .all: break
            case .today:
                if !calendar.isDate(row.dueDate, inSameDayAs: now) { return false }
            case .thisWeek:
                let dayStart = calendar.startOfDay(for: row.dueDate)
                if dayStart < startOfToday || dayStart > endOfWeek { return false }
            case .overdue:
                if !row.isOverdue { return false }
            }

            if !query.isEmpty {
                let matchesTitle = row.title.localizedStandardContains(query)
                let matchesGoal = row.linkedGoalTitle.localizedStandardContains(query)
                if !matchesTitle && !matchesGoal { return false }
            }

            return true
        }
    }

    // MARK: - إجراءات جماعية آمنة (لا تمنح XP ولا تسجل ActivityEvent)

    static func applyBulkPriority(
        _ priority: TaskPriority,
        to taskIDs: Set<UUID>,
        in context: ModelContext
    ) {
        for id in taskIDs {
            TaskPriorityService.set(priority, for: id, in: context)
        }
        try? context.save()
    }

    static func applyBulkReschedule(
        to targetDate: Date,
        taskIDs: Set<UUID>,
        tasks: [DailyTask],
        in context: ModelContext
    ) {
        for task in tasks where taskIDs.contains(task.id) {
            task.day = targetDate
        }
        try? context.save()
    }
}

// MARK: - جدول الأهداف (Goals Table Engine)

nonisolated enum GoalTableStatusFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "الكل"
    case active = "نشطة"
    case paused = "متوقفة"
    case completed = "مكتملة"
    case archived = "مؤرشفة"

    var id: String { rawValue }
}

nonisolated struct GoalTableRowModel: Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    let statusRaw: String
    let statusTitle: String
    let actualProgress: Double
    let progressLabel: String
    let targetValueLabel: String
    let targetSortValue: Double
    let deadline: Date?
    let deadlineSortKey: TimeInterval
    let milestonesCount: Int
    let milestonesDoneCount: Int
    let isOverdue: Bool
}

enum GoalsTableEngine {

    @MainActor
    static func buildRows(
        goals: [Goal],
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        defaults: UserDefaults = .standard
    ) -> [GoalTableRowModel] {
        goals.map { goal in
            let ext = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
            let progress = GoalIntelligenceEngine.weightedFraction(
                for: goal,
                tasks: tasks,
                links: links,
                habits: habits,
                extended: ext
            )
            let pct = Int((progress * 100).rounded())
            let targetLabel: String
            let targetSort: Double
            if let target = ext.target, target.targetValue > 0 {
                let unitSuffix = target.unit.isEmpty ? "" : " \(target.unit)"
                targetLabel = "\(Int(target.currentValue)) / \(Int(target.targetValue))\(unitSuffix)"
                targetSort = target.fraction
            } else {
                targetLabel = "—"
                targetSort = -1
            }

            let doneMilestones = ext.milestones.filter(\.isCompleted).count

            return GoalTableRowModel(
                id: goal.id,
                title: goal.title,
                statusRaw: goal.status.rawValue,
                statusTitle: goal.status.title,
                actualProgress: progress,
                progressLabel: "\(pct)٪",
                targetValueLabel: targetLabel,
                targetSortValue: targetSort,
                deadline: goal.targetDate,
                deadlineSortKey: goal.targetDate?.timeIntervalSinceReferenceDate ?? Date.distantFuture.timeIntervalSinceReferenceDate,
                milestonesCount: ext.milestones.count,
                milestonesDoneCount: doneMilestones,
                isOverdue: goal.isTargetOverdue()
            )
        }
    }

    static func filter(
        _ rows: [GoalTableRowModel],
        statusFilter: GoalTableStatusFilter = .all,
        onlyOverdue: Bool = false,
        searchQuery: String = ""
    ) -> [GoalTableRowModel] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return rows.filter { row in
            switch statusFilter {
            case .all: break
            case .active: if row.statusRaw != GoalStatus.active.rawValue { return false }
            case .paused: if row.statusRaw != GoalStatus.paused.rawValue { return false }
            case .completed: if row.statusRaw != GoalStatus.completed.rawValue { return false }
            case .archived: if row.statusRaw != GoalStatus.archived.rawValue { return false }
            }

            if onlyOverdue && !row.isOverdue {
                return false
            }

            if !query.isEmpty && !row.title.localizedStandardContains(query) {
                return false
            }

            return true
        }
    }

    /// تغيير حالة الأهداف بشكل جماعي آمن (لا يُسمح بإكمال الأهداف جماعياً لمنع منح XP غير حقيقي).
    @MainActor
    static func applySafeBulkStatus(
        _ status: GoalStatus,
        to goalIDs: Set<UUID>,
        goals: [Goal],
        in context: ModelContext
    ) {
        guard status != .completed else { return }
        for goal in goals where goalIDs.contains(goal.id) {
            _ = ActivityProgressEngine.setGoalStatus(goal, to: status, in: context)
        }
        try? context.save()
    }
}

// MARK: - جدول العادات (Habits Table Engine)

nonisolated enum HabitTableStatusFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "الكل"
    case scheduledToday = "مجدولة اليوم"
    case completedToday = "منجزة اليوم"
    case needsRecovery = "تحتاج تعافياً"
    case archived = "مؤرشفة"

    var id: String { rawValue }
}

nonisolated struct HabitTableRowModel: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let scheduleDescription: String
    let isDoneToday: Bool
    let isScheduledToday: Bool
    let todayStatusTitle: String
    let todayStatusRank: Int
    let consistencyPercent: Int?
    let consistencyLabel: String
    let consistencySortValue: Int
    let recoveryTitle: String
    let recoveryRank: Int
    let isArchived: Bool
}

enum HabitsTableEngine {

    @MainActor
    static func buildRows(
        habits: [Habit],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> [HabitTableRowModel] {
        let snapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: habits,
            today: today,
            calendar: calendar,
            defaults: defaults
        )

        return habits.map { habit in
            let isArchived = HabitManagementPersistence.isArchived(habit.id, defaults: defaults)
            let isScheduled = habit.existed(on: today) && habit.isScheduled(on: today) && !habit.isPaused(on: today)
            let isDone = habit.isCompleted(on: today)

            let todayStatusTitle: String
            let todayStatusRank: Int
            if isArchived {
                todayStatusTitle = "مؤرشفة"
                todayStatusRank = 4
            } else if habit.isPaused(on: today) {
                todayStatusTitle = "متوقفة"
                todayStatusRank = 3
            } else if !isScheduled {
                todayStatusTitle = "غير مجدولة اليوم"
                todayStatusRank = 2
            } else if isDone {
                todayStatusTitle = "منجزة"
                todayStatusRank = 0
            } else {
                todayStatusTitle = "متبقية"
                todayStatusRank = 1
            }

            let snap = snapshots[habit.id]
            let hasSufficient = snap?.recoveryReport.metrics.hasSufficientData ?? false
            let consistencyPct: Int? = hasSufficient
                ? Int(((snap?.smartReport.consistency.rate14Days ?? 0) * 100).rounded())
                : nil
            let consistencyLabel = consistencyPct.map { "\($0)٪" } ?? "بيانات غير كافية"

            let recoveryState = snap?.recoveryReport.state ?? .insufficientData
            let recoveryRank: Int = {
                switch recoveryState {
                case .missed, .recoverySuggested: return 0
                case .atRisk: return 1
                case .recovering: return 2
                case .onTrack, .recovered: return 3
                case .paused: return 4
                case .insufficientData: return 5
                }
            }()

            return HabitTableRowModel(
                id: habit.id,
                name: habit.name,
                scheduleDescription: habit.scheduleDescription,
                isDoneToday: isDone,
                isScheduledToday: isScheduled,
                todayStatusTitle: todayStatusTitle,
                todayStatusRank: todayStatusRank,
                consistencyPercent: consistencyPct,
                consistencyLabel: consistencyLabel,
                consistencySortValue: consistencyPct ?? -1,
                recoveryTitle: recoveryState.title,
                recoveryRank: recoveryRank,
                isArchived: isArchived
            )
        }
    }

    static func filter(
        _ rows: [HabitTableRowModel],
        statusFilter: HabitTableStatusFilter = .all,
        searchQuery: String = ""
    ) -> [HabitTableRowModel] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return rows.filter { row in
            switch statusFilter {
            case .all:
                if row.isArchived { return false }
            case .scheduledToday:
                if row.isArchived || !row.isScheduledToday { return false }
            case .completedToday:
                if row.isArchived || !row.isDoneToday { return false }
            case .needsRecovery:
                if row.isArchived || row.recoveryRank > 1 { return false }
            case .archived:
                if !row.isArchived { return false }
            }

            if !query.isEmpty && !row.name.localizedStandardContains(query) {
                return false
            }

            return true
        }
    }

    static func applyBulkArchive(
        _ archived: Bool,
        habitIDs: Set<UUID>,
        defaults: UserDefaults = .standard
    ) {
        for id in habitIDs {
            HabitManagementPersistence.setArchived(archived, for: id, defaults: defaults)
        }
    }
}
