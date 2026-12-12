import Foundation
import SwiftData
import WidgetKit

/// App-level integration that projects feature data into widget snapshots (`v1` and `v2`).
@MainActor
enum WidgetSync {
    private static var pendingTask: Task<Void, Never>?
    private static var lastSignature: String?
    private static var lastSectionSignatures: WidgetSnapshotBuilder.SectionSignatures?

    /// يبني مدخلات الأهداف باستخدام `GoalSmartEngine.combinedFraction` مع تمرير العادات المرتبطة بالهدف
    /// لتطابق النسبة في شاشة تفاصيل الهدف تماماً.
    static func makeGoalInputs(
        goals: [Goal],
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        extendedByGoalID: [UUID: GoalExtendedData]? = nil,
        today: DayKey = DayKey.today(calendar: .gregorian())
    ) -> [WidgetSnapshotBuilder.GoalInput] {
        goals.map { goal in
            let ext = extendedByGoalID?[goal.id] ?? GoalRoutinePersistence.extendedData(for: goal.id)
            let fraction = GoalSmartEngine.combinedFraction(
                for: goal,
                tasks: tasks,
                links: links,
                habits: habits,
                extended: ext,
                today: today
            )
            return WidgetSnapshotBuilder.GoalInput(
                id: goal.id,
                title: goal.title,
                isActive: goal.status == .active,
                combinedFraction: fraction,
                daysRemaining: goal.daysUntilTarget(),
                createdAt: goal.createdAt
            )
        }
    }

    private static let widgetRelevantEntityNames: Set<String> = [
        "Habit", "HabitLog", "HabitSchedulePeriod", "HabitConfig", "HabitProgressEntry",
        "DailyTask", "TaskMeta", "Goal", "GoalTaskLink"
    ]

    /// يصفّي إشعارات `ModelContext.didSave` بحيث لا يُعاد بناء لقطات الودجت عند حفظ كيانات غير مرتبطة بها (مثل المالية أو النوم).
    static func shouldRefresh(for notification: Notification) -> Bool {
        guard let userInfo = notification.userInfo else { return true }
        var inspectedAny = false
        let keys: [ModelContext.NotificationKey] = [
            .insertedIdentifiers,
            .updatedIdentifiers,
            .deletedIdentifiers
        ]
        for key in keys {
            if let ids = userInfo[key] as? Set<PersistentIdentifier>, !ids.isEmpty {
                inspectedAny = true
                if ids.contains(where: { widgetRelevantEntityNames.contains($0.entityName) }) {
                    return true
                }
            } else if let ids = userInfo[key] as? [PersistentIdentifier], !ids.isEmpty {
                inspectedAny = true
                if ids.contains(where: { widgetRelevantEntityNames.contains($0.entityName) }) {
                    return true
                }
            }
        }
        return !inspectedAny
    }

    /// Coalesces rapid `ModelContext.didSave` bursts so `MainActor` doesn't fetch and reload WidgetKit on every keystroke.
    static func scheduleRefresh(in context: ModelContext, delay: Duration = .milliseconds(750)) {
        pendingTask?.cancel()
        pendingTask = Task { @MainActor in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            refresh(in: context)
        }
    }

    static func flushPendingRefresh(in context: ModelContext) {
        guard pendingTask != nil else { return }
        pendingTask?.cancel()
        pendingTask = nil
        refresh(in: context)
    }

