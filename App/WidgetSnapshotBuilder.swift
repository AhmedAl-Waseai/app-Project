import Foundation

/// مدخلات نقية لبناء لقطات الودجت دون اعتماد على SwiftData في الاختبارات.
nonisolated enum WidgetSnapshotBuilder {

    struct HabitInput: Sendable {
        var id: UUID
        var name: String
        var icon: String
        var colorName: String
        var isCompletedToday: Bool
        var isScheduledToday: Bool
        var existedToday: Bool
        var isArchived: Bool
        var isRecovery: Bool
    }

    struct TaskInput: Sendable {
        var id: UUID
        var title: String
        var isDone: Bool
        var isDueToday: Bool
        var isOverdue: Bool
        var timeMinutes: Int?
        var priorityRaw: Int
        var createdAt: Date
    }

    struct GoalInput: Sendable {
        var id: UUID
        var title: String
        var isActive: Bool
        /// محسوبة مسبقاً عبر `GoalSmartEngine.combinedFraction`.
        var combinedFraction: Double
        var daysRemaining: Int?
        var createdAt: Date
    }

    struct AdhkarPeriodInput: Sendable {
        var doneItems: Int
        var totalItems: Int
        var reminderMinutes: Int?
        var reminderEnabled: Bool
    }

    struct BookInput: Sendable {
        var id: UUID
        var title: String
        var currentPage: Int
        var totalPages: Int?
        var dailyPageGoal: Int?
        var pagesToday: Int
    }

    struct PrivacyOptions: Sendable {
        var hideRecoveryInWidget: Bool = true
        var hideTitlesInWidget: Bool = false
    }

    struct SectionSignatures: Equatable, Sendable {
        var today: String
        var tasks: String
        var goals: String
        var adhkar: String
        var reading: String
        var privacy: String
        var language: String
    }

    struct Output: Sendable {
        var v1: WidgetSnapshot
        var v2: WidgetSnapshotV2
        var v1Signature: String
        var sectionSignatures: SectionSignatures
    }

    static func build(
        dayKey: String,
        updatedAt: Date = .now,
        language: String? = nil,
        habits: [HabitInput],
        tasks: [TaskInput],
        goals: [GoalInput],
        morningAdhkar: AdhkarPeriodInput,
        eveningAdhkar: AdhkarPeriodInput,
        currentBook: BookInput?,
        privacy: PrivacyOptions
    ) -> Output {
        let activeHabits = habits.filter { !$0.isArchived }
        let scheduledToday = activeHabits.filter { $0.existedToday && $0.isScheduledToday }
        let habitsDone = scheduledToday.filter(\.isCompletedToday).count
        let habitsTotal = scheduledToday.count

        let visibleHabits = scheduledToday.filter { habit in
            if privacy.hideRecoveryInWidget && habit.isRecovery { return false }
            return true
        }

        let habitItems: [WidgetHabitItem] = visibleHabits.prefix(8).map { habit in
            WidgetHabitItem(
                id: habit.id.uuidString,
                name: privacy.hideTitlesInWidget ? "" : habit.name,
                icon: habit.icon,
                colorName: habit.colorName,
                isDone: habit.isCompletedToday
            )
        }

        let dueTodayTasks = tasks.filter(\.isDueToday)
        let overdueCount = tasks.filter { $0.isOverdue && !$0.isDone }.count
        let tasksDone = dueTodayTasks.filter(\.isDone).count
        let tasksTotal = dueTodayTasks.count
        let pendingTodayCount = max(0, tasksTotal - tasksDone)

        let sortedTodayTasks = dueTodayTasks.sorted { lhs, rhs in
            if lhs.isDone != rhs.isDone { return !lhs.isDone }
            switch (lhs.timeMinutes, rhs.timeMinutes) {
            case let (l?, r?):
                if l != r { return l < r }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                break
            }
            if lhs.priorityRaw != rhs.priorityRaw { return lhs.priorityRaw > rhs.priorityRaw }
            return lhs.createdAt < rhs.createdAt
        }

        let topTaskItems: [WidgetTaskItem] = sortedTodayTasks.prefix(4).map { task in
            WidgetTaskItem(
                id: task.id.uuidString,
                title: privacy.hideTitlesInWidget ? "" : task.title,
                timeMinutes: task.timeMinutes,
                isDone: task.isDone
            )
        }

        let activeGoals = goals.filter(\.isActive)
        let sortedGoals = activeGoals.sorted { lhs, rhs in
            switch (lhs.daysRemaining, rhs.daysRemaining) {
            case let (l?, r?):
                if l != r { return l < r }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                break
            }
            return lhs.createdAt < rhs.createdAt
        }

        let nearestGoal: WidgetGoalSummary? = sortedGoals.first.map { goal in
            WidgetGoalSummary(
                id: goal.id.uuidString,
                title: privacy.hideTitlesInWidget ? "" : goal.title,
                fraction: min(max(goal.combinedFraction, 0), 1),
                daysRemaining: goal.daysRemaining
            )
        }

        let morningSummary = makeAdhkarSummary(morningAdhkar)
        let eveningSummary = makeAdhkarSummary(eveningAdhkar)

        let bookSummary: WidgetReadingBookSummary? = currentBook.map { book in
            WidgetReadingBookSummary(
                id: book.id.uuidString,
                title: privacy.hideTitlesInWidget ? "" : book.title,
                currentPage: max(0, book.currentPage),
                totalPages: book.totalPages.flatMap { $0 > 0 ? $0 : nil },
                dailyPageGoal: book.dailyPageGoal.flatMap { $0 > 0 ? $0 : nil },
                pagesToday: max(0, book.pagesToday)
            )
        }

        let todaySection = WidgetTodaySection(
            habitsDone: habitsDone,
            habitsTotal: habitsTotal,
            tasksDone: tasksDone,
            tasksTotal: tasksTotal,
            habits: habitItems
        )
        let tasksSection = WidgetTasksSection(
            topTasks: topTaskItems,
            overdueCount: overdueCount,
            pendingTodayCount: pendingTodayCount,
            doneTodayCount: tasksDone
        )
        let goalsSection = WidgetGoalsSection(
            nearestGoal: nearestGoal,
            activeCount: activeGoals.count
        )
        let adhkarSection = WidgetAdhkarSection(
            morning: morningSummary,
            evening: eveningSummary
        )
        let readingSection = WidgetReadingSection(
            currentBook: bookSummary
        )

        let v1 = WidgetSnapshot(
            updatedAt: updatedAt,
            dayKey: dayKey,
            habitsDone: habitsDone,
            habitsTotal: habitsTotal,
            tasksDone: tasksDone,
            tasksTotal: tasksTotal,
            habits: habitItems
        )

        let v2 = WidgetSnapshotV2(
            updatedAt: updatedAt,
            dayKey: dayKey,
            hideTitlesInWidget: privacy.hideTitlesInWidget,
            language: language,
            today: todaySection,
            tasks: tasksSection,
            goals: goalsSection,
            adhkar: adhkarSection,
            reading: readingSection
        )

        let itemSig = habitItems.map { "\($0.id):\($0.name):\($0.icon):\($0.colorName):\($0.isDone)" }.joined(separator: "|")
        let v1Signature = "\(dayKey)#\(habitsDone)/\(habitsTotal)#\(tasksDone)/\(tasksTotal)#\(itemSig)"

        let taskSig = topTaskItems.map { "\($0.id):\($0.title):\($0.timeMinutes ?? -1):\($0.isDone)" }.joined(separator: "|")
        let tasksSignature = "\(dayKey)#\(overdueCount)#\(pendingTodayCount)/\(doneTodayCountLabel(tasksDone))#\(taskSig)"
        let goalsSignature = "\(dayKey)#\(activeGoals.count)#\(nearestGoal?.id ?? ""):\(nearestGoal?.title ?? ""):\(Int(((nearestGoal?.fraction ?? 0) * 1000).rounded())):\(nearestGoal?.daysRemaining.map(String.init) ?? "nil")"
        let adhkarSignature = "\(dayKey)#\(morningSummary.status.rawValue):\(morningSummary.doneItems)/\(morningSummary.totalItems):\(morningSummary.reminderEnabled):\(morningSummary.reminderMinutes ?? -1)#\(eveningSummary.status.rawValue):\(eveningSummary.doneItems)/\(eveningSummary.totalItems):\(eveningSummary.reminderEnabled):\(eveningSummary.reminderMinutes ?? -1)"
        let readingSignature = "\(dayKey)#\(bookSummary?.id ?? ""):\(bookSummary?.title ?? ""):\(bookSummary?.currentPage ?? 0)/\(bookSummary?.totalPages ?? 0):\(bookSummary?.pagesToday ?? 0)/\(bookSummary?.dailyPageGoal ?? 0)"
        let privacySignature = "\(privacy.hideRecoveryInWidget)#\(privacy.hideTitlesInWidget)"
        let languageSignature = language ?? "ar"

        return Output(
            v1: v1,
            v2: v2,
            v1Signature: v1Signature,
            sectionSignatures: SectionSignatures(
                today: v1Signature,
                tasks: tasksSignature,
                goals: goalsSignature,
                adhkar: adhkarSignature,
                reading: readingSignature,
                privacy: privacySignature,
                language: languageSignature
            )
        )
    }

    private static func doneTodayCountLabel(_ value: Int) -> Int {
        max(0, value)
    }

    static func makeAdhkarSummary(_ input: AdhkarPeriodInput) -> WidgetAdhkarPeriodSummary {
        let total = max(0, input.totalItems)
        let done = min(max(0, input.doneItems), total)
        let status: WidgetAdhkarStatus = {
            if total > 0 && done >= total { return .completed }
            if done > 0 { return .inProgress }
            return .notStarted
        }()
        return WidgetAdhkarPeriodSummary(
            status: status,
            doneItems: done,
            totalItems: total,
            reminderMinutes: input.reminderMinutes,
            reminderEnabled: input.reminderEnabled
        )
    }
}
