import Foundation
import SwiftData

/// طبقة العلاقات الموحدة (Domain Relationships Layer) — المرحلة 1B.
///
/// تعمل كمنسق موحد فوق مصادر الحقيقة القائمة (SSOT) دون إنشاء مخزن موازٍ أو تعديل `AppSchema`:
/// - `DailyTask ↔ Goal`: عبر `GoalTaskLink` (Many-to-Many).
/// - `Habit ↔ Goal`: عبر `GoalRoutinePersistence` (`GoalExtendedData.linkedHabitIDs`, Many-to-Many).
/// - `RoutineStep ↔ Habit`: عبر `GoalRoutinePersistence` (`RoutineStep.linkedHabitID`).
/// - `LibraryBook ↔ Goal / Habit`: عبر `LibraryPersistence`.
/// - `LearningCourse ↔ Goal / Habit` و `KnowledgeEntry`: عبر `LearningKnowledgeStore`.
/// - `FocusSessionRecord ↔ DailyTask / Habit`: عبر `WellbeingIntelligenceEngine`.
/// - `PersonalCollection ↔ Goal`: عبر `CollectionsStore`.
/// - `SleepHabitLink ↔ Habit`: عبر SwiftData (`SleepHabitLink`).
@MainActor
enum DomainRelationshipService {

    struct OrphanCleanupReport: Equatable, Sendable {
        var removedDuplicateTaskGoalLinks: Int = 0
        var removedOrphanTaskGoalLinks: Int = 0
        var removedOrphanHabitGoalLinks: Int = 0
        var removedOrphanRoutineHabitLinks: Int = 0
        var removedOrphanSleepHabitLinks: Int = 0
        var removedOrphanBookLinks: Int = 0
        var removedOrphanCourseLinks: Int = 0
        var removedOrphanKnowledgeLinks: Int = 0
        var removedOrphanCollectionLinks: Int = 0
        var removedOrphanFocusLinks: Int = 0

        var totalRemoved: Int {
            removedDuplicateTaskGoalLinks
                + removedOrphanTaskGoalLinks
                + removedOrphanHabitGoalLinks
                + removedOrphanRoutineHabitLinks
                + removedOrphanSleepHabitLinks
                + removedOrphanBookLinks
                + removedOrphanCourseLinks
                + removedOrphanKnowledgeLinks
                + removedOrphanCollectionLinks
                + removedOrphanFocusLinks
        }
    }

    // MARK: - 1. القراءة وحساب الأهداف المتأثرة (Impact Resolution)

    static func linkedHabitIDs(forGoalID goalID: UUID, defaults: UserDefaults = .standard) -> [UUID] {
        deduplicateUUIDs(GoalRoutinePersistence.extendedData(for: goalID, defaults: defaults).linkedHabitIDs)
    }

    static func affectedGoalIDs(forHabitID habitID: UUID, defaults: UserDefaults = .standard) -> [UUID] {
        let state = GoalRoutinePersistence.load(defaults: defaults)
        var result: [UUID] = []
        var seen: Set<UUID> = []
        for (key, ext) in state.goalExtras where ext.linkedHabitIDs.contains(habitID) {
            if let uuid = UUID(uuidString: key), seen.insert(uuid).inserted {
                result.append(uuid)
            }
        }
        return result.sorted { $0.uuidString < $1.uuidString }
    }

    static func affectedGoalIDs(forTaskID taskID: UUID, links: [GoalTaskLink]) -> [UUID] {
        GoalLinkService.goalIDs(forTaskID: taskID, in: links)
    }

