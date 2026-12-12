import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

/// Application composition root and window-level navigation shell.
///
/// - **macOS**: Native `NavigationSplitView` with 4 structured sidebar groups,
///   a contextual toolbar, and keyboard-first shortcuts (`⌘N`, `⌘1–9`, `⌘,`).
/// - **iPhone**: Fixed 4-tab Liquid Glass `TabView` (`اليوم`, `التخطيط`, `العادات`,
///   `المساحات`) + prominent Quick Capture `+` button (zero `More` overflow).
struct AppRootView: View {
    @Environment(AppRouter.self) private var router
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query private var tasks: [DailyTask]
    @Query private var goals: [Goal]
    @Query(sort: \FinanceCategory.sortOrder) private var financeCategories: [FinanceCategory]
    @Query private var financeRules: [FinanceCategorizationRule]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var financeTransactions: [FinanceTransaction]
    @Query private var financeObligations: [FinanceObligation]
    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var sleepLogs: [SleepLog]

    @AppStorage(AppSettingsKeys.onboarding) private var hasCompletedOnboarding = false

    @State private var showsOnboarding = false
    @State private var dayRefreshToken = 0
    @State private var quickSaveUndoMessage: String? = nil
    @State private var quickSaveUndoAction: (() -> Void)? = nil
    @State private var completedSaveAttemptIDs: Set<UUID> = []
    @State private var focusCoordinator = FocusSessionCoordinator.shared
    @State private var expandedFocusHabit: Habit? = nil