    static func refresh(in context: ModelContext) {
        pendingTask?.cancel()
        pendingTask = nil

        let today = DayKey.today(calendar: .gregorian())
        let dayKey = today.rawValue

        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        let tasks = (try? context.fetch(FetchDescriptor<DailyTask>())) ?? []
        let goals = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
        let goalLinks = (try? context.fetch(FetchDescriptor<GoalTaskLink>())) ?? []
        let taskMetas = (try? context.fetch(FetchDescriptor<TaskMeta>())) ?? []

        let priorityByTaskID = Dictionary(
            taskMetas.map { ($0.taskID, $0.priorityRaw) },
            uniquingKeysWith: { first, _ in first }
        )

        let recoveryPrivacy = BadHabitRecoveryPersistence.privacySettings()
        let hideRecoveryInWidget = recoveryPrivacy.excludeFromPublicActivityFeed || recoveryPrivacy.hideDetailsOnLockScreen
        let hideTitlesInWidget = UserDefaults.standard.bool(forKey: AppSettingsKeys.widgetHideTitles)

        let habitInputs: [WidgetSnapshotBuilder.HabitInput] = habits.map { habit in
            let isRecovery = HabitProgressService.kind(for: habit.id, in: context) == .negative
                || HabitSmartPersistence.profile(for: habit.id).executionMode == .recovery
            return WidgetSnapshotBuilder.HabitInput(
                id: habit.id,
                name: habit.name,
                icon: habit.icon,
                colorName: habit.colorName,
                isCompletedToday: habit.isCompleted(),
                isScheduledToday: habit.isScheduled(),
                existedToday: habit.existed(),
                isArchived: HabitManagementPersistence.isArchived(habit.id),
                isRecovery: isRecovery
            )
        }

        let taskInputs: [WidgetSnapshotBuilder.TaskInput] = tasks.map { task in
            let planMeta = TaskPlanMetaStore.load(for: task.id)
            return WidgetSnapshotBuilder.TaskInput(
                id: task.id,
                title: task.title,
                isDone: task.isDone,
                isDueToday: task.isDue(),
                isOverdue: task.isOverdue(),
                timeMinutes: planMeta.reminderMinutes,
                priorityRaw: priorityByTaskID[task.id] ?? 0,
                createdAt: task.createdAt
            )
        }

        let goalInputs = makeGoalInputs(
            goals: goals,
            tasks: tasks,
            links: goalLinks,
            habits: habits,
            today: today
        )

        let defaults = UserDefaults.standard
        let languageCode = AppLanguage.current(defaults: defaults).rawValue
        let morningSummary = AdhkarProgressStore.completionSummary(for: .morning, on: today, defaults: defaults)
        let eveningSummary = AdhkarProgressStore.completionSummary(for: .evening, on: today, defaults: defaults)
        let morningEnabled = defaults.object(forKey: AppSettingsKeys.adhkarMorningEnabled) as? Bool ?? true
        let morningMinutes = defaults.object(forKey: AppSettingsKeys.adhkarMorningMinutes) as? Int ?? (6 * 60)
        let eveningEnabled = defaults.object(forKey: AppSettingsKeys.adhkarEveningEnabled) as? Bool ?? true
        let eveningMinutes = defaults.object(forKey: AppSettingsKeys.adhkarEveningMinutes) as? Int ?? (17 * 60 + 30)

        let currentBook = resolveCurrentBook(habits: habits, today: today, context: context)

        let output = WidgetSnapshotBuilder.build(
            dayKey: dayKey,
            updatedAt: .now,
            language: languageCode,
            habits: habitInputs,
            tasks: taskInputs,
            goals: goalInputs,
            morningAdhkar: .init(
                doneItems: morningSummary.done,
                totalItems: morningSummary.total,
                reminderMinutes: morningMinutes,
                reminderEnabled: morningEnabled
            ),
            eveningAdhkar: .init(
                doneItems: eveningSummary.done,
                totalItems: eveningSummary.total,
                reminderMinutes: eveningMinutes,
                reminderEnabled: eveningEnabled
            ),
            currentBook: currentBook,
            privacy: .init(
                hideRecoveryInWidget: hideRecoveryInWidget,
                hideTitlesInWidget: hideTitlesInWidget
            )
        )

        var kindsToReload: [String] = []

        if output.v1Signature != lastSignature {
            lastSignature = output.v1Signature
            output.v1.save()
            kindsToReload.append(WidgetKinds.today)
        }

        let prev = lastSectionSignatures
        if output.sectionSignatures != prev {
            lastSectionSignatures = output.sectionSignatures
            output.v2.save()

            if prev == nil
                || prev?.privacy != output.sectionSignatures.privacy
                || prev?.language != output.sectionSignatures.language {
                kindsToReload = WidgetKinds.all
            } else {
                if prev?.tasks != output.sectionSignatures.tasks {
                    kindsToReload.append(WidgetKinds.tasks)
                }
                if prev?.goals != output.sectionSignatures.goals {
                    kindsToReload.append(WidgetKinds.goal)
                }
                if prev?.adhkar != output.sectionSignatures.adhkar {
                    kindsToReload.append(WidgetKinds.adhkar)
                }
                if prev?.reading != output.sectionSignatures.reading {
                    kindsToReload.append(WidgetKinds.reading)
                }
            }
        }

        let uniqueKinds = Array(Set(kindsToReload))
        for kind in uniqueKinds {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }

    private static func resolveCurrentBook(
        habits: [Habit],
        today: DayKey,
        context: ModelContext
    ) -> WidgetSnapshotBuilder.BookInput? {
        if let book = LibraryPersistence.loadBooks().first(where: { $0.status == .reading }) {
            let dailyGoal = book.linkedHabitID.flatMap { HabitProgressService.target(for: $0, in: context) }
            let pagesToday: Int = {
                if let habitID = book.linkedHabitID {
                    return HabitSmartPersistence.session(for: habitID, on: today).pagesRead
                }
                return LibraryPersistence.sessions(for: book.id)
                    .filter { $0.dayKey == today.rawValue }
                    .reduce(0) { $0 + max(0, $1.pagesRead) }
            }()
            return WidgetSnapshotBuilder.BookInput(
                id: book.id,
                title: book.title,
                currentPage: book.currentPage,
                totalPages: book.totalPages,
                dailyPageGoal: dailyGoal,
                pagesToday: pagesToday
            )
        }

        for habit in habits where !HabitManagementPersistence.isArchived(habit.id) {
            let profile = HabitSmartPersistence.profile(for: habit.id)
            guard profile.executionMode == .bookPages else { continue }
            let dailyGoal = HabitProgressService.target(for: habit.id, in: context)
            let pagesToday = HabitSmartPersistence.session(for: habit.id, on: today).pagesRead
            let title = profile.bookConfig.bookTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            return WidgetSnapshotBuilder.BookInput(
                id: habit.id,
                title: title.isEmpty ? habit.name : title,
                currentPage: profile.bookConfig.currentPage,
                totalPages: profile.bookConfig.totalPages,
                dailyPageGoal: dailyGoal,
                pagesToday: pagesToday
            )
        }

        return nil
    }
}
