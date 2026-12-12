import SwiftUI
import SwiftData

private enum DashboardSheet: Identifiable {
    case habit
    case task
    case financeIncome
    case financeExpense
    case sleep
    case newGoal
    case planner(PlannerDisplayMode, DayKey)
    case focusTimer(Habit)
    case adhkar(Habit)

    var id: String {
        switch self {
        case .habit: "habit"
        case .task: "task"
        case .financeIncome: "financeIncome"
        case .financeExpense: "financeExpense"
        case .sleep: "sleep"
        case .newGoal: "newGoal"
        case .planner(let mode, let day): "planner-\(mode.rawValue)-\(day.rawValue)"
        case .focusTimer(let habit): "focusTimer-\(habit.id.uuidString)"
        case .adhkar(let habit): "adhkar-\(habit.id.uuidString)"
        }
    }
}

private enum DashboardInspectorSelection: Equatable {
    case priority(DashboardPriorityItemModel)
    case recommendation(UnifiedRecommendation)
    case task(DailyTask)
    case habit(Habit)

    static func == (lhs: DashboardInspectorSelection, rhs: DashboardInspectorSelection) -> Bool {
        switch (lhs, rhs) {
        case (.priority(let a), .priority(let b)): return a == b
        case (.recommendation(let a), .recommendation(let b)): return a == b
        case (.task(let a), .task(let b)): return a.id == b.id && a.isDone == b.isDone
        case (.habit(let a), .habit(let b)): return a.id == b.id && a.logs.count == b.logs.count
        default: return false
        }
    }
}

private struct PendingRecommendationConfirmation: Identifiable {
    var id: String { recommendation.id }
    let recommendation: UnifiedRecommendation
    let descriptor: RecommendationActionDescriptor
}

struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \DailyTask.day) private var tasks: [DailyTask]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var goalLinks: [GoalTaskLink]
    @Query private var taskMetas: [TaskMeta]
    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var sleepLogs: [SleepLog]
    @Query private var sleepSchedules: [SleepSchedule]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var financeTransactions: [FinanceTransaction]
    @Query(sort: \FinanceCategory.sortOrder) private var financeCategories: [FinanceCategory]
    @Query private var financeAccounts: [FinanceAccount]

    @AppStorage(AppSettingsKeys.busyDayKey) private var busyDayKey: String = ""
    @AppStorage(AppSettingsKeys.weeklyReviewDismissedWeek) private var weeklyReviewDismissedWeek: String = ""
    @AppStorage(AppSettingsKeys.financeIncomePattern) private var financePatternRaw = IncomePattern.variableDaily.rawValue
    @AppStorage(AppSettingsKeys.gamificationEnabled) private var gamificationEnabled = true
    @AppStorage(AppSettingsKeys.virtualGardenEnabled) private var virtualGardenEnabled = true
    @AppStorage(AppSettingsKeys.userDisplayName) private var userDisplayName = ""
    @AppStorage(DailyPriorityStore.storageKey) private var priorityData: Data = Data()
    @AppStorage(AppSettingsKeys.quietHoursEnabled) private var quietHoursEnabled = false
    @AppStorage(AppSettingsKeys.quietStartMinutes) private var quietStartMinutes = 22 * 60
    @AppStorage(AppSettingsKeys.financePrivacyLockEnabled) private var financePrivacyLockEnabled = false
    @AppStorage(AppSettingsKeys.financeHideAmounts) private var financeHideAmounts = false
    @AppStorage(AppSettingsKeys.pinnedMainGoalID) private var pinnedMainGoalIDRaw = ""
    @State private var eveningReviewVersion = 0

    @State private var presentationStore = IntelligencePresentationStore()
    @State private var snapshot: DashboardSnapshot?
    @State private var dismissalVersion = 0
    @State private var sheet: DashboardSheet?
    @State private var newItemIsPriority = false
    @State private var showsRewardsCenter = false
    @State private var financeUndoNotice: FinanceUndoNotice?
    @State private var inspectorSelection: DashboardInspectorSelection?
    @State private var pendingRecommendationConfirmation: PendingRecommendationConfirmation?
    @State private var recommendationUndoToken: RecommendationUndoToken?
    @State private var recommendationActionVersion = 0

    // حالة التنفيذ اليومي المستعادة
    @State private var showsQuickAddTask = false
    @State private var quickTaskTitle = ""
    @State private var expandsDoneTasks = false
    @State private var expandsDoneHabits = false

    private var isEnglish: Bool { AppLanguage.current() == .english }
    private var today: DayKey { DayKey.today(calendar: .gregorian()) }
    private var todayKey: String { today.rawValue }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        if isEnglish {
            switch hour {
            case 5..<12: return "Good morning"
            case 12..<17: return "Good afternoon"
            case 17..<22: return "Good evening"
            default: return "Quiet night"
            }
        }
        switch hour {
        case 5..<12: return "صباح الخير"
        case 12..<17: return "نهارك سعيد"
        case 17..<22: return "مساء الخير"
        default: return "ليلة هادئة"
        }
    }

    private var bestCurrentStreak: Int {
        habits.map { $0.currentStreak() }.max() ?? 0
    }

    private var rewardSummary: RewardSummary {
        RewardEngine.evaluate(habits: habits, tasks: tasks, goals: goals)
    }

    private var priorityPins: DailyPriorityStore.Pins {
        DailyPriorityStore.decode(priorityData)
    }

    private var taskPriorityByID: [UUID: TaskPriority] {
        Dictionary(
            taskMetas.map { ($0.taskID, $0.priority) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private var linkedGoalByTaskID: [UUID: String] {
        var map: [UUID: String] = [:]
        for task in tasks {
            if let goal = GoalLinkService.goal(for: task, goals: goals, links: goalLinks) {
                map[task.id] = goal.title
            }
        }
        return map
    }

    private var focusTasks: [DailyTask] {
        let todayDate = today.date(in: Calendar.gregorian().timeZone)
        let overdue = tasks.filter { $0.isOverdue(asOf: todayDate) }.sorted { $0.day < $1.day }
        let due = tasks.filter { $0.isDue(on: todayDate) }
        let sortedDue = due.filter { !$0.isDone } + due.filter { $0.isDone }
        return overdue + sortedDue
    }

    private var scheduledHabits: [Habit] {
        let active = habits.filter { !HabitManagementPersistence.isArchived($0.id) && $0.isScheduled(on: today) }
        return active.filter { !$0.isCompleted(on: today) } + active.filter { $0.isCompleted(on: today) }
    }

    /// بصمة خفيفة لإعادة بناء لقطة العرض فقط عند تغيّر المدخلات الفعلية.
    private var snapshotFingerprint: String {
        let habitLogCount = habits.reduce(0) { $0 + $1.logs.count }
        let doneTasks = tasks.filter(\.isDone).count
        let doneGoals = goals.filter(\.isCompleted).count
        return [
            todayKey,
            "h:\(habits.count)-\(habitLogCount)",
            "t:\(tasks.count)-\(doneTasks)",
            "g:\(goals.count)-\(doneGoals)",
            "l:\(goalLinks.count)",
            "m:\(taskMetas.count)",
            "s:\(sleepLogs.count)-\(sleepSchedules.count)",
            "f:\(financeTransactions.count)-\(financePrivacyLockEnabled)-\(financeHideAmounts)",
            "b:\(busyDayKey)",
            "w:\(weeklyReviewDismissedWeek)",
            "q:\(quietHoursEnabled)-\(quietStartMinutes)",
            "p:\(priorityData.count)",
            "d:\(dismissalVersion)",
            "r:\(recommendationActionVersion)",
            "mg:\(pinnedMainGoalIDRaw)",
            "er:\(eveningReviewVersion)"
        ].joined(separator: "|")
    }

    var body: some View {
        let currentSnapshot = snapshot ?? buildSnapshot()

        Group {
            #if os(macOS)
            macOSExperience(snapshot: currentSnapshot)
            #else
            iPhoneExperience(snapshot: currentSnapshot)
            #endif
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.dashboard.title, displayMode: .large)
        .task(id: snapshotFingerprint) {
            snapshot = buildSnapshot()
        }
        .onReceive(NotificationCenter.default.publisher(for: .dashboardQuickTaskRequested)) { _ in
            if currentSnapshot.adaptiveState == .emptyStart {
                newItemIsPriority = false
                sheet = .task
            } else {
                withAnimation(.snappy) { showsQuickAddTask = true }
            }
        }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: .macToggleInspector)) { _ in
            withAnimation(.snappy) {
                if inspectorSelection != nil {
                    inspectorSelection = nil
                } else if let firstPriority = currentSnapshot.topPriorities.first {
                    inspectorSelection = .priority(firstPriority)
                } else if let firstTask = focusTasks.first {
                    inspectorSelection = .task(firstTask)
                } else if let firstHabit = scheduledHabits.first {
                    inspectorSelection = .habit(firstHabit)
                } else if let rec = currentSnapshot.primaryRecommendation {
                    inspectorSelection = .recommendation(rec)
                }
            }
        }
        #endif
        .sheet(item: $sheet, onDismiss: {
            newItemIsPriority = false
            presentationStore.invalidateAll()
            snapshot = buildSnapshot()
        }) { activeSheet in
            Group {
                switch activeSheet {
                case .habit:
                    AddEditHabitView(defaultsToPriority: newItemIsPriority)
                case .task:
                    AddEditTaskView(defaultsToPriority: newItemIsPriority)
                case .financeIncome:
                    FinanceTransactionEditorView(initialType: .income) { snap in
                        financeUndoNotice = makeFinanceUndoNotice(
                            message: isEnglish ? "Deleted “\(snap.label)”" : "حُذفت «\(snap.label)»",
                            snapshot: snap,
                            in: context
                        )
                    }
                case .financeExpense:
                    FinanceTransactionEditorView(initialType: .expense) { snap in
                        financeUndoNotice = makeFinanceUndoNotice(
                            message: isEnglish ? "Deleted “\(snap.label)”" : "حُذفت «\(snap.label)»",
                            snapshot: snap,
                            in: context
                        )
                    }
                case .sleep:
                    SleepLogEditorView()
                case .newGoal:
                    GoalEditorView()
                case .planner(let mode, let day):
                    DailyPlannerView(initialMode: mode, initialDay: day)
                case .focusTimer(let habit):
                    let targetMins = max(HabitProgressService.config(for: habit.id, in: context)?.targetCount ?? 15, 1)
                    FocusTimerView(habit: habit, targetMinutes: targetMins, day: today)
                case .adhkar(let habit):
                    let configured = HabitSmartPersistence.profile(for: habit.id).adhkarPeriod
                    AdhkarView(
                        initialPeriod: configured ?? AdhkarPeriod.matchingHabitName(habit.name),
                        linkedHabit: habit,
                        linkedDay: today
                    )
                }
            }
            .appSheetPresentation()
        }
        .sheet(isPresented: $showsRewardsCenter) {
            RewardsCenterView(summary: rewardSummary)
                .appSheetPresentation()
        }
        .financeUndoBanner($financeUndoNotice)
        .confirmationDialog(
            isEnglish ? "Confirm Action" : "تأكيد الإجراء",
            isPresented: Binding(
                get: { pendingRecommendationConfirmation != nil },
                set: { if !$0 { pendingRecommendationConfirmation = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pending = pendingRecommendationConfirmation {
                Button(pending.descriptor.title) {
                    commitRecommendationAction(pending.recommendation)
                    pendingRecommendationConfirmation = nil
                }
                Button(isEnglish ? "Cancel" : "إلغاء", role: .cancel) {
                    pendingRecommendationConfirmation = nil
                }
            }
        } message: {
            if let pending = pendingRecommendationConfirmation, let impact = pending.descriptor.impactSummary {
                Text(impact)
            }
        }
        .overlay(alignment: .bottom) {
            if let token = recommendationUndoToken {
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppColors.emerald)
                    Text(token.message)
                        .font(.caption.weight(.semibold))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button(isEnglish ? "Undo" : "تراجع") {
                        undoRecommendationAction(token)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.colorIdentity.accent)
                    .buttonStyle(.plain)
                    Button {
                        withAnimation(.snappy) { recommendationUndoToken = nil }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .buttonStyle(.plain)
                }
                .appCard(padding: AppSpacing.sm, cornerRadius: AppRadius.card)
                .padding(.horizontal, AppSpacing.md)
                .padding(.bottom, AppSpacing.md)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - iPhone Experience (Compact Vertical Command Cockpit)

    #if os(iOS)
    private func iPhoneExperience(snapshot: DashboardSnapshot) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    DashboardHeaderView(
                        greeting: greeting,
                        displayName: userDisplayName,
                        snapshot: snapshot,
                        bestStreak: bestCurrentStreak,
                        totalXP: rewardSummary.totalXP,
                        gamificationEnabled: gamificationEnabled,
                        isCompact: true,
                        onToggleBusyDay: toggleBusyDay,
                        onOpenSettings: { shell.showsSettings = true },
                        onOpenRewards: { showsRewardsCenter = true },
                        onOpenHabits: { router.select(.habits) },
                        onQuickAction: handleQuickAction
                    )

                    if snapshot.adaptiveState == .emptyStart {
                        DashboardEmptyLaunchpad(
                            onAddTask: { sheet = .task },
                            onAddHabit: { sheet = .habit },
                            onAddGoal: { sheet = .newGoal }
                        )
                    } else {
                        if snapshot.shouldShowWeeklyReviewBanner {
                            weeklyReviewBanner(summary: snapshot.weeklyReviewSummary)
                        }

                        primaryRecommendationSection(snapshot: snapshot)

                        DashboardAdaptiveActionCard(
                            snapshot: snapshot,
                            onDeferTaskToTomorrow: deferTaskToTomorrow,
                            onOpenPlanner: { openPlanner(mode: .timeline) },
                            onDisableBusyDay: { busyDayKey = "" },
                            onSaveEveningReview: { note, suggestion in
                                saveEveningReviewSnapshot(note: note, suggestion: suggestion, snapshot: snapshot)
                            }
                        )

                        DashboardPrioritiesCard(
                            items: snapshot.topPriorities,
                            totalCount: snapshot.totalPriorityCandidatesCount,
                            isBusyDay: snapshot.isBusyDay,
                            today: today,
                            selectedID: nil,
                            habitLookup: { id in habits.first(where: { $0.id == id }) },
                            onToggleItem: togglePriorityItem,
                            onStartHabitTimer: { sheet = .focusTimer($0) },
                            onUnpinItem: unpinPriorityItem,
                            onSelectItem: { openPriorityDestination($0) },
                            onOpenPlanner: { openPlanner(mode: .timeline) },
                            onAddPriorityTask: {
                                newItemIsPriority = true
                                sheet = .task
                            },
                            onAddPriorityHabit: {
                                newItemIsPriority = true
                                sheet = .habit
                            }
                        )

                        DashboardTimelineCard(
                            entries: snapshot.timelineEntries,
                            currentPeriod: snapshot.currentTimelinePeriod,
                            onOpenPlanner: { openPlanner(mode: .timeline) }
                        )

                        DashboardExecutionCard(
                            today: today,
                            focusTasks: focusTasks,
                            scheduledHabits: scheduledHabits,
                            taskPriorityByID: taskPriorityByID,
                            linkedGoalByTaskID: linkedGoalByTaskID,
                            priorityPins: priorityPins,
                            isBusyDay: snapshot.isBusyDay,
                            isCompact: true,
                            selectedTaskID: nil,
                            selectedHabitID: nil,
                            showsQuickAdd: $showsQuickAddTask,
                            quickTaskTitle: $quickTaskTitle,
                            expandsDoneTasks: $expandsDoneTasks,
                            expandsDoneHabits: $expandsDoneHabits,
                            onAddQuickTask: addQuickTask,
                            onToggleTask: toggleTask,
                            onPinTask: setTaskPinned,
                            onPinHabit: setHabitPinned,
                            onMakeUpHabit: makeUpHabit,
                            onStartHabitTimer: { sheet = .focusTimer($0) },
                            onSelectTask: { _ in router.select(.tasks) },
                            onSelectHabit: { _ in router.select(.habits) },
                            onOpenAllTasks: { router.select(.tasks) },
                            onOpenAllHabits: { router.select(.habits) },
                            onOpenAddTaskSheet: { sheet = .task },
                            onOpenAddHabitSheet: { sheet = .habit },
                            onToggleBusyDay: toggleBusyDay
                        )

                        glimpsesStack(snapshot: snapshot, isCompact: true)
                    }
                }
                .appScreenContent(maxWidth: 720)
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: showsQuickAddTask) { _, isShowing in
                guard isShowing else { return }
                withAnimation(.snappy) {
                    proxy.scrollTo("dashboardQuickAdd", anchor: .center)
                }
            }
        }
    }
    #endif

    // MARK: - macOS Experience (Adaptive Multi-Column Studio + MacInspectorShell)

    #if os(macOS)
    private func macOSExperience(snapshot: DashboardSnapshot) -> some View {
        HStack(alignment: .top, spacing: 0) {
            GeometryReader { geo in
                let isCompactWidth = geo.size.width < 720
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        DashboardHeaderView(
                            greeting: greeting,
                            displayName: userDisplayName,
                            snapshot: snapshot,
                            bestStreak: bestCurrentStreak,
                            totalXP: rewardSummary.totalXP,
                            gamificationEnabled: gamificationEnabled,
                            isCompact: isCompactWidth,
                            onToggleBusyDay: toggleBusyDay,
                            onOpenSettings: nil,
                            onOpenRewards: { showsRewardsCenter = true },
                            onOpenHabits: { router.select(.habits) },
                            onQuickAction: handleQuickAction
                        )

                        if snapshot.adaptiveState == .emptyStart {
                            DashboardEmptyLaunchpad(
                                onAddTask: { sheet = .task },
                                onAddHabit: { sheet = .habit },
                                onAddGoal: { sheet = .newGoal }
                            )
                        } else {
                            if snapshot.shouldShowWeeklyReviewBanner {
                                weeklyReviewBanner(summary: snapshot.weeklyReviewSummary)
                            }

                            if !isCompactWidth {
                                HStack(alignment: .top, spacing: AppSpacing.md) {
                                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                                        primaryRecommendationSection(snapshot: snapshot)

                                        DashboardAdaptiveActionCard(
                                            snapshot: snapshot,
                                            onDeferTaskToTomorrow: deferTaskToTomorrow,
                                            onOpenPlanner: { openPlanner(mode: .timeline) },
                                            onDisableBusyDay: { busyDayKey = "" },
                                            onSaveEveningReview: { note, suggestion in
                                                saveEveningReviewSnapshot(note: note, suggestion: suggestion, snapshot: snapshot)
                                            }
                                        )

                                        DashboardPrioritiesCard(
                                            items: snapshot.topPriorities,
                                            totalCount: snapshot.totalPriorityCandidatesCount,
                                            isBusyDay: snapshot.isBusyDay,
                                            today: today,
                                            selectedID: selectedPriorityID,
                                            habitLookup: { id in habits.first(where: { $0.id == id }) },
                                            onToggleItem: togglePriorityItem,
                                            onStartHabitTimer: { sheet = .focusTimer($0) },
                                            onUnpinItem: unpinPriorityItem,
                                            onSelectItem: { inspectorSelection = .priority($0) },
                                            onOpenPlanner: { openPlanner(mode: .timeline) },
                                            onAddPriorityTask: {
                                                newItemIsPriority = true
                                                sheet = .task
                                            },
                                            onAddPriorityHabit: {
                                                newItemIsPriority = true
                                                sheet = .habit
                                            }
                                        )

                                        DashboardTimelineCard(
                                            entries: snapshot.timelineEntries,
                                            currentPeriod: snapshot.currentTimelinePeriod,
                                            onOpenPlanner: { openPlanner(mode: .timeline) }
                                        )

                                        DashboardExecutionCard(
                                            today: today,
                                            focusTasks: focusTasks,
                                            scheduledHabits: scheduledHabits,
                                            taskPriorityByID: taskPriorityByID,
                                            linkedGoalByTaskID: linkedGoalByTaskID,
                                            priorityPins: priorityPins,
                                            isBusyDay: snapshot.isBusyDay,
                                            isCompact: geo.size.width < 1040,
                                            selectedTaskID: selectedTaskID,
                                            selectedHabitID: selectedHabitID,
                                            showsQuickAdd: $showsQuickAddTask,
                                            quickTaskTitle: $quickTaskTitle,
                                            expandsDoneTasks: $expandsDoneTasks,
                                            expandsDoneHabits: $expandsDoneHabits,
                                            onAddQuickTask: addQuickTask,
                                            onToggleTask: toggleTask,
                                            onPinTask: setTaskPinned,
                                            onPinHabit: setHabitPinned,
                                            onMakeUpHabit: makeUpHabit,
                                            onStartHabitTimer: { sheet = .focusTimer($0) },
                                            onSelectTask: { inspectorSelection = .task($0) },
                                            onSelectHabit: { inspectorSelection = .habit($0) },
                                            onOpenAllTasks: { router.select(.tasks) },
                                            onOpenAllHabits: { router.select(.habits) },
                                            onOpenAddTaskSheet: { sheet = .task },
                                            onOpenAddHabitSheet: { sheet = .habit },
                                            onToggleBusyDay: toggleBusyDay
                                        )
                                    }
                                    .frame(maxWidth: .infinity, alignment: .topLeading)

                                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                                        glimpsesStack(snapshot: snapshot, isCompact: false)
                                    }
                                    .frame(width: min(360, max(290, geo.size.width * 0.34)), alignment: .topLeading)
                                }
                            } else {
                                VStack(alignment: .leading, spacing: AppSpacing.md) {
                                    primaryRecommendationSection(snapshot: snapshot)

                                    DashboardAdaptiveActionCard(
                                        snapshot: snapshot,
                                        onDeferTaskToTomorrow: deferTaskToTomorrow,
                                        onOpenPlanner: { openPlanner(mode: .timeline) },
                                        onDisableBusyDay: { busyDayKey = "" },
                                        onSaveEveningReview: { note, suggestion in
                                            saveEveningReviewSnapshot(note: note, suggestion: suggestion, snapshot: snapshot)
                                        }
                                    )

                                    DashboardPrioritiesCard(
                                        items: snapshot.topPriorities,
                                        totalCount: snapshot.totalPriorityCandidatesCount,
                                        isBusyDay: snapshot.isBusyDay,
                                        today: today,
                                        selectedID: selectedPriorityID,
                                        habitLookup: { id in habits.first(where: { $0.id == id }) },
                                        onToggleItem: togglePriorityItem,
                                        onStartHabitTimer: { sheet = .focusTimer($0) },
                                        onUnpinItem: unpinPriorityItem,
                                        onSelectItem: { inspectorSelection = .priority($0) },
                                        onOpenPlanner: { openPlanner(mode: .timeline) },
                                        onAddPriorityTask: {
                                            newItemIsPriority = true
                                            sheet = .task
                                        },
                                        onAddPriorityHabit: {
                                            newItemIsPriority = true
                                            sheet = .habit
                                        }
                                    )

                                    DashboardTimelineCard(
                                        entries: snapshot.timelineEntries,
                                        currentPeriod: snapshot.currentTimelinePeriod,
                                        onOpenPlanner: { openPlanner(mode: .timeline) }
                                    )

                                    DashboardExecutionCard(
                                        today: today,
                                        focusTasks: focusTasks,
                                        scheduledHabits: scheduledHabits,
                                        taskPriorityByID: taskPriorityByID,
                                        linkedGoalByTaskID: linkedGoalByTaskID,
                                        priorityPins: priorityPins,
                                        isBusyDay: snapshot.isBusyDay,
                                        isCompact: true,
                                        selectedTaskID: selectedTaskID,
                                        selectedHabitID: selectedHabitID,
                                        showsQuickAdd: $showsQuickAddTask,
                                        quickTaskTitle: $quickTaskTitle,
                                        expandsDoneTasks: $expandsDoneTasks,
                                        expandsDoneHabits: $expandsDoneHabits,
                                        onAddQuickTask: addQuickTask,
                                        onToggleTask: toggleTask,
                                        onPinTask: setTaskPinned,
                                        onPinHabit: setHabitPinned,
                                        onMakeUpHabit: makeUpHabit,
                                        onStartHabitTimer: { sheet = .focusTimer($0) },
                                        onSelectTask: { inspectorSelection = .task($0) },
                                        onSelectHabit: { inspectorSelection = .habit($0) },
                                        onOpenAllTasks: { router.select(.tasks) },
                                        onOpenAllHabits: { router.select(.habits) },
                                        onOpenAddTaskSheet: { sheet = .task },
                                        onOpenAddHabitSheet: { sheet = .habit },
                                        onToggleBusyDay: toggleBusyDay
                                    )

                                    glimpsesStack(snapshot: snapshot, isCompact: true)
                                }
                            }
                        }
                    }
                    .appScreenContent(maxWidth: .infinity)
                }
            }

            if inspectorSelection != nil {
                MacInspectorShell(
                    title: isEnglish ? "Quick Inspector" : "المعاينة السريعة",
                    onClose: {
                        withAnimation(.snappy) {
                            inspectorSelection = nil
                        }
                    }
                ) {
                    macOSInspectorContent
                }
                .frame(width: 320)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: inspectorSelection)
    }

    private var selectedPriorityID: UUID? {
        if case .priority(let item) = inspectorSelection { return item.id }
        return nil
    }

    private var selectedTaskID: UUID? {
        if case .task(let task) = inspectorSelection { return task.id }
        return nil
    }

    private var selectedHabitID: UUID? {
        if case .habit(let habit) = inspectorSelection { return habit.id }
        return nil
    }

    @ViewBuilder
    private var macOSInspectorContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            switch inspectorSelection {
            case .priority(let item):
                if item.kind == .habit, let habit = habits.first(where: { $0.id == item.id }) {
                    habitInspectorBody(habit)
                } else {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        DomainBadge(
                            title: isEnglish ? "Task" : "مهمة",
                            systemImage: item.systemImage,
                            tint: item.tint
                        )
                        Text(item.title)
                            .font(AppTypography.rowTitle)
                        if let sub = item.subtitle, !sub.isEmpty {
                            Text(sub)
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        Divider()
                        Button {
                            togglePriorityItem(item)
                            inspectorSelection = nil
                        } label: {
                            Label(
                                item.isDone
                                    ? (isEnglish ? "Mark Incomplete" : "إلغاء الإنجاز")
                                    : (isEnglish ? "Complete Now" : "إنجاز الآن"),
                                systemImage: item.isDone ? "arrow.uturn.backward.circle" : "checkmark.circle.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        Button {
                            openPriorityDestination(item)
                        } label: {
                            Label(isEnglish ? "Open Full Workspace" : "فتح القسم الكامل", systemImage: "arrow.up.right.square")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }

            case .task(let task):
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    DomainBadge(
                        title: isEnglish ? "Task" : "مهمة",
                        systemImage: "checklist",
                        tint: DesignTokens.DomainColor.tasks.color
                    )
                    Text(task.title)
                        .font(AppTypography.rowTitle)
                    if let goalTitle = linkedGoalByTaskID[task.id] {
                        Label(goalTitle, systemImage: "target")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.DomainColor.goals.color)
                    }
                    Divider()
                    Button {
                        toggleTask(task)
                        inspectorSelection = nil
                    } label: {
                        Label(
                            task.isDone
                                ? (isEnglish ? "Mark Incomplete" : "إلغاء الإنجاز")
                                : (isEnglish ? "Complete Task" : "إنجاز المهمة"),
                            systemImage: task.isDone ? "arrow.uturn.backward.circle" : "checkmark.circle.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        router.select(.tasks)
                    } label: {
                        Label(isEnglish ? "Open Tasks" : "فتح المهام", systemImage: "arrow.up.right.square")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

            case .habit(let habit):
                habitInspectorBody(habit)

            case .recommendation(let rec):
                let fields = UnifiedRecommendationDisplayFields(from: rec)
                let descriptor = RecommendationActionService.describeAction(
                    for: rec,
                    tasks: tasks,
                    habits: habits,
                    goals: goals
                )
                let lifecycle = RecommendationStateStore.lifecycleState(for: rec)

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack(spacing: 6) {
                        DomainBadge(
                            title: rec.category.title,
                            systemImage: iconForRecommendation(rec),
                            tint: tintForRecommendation(rec)
                        )
                        Text(fields.basisTitle)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    Text(fields.title)
                        .font(AppTypography.rowTitle)
                    if let explanation = fields.explanation {
                        Text(explanation)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    if let evidence = fields.evidence {
                        Label(evidence, systemImage: "chart.line.uptrend.xyaxis")
                            .font(.caption2)
                            .foregroundStyle(tintForRecommendation(rec))
                    }
                    Text("\(fields.sourceEngineTitle) · \(fields.confidenceTitle) · \(fields.sufficiencyTitle)")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    if let window = fields.timeWindowLabel {
                        Label(window, systemImage: "clock")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    if let priorityReason = fields.priorityReason {
                        Label(priorityReason, systemImage: "arrow.up.circle")
                            .font(.caption2)
                            .foregroundStyle(.primary)
                    }
                    if let invalidation = fields.invalidationCondition {
                        Label(invalidation, systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    Divider()
                    Button {
                        requestExecuteRecommendation(rec)
                    } label: {
                        Label(lifecycle == .executed ? "تم التنفيذ" : descriptor.title, systemImage: lifecycle == .executed ? "checkmark.seal.fill" : "arrow.forward.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(lifecycle == .executed)

                    if lifecycle == .pending {
                        Button {
                            acceptRecommendation(rec)
                        } label: {
                            Label("قبول التوصية", systemImage: "hand.thumbsup")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }

                    if lifecycle != .executed {
                        Menu {
                            ForEach(RecommendationSnoozeOption.allCases) { option in
                                Button(option.title) {
                                    snoozeRecommendation(rec, option: option)
                                    inspectorSelection = nil
                                }
                            }
                        } label: {
                            Label("تأجيل التوصية", systemImage: "clock.badge.questionmark")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }

                    Button {
                        dismissRecommendation(rec)
                        inspectorSelection = nil
                    } label: {
                        Label(isEnglish ? "Dismiss" : "تجاهل", systemImage: "xmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

            case nil:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private func habitInspectorBody(_ habit: Habit) -> some View {
        let done = habit.isCompleted(on: today)
        let isAdhkar = isAdhkarHabit(habit)
        let streak = habit.currentStreak(today: today)

        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            DomainBadge(
                title: isEnglish ? "Habit" : "عادة",
                systemImage: habit.icon,
                tint: habit.color
            )
            Text(habit.name)
                .font(AppTypography.rowTitle)
            if streak > 0 {
                Label(ArabicCount.streakDays(streak), systemImage: "flame.fill")
                    .font(.caption)
                    .foregroundStyle(AppColors.luminousAmber)
            }
            if !habit.cue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Label(habit.cue, systemImage: "link")
                    .font(.caption)
                    .foregroundStyle(habit.color)
            }
            Divider()

            if isAdhkar && !done {
                Button {
                    sheet = .adhkar(habit)
                } label: {
                    Label(isEnglish ? "Open Adhkar Checklist" : "فتح قائمة الأذكار", systemImage: "book.pages.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
            } else {
                Button {
                    _ = ActivityProgressEngine.toggleHabit(habit, on: today, source: "dashboardInspector", in: context)
                    try? context.save()
                    Task { await HabitReminder.refresh(habit: habit) }
                    presentationStore.invalidateAll()
                    snapshot = buildSnapshot()
                    inspectorSelection = nil
                } label: {
                    Label(
                        done
                            ? (isEnglish ? "Mark Incomplete" : "إلغاء الإنجاز")
                            : (isEnglish ? "Complete Habit" : "إنجاز العادة"),
                        systemImage: done ? "arrow.uturn.backward.circle" : "checkmark.circle.fill"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
            }

            Button {
                sheet = .focusTimer(habit)
            } label: {
                Label(isEnglish ? "Focus Timer" : "مؤقت التركيز", systemImage: "timer")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())

            Button {
                router.select(.habits)
            } label: {
                Label(isEnglish ? "Open Habits" : "فتح العادات", systemImage: "arrow.up.right.square")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
    #endif

    // MARK: - Shared Sections

    @ViewBuilder
    private func primaryRecommendationSection(snapshot: DashboardSnapshot) -> some View {
        if let rec = snapshot.primaryRecommendation {
            let descriptor = RecommendationActionService.describeAction(
                for: rec,
                tasks: tasks,
                habits: habits,
                goals: goals
            )
            #if os(macOS)
            let inspectHandler: (() -> Void)? = { inspectorSelection = .recommendation(rec) }
            #else
            let inspectHandler: (() -> Void)? = nil
            #endif
            UnifiedRecommendationCard(
                recommendation: rec,
                lifecycleState: RecommendationStateStore.lifecycleState(for: rec),
                actionTitle: descriptor.title,
                onAccept: { acceptRecommendation(rec) },
                onSnooze: { option in snoozeRecommendation(rec, option: option) },
                onDismiss: { dismissRecommendation(rec) },
                onInspect: inspectHandler,
                onExecute: { requestExecuteRecommendation(rec) }
            )
        } else {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppColors.emerald)
                    .frame(width: 30, height: 30)
                    .background(AppColors.emerald.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(isEnglish ? "Steady Day — No Urgent Alerts" : "يوم مستقر — لا توجد تنبيهات عاجلة")
                        .font(.subheadline.weight(.semibold))
                    Text(isEnglish
                         ? "Focus on your top priorities at your own pace."
                         : "ركّز على أولوياتك بهدوء وبالوتيرة التي تناسبك.")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: AppSpacing.sm, cornerRadius: AppRadius.card)
        }
    }

    private func glimpsesStack(snapshot: DashboardSnapshot, isCompact: Bool) -> some View {
        let visibleCards = theme.visibleDashboardCards
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(visibleCards) { card in
                switch card {
                case .goalRunway:
                    DashboardGoalGlimpseCard(
                        glimpse: snapshot.goalGlimpse,
                        activeGoalsCount: snapshot.activeGoalsCount,
                        maxLinkedTasks: isCompact ? 1 : 3,
                        onOpenGoals: { router.select(.goals) },
                        onNewGoal: { sheet = .newGoal },
                        onToggleLinkedTask: toggleLinkedTask,
                        onTogglePinMainGoal: togglePinMainGoal
                    )
                case .finance:
                    DashboardFinanceGlimpseCard(
                        glimpse: snapshot.financeGlimpse,
                        onOpenFinance: { router.select(.finance) },
                        onAddIncome: { sheet = .financeIncome },
                        onAddExpense: { sheet = .financeExpense }
                    )
                case .sleep:
                    if let sleepGlimpse = snapshot.sleepGlimpse {
                        DashboardSleepGlimpseCard(
                            glimpse: sleepGlimpse,
                            onOpenSleep: { router.select(.sleep) },
                            onLogSleep: { sheet = .sleep }
                        )
                    }
                case .insights:
                    DashboardInsightsCard(
                        snapshot: snapshot,
                        rewardSummary: gamificationEnabled ? rewardSummary : nil,
                        virtualGardenEnabled: virtualGardenEnabled,
                        isCompact: isCompact,
                        onOpenHabits: { router.select(.habits) },
                        onOpenTasks: { router.select(.tasks) },
                        onOpenPlanner: { openPlanner(mode: .timeline) },
                        onOpenAnalytics: { router.select(.analytics) },
                        onOpenLibrary: { router.select(.library) },
                        onOpenRewards: { showsRewardsCenter = true }
                    )
                case .dayDeck, .priorities, .execution:
                    EmptyView()
                }
            }
        }
    }

    private func weeklyReviewBanner(summary: String?) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "sparkles")
                .foregroundStyle(theme.colorIdentity.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(isEnglish ? "Weekly Review Ready" : "المراجعة الأسبوعية جاهزة")
                    .font(.caption.weight(.bold))
                if let summary, !summary.isEmpty {
                    Text(summary)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(2)
                }
            }
            Spacer()
            Button(isEnglish ? "Open" : "عرض") {
                router.select(.analytics)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(theme.colorIdentity.accent, in: Capsule())
            .buttonStyle(.plain)
        }
        .appCard(padding: AppSpacing.sm, cornerRadius: AppRadius.card)
    }

    // MARK: - Actions & Helpers

    private func buildSnapshot() -> DashboardSnapshot {
        DashboardPresentationBuilder.build(
            store: presentationStore,
            habits: habits,
            tasks: tasks,
            goals: goals,
            goalLinks: goalLinks,
            taskMetas: taskMetas,
            sleepLogs: sleepLogs,
            sleepSchedules: sleepSchedules,
            financeTransactions: financeTransactions,
            financeCategories: financeCategories,
            financeAccounts: financeAccounts,
            financePatternRaw: financePatternRaw,
            priorityPins: priorityPins
        )
    }

    private func isAdhkarHabit(_ habit: Habit) -> Bool {
        HabitSmartPersistence.profile(for: habit.id).executionMode == .adhkar
            || AdhkarPeriod.isAdhkarHabit(name: habit.name)
    }

    private func toggleBusyDay() {
        withAnimation(.snappy) {
            busyDayKey = (busyDayKey == todayKey) ? "" : todayKey
        }
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func handleQuickAction(_ target: QuickAddTarget) {
        switch target {
        case .task:
            if snapshot?.adaptiveState == .emptyStart {
                sheet = .task
            } else {
                withAnimation(.snappy) { showsQuickAddTask = true }
            }
        case .habit:
            sheet = .habit
        case .goal:
            sheet = .newGoal
        case .finance:
            sheet = .financeExpense
        case .sleep:
            sheet = .sleep
        case .knowledge:
            shell.quickAddTarget = .knowledge
        }
    }

    private func openPlanner(mode: PlannerDisplayMode) {
        #if os(iOS)
        shell.selectedPlanTab = (mode == .calendar) ? .calendar : .timeline
        router.select(.planner)
        #else
        sheet = .planner(mode, today)
        #endif
    }

    private func addQuickTask() {
        let trimmed = quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(.snappy) {
            context.insert(DailyTask(title: trimmed, day: .now))
            quickTaskTitle = ""
        }
        try? context.save()
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func toggleTask(_ task: DailyTask) {
        withAnimation(.snappy) {
            _ = ActivityProgressEngine.toggleTask(task, in: context)
            try? context.save()
        }
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func toggleLinkedTask(_ taskID: UUID) {
        guard let task = tasks.first(where: { $0.id == taskID }) else { return }
        toggleTask(task)
    }

    private func makeUpHabit(_ habit: Habit, on missedDay: DayKey) {
        withAnimation(.snappy) {
            _ = ActivityProgressEngine.markHabitCompleted(habit, on: missedDay, source: "dashboardMakeup", in: context)
            try? context.save()
        }
        Task { await HabitReminder.refresh(habit: habit) }
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func setTaskPinned(_ taskID: UUID, pinned: Bool) {
        var data = priorityData
        DailyPriorityStore.setTask(taskID, pinned: pinned, in: &data)
        withAnimation(.snappy) { priorityData = data }
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func setHabitPinned(_ habitID: UUID, pinned: Bool) {
        var data = priorityData
        DailyPriorityStore.setHabit(habitID, pinned: pinned, in: &data)
        withAnimation(.snappy) { priorityData = data }
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func unpinPriorityItem(_ item: DashboardPriorityItemModel) {
        switch item.kind {
        case .task: setTaskPinned(item.id, pinned: false)
        case .habit: setHabitPinned(item.id, pinned: false)
        }
    }

    private func togglePriorityItem(_ item: DashboardPriorityItemModel) {
        switch item.kind {
        case .task:
            if let task = tasks.first(where: { $0.id == item.id }) {
                toggleTask(task)
            }
        case .habit:
            if let habit = habits.first(where: { $0.id == item.id }) {
                if isAdhkarHabit(habit) && !habit.isCompleted(on: today) {
                    sheet = .adhkar(habit)
                    return
                }
                withAnimation(.snappy) {
                    _ = ActivityProgressEngine.toggleHabit(habit, on: today, source: "dashboardPriority", in: context)
                    try? context.save()
                }
                Task { await HabitReminder.refresh(habit: habit) }
                presentationStore.invalidateAll()
                snapshot = buildSnapshot()
            }
        }
    }

    private func openPriorityDestination(_ item: DashboardPriorityItemModel) {
        switch item.kind {
        case .task: router.select(.tasks)
        case .habit: router.select(.habits)
        }
    }

    private func togglePinMainGoal(_ goalID: UUID, pin: Bool) {
        withAnimation(.snappy) {
            pinnedMainGoalIDRaw = pin ? goalID.uuidString : ""
        }
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func saveEveningReviewSnapshot(note: String, suggestion: String?, snapshot currentSnapshot: DashboardSnapshot) {
        let autoSummary = isEnglish
            ? "Completed \(currentSnapshot.taskProgress.done)/\(currentSnapshot.taskProgress.total) tasks and \(currentSnapshot.habitProgress.done)/\(currentSnapshot.habitProgress.total) habits."
            : "تم إنجاز \(currentSnapshot.taskProgress.done)/\(currentSnapshot.taskProgress.total) مهام و\(currentSnapshot.habitProgress.done)/\(currentSnapshot.habitProgress.total) عادات."
        EveningReviewStore.upsert(
            dayKey: currentSnapshot.dayKey.rawValue,
            tasksDone: currentSnapshot.taskProgress.done,
            tasksTotal: currentSnapshot.taskProgress.total,
            habitsDone: currentSnapshot.habitProgress.done,
            habitsTotal: currentSnapshot.habitProgress.total,
            autoSummary: autoSummary,
            userReflectionNote: note,
            tomorrowSuggestion: suggestion
        )
        withAnimation(.snappy) {
            eveningReviewVersion += 1
        }
        self.snapshot = buildSnapshot()
    }

    private func deferTaskToTomorrow(_ candidate: DashboardDeferralCandidate) {
        guard let task = tasks.first(where: { $0.id == candidate.id }) else { return }
        withAnimation(.snappy) {
            task.day = candidate.suggestedDay.date(in: Calendar.gregorian().timeZone)
            try? context.save()
        }
        presentationStore.invalidateAll()
        snapshot = buildSnapshot()
    }

    private func acceptRecommendation(_ rec: UnifiedRecommendation) {
        withAnimation(.snappy) {
            RecommendationStateStore.accept(rec)
            recommendationActionVersion += 1
        }
        snapshot = buildSnapshot()
    }

    private func snoozeRecommendation(_ rec: UnifiedRecommendation, option: RecommendationSnoozeOption) {
        withAnimation(.snappy) {
            RecommendationStateStore.snooze(rec, option: option)
            recommendationActionVersion += 1
        }
        snapshot = buildSnapshot()
    }

    private func dismissRecommendation(_ rec: UnifiedRecommendation) {
        withAnimation(.snappy) {
            RecommendationStateStore.dismiss(rec)
            dismissalVersion += 1
            recommendationActionVersion += 1
        }
        snapshot = buildSnapshot()
    }

    private func requestExecuteRecommendation(_ rec: UnifiedRecommendation) {
        let descriptor = RecommendationActionService.describeAction(
            for: rec,
            tasks: tasks,
            habits: habits,
            goals: goals
        )
        if descriptor.requiresConfirmation {
            pendingRecommendationConfirmation = PendingRecommendationConfirmation(
                recommendation: rec,
                descriptor: descriptor
            )
        } else {
            commitRecommendationAction(rec)
        }
    }

    private func commitRecommendationAction(_ rec: UnifiedRecommendation) {
        let outcome = RecommendationActionService.execute(
            rec,
            tasks: tasks,
            habits: habits,
            goals: goals,
            context: context
        )
        switch outcome {
        case .executed(let undoToken):
            withAnimation(.snappy) {
                recommendationUndoToken = undoToken
                recommendationActionVersion += 1
                presentationStore.invalidateAll()
            }
            snapshot = buildSnapshot()
        case .navigate(let destination):
            navigateToRecommendationDestination(destination)
        case .alreadyExecuted, .targetUnavailable:
            break
        }
    }

    private func undoRecommendationAction(_ token: RecommendationUndoToken) {
        RecommendationActionService.undo(token, goals: goals, context: context)
        withAnimation(.snappy) {
            recommendationUndoToken = nil
            recommendationActionVersion += 1
            presentationStore.invalidateAll()
        }
        snapshot = buildSnapshot()
    }

    private func navigateToRecommendationDestination(_ destination: RecommendationNavigationDestination) {
        switch destination {
        case .habits: router.select(.habits)
        case .goals: router.select(.goals)
        case .planner: openPlanner(mode: .timeline)
        case .analytics: router.select(.analytics)
        case .sleep: router.select(.sleep)
        }
    }

    private func iconForRecommendation(_ rec: UnifiedRecommendation) -> String {
        switch rec.category {
        case .habit:    return "repeat"
        case .recovery: return "heart.circle.fill"
        case .goal:     return "target"
        case .planning: return "calendar.day.timeline.left"
        case .review:   return "sparkles"
        case .sleep:    return "moon.stars.fill"
        case .workload: return "bolt.fill"
        }
    }

    private func tintForRecommendation(_ rec: UnifiedRecommendation) -> Color {
        switch rec.category {
        case .habit:    return DesignTokens.DomainColor.habits.color
        case .recovery: return AppColors.luminousAmber
        case .goal:     return DesignTokens.DomainColor.goals.color
        case .planning: return DesignTokens.DomainColor.planner.color
        case .review:   return DesignTokens.DomainColor.analytics.color
        case .sleep:    return DesignTokens.DomainColor.sleep.color
        case .workload: return AppColors.luminousAmber
        }
    }
}

extension Notification.Name {
    /// يُرسل من قائمة (+) العائمة لفتح حقل المهمة السريعة في الرئيسية.
    static let dashboardQuickTaskRequested = Notification.Name("dashboardQuickTaskRequested")
}