    static func affectedGoalIDs(forTaskID taskID: UUID, in context: ModelContext) -> [UUID] {
        let targetTaskID = taskID
        let descriptor = FetchDescriptor<GoalTaskLink>(predicate: #Predicate { $0.taskID == targetTaskID })
        let links = (try? context.fetch(descriptor)) ?? []
        return affectedGoalIDs(forTaskID: taskID, links: links)
    }

    static func affectedGoalIDs(
        forBookID bookID: UUID?,
        habitID: UUID?,
        defaults: UserDefaults = .standard
    ) -> [UUID] {
        var ids: [UUID] = []
        if let bookID, let book = LibraryPersistence.book(for: bookID, defaults: defaults) {
            if let linkedGoalID = book.linkedGoalID {
                ids.append(linkedGoalID)
            }
            if let bookHabitID = book.linkedHabitID {
                ids.append(contentsOf: affectedGoalIDs(forHabitID: bookHabitID, defaults: defaults))
            }
        }
        if let habitID {
            ids.append(contentsOf: affectedGoalIDs(forHabitID: habitID, defaults: defaults))
        }
        return deduplicateUUIDs(ids)
    }

    static func affectedGoalIDs(
        forCourse course: LearningCourse,
        defaults: UserDefaults = .standard
    ) -> [UUID] {
        var ids: [UUID] = []
        if let goalID = course.linkedGoalID {
            ids.append(goalID)
        }
        if let habitID = course.linkedHabitID {
            ids.append(contentsOf: affectedGoalIDs(forHabitID: habitID, defaults: defaults))
        }
        return deduplicateUUIDs(ids)
    }

    static func affectedGoalIDs(
        forFocusSession session: FocusSessionRecord,
        links: [GoalTaskLink],
        defaults: UserDefaults = .standard
    ) -> [UUID] {
        var ids: [UUID] = []
        if let taskID = session.linkedTaskID {
            ids.append(contentsOf: affectedGoalIDs(forTaskID: taskID, links: links))
        }
        if let habitID = session.linkedHabitID {
            ids.append(contentsOf: affectedGoalIDs(forHabitID: habitID, defaults: defaults))
        }
        return deduplicateUUIDs(ids)
    }

    static func affectedGoalIDs(
        forFocusSession session: FocusSessionRecord,
        in context: ModelContext? = nil,
        defaults: UserDefaults = .standard
    ) -> [UUID] {
        var ids: [UUID] = []
        if let taskID = session.linkedTaskID, let context {
            ids.append(contentsOf: affectedGoalIDs(forTaskID: taskID, in: context))
        }
        if let habitID = session.linkedHabitID {
            ids.append(contentsOf: affectedGoalIDs(forHabitID: habitID, defaults: defaults))
        }
        return deduplicateUUIDs(ids)
    }

    static func affectedGoalIDs(
        forRoutineStep step: RoutineStep,
        defaults: UserDefaults = .standard
    ) -> [UUID] {
        guard let habitID = step.linkedHabitID else { return [] }
        return affectedGoalIDs(forHabitID: habitID, defaults: defaults)
    }

    // MARK: - 2. الربط وفك الربط الاختياري (Many-to-Many & Idempotent)

    @discardableResult
    static func linkTask(
        _ taskID: UUID,
        toGoalID goalID: UUID,
        in context: ModelContext,
        links: [GoalTaskLink]
    ) -> Bool {
        GoalLinkService.linkTask(taskID, toGoalID: goalID, in: context, links: links)
    }

    @discardableResult
    static func unlinkTask(
        _ taskID: UUID,
        fromGoalID goalID: UUID,
        in context: ModelContext,
        links: [GoalTaskLink]
    ) -> Int {
        GoalLinkService.unlinkTask(taskID, fromGoalID: goalID, in: context, links: links)
    }

    /// يربط عادة بهدف (Many-to-Many) دون تكرار.
    @discardableResult
    static func linkHabit(
        _ habitID: UUID,
        toGoalID goalID: UUID,
        defaults: UserDefaults = .standard
    ) -> Bool {
        var inserted = false
        GoalRoutinePersistence.updateExtendedData(for: goalID, defaults: defaults) { ext in
            ext.linkedHabitIDs = deduplicateUUIDs(ext.linkedHabitIDs)
            if !ext.linkedHabitIDs.contains(habitID) {
                ext.linkedHabitIDs.append(habitID)
                inserted = true
            }
        }
        return inserted
    }

    /// يفك ربط عادة بهدف محدد دون حذف العادة أو الهدف.
    @discardableResult
    static func unlinkHabit(
        _ habitID: UUID,
        fromGoalID goalID: UUID,
        defaults: UserDefaults = .standard
    ) -> Bool {
        var removed = false
        GoalRoutinePersistence.updateExtendedData(for: goalID, defaults: defaults) { ext in
            let before = ext.linkedHabitIDs.count
            ext.linkedHabitIDs.removeAll { $0 == habitID }
            removed = ext.linkedHabitIDs.count != before
        }
        return removed
    }

    // MARK: - 3. تنظيف المراجع اليتيمة ومنع التكرار

    static func cleanupForDeletedHabit(
        id habitID: UUID,
        in context: ModelContext,
        defaults: UserDefaults = .standard
    ) {
        var routineState = GoalRoutinePersistence.load(defaults: defaults)
        var routineChanged = false
        for key in routineState.goalExtras.keys {
            if routineState.goalExtras[key]?.linkedHabitIDs.contains(habitID) == true {
                routineState.goalExtras[key]?.linkedHabitIDs.removeAll { $0 == habitID }
                routineChanged = true
            }
        }
        for idx in routineState.routines.indices {
            for stepIdx in routineState.routines[idx].steps.indices {
                if routineState.routines[idx].steps[stepIdx].linkedHabitID == habitID {
                    routineState.routines[idx].steps[stepIdx].linkedHabitID = nil
                    routineChanged = true
                }
            }
        }
        if routineChanged {
            GoalRoutinePersistence.save(routineState, defaults: defaults)
        }

        let targetHabitID = habitID
        if let sleepLinks = try? context.fetch(FetchDescriptor<SleepHabitLink>(predicate: #Predicate { $0.habitID == targetHabitID })) {
            sleepLinks.forEach { context.delete($0) }
        }

        var books = LibraryPersistence.loadBooks(defaults: defaults)
        var booksChanged = false
        for idx in books.indices where books[idx].linkedHabitID == habitID {
            books[idx].linkedHabitID = nil
            booksChanged = true
        }
        if booksChanged {
            LibraryPersistence.saveBooks(books, defaults: defaults)
        }

        if var data = defaults.data(forKey: DailyPriorityStore.storageKey) {
            DailyPriorityStore.setHabit(habitID, pinned: false, in: &data)
            defaults.set(data, forKey: DailyPriorityStore.storageKey)
        }
        LearningKnowledgeStore.unlinkHabit(id: habitID, defaults: defaults)
        WellbeingIntelligenceEngine.unlinkHabit(id: habitID, defaults: defaults)
    }

    static func cleanupForDeletedGoal(
        id goalID: UUID,
        links: [GoalTaskLink]? = nil,
        in context: ModelContext? = nil,
        defaults: UserDefaults = .standard
    ) {
        if let context {
            let resolvedLinks = links ?? ((try? context.fetch(FetchDescriptor<GoalTaskLink>())) ?? [])
            GoalLinkService.removeLinks(forGoalID: goalID, from: resolvedLinks, in: context)
        }

        var routineState = GoalRoutinePersistence.load(defaults: defaults)
        if routineState.goalExtras.removeValue(forKey: goalID.uuidString) != nil {
            GoalRoutinePersistence.save(routineState, defaults: defaults)
        }

        var books = LibraryPersistence.loadBooks(defaults: defaults)
        var booksChanged = false
        for idx in books.indices where books[idx].linkedGoalID == goalID {
            books[idx].linkedGoalID = nil
            booksChanged = true
        }
        if booksChanged {
            LibraryPersistence.saveBooks(books, defaults: defaults)
        }
        GoalIntelligenceStore.removeWeights(for: goalID, defaults: defaults)
        LearningKnowledgeStore.unlinkGoal(id: goalID, defaults: defaults)
        FinanceExpansionEngine.unlinkMainGoal(id: goalID, defaults: defaults)
        CollectionsStore.unlinkGoal(id: goalID, defaults: defaults)
    }

    static func cleanupForDeletedTask(
        id taskID: UUID,
        links: [GoalTaskLink]? = nil,
        in context: ModelContext? = nil,
        defaults: UserDefaults = .standard
    ) {
        if let context {
            let resolvedLinks = links ?? ((try? context.fetch(FetchDescriptor<GoalTaskLink>())) ?? [])
            GoalLinkService.removeLinks(forTaskID: taskID, from: resolvedLinks, in: context)
        }

        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(), for: taskID, defaults: defaults)

        if var iconData = defaults.data(forKey: TaskIconStore.storageKey) {
            TaskIconStore.setIcon(nil, for: taskID, in: &iconData)
            defaults.set(iconData, forKey: TaskIconStore.storageKey)
        }

        if var priorityData = defaults.data(forKey: DailyPriorityStore.storageKey) {
            DailyPriorityStore.setTask(taskID, pinned: false, in: &priorityData)
            defaults.set(priorityData, forKey: DailyPriorityStore.storageKey)
        }

        TaskIntelligencePersistence.remove(for: taskID, defaults: defaults)
        WellbeingIntelligenceEngine.unlinkTask(id: taskID, defaults: defaults)
    }

    /// فحص شامل وإزالة جميع الروابط اليتيمة والمكررة عبر الطبقات دون مساس بالكيانات الأصلية.
    @discardableResult
    static func pruneOrphansAndDuplicates(
        goals: [Goal],
        tasks: [DailyTask],
        habits: [Habit],
        links: [GoalTaskLink],
        in context: ModelContext,
        defaults: UserDefaults = .standard
    ) -> OrphanCleanupReport {
        var report = OrphanCleanupReport()
        let goalIDs = Set(goals.map(\.id))
        let taskIDs = Set(tasks.map(\.id))
        let habitIDs = Set(habits.map(\.id))

        // 1. GoalTaskLink: إزالة المكرر واليتيم
        report.removedOrphanTaskGoalLinks = GoalLinkService.pruneOrphans(
            goals: goals,
            tasks: tasks,
            links: links,
            in: context
        )
        let remainingLinks = links.filter { goalIDs.contains($0.goalID) && taskIDs.contains($0.taskID) }
        report.removedDuplicateTaskGoalLinks = GoalLinkService.deduplicateLinks(in: context, links: remainingLinks)

        // 2. GoalRoutinePersistence: GoalExtendedData.linkedHabitIDs + RoutineStep.linkedHabitID
        var routineState = GoalRoutinePersistence.load(defaults: defaults)
        var routineChanged = false
        for key in Array(routineState.goalExtras.keys) {
            if let goalUUID = UUID(uuidString: key), !goalIDs.contains(goalUUID) {
                let removed = routineState.goalExtras[key]?.linkedHabitIDs.count ?? 0
                report.removedOrphanHabitGoalLinks += removed
                routineState.goalExtras.removeValue(forKey: key)
                routineChanged = true
                continue
            }
            guard let existing = routineState.goalExtras[key]?.linkedHabitIDs else { continue }
            var seen: Set<UUID> = []
            let cleaned = existing.filter { id in
                habitIDs.contains(id) && seen.insert(id).inserted
            }
            if cleaned.count != existing.count {
                report.removedOrphanHabitGoalLinks += (existing.count - cleaned.count)
                routineState.goalExtras[key]?.linkedHabitIDs = cleaned
                routineChanged = true
            }
        }
        for rIdx in routineState.routines.indices {
            for sIdx in routineState.routines[rIdx].steps.indices {
                if let hid = routineState.routines[rIdx].steps[sIdx].linkedHabitID, !habitIDs.contains(hid) {
                    routineState.routines[rIdx].steps[sIdx].linkedHabitID = nil
                    report.removedOrphanRoutineHabitLinks += 1
                    routineChanged = true
                }
            }
        }
        if routineChanged {
            GoalRoutinePersistence.save(routineState, defaults: defaults)
        }

        // 3. SleepHabitLink
        if let sleepLinks = try? context.fetch(FetchDescriptor<SleepHabitLink>()) {
            for link in sleepLinks where !habitIDs.contains(link.habitID) {
                context.delete(link)
                report.removedOrphanSleepHabitLinks += 1
            }
        }

        // 4. LibraryBook
        var books = LibraryPersistence.loadBooks(defaults: defaults)
        var booksChanged = false
        for idx in books.indices {
            if let gid = books[idx].linkedGoalID, !goalIDs.contains(gid) {
                books[idx].linkedGoalID = nil
                report.removedOrphanBookLinks += 1
                booksChanged = true
            }
            if let hid = books[idx].linkedHabitID, !habitIDs.contains(hid) {
                books[idx].linkedHabitID = nil
                report.removedOrphanBookLinks += 1
                booksChanged = true
            }
        }
        if booksChanged {
            LibraryPersistence.saveBooks(books, defaults: defaults)
        }
        let bookIDs = Set(books.map(\.id))

        // 5. LearningCourse & KnowledgeEntry
        var courses = LearningKnowledgeStore.loadCourses(defaults: defaults)
        var coursesChanged = false
        for idx in courses.indices {
            if let gid = courses[idx].linkedGoalID, !goalIDs.contains(gid) {
                courses[idx].linkedGoalID = nil
                report.removedOrphanCourseLinks += 1
                coursesChanged = true
            }
            if let hid = courses[idx].linkedHabitID, !habitIDs.contains(hid) {
                courses[idx].linkedHabitID = nil
                report.removedOrphanCourseLinks += 1
                coursesChanged = true
            }
        }
        if coursesChanged {
            LearningKnowledgeStore.saveCourses(courses, defaults: defaults)
        }
        let courseIDs = Set(courses.map(\.id))

        var entries = LearningKnowledgeStore.loadKnowledge(defaults: defaults)
        var entriesChanged = false
        for idx in entries.indices {
            if let gid = entries[idx].linkedGoalID, !goalIDs.contains(gid) {
                entries[idx].linkedGoalID = nil
                report.removedOrphanKnowledgeLinks += 1
                entriesChanged = true
            }
            if let bid = entries[idx].linkedBookID, !bookIDs.contains(bid) {
                entries[idx].linkedBookID = nil
                report.removedOrphanKnowledgeLinks += 1
                entriesChanged = true
            }
            if let cid = entries[idx].linkedCourseID, !courseIDs.contains(cid) {
                entries[idx].linkedCourseID = nil
                report.removedOrphanKnowledgeLinks += 1
                entriesChanged = true
            }
        }
        if entriesChanged {
            LearningKnowledgeStore.saveKnowledge(entries, defaults: defaults)
        }

        // 6. CollectionsStore
        var collections = CollectionsStore.loadAll(defaults: defaults)
        var collectionsChanged = false
        for idx in collections.indices {
            if let gid = collections[idx].linkedGoalID, !goalIDs.contains(gid) {
                collections[idx].linkedGoalID = nil
                report.removedOrphanCollectionLinks += 1
                collectionsChanged = true
            }
        }
        if collectionsChanged {
            CollectionsStore.saveAll(collections, defaults: defaults)
        }

        // 7. WellbeingIntelligenceEngine FocusSessionRecord
        var focusSessions = WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
        var focusChanged = false
        for idx in focusSessions.indices {
            if let tid = focusSessions[idx].linkedTaskID, !taskIDs.contains(tid) {
                focusSessions[idx].linkedTaskID = nil
                report.removedOrphanFocusLinks += 1
                focusChanged = true
            }
            if let hid = focusSessions[idx].linkedHabitID, !habitIDs.contains(hid) {
                focusSessions[idx].linkedHabitID = nil
                report.removedOrphanFocusLinks += 1
                focusChanged = true
            }
        }
        if focusChanged, let data = try? JSONEncoder().encode(focusSessions) {
            defaults.set(data, forKey: WellbeingIntelligenceEngine.focusSessionsKey)
        }

        return report
    }

    private static func deduplicateUUIDs(_ ids: [UUID]) -> [UUID] {
        var seen: Set<UUID> = []
        return ids.filter { seen.insert($0).inserted }
    }
}

// MARK: - المرحلة 2B: خدمة سلامة البيانات والاتساق المرجعي (DataIntegrityService)

/// خدمة موحدة لفحص سلامة البيانات وإصلاح الروابط اليتيمة والسجلات المكررة والحالات غير المتسقة بأمان،
/// دون حذف أي بيانات صالحة للمستخدم ودون تعديل `AppSchema`.
@MainActor
enum DataIntegrityService {