    var body: some View {
        content
            .id(dayRefreshToken)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appTheme(theme)
            .task { await refreshReminders(habits: habits) }
            .task { await refreshFinanceObligationReminders(startupDelayMilliseconds: 600) }
            .task { _ = FinanceRecurringService.generateDueTransactions(in: context) }
            .task { await FinanceDebtService.refreshReminders(in: context) }
            .task { await AdhkarReminderService.syncFromDefaults() }
            .task { await SleepReminderService.syncChallengeAlarmFromDefaults() }
            .task { WidgetSync.refresh(in: context) }
            .task { repairDuplicateLogs() }
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { notification in
                if WidgetSync.shouldRefresh(for: notification) {
                    WidgetSync.scheduleRefresh(in: context)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .adhkarReminderTapped)) { notification in
                let raw = notification.userInfo?["period"] as? String
                let period = raw.flatMap(AdhkarPeriod.init(rawValue:)) ?? AdhkarPeriod.suggestedForCurrentTime()
                shell.activeAdhkarPeriod = period
            }
            .onReceive(NotificationCenter.default.publisher(for: .sleepChallengeAlarmTriggered)) { _ in
                shell.pendingSleepChallengeAlarm = true
                router.select(.sleep)
            }
            .onReceive(NotificationCenter.default.publisher(for: .habitReminderTapped)) { notification in
                guard let rawID = notification.userInfo?["habitID"] as? String,
                      let habitID = UUID(uuidString: rawID) else { return }
                shell.pendingTappedHabitID = habitID
                router.select(.habits)
            }
            .onReceive(NotificationCenter.default.publisher(for: .habitReminderCompleted)) { notification in
                guard let rawID = notification.userInfo?["habitID"] as? String,
                      let habitID = UUID(uuidString: rawID),
                      let habit = habits.first(where: { $0.id == habitID }) else { return }
                if !habit.isCompleted() {
                    _ = ActivityProgressEngine.markHabitCompleted(habit, source: "notification", in: context)
                    try? context.save()
                    WidgetSync.refresh(in: context)
                    Task { await HabitReminder.refresh(habit: habit) }
                }
            }
            .onOpenURL { url in
                handleDeepLink(url)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    WidgetSync.flushPendingRefresh(in: context)
                    shell.showsQuickComposer = false
                    return
                }
                WidgetSync.scheduleRefresh(in: context, delay: .milliseconds(250))
                _ = FinanceRecurringService.generateDueTransactions(in: context)
                Task { await refreshReminders(habits: habits) }
                Task { await refreshFinanceObligationReminders() }
                Task { await FinanceDebtService.refreshReminders(in: context) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                handleDayOrTimeZoneChange()
            }
            #if os(iOS)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                handleDayOrTimeZoneChange()
            }
            #elseif os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                handleDayOrTimeZoneChange()
            }
            #endif
            .onAppear {
                if !hasCompletedOnboarding {
                    showsOnboarding = true
                }
            }
            .onChange(of: hasCompletedOnboarding) { _, completed in
                if !completed {
                    shell.showsSettings = false
                    showsOnboarding = true
                }
            }
            .sheet(isPresented: settingsBinding) {
                SettingsView(showsCloseButton: true)
                    .appSheetPresentation()
            }
            .sheet(item: adhkarBinding) { period in
                AdhkarView(initialPeriod: period)
                    .appSheetPresentation()
            }
            .sheet(item: $expandedFocusHabit) { habit in
                FocusTimerView(
                    habit: habit,
                    targetMinutes: focusCoordinator.targetMinutes,
                    day: focusCoordinator.day
                )
                .appSheetPresentation()
            }
            .sheet(item: quickAddBinding, onDismiss: { shell.quickAddTitle = "" }) { target in
                Group {
                    switch target {
                    case .habit:     AddEditHabitView(initialTitle: shell.quickAddTitle)
                    case .task:      AddEditTaskView(initialTitle: shell.quickAddTitle)
                    case .finance:   FinanceQuickEntryView(initialText: shell.quickAddTitle)
                    case .sleep:     SleepLogEditorView()
                    case .goal:      GoalEditorView(initialTitle: shell.quickAddTitle)
                    case .knowledge: MyLibraryView(showsCloseButton: true)
                    }
                }
                .appSheetPresentation()
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showsOnboarding) {
                OnboardingView {
                    hasCompletedOnboarding = true
                    showsOnboarding = false
                }
            }
            #elseif os(macOS)
            .sheet(isPresented: $showsOnboarding) {
                OnboardingView {
                    hasCompletedOnboarding = true
                    showsOnboarding = false
                }
                .interactiveDismissDisabled()
            }
            #endif
    }

    private var settingsBinding: Binding<Bool> {
        Binding(
            get: { shell.showsSettings },
            set: { shell.showsSettings = $0 }
        )
    }

    private var adhkarBinding: Binding<AdhkarPeriod?> {
        Binding(
            get: { shell.activeAdhkarPeriod },
            set: { shell.activeAdhkarPeriod = $0 }
        )
    }

    private var quickAddBinding: Binding<QuickAddTarget?> {
        Binding(
            get: { shell.quickAddTarget },
            set: { shell.quickAddTarget = $0 }
        )
    }

    private func refreshReminders(habits: [Habit]) async {
        await HabitReminder.refreshAll(habits: habits)
    }

    private func refreshFinanceObligationReminders(startupDelayMilliseconds: Int = 0) async {
        await FinanceObligationReminder.refreshAll(
            obligations: financeObligations,
            startupDelayMilliseconds: startupDelayMilliseconds
        )
    }

    private func handleDayOrTimeZoneChange() {
        dayRefreshToken += 1
        WidgetSync.refresh(in: context)
        _ = FinanceRecurringService.generateDueTransactions(in: context)
        Task { await refreshReminders(habits: habits) }
        Task { await refreshFinanceObligationReminders() }
        Task { await FinanceDebtService.refreshReminders(in: context) }
    }

    private func repairDuplicateLogs() {
        let report = DataIntegrityService.auditAndRepair(in: context)
        guard report.totalRepaired > 0 else { return }
        try? context.save()
        WidgetSync.refresh(in: context)
    }

    private func handleDeepLink(_ url: URL) {
        DeepLinkRouter.apply(
            url,
            router: router,
            shell: shell,
            activeHabitIDs: Set(activeHabits.map(\.id)),
            taskIDs: Set(tasks.map(\.id)),
            goalIDs: Set(goals.map(\.id)),
            linkedBookHabitID: { LibraryPersistence.book(for: $0)?.linkedHabitID }
        )
    }

    // MARK: - iPhone / iPad (4 Fixed Tabs + Prominent Quick Capture, Zero More Tab)

    #if os(iOS)
    private enum IOSTab: Hashable {
        case host(IOSTabHost)
        case add
    }

    @State private var workspacesCoordinator = WorkspacesNavigationCoordinator()
    @Environment(\.layoutDirection) private var appLayoutDirection

    private var iosTabSelection: Binding<IOSTab> {
        Binding(
            get: { .host(router.section.iosTabHost) },
            set: { newValue in
                switch newValue {
                case .host(let host):
                    shell.showsQuickComposer = false
                    switch host {
                    case .today:
                        router.select(.dashboard)
                    case .plan:
                        if router.section != .planner && router.section != .tasks {
                            router.select(shell.selectedPlanTab == .tasks ? .tasks : .planner)
                        }
                    case .habits:
                        router.select(.habits)
                    case .workspaces:
                        workspacesCoordinator.selectWorkspacesTab(router: router)
                    }
                case .add:
                    withAnimation(DesignTokens.Motion.snappy) {
                        shell.showsQuickComposer.toggle()
                    }
                }
            }
        )
    }

    private var content: some View {
        TabView(selection: iosTabSelection) {
            Tab(value: IOSTab.host(.today)) {
                NavigationStack {
                    AppSectionView(section: .dashboard)
                }
                .environment(\.layoutDirection, appLayoutDirection)
            } label: {
                Label(IOSTabHost.today.title, systemImage: IOSTabHost.today.systemImage)
            }

            Tab(value: IOSTab.host(.plan)) {
                PlanWorkspaceHubView()
                    .environment(\.layoutDirection, appLayoutDirection)
            } label: {
                Label(IOSTabHost.plan.title, systemImage: IOSTabHost.plan.systemImage)
            }
            .badge(tabBadge(for: .plan))

            Tab(value: IOSTab.host(.habits)) {
                NavigationStack {
                    AppSectionView(section: .habits)
                }
                .environment(\.layoutDirection, appLayoutDirection)
            } label: {
                Label(IOSTabHost.habits.title, systemImage: IOSTabHost.habits.systemImage)
            }
            .badge(tabBadge(for: .habits))

            Tab(value: IOSTab.host(.workspaces)) {
                NavigationStack(path: $workspacesCoordinator.path) {
                    WorkspacesHubView()
                        .navigationDestination(for: AppSection.self) { destination in
                            AppSectionView(section: destination)
                        }
                }
                .environment(\.layoutDirection, appLayoutDirection)
            } label: {
                Label(IOSTabHost.workspaces.title, systemImage: IOSTabHost.workspaces.systemImage)
            }

            if #available(iOS 27.0, *) {
                Tab(
                    AppLanguage.current() == .english ? "Add" : "إضافة",
                    systemImage: shell.showsQuickComposer ? "xmark" : "plus",
                    value: IOSTab.add,
                    role: .prominent
                ) {
                    Color.clear
                }
            }
        }
        .onChange(of: router.section) { _, newSection in
            switch newSection {
            case .tasks:
                shell.selectedPlanTab = .tasks
            case .planner:
                if shell.selectedPlanTab == .tasks {
                    shell.selectedPlanTab = .timeline
                }
            default:
                break
            }
            workspacesCoordinator.handleRouterSectionChange(newSection)
        }
        .onChange(of: workspacesCoordinator.path) { _, newPath in
            workspacesCoordinator.syncPathChange(newPath, router: router)
        }
        .onChange(of: shell.pendingTappedGoalID) { _, goalID in
            if goalID != nil {
                workspacesCoordinator.openWorkspaceDestination(.goals, router: router)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .tabViewStyle(.automatic)
        .modifier(MinimizingTabBar())
        .overlay {
            if shell.showsQuickComposer {
                QuickComposerOverlay(
                    initialSection: router.section,
                    existingHabits: quickCaptureHabitsInfo,
                    existingTaskTitlesToday: Set(tasks.filter { $0.isDue() }.map { SmartText.normalize($0.title) }),
                    existingHabitNames: Set(activeHabits.map { SmartText.normalize($0.name) }),
                    existingGoalTitles: Set(goals.filter { !$0.isCompleted }.map { SmartText.normalize($0.title) }),
                    hasSleepLoggedToday: sleepLogs.contains { $0.dayKey == DayKey.today(calendar: .gregorian()).rawValue },
                    onSaveInstant: { payload in await handleInstantQuickSave(payload) },
                    onOpenFullEditor: { target, title in queueQuickAdd(target, title: title) },
                    onReviewSection: { section in router.select(section) },
                    onDismiss: { shell.showsQuickComposer = false }
                )
                .environment(\.layoutDirection, appLayoutDirection)
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .overlay(alignment: .bottom) {
            if focusCoordinator.isActive && !shell.showsQuickComposer {
                PersistentFocusBar(
                    sessionTitle: focusCoordinator.sessionTitle,
                    remainingSeconds: focusCoordinator.remainingSeconds,
                    isPaused: focusCoordinator.isPaused,
                    tint: focusCoordinator.tint,
                    onTogglePause: { focusCoordinator.togglePause() },
                    onStop: {
                        focusCoordinator.finishAndClear(in: context, habits: habits)
                    },
                    onTapExpand: {
                        if let hID = focusCoordinator.activeHabitID,
                           let h = habits.first(where: { $0.id == hID }) {
                            expandedFocusHabit = h
                        }
                    }
                )
                .environment(\.layoutDirection, appLayoutDirection)
                .padding(.horizontal, AppSpacing.md)
                .padding(.bottom, 64)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(14)
            }
        }
        .overlay(alignment: .bottom) {
            if let msg = quickSaveUndoMessage {
                UndoBanner(
                    message: msg,
                    onUndo: {
                        quickSaveUndoAction?()
                        withAnimation(.snappy) {
                            quickSaveUndoMessage = nil
                            quickSaveUndoAction = nil
                        }
                    },
                    onDismiss: {
                        withAnimation(.snappy) {
                            quickSaveUndoMessage = nil
                            quickSaveUndoAction = nil
                        }
                    }
                )
                .padding(.horizontal, AppSpacing.md)
                .padding(.bottom, 92)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(15)
            }
        }
    }

    private func tabBadge(for host: IOSTabHost) -> Int {
        switch host {
        case .today, .workspaces:
            return 0
        case .plan:
            return tasks.filter { !$0.isDone && ($0.isDue() || $0.isOverdue()) }.count
        case .habits:
            return activeHabits.filter { $0.isScheduled() && !$0.isCompleted() }.count
        }
    }
    #endif

    // MARK: - Shared Smart Quick Capture Save & Habits Lookup

    private var quickCaptureHabitsInfo: [QuickCaptureHabitInfo] {
        let today = DayKey.today(calendar: .gregorian())
        return activeHabits.map { habit in
            let cfg = HabitProgressService.config(for: habit.id, in: context)
            return QuickCaptureHabitInfo(
                id: habit.id,
                name: habit.name,
                unit: cfg?.unit ?? "",
                isDuration: cfg?.isDuration ?? false,
                isCounted: cfg?.isCounted ?? false,
                currentTodayCount: HabitProgressService.count(for: habit.id, on: today, in: context),
                targetTodayCount: cfg.map(\.targetCount),
                isCompletedToday: habit.isCompleted(on: today)
            )
        }
    }

    @MainActor
    private func handleInstantQuickSave(_ payload: QuickComposerPayload) async -> QuickCaptureSaveResult {
        if completedSaveAttemptIDs.contains(payload.saveAttemptID) {
            return .saved(summary: "تم الحفظ مسبقاً")
        }

        let itemsToSave: [QuickComposerPayload] = payload.multiItems.isEmpty ? [payload] : payload.multiItems
        guard !itemsToSave.isEmpty else {
            return .failed(message: "لا توجد عناصر صالحة للحفظ.")
        }

        for item in itemsToSave where item.type == .finance {
            guard let amount = item.amount, amount > 0 else {
                return .failed(message: "يرجى إدخال مبلغ مالي أكبر من 0 قبل الحفظ.")
            }
        }

        var undoBlocks: [() -> Void] = []
        var savedLabels: [String] = []
        var affectedHabits: [Habit] = []
        let today = DayKey.today(calendar: .gregorian())

        for item in itemsToSave {
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            switch item.type {
            case .task:
                let cal = Calendar.gregorian()
                let day: Date = {
                    if let wd = item.weekday, let resolved = SmartDateResolver.date(dayOffset: nil, weekday: wd, now: .now, calendar: cal) {
                        return resolved
                    }
                    return cal.date(byAdding: .day, value: item.dayOffset, to: .now) ?? .now
                }()
                let task = DailyTask(title: title, day: day)
                context.insert(task)
                if let priorityRaw = item.priorityRaw {
                    let meta = TaskMeta(taskID: task.id, priorityRaw: priorityRaw)
                    context.insert(meta)
                    undoBlocks.append { [context] in context.delete(meta) }
                }
                if item.timeMinutes != nil || item.estimatedMinutes != nil {
                    TaskPlanMetaStore.save(
                        TaskPlanMetaStore.Meta(reminderMinutes: item.timeMinutes, estimatedMinutes: item.estimatedMinutes),
                        for: task.id
                    )
                    undoBlocks.append {
                        TaskPlanMetaStore.save(TaskPlanMetaStore.Meta(), for: task.id)
                    }
                }
                let eventKey = "quick_task:\(item.saveAttemptID.uuidString):\(task.id.uuidString)"
                let event = ActivityEvent(
                    eventKey: eventKey,
                    domain: .task,
                    title: title,
                    subtitle: "إضافة مهمة سريعة",
                    dayKey: DayKey(date: day, calendar: cal).rawValue,
                    entityID: task.id
                )
                ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: 0)
                undoBlocks.append { [context] in
                    ActivityLedgerPersistence.revert(eventKey: eventKey)
                    context.delete(task)
                }
                savedLabels.append(title)

            case .habit:
                switch item.habitAction {
                case .logSession(let habitID, let habitName, let durationMinutes, let quantity, let unit):
                    guard let habit = habits.first(where: { $0.id == habitID }) else {
                        return .failed(message: "تعذّر العثور على العادة «\(habitName)».")
                    }
                    let previousCount = HabitProgressService.count(for: habit.id, on: today, in: context)
                    let wasCompleted = habit.isCompleted(on: today)
                    let sessionID = UUID()
                    let seconds = max(0, (durationMinutes ?? 0) * 60)
                    let delta = durationMinutes ?? quantity ?? 0
                    let sessionRecord = HabitSessionRecord(
                        id: sessionID,
                        habitID: habit.id,
                        dayKey: today.rawValue,
                        startedAt: Date.now.addingTimeInterval(-TimeInterval(seconds)),
                        endedAt: Date.now,
                        durationSeconds: seconds,
                        repetitionCount: quantity ?? 0,
                        note: item.notes.isEmpty ? "إضافة سريعة" : item.notes
                    )
                    HabitSmartPersistence.addIndividualSession(sessionRecord)

                    if delta > 0 && HabitProgressService.target(for: habit.id, in: context) != nil {
                        HabitProgressService.increment(by: delta, for: habit, on: today, in: context)
                    } else {
                        ActivityProgressEngine.markHabitCompleted(habit, on: today, source: "quick_capture", in: context)
                    }

                    let eventKey = "quick_habit_session:\(item.saveAttemptID.uuidString):\(sessionID.uuidString)"
                    let event = ActivityEvent(
                        eventKey: eventKey,
                        domain: .habit,
                        title: habit.name,
                        subtitle: delta > 0 ? "جلسة \(delta) \(unit)" : "إنجاز جلسة",
                        dayKey: today.rawValue,
                        durationSeconds: seconds,
                        quantity: max(1, delta),
                        unit: unit.isEmpty ? "مرة" : unit,
                        entityID: habit.id
                    )
                    ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: 10)
                    affectedHabits.append(habit)
                    savedLabels.append("جلسة \(habit.name)")

                    undoBlocks.append { [context] in
                        HabitSmartPersistence.deleteIndividualSession(id: sessionID, habitID: habit.id, dayKey: today.rawValue)
                        if HabitProgressService.target(for: habit.id, in: context) != nil {
                            HabitProgressService.setCount(previousCount, for: habit, on: today, in: context)
                        } else if !wasCompleted {
                            HabitLogService.removeLogs(for: habit, on: today, in: context)
                        }
                        ActivityLedgerPersistence.revert(eventKey: eventKey)
                    }

                case .createNew:
                    let weekdays = item.habitWeekdays ?? (item.habitWeekdaysOnly ? [1, 2, 3, 4, 5] : [1, 2, 3, 4, 5, 6, 7])
                    let appearance = HabitIcons.bestMatch(for: title)
                    let habit = Habit(
                        name: title,
                        icon: appearance?.symbol ?? "repeat",
                        colorName: appearance?.colorName ?? "teal",
                        targetWeekdays: weekdays,
                        cue: item.habitCue ?? ""
                    )
                    context.insert(habit)
                    habit.seedInitialSchedulePeriod(in: context)
                    let habitKind = HabitKind(rawValue: item.habitKindRaw ?? 0) ?? .done
                    if habitKind != .done || (item.habitTarget ?? 1) > 1 {
                        HabitProgressService.setConfig(
                            kind: habitKind,
                            target: item.habitTarget ?? 1,
                            unit: item.habitUnit,
                            for: habit,
                            in: context
                        )
                    }
                    affectedHabits.append(habit)
                    savedLabels.append(title)
                    undoBlocks.append { [context] in
                        HabitProgressService.deleteData(for: habit.id, in: context)
                        context.delete(habit)
                    }
                }

            case .finance:
                guard let amount = item.amount, amount > 0 else { continue }
                let date = Calendar.gregorian().date(byAdding: .day, value: item.dayOffset, to: .now) ?? .now
                let parsed = FinanceQuickEntryParser.parse(
                    item.rawText.isEmpty ? title : item.rawText,
                    categories: financeCategories.map(\.snapshot),
                    learnedRules: financeRules.map(\.snapshot),
                    pastTransactions: financeTransactions.map(\.snapshot),
                    now: date
                )
                let txType: FinanceTransactionType = item.isTransfer ? .transfer : (item.isIncome ? .income : .expense)
                let finalTitle = parsed.cleanTitle.isEmpty ? title : parsed.cleanTitle
                let tx = FinanceTransaction(
                    type: txType,
                    amount: amount,
                    date: date,
                    title: finalTitle,
                    notes: item.notes,
                    categoryID: parsed.categorySuggestion.categoryID,
                    workType: parsed.suggestedWorkType,
                    wasAutoCategorized: parsed.categorySuggestion.categoryID != nil
                )
                context.insert(tx)
                savedLabels.append(finalTitle)
                undoBlocks.append { [context] in context.delete(tx) }

            case .sleep:
                let cal = Calendar.gregorian()
                let now = Date.now
                let wake: Date
                let bed: Date
                let minutes: Int
                if let wH = item.sleepWakeHour, let wM = item.sleepWakeMinute,
                   let bH = item.sleepBedHour, let bM = item.sleepBedMinute {
                    let todayStart = cal.startOfDay(for: now)
                    wake = cal.date(bySettingHour: wH, minute: wM, second: 0, of: todayStart) ?? now
                    let bedBase = (bH * 60 + bM) > (wH * 60 + wM)
                        ? (cal.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart)
                        : todayStart
                    bed = cal.date(bySettingHour: bH, minute: bM, second: 0, of: bedBase) ?? wake
                    minutes = max(30, Int(wake.timeIntervalSince(bed) / 60))
                } else {
                    wake = now
                    minutes = max(30, item.sleepDurationMinutes ?? (item.sleepHours * 60))
                    bed = cal.date(byAdding: .minute, value: -minutes, to: wake) ?? wake
                }
                let dayKey = DayKey(date: wake, timeZone: cal.timeZone).rawValue
                let log = SleepLog(
                    dayKey: dayKey,
                    bedtime: bed,
                    wakeTime: wake,
                    durationMinutes: minutes,
                    qualityRating: item.sleepQuality,
                    notes: item.notes
                )
                context.insert(log)
                savedLabels.append("سجل نوم")
                undoBlocks.append { [context] in context.delete(log) }

            case .goal:
                let targetDate: Date? = {
                    if let kind = item.goalDeadlineKindRaw {
                        return SmartGoalParser.targetDate(forKind: kind)
                    }
                    return item.goalMonths > 0
                        ? Calendar.gregorian().date(byAdding: .month, value: item.goalMonths, to: .now)
                        : nil
                }()
                let goal = Goal(title: title, details: item.notes, targetDate: targetDate)
                context.insert(goal)
                savedLabels.append(title)
                undoBlocks.append { [context] in
                    ActivityProgressEngine.cleanupOrphansForDeletedGoal(id: goal.id)
                    context.delete(goal)
                }

            case .intention:
                let added = IntentionsInboxStore.add(
                    title: title,
                    notes: item.notes,
                    category: item.intentionCategory
                )
                savedLabels.append(title)
                if let added {
                    undoBlocks.append {
                        IntentionsInboxStore.delete(id: added.id)
                    }
                }

            case .knowledge:
                let entry = KnowledgeEntry(
                    kind: .note,
                    title: "",
                    content: title,
                    tags: []
                )
                LearningKnowledgeStore.upsertKnowledge(entry)
                savedLabels.append(title)
                undoBlocks.append {
                    LearningKnowledgeStore.deleteKnowledge(id: entry.id)
                }
            }
        }

        guard !savedLabels.isEmpty else {
            return .failed(message: "تعذّر تجهيز البيانات للحفظ.")
        }

        do {
            try context.save()
        } catch {
            for block in undoBlocks.reversed() { block() }
            return .failed(message: "تعذّر حفظ التغييرات: \(error.localizedDescription)")
        }

        completedSaveAttemptIDs.insert(payload.saveAttemptID)
        WidgetSync.refresh(in: context)
        for habit in affectedHabits {
            Task { await HabitReminder.refresh(habit: habit) }
        }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif

        let summaryText = savedLabels.count == 1
            ? "تم حفظ «\(savedLabels[0])»"
            : "تم حفظ \(savedLabels.count) عناصر"
        withAnimation(.snappy) {
            quickSaveUndoMessage = summaryText
            quickSaveUndoAction = { [context] in
                for block in undoBlocks.reversed() { block() }
                try? context.save()
                WidgetSync.refresh(in: context)
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4.5))
            if quickSaveUndoMessage == summaryText {
                withAnimation(.snappy) {
                    quickSaveUndoMessage = nil
                    quickSaveUndoAction = nil
                }
            }
        }
        return .saved(summary: summaryText)
    }

    private func queueQuickAdd(_ target: QuickAddTarget, title: String) {
        shell.quickAddTitle = title
        shell.showsQuickComposer = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(160))
            shell.quickAddTarget = target
        }
    }

    // MARK: - Mac (Native NavigationSplitView with 4 Sidebar Groups)

    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @Environment(\.layoutDirection) private var macLayoutDirection
    @AppStorage(AppSettingsKeys.userDisplayName) private var macDisplayName = ""
    @AppStorage(AppSettingsKeys.macSidebarPinnedSections) private var macPinnedSectionsRaw = ""
    @AppStorage(AppSettingsKeys.macSidebarCollapsedGroups) private var macCollapsedGroupsRaw = ""
    @AppStorage(AppSettingsKeys.macSidebarVisible) private var macSidebarVisible = true
    @AppStorage(AppSettingsKeys.macLastSection) private var macLastSectionRaw = ""
    @State private var didRestoreMacSection = false

    private var macPinnedSections: [AppSection] {
        MacSidebarPreferences.parseSections(macPinnedSectionsRaw)
    }

    private var macCollapsedGroups: Set<AppSectionGroup> {
        MacSidebarPreferences.parseGroups(macCollapsedGroupsRaw)
    }

    private var macSidebarSelection: Binding<AppSection?> {
        Binding(
            get: { router.section },
            set: { newValue in
                if let newValue {
                    router.select(newValue)
                }
            }
        )
    }

    private var content: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                macSidebarList
                    .navigationSplitViewColumnWidth(min: 215, ideal: 245, max: 290)
            } detail: {
                NavigationStack {
                    AppSectionView(section: router.section)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .appScreenBackground()
                .toolbar {
                    macDetailToolbar
                }
            }
            .navigationSplitViewStyle(.balanced)
            .onAppear(perform: restoreMacSectionIfNeeded)
            .onChange(of: router.section) { _, newSection in
                macLastSectionRaw = newSection.rawValue
            }
            .onChange(of: columnVisibility) { _, newVisibility in
                macSidebarVisible = (newVisibility != .detailOnly)
            }

            if shell.showsQuickComposer {
                QuickComposerOverlay(
                    initialSection: router.section,
                    existingHabits: quickCaptureHabitsInfo,
                    existingTaskTitlesToday: Set(tasks.filter { $0.isDue() }.map { SmartText.normalize($0.title) }),
                    existingHabitNames: Set(activeHabits.map { SmartText.normalize($0.name) }),
                    existingGoalTitles: Set(goals.filter { !$0.isCompleted }.map { SmartText.normalize($0.title) }),
                    hasSleepLoggedToday: sleepLogs.contains { $0.dayKey == DayKey.today(calendar: .gregorian()).rawValue },
                    onSaveInstant: { payload in await handleInstantQuickSave(payload) },
                    onOpenFullEditor: { target, title in queueQuickAdd(target, title: title) },
                    onReviewSection: { section in router.select(section) },
                    onDismiss: { shell.showsQuickComposer = false }
                )
                .environment(\.layoutDirection, macLayoutDirection)
                .transition(.opacity)
                .zIndex(25)
            }

            if shell.showsCommandPalette {
                CommandPaletteView()
                    .environment(\.layoutDirection, macLayoutDirection)
                    .zIndex(40)
            }

            if shell.showsQuickFind {
                MacQuickFindView()
                    .environment(\.layoutDirection, macLayoutDirection)
                    .zIndex(41)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if focusCoordinator.isActive && !shell.showsQuickComposer {
                PersistentFocusBar(
                    sessionTitle: focusCoordinator.sessionTitle,
                    remainingSeconds: focusCoordinator.remainingSeconds,
                    isPaused: focusCoordinator.isPaused,
                    tint: focusCoordinator.tint,
                    onTogglePause: { focusCoordinator.togglePause() },
                    onStop: {
                        focusCoordinator.finishAndClear(in: context, habits: habits)
                    },
                    onTapExpand: {
                        if let hID = focusCoordinator.activeHabitID,
                           let h = habits.first(where: { $0.id == hID }) {
                            expandedFocusHabit = h
                        }
                    }
                )
                .environment(\.layoutDirection, macLayoutDirection)
                .frame(maxWidth: 360)
                .padding(AppSpacing.lg)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(28)
            }
        }
        .overlay(alignment: .bottom) {
            if let msg = quickSaveUndoMessage {
                UndoBanner(
                    message: msg,
                    onUndo: {
                        quickSaveUndoAction?()
                        withAnimation(.snappy) {
                            quickSaveUndoMessage = nil
                            quickSaveUndoAction = nil
                        }
                    },
                    onDismiss: {
                        withAnimation(.snappy) {
                            quickSaveUndoMessage = nil
                            quickSaveUndoAction = nil
                        }
                    }
                )
                .padding(.horizontal, AppSpacing.md)
                .padding(.bottom, 20)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(30)
            }
        }
        .animation(DesignTokens.Motion.snappy, value: shell.showsQuickComposer)
        .animation(DesignTokens.Motion.snappy, value: shell.showsCommandPalette)
        .animation(DesignTokens.Motion.snappy, value: shell.showsQuickFind)
        .onExitCommand {
            _ = shell.dismissTransientOverlays()
        }
    }

    private var macSidebarList: some View {
        let isEnglish = AppLanguage.current() == .english
        return List(selection: macSidebarSelection) {
            if !macPinnedSections.isEmpty {
                Section(isEnglish ? "Favorites" : "المفضلة") {
                    ForEach(macPinnedSections) { section in
                        macSidebarRow(section, isPinned: true)
                    }
                }
            }

            ForEach(AppSectionGroup.allCases) { group in
                let visible = MacSidebarPreferences.visibleSections(
                    in: group,
                    pinnedRaw: macPinnedSectionsRaw,
                    collapsedRaw: macCollapsedGroupsRaw
                )
                let isCollapsed = macCollapsedGroups.contains(group)

                if !visible.isEmpty || !group.sections.allSatisfy({ macPinnedSections.contains($0) }) {
                    Section {
                        ForEach(visible) { section in
                            macSidebarRow(section, isPinned: false)
                        }
                    } header: {
                        Button {
                            withAnimation(DesignTokens.Motion.snappy) {
                                macCollapsedGroupsRaw = MacSidebarPreferences.togglingGroup(group, raw: macCollapsedGroupsRaw)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(group.title)
                                Spacer(minLength: 4)
                                Image(systemName: isCollapsed ? "chevron.forward" : "chevron.down")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(isCollapsed
                              ? (isEnglish ? "Expand group" : "توسيع المجموعة")
                              : (isEnglish ? "Collapse group" : "طي المجموعة"))
                    }
                }
            }

            Section(isEnglish ? "System" : "النظام") {
                Button {
                    shell.showsCommandPalette = true
                } label: {
                    Label(isEnglish ? "Command Palette (⌘K)" : "لوحة الأوامر (⌘K)", systemImage: "command")
                        .foregroundStyle(theme.colorIdentity.accent)
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(DesignTokens.Motion.snappy) {
                        shell.showsQuickComposer.toggle()
                    }
                } label: {
                    Label(isEnglish ? "Quick Capture (⌘N)" : "إضافة سريعة (⌘N)", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.plain)

                Button {
                    shell.showsSettings = true
                } label: {
                    Label(isEnglish ? "Settings (⌘,)" : "الإعدادات (⌘,)", systemImage: "gearshape.fill")
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.sidebar)
    }

    private func macSidebarRow(_ section: AppSection, isPinned: Bool) -> some View {
        Label {
            HStack(spacing: 6) {
                Text(section.title)
                Spacer(minLength: 4)
                if isPinned {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(theme.colorIdentity.secondaryAccent)
                }
                if let badge = sidebarBadge(for: section) {
                    Text("\(badge)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(section.domainColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(section.domainColor.opacity(0.14), in: Capsule())
                }
            }
        } icon: {
            Image(systemName: section.systemImage)
                .foregroundStyle(section.domainColor)
        }
        .tag(section)
        .help(section.subtitle)
        .contextMenu {
            Button {
                macPinnedSectionsRaw = MacSidebarPreferences.togglingPinned(section, raw: macPinnedSectionsRaw)
            } label: {
                Label(
                    isPinned
                        ? (AppLanguage.current() == .english ? "Remove from Favorites" : "إزالة من المفضلة")
                        : (AppLanguage.current() == .english ? "Add to Favorites" : "إضافة إلى المفضلة"),
                    systemImage: isPinned ? "star.slash" : "star"
                )
            }

            if let windowID = WorkspaceWindowID.forSection(section) {
                Button {
                    openWindow(id: windowID.rawValue)
                } label: {
                    Label(
                        AppLanguage.current() == .english ? "Open in Separate Window" : "فتح في نافذة مستقلة",
                        systemImage: "macwindow.badge.plus"
                    )
                }
            }
        }
    }

    private func restoreMacSectionIfNeeded() {
        guard !didRestoreMacSection else { return }
        didRestoreMacSection = true
        columnVisibility = macSidebarVisible ? .all : .detailOnly
        guard let saved = MacSidebarPreferences.loadLastSection(),
              saved != router.section else { return }
        router.select(saved)
    }

    @ToolbarContentBuilder
    private var macDetailToolbar: some ToolbarContent {
        let pendingTasks = tasks.filter { !$0.isDone && ($0.isDue() || $0.isOverdue()) }.count
        let pendingHabits = activeHabits.filter { $0.isScheduled() && !$0.isCompleted() }.count
        let totalPending = pendingTasks + pendingHabits
        let reward = RewardEngine.evaluate(habits: habits, tasks: tasks, goals: goals)
        let trimmedName = macDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)

        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                shell.showsCommandPalette = true
            } label: {
                Label(AppLanguage.current() == .english ? "Commands" : "الأوامر", systemImage: "command")
            }
            .help("لوحة الأوامر (⌘K)")

            Button {
                shell.showsQuickFind = true
            } label: {
                Label(AppLanguage.current() == .english ? "Search" : "بحث", systemImage: "magnifyingglass")
            }
            .help("البحث الشامل (⌘F)")

            Button {
                withAnimation(DesignTokens.Motion.snappy) {
                    shell.showsQuickComposer.toggle()
                }
            } label: {
                Label(AppLanguage.current() == .english ? "Quick Capture" : "إضافة سريعة", systemImage: "plus")
            }
            .help("إضافة سريعة ذكية (⌘N)")

            Button {
                router.select(.tasks)
            } label: {
                Label("المتبقي اليوم: \(totalPending)", systemImage: totalPending > 0 ? "bell.badge.fill" : "bell")
            }
            .help("المهام والعادات المتبقية اليوم: \(totalPending)")

            Button {
                shell.showsSettings = true
            } label: {
                Label(AppLanguage.current() == .english ? "Settings" : "الإعدادات", systemImage: "gearshape")
            }
            .help("الإعدادات (⌘,)")

            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill")
                    .foregroundStyle(theme.colorIdentity.accent)
                Text(trimmedName.isEmpty ? "المستوى \(reward.level.level)" : trimmedName)
                    .font(.caption.weight(.semibold))
                Text("· \(reward.totalXP) XP")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AppColors.secondaryText)
            }
            .padding(.horizontal, 8)
        }
    }

    private func sidebarBadge(for section: AppSection) -> Int? {
        switch section {
        case .tasks:
            let pending = tasks.filter { !$0.isDone && ($0.isDue() || $0.isOverdue()) }.count
            return pending > 0 ? pending : nil
        case .habits:
            let pending = activeHabits.filter { $0.isScheduled() && !$0.isCompleted() }.count
            return pending > 0 ? pending : nil
        case .goals:
            let active = goals.filter { !$0.isCompleted }.count
            return active > 0 ? active : nil
        default:
            return nil
        }
    }
    #endif

    private var activeHabits: [Habit] {
        habits.filter { !HabitManagementPersistence.isArchived($0.id) }
    }
}

#Preview {
    AppRootView()
        .environment(AppRouter())
        .environment(AppShell())
        .environment(AppTheme.preview())
        .modelContainer(AppModelContainer.make(inMemory: true))
}

#if os(iOS)
private struct MinimizingTabBar: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}
#endif

// MARK: - Glass surface

struct AppGlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive: Bool = false

    func body(content: Content) -> some View {
        content.appControlSurface(shape: shape, tint: tint, interactive: interactive)
    }
}
