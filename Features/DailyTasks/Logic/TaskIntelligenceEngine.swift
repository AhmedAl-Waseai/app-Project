import Foundation
import SwiftData

/// تكرار المهمة الذكي.
nonisolated enum TaskRecurrenceFrequency: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case daily
    case weekdays
    case weekly
    case monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "بدون تكرار"
        case .daily: "يومياً"
        case .weekdays: "أيام العمل (الأحد–الخميس)"
        case .weekly: "أسبوعياً"
        case .monthly: "شهرياً"
        }
    }

    var shortTitle: String {
        switch self {
        case .none: "مرة واحدة"
        case .daily: "يومي"
        case .weekdays: "أيام العمل"
        case .weekly: "أسبوعي"
        case .monthly: "شهري"
        }
    }

    var systemImage: String {
        switch self {
        case .none: "circle"
        case .daily: "repeat"
        case .weekdays: "briefcase.fill"
        case .weekly: "calendar.badge.clock"
        case .monthly: "calendar"
        }
    }
}

nonisolated struct TaskRecurrenceRule: Codable, Equatable, Sendable {
    var frequency: TaskRecurrenceFrequency = .none
    var interval: Int = 1
    var endDate: Date? = nil

    var isActive: Bool {
        frequency != .none
    }
}

/// مهمة فرعية مرتبطة بمهمة رئيسية.
nonisolated struct TaskSubtask: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false
    var createdAt: Date = .now
}

/// البيانات الذكية للمهمة (المهام الفرعية، التكرار، الاعتماديات).
nonisolated struct TaskIntelligenceMeta: Codable, Equatable, Sendable {
    var subtasks: [TaskSubtask] = []
    var recurrence: TaskRecurrenceRule = TaskRecurrenceRule()
    var blockedByTaskIDs: [UUID] = []
    /// يمنع توليد نسخة متكررة مرتين لنفس اليوم عند التراجع وإعادة الإكمال.
    var lastSpawnedOccurrenceDayKey: String? = nil

    var subtaskDoneCount: Int {
        subtasks.filter(\.isDone).count
    }

    var subtaskFraction: Double {
        guard !subtasks.isEmpty else { return 0 }
        return Double(subtaskDoneCount) / Double(subtasks.count)
    }
}