    struct IntegrityReport: Equatable, Sendable {
        var duplicateHabitLogsRemoved: Int = 0
        var duplicateSleepLogsRemoved: Int = 0
        var duplicateLedgerItemsRemoved: Int = 0
        var orphanConfigsAndMetasRemoved: Int = 0
        var orphanRelationshipsRemoved: Int = 0
        var brokenFinanceReferencesCleared: Int = 0
        var inconsistentStatesRepaired: Int = 0
        var unrepairableWarnings: [String] = []

        var totalRepaired: Int {
            duplicateHabitLogsRemoved
                + duplicateSleepLogsRemoved
                + duplicateLedgerItemsRemoved
                + orphanConfigsAndMetasRemoved
                + orphanRelationshipsRemoved
                + brokenFinanceReferencesCleared
                + inconsistentStatesRepaired
        }

        var isClean: Bool {
            totalRepaired == 0 && unrepairableWarnings.isEmpty
        }
    }

    /// يفحص قاعدة البيانات ومخازن `UserDefaults` ويصلح المكررات والمراجع اليتيمة بأمان.
    @discardableResult
    static func auditAndRepair(
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> IntegrityReport {
        var report = IntegrityReport()

        // 1. إزالة سجلات العادات المكررة لنفس اليوم
        report.duplicateHabitLogsRemoved = HabitLogService.dedupeAll(in: context)

        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        let tasks = (try? context.fetch(FetchDescriptor<DailyTask>())) ?? []
        let goals = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
        let links = (try? context.fetch(FetchDescriptor<GoalTaskLink>())) ?? []

        let habitIDs = Set(habits.map(\.id))
        let taskIDs = Set(tasks.map(\.id))
        let goalIDs = Set(goals.map(\.id))

        // 2. تنظيف الروابط اليتيمة والمكررة عبر DomainRelationshipService
        let relReport = DomainRelationshipService.pruneOrphansAndDuplicates(
            goals: goals,
            tasks: tasks,
            habits: habits,
            links: links,
            in: context,
            defaults: defaults
        )
        report.orphanRelationshipsRemoved += relReport.totalRemoved

        // 3. فحص وتنظيف HabitConfig / HabitProgressEntry / TaskMeta اليتيمة أو غير الصالحة
        if let configs = try? context.fetch(FetchDescriptor<HabitConfig>()) {
            for cfg in configs {
                if !habitIDs.contains(cfg.habitID) {
                    context.delete(cfg)
                    report.orphanConfigsAndMetasRemoved += 1
                } else if cfg.targetCount < 1 {
                    cfg.targetCount = 1
                    report.inconsistentStatesRepaired += 1
                }
            }
        }

        if let progressEntries = try? context.fetch(FetchDescriptor<HabitProgressEntry>()) {
            for entry in progressEntries {
                if !habitIDs.contains(entry.habitID) {
                    context.delete(entry)
                    report.orphanConfigsAndMetasRemoved += 1
                } else if entry.count < 0 {
                    entry.count = 0
                    report.inconsistentStatesRepaired += 1
                }
            }
        }

        if let taskMetas = try? context.fetch(FetchDescriptor<TaskMeta>()) {
            for meta in taskMetas where !taskIDs.contains(meta.taskID) {
                context.delete(meta)
                report.orphanConfigsAndMetasRemoved += 1
            }
        }

        // 4. إصلاح الحالات غير المتسقة في المهام والأهداف
        for task in tasks where task.isDone && task.completedAt == nil {
            task.completedAt = now
            report.inconsistentStatesRepaired += 1
        }
        for goal in goals where goal.status == .completed && goal.completedAt == nil {
            goal.completedAt = now
            report.inconsistentStatesRepaired += 1
        }

        // 5. إزالة سجلات النوم المكررة لنفس dayKey وإصلاح المدة غير الصالحة
        if let sleepLogs = try? context.fetch(FetchDescriptor<SleepLog>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])) {
            var seenDayKeys: Set<String> = []
            for log in sleepLogs {
                if !log.dayKey.isEmpty, !seenDayKeys.insert(log.dayKey).inserted {
                    context.delete(log)
                    report.duplicateSleepLogsRemoved += 1
                    continue
                }
                if log.durationMinutes <= 0 && log.wakeTime > log.bedtime {
                    log.durationMinutes = max(1, Int(log.wakeTime.timeIntervalSince(log.bedtime) / 60))
                    report.inconsistentStatesRepaired += 1
                }
            }
        }

        // 6. فحص سلامة مراجع المالية دون حذف أي معاملة أو التزام
        let categories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        let accounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        let categoryIDs = Set(categories.map(\.id))
        let accountIDs = Set(accounts.map(\.id))

        if let transactions = try? context.fetch(FetchDescriptor<FinanceTransaction>()) {
            for tx in transactions {
                if let cid = tx.categoryID, !categoryIDs.contains(cid) {
                    tx.categoryID = nil
                    report.brokenFinanceReferencesCleared += 1
                }
                if let aid = tx.accountID, !accountIDs.contains(aid) {
                    tx.accountID = nil
                    report.brokenFinanceReferencesCleared += 1
                }
                if let taid = tx.targetAccountID, !accountIDs.contains(taid) {
                    tx.targetAccountID = nil
                    report.brokenFinanceReferencesCleared += 1
                }
                if tx.amount < 0 {
                    report.unrepairableWarnings.append("معاملة مالية بمبلغ سالب: \(tx.title)")
                }
            }
        }

        // 7. تنظيف TaskIntelligencePersistence (مهام محذوفة + اعتماديات يتيمة)
        var taskIntel = TaskIntelligencePersistence.loadAll(defaults: defaults)
        var taskIntelChanged = false
        for key in Array(taskIntel.keys) {
            guard let tid = UUID(uuidString: key), taskIDs.contains(tid) else {
                taskIntel.removeValue(forKey: key)
                report.orphanRelationshipsRemoved += 1
                taskIntelChanged = true
                continue
            }
            if let deps = taskIntel[key]?.blockedByTaskIDs {
                let validDeps = deps.filter { $0 != tid && taskIDs.contains($0) }
                if validDeps.count != deps.count {
                    report.orphanRelationshipsRemoved += (deps.count - validDeps.count)
                    taskIntel[key]?.blockedByTaskIDs = validDeps
                    taskIntelChanged = true
                }
            }
        }
        if taskIntelChanged {
            TaskIntelligencePersistence.saveAll(taskIntel, defaults: defaults)
        }