/// مخزن جانبي آمن للبيانات الذكية للمهام (دون تعديل مخطط SwiftData V7).
nonisolated enum TaskIntelligencePersistence {
    static let storageKey = "personalos.tasks.intelligence.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [String: TaskIntelligenceMeta] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: TaskIntelligenceMeta].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAll(_ map: [String: TaskIntelligenceMeta], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func load(for taskID: UUID, defaults: UserDefaults = .standard) -> TaskIntelligenceMeta {
        loadAll(defaults: defaults)[taskID.uuidString] ?? TaskIntelligenceMeta()
    }

    static func save(_ meta: TaskIntelligenceMeta, for taskID: UUID, defaults: UserDefaults = .standard) {
        var map = loadAll(defaults: defaults)
        if meta == TaskIntelligenceMeta() {
            map.removeValue(forKey: taskID.uuidString)
        } else {
            map[taskID.uuidString] = meta
        }
        saveAll(map, defaults: defaults)
    }

    static func remove(for taskID: UUID, defaults: UserDefaults = .standard) {
        var map = loadAll(defaults: defaults)
        var changed = map.removeValue(forKey: taskID.uuidString) != nil
        for key in map.keys {
            if map[key]?.blockedByTaskIDs.contains(taskID) == true {
                map[key]?.blockedByTaskIDs.removeAll { $0 == taskID }
                changed = true
            }
        }
        if changed {
            saveAll(map, defaults: defaults)
        }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

/// محرك ذكاء المهام: المهام الفرعية، الاعتماديات وكشف الدورات، والتكرار التلقائي.
enum TaskIntelligenceEngine {

    // MARK: - Subtasks

    static func subtaskProgress(for taskID: UUID, defaults: UserDefaults = .standard) -> (done: Int, total: Int) {
        let meta = TaskIntelligencePersistence.load(for: taskID, defaults: defaults)
        return (meta.subtaskDoneCount, meta.subtasks.count)
    }

    @discardableResult
    static func addSubtask(
        title: String,
        to taskID: UUID,
        defaults: UserDefaults = .standard
    ) -> TaskIntelligenceMeta {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var meta = TaskIntelligencePersistence.load(for: taskID, defaults: defaults)
        guard !clean.isEmpty else { return meta }
        meta.subtasks.append(TaskSubtask(title: clean))
        TaskIntelligencePersistence.save(meta, for: taskID, defaults: defaults)
        return meta
    }

    @discardableResult
    static func toggleSubtask(
        _ subtaskID: UUID,
        for taskID: UUID,
        defaults: UserDefaults = .standard
    ) -> TaskIntelligenceMeta {
        var meta = TaskIntelligencePersistence.load(for: taskID, defaults: defaults)
        if let idx = meta.subtasks.firstIndex(where: { $0.id == subtaskID }) {
            meta.subtasks[idx].isDone.toggle()
            TaskIntelligencePersistence.save(meta, for: taskID, defaults: defaults)
        }
        return meta
    }

    @discardableResult
    static func deleteSubtask(
        _ subtaskID: UUID,
        for taskID: UUID,
        defaults: UserDefaults = .standard
    ) -> TaskIntelligenceMeta {
        var meta = TaskIntelligencePersistence.load(for: taskID, defaults: defaults)
        meta.subtasks.removeAll { $0.id == subtaskID }
        TaskIntelligencePersistence.save(meta, for: taskID, defaults: defaults)
        return meta
    }

    // MARK: - Dependencies & Cycle Detection

    /// يتحقق من أن ربط `taskID` بالاعتماد على `dependencyID` لن يُنشئ حلقة دائرية.
    static func wouldCreateCycle(
        taskID: UUID,
        addingDependency dependencyID: UUID,
        defaults: UserDefaults = .standard
    ) -> Bool {
        if taskID == dependencyID { return true }
        let all = TaskIntelligencePersistence.loadAll(defaults: defaults)
        var visited: Set<UUID> = []
        var stack: [UUID] = [dependencyID]

        while let current = stack.popLast() {
            if current == taskID { return true }
            if visited.contains(current) { continue }
            visited.insert(current)
            let deps = all[current.uuidString]?.blockedByTaskIDs ?? []
            stack.append(contentsOf: deps)
        }
        return false
    }

    /// المهام السابقة غير المكتملة التي تمنع بدء هذه المهمة.
    static func blockingTasks(
        for taskID: UUID,
        in allTasks: [DailyTask],
        defaults: UserDefaults = .standard
    ) -> [DailyTask] {
        let depIDs = Set(TaskIntelligencePersistence.load(for: taskID, defaults: defaults).blockedByTaskIDs)
        guard !depIDs.isEmpty else { return [] }
        return allTasks.filter { depIDs.contains($0.id) && !$0.isDone }
    }

    static func isBlocked(
        _ taskID: UUID,
        in allTasks: [DailyTask],
        defaults: UserDefaults = .standard
    ) -> Bool {
        !blockingTasks(for: taskID, in: allTasks, defaults: defaults).isEmpty
    }

    // MARK: - Recurring Tasks

    /// يحسب تاريخ التكرار التالي بناءً على قاعدة التكرار، أو `nil` إذا انتهى أو لم يكن مفعّلاً.
    static func nextOccurrenceDate(
        after date: Date,
        rule: TaskRecurrenceRule,
        calendar: Calendar = .current
    ) -> Date? {
        guard rule.isActive else { return nil }
        let step = max(1, rule.interval)
        let start = calendar.startOfDay(for: date)

        let candidate: Date?
        switch rule.frequency {
        case .none:
            return nil
        case .daily:
            candidate = calendar.date(byAdding: .day, value: step, to: start)
        case .weekdays:
            // أيام العمل في السعودية/العالم العربي: الأحد (1) إلى الخميس (5)
            var next = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            for _ in 0..<7 {
                let wd = calendar.component(.weekday, from: next)
                if (1...5).contains(wd) { break }
                next = calendar.date(byAdding: .day, value: 1, to: next) ?? next
            }
            candidate = next
        case .weekly:
            candidate = calendar.date(byAdding: .day, value: 7 * step, to: start)
        case .monthly:
            candidate = calendar.date(byAdding: .month, value: step, to: start)
        }

        guard let resolved = candidate else { return nil }
        if let endDate = rule.endDate, resolved > calendar.startOfDay(for: endDate) {
            return nil
        }
        return resolved
    }

    /// يولّد النسخة التالية من المهمة المتكررة عند إكمالها (مرة واحدة لكل دورة).
    @MainActor
    @discardableResult
    static func spawnNextOccurrenceIfNeeded(
        for completedTask: DailyTask,
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current
    ) -> DailyTask? {
        guard completedTask.isDone else { return nil }
        var meta = TaskIntelligencePersistence.load(for: completedTask.id, defaults: defaults)
        guard meta.recurrence.isActive else { return nil }

        let currentDayKey = DayKey(date: completedTask.day, calendar: calendar).rawValue
        if meta.lastSpawnedOccurrenceDayKey == currentDayKey {
            return nil
        }

        guard let nextDate = nextOccurrenceDate(after: completedTask.day, rule: meta.recurrence, calendar: calendar) else {
            return nil
        }

        let nextTask = DailyTask(
            title: completedTask.title,
            day: nextDate,
            groupID: completedTask.groupID
        )
        context.insert(nextTask)

        // نسخ المهام الفرعية بحالة غير مكتملة + قاعدة التكرار للنسخة الجديدة
        var nextMeta = TaskIntelligenceMeta()
        nextMeta.recurrence = meta.recurrence
        nextMeta.subtasks = meta.subtasks.map {
            TaskSubtask(title: $0.title, isDone: false)
        }
        TaskIntelligencePersistence.save(nextMeta, for: nextTask.id, defaults: defaults)

        // نسخ الوقت والمدة المقدرة والأولوية وربط الهدف
        let planMeta = TaskPlanMetaStore.load(for: completedTask.id, defaults: defaults)
        if planMeta.reminderMinutes != nil || planMeta.estimatedMinutes != nil {
            TaskPlanMetaStore.save(planMeta, for: nextTask.id, defaults: defaults)
        }

        let priority = TaskPriorityService.priority(for: completedTask.id, in: context)
        if priority != .none {
            TaskPriorityService.set(priority, for: nextTask.id, in: context)
        }

        if let existingLinks = try? context.fetch(FetchDescriptor<GoalTaskLink>()) {
            let linkedGoalIDs = GoalLinkService.goalIDs(for: completedTask, in: existingLinks)
            if !linkedGoalIDs.isEmpty {
                GoalLinkService.setGoals(linkedGoalIDs, for: nextTask, in: context, links: existingLinks)
            }
        }

        meta.lastSpawnedOccurrenceDayKey = currentDayKey
        TaskIntelligencePersistence.save(meta, for: completedTask.id, defaults: defaults)

        return nextTask
    }
}