        // 8. تنظيف GoalIntelligenceStore وFinanceExpansionEngine روابط الأهداف المحذوفة
        var weightsMap = GoalIntelligenceStore.loadAll(defaults: defaults)
        var weightsChanged = false
        for key in Array(weightsMap.keys) {
            if let gid = UUID(uuidString: key), !goalIDs.contains(gid) {
                weightsMap.removeValue(forKey: key)
                report.orphanRelationshipsRemoved += 1
                weightsChanged = true
            }
        }
        if weightsChanged {
            GoalIntelligenceStore.saveAll(weightsMap, defaults: defaults)
        }

        let savingsGoals = (try? context.fetch(FetchDescriptor<FinanceSavingsGoal>())) ?? []
        let savingsIDs = Set(savingsGoals.map(\.id))
        var financeGoalLinks = FinanceExpansionEngine.loadGoalLinks(defaults: defaults)
        var financeLinksChanged = false
        for (savingsKey, mainKey) in financeGoalLinks {
            let validSavings = UUID(uuidString: savingsKey).map { savingsIDs.contains($0) } ?? false
            let validMain = UUID(uuidString: mainKey).map { goalIDs.contains($0) } ?? false
            if !validSavings || !validMain {
                financeGoalLinks.removeValue(forKey: savingsKey)
                report.orphanRelationshipsRemoved += 1
                financeLinksChanged = true
            }
        }
        if financeLinksChanged, let data = try? JSONEncoder().encode(financeGoalLinks) {
            defaults.set(data, forKey: FinanceExpansionEngine.goalLinksKey)
        }

        // 9. إزالة التكرار في سجل الأحداث ومعاملات المكافآت
        let events = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        var seenEventKeys: Set<String> = []
        let uniqueEvents = events.filter { seenEventKeys.insert($0.eventKey).inserted }
        if uniqueEvents.count != events.count {
            report.duplicateLedgerItemsRemoved += (events.count - uniqueEvents.count)
            ActivityLedgerPersistence.saveEvents(uniqueEvents, defaults: defaults)
        }

        let txs = ActivityLedgerPersistence.loadTransactions(defaults: defaults)
        var seenTxKeys: Set<String> = []
        let uniqueTxs = txs.filter { seenTxKeys.insert($0.sourceEventKey).inserted }
        if uniqueTxs.count != txs.count {
            report.duplicateLedgerItemsRemoved += (txs.count - uniqueTxs.count)
            ActivityLedgerPersistence.saveTransactions(uniqueTxs, defaults: defaults)
        }

        if context.hasChanges {
            try? context.save()
        }

        return report
    }
}
