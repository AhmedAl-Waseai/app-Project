import SwiftUI
import SwiftData

/// عنصر داخل بطاقة «أولويات اليوم»: مهمة أو عادة معلّمة صراحةً.
private enum DashboardPriorityItem: Identifiable {
    case task(DailyTask)
    case habit(Habit)

    var id: UUID {
        switch self {
        case .task(let task): task.id
        case .habit(let habit): habit.id
        }
    }

    var isDone: Bool {
        switch self {
        case .task(let task): task.isDone
        case .habit(let habit): habit.isCompleted()
        }
    }
}

private enum DashboardSheet: Identifiable {
    case habit
    case task
    case financeIncome
    case financeExpense
    case sleep
    case newGoal

    var id: String {
        switch self {
        case .habit: "habit"
        case .task: "task"
        case .financeIncome: "financeIncome"
        case .financeExpense: "financeExpense"
        case .sleep: "sleep"
        case .newGoal: "newGoal"
        }
    }
}

struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
    @AppStorage(AppSettingsKeys.financeIncomePattern) private var financePatternRaw = IncomePattern.variableDaily.rawValue
    @AppStorage(AppSettingsKeys.gamificationEnabled) private var gamificationEnabled = true
    @AppStorage(AppSettingsKeys.virtualGardenEnabled) private var virtualGardenEnabled = true
    @AppStorage(DailyPriorityStore.storageKey) private var priorityData: Data = Data()
    @State private var sheet: DashboardSheet?
    @State private var showsRewardsCenter = false
    @State private var quickTaskTitle = ""
    @State private var showsQuickAdd = false
    @State private var expandsDoneTasks = false
    @State private var expandsDoneHabits = false
    @State private var newItemIsPriority = false
    @FocusState private var quickAddFocused: Bool

    private var isEmpty: Bool { habits.isEmpty && tasks.isEmpty && goals.isEmpty }
    private var todayKey: String { DayKey.today(calendar: .gregorian()).rawValue }
    private var isBusyDay: Bool { busyDayKey == todayKey }

    private var busyBinding: Binding<Bool> {
        Binding(
            get: { isBusyDay },
            set: { busyDayKey = $0 ? todayKey : "" }
        )
    }

    private var scheduledHabits: [Habit] {
        let today = habits.filter { $0.isScheduled() }
        return today.filter { !$0.isCompleted() } + today.filter { $0.isCompleted() }
    }

    private var overdueTasks: [DailyTask] {
        tasks.filter { $0.isOverdue() }.sorted { $0.day < $1.day }
    }

    private var todayTasks: [DailyTask] {
        let due = tasks.filter { $0.isDue() }
        return due.filter { !$0.isDone } + due.filter { $0.isDone }
    }

    private var focusTasks: [DailyTask] { overdueTasks + todayTasks }

    private var upcomingTasks: [DailyTask] {
        tasks.filter { $0.isUpcoming() }.sorted { $0.day < $1.day }
    }

    private var activeGoals: [Goal] {
        goals
            .filter { !$0.isCompleted }
            .sorted { lhs, rhs in
                switch (lhs.targetDate, rhs.targetDate) {
                case let (left?, right?):
                    if left != right { return left < right }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    break
                }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var nearestGoal: Goal? { activeGoals.first }
    private var rewardSummary: RewardSummary { RewardEngine.evaluate(habits: habits, tasks: tasks, goals: goals) }
    private var bestCurrentStreak: Int { habits.map { $0.currentStreak() }.max() ?? 0 }

    private var last7DaySummaries: [TodayHeroCard.DaySummary] {
        let today = DayKey.today(calendar: .gregorian())
        return (0..<7).reversed().map { offset in
            let day = today.adding(days: -offset)
            let p = habits.dailyProgress(on: day)
            return TodayHeroCard.DaySummary(day: day, done: p.done, total: p.total)
        }
    }

    var body: some View {
        Group {
            if isEmpty {
                #if os(iOS)
                ScrollView {
                    iPhoneEmptyCanvas
                        .appScreenContent(maxWidth: 720)
                }
                .scrollDismissesKeyboard(.interactively)
                .dashboardTopInset()
                #else
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        TodayHeroCard(
                            habitProgress: habits.dailyProgress(),
                            taskProgress: tasks.progress()
                        )
                        getStartedCard
                    }
                    .appScreenContent(maxWidth: 720)
                }
                #endif
            } else {
                #if os(macOS)
                GeometryReader { geo in
                    let sizeClass = MacWorkspaceSizeClass(width: geo.size.width)
                    ScrollView {
                        VStack(alignment: .leading, spacing: AppSpacing.md) {
                            macOSTelemetryStrip(sizeClass: sizeClass)
                            macOSAdaptiveWorkspace(sizeClass: sizeClass)
                        }
                        .appScreenContent(maxWidth: .infinity)
                    }
                }
                #else
                ScrollViewReader { proxy in
                    ScrollView {
                        iPhoneCockpit
                            .appScreenContent(maxWidth: 720)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .dashboardTopInset()
                    .onChange(of: showsQuickAdd) { _, isShowing in
                        guard isShowing else { return }
                        withAnimation(.snappy) {
                            proxy.scrollTo("dashboardQuickAdd", anchor: .center)
                        }
                    }
                }
                #endif
            }
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.dashboard.title, displayMode: .large)
        .dashboardChrome(island: topIsland)
        .onReceive(NotificationCenter.default.publisher(for: .dashboardQuickTaskRequested)) { _ in
            handleQuickTaskRequest()
        }
        .toolbar {
            #if os(macOS)
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("مهمة جديدة", systemImage: "checklist") { sheet = .task }
                    Button("عادة جديدة", systemImage: "repeat") { sheet = .habit }
                    Button("هدف جديد", systemImage: "target") { sheet = .newGoal }
                } label: {
                    Label("إضافة", systemImage: "plus")
                }
            }
            #endif
        }
        .sheet(item: $sheet, onDismiss: { newItemIsPriority = false }) { sheet in
            Group {
                switch sheet {
                case .habit: AddEditHabitView(defaultsToPriority: newItemIsPriority)
                case .task: AddEditTaskView(defaultsToPriority: newItemIsPriority)
                case .financeIncome: FinanceTransactionEditorView(initialType: .income)
                case .financeExpense: FinanceTransactionEditorView(initialType: .expense)
                case .sleep: SleepLogEditorView()
                case .newGoal: GoalEditorView()
                }
            }
            .appSheetPresentation()
        }
        .sheet(isPresented: $showsRewardsCenter) {
            RewardsCenterView(summary: rewardSummary)
                .appSheetPresentation()
        }
    }

    @ViewBuilder
    private var topIsland: some View {
        #if os(iOS)
        iPhoneTopIsland
        #else
        EmptyView()
        #endif
    }

    private func handleQuickTaskRequest() {
        if isEmpty {
            sheet = .task
            return
        }
        #if os(iOS)
        startIPhoneQuickAdd()
        #else
        sheet = .task
        #endif
    }

    // MARK: - iPhone Daily Command Center

    #if os(iOS)

    // MARK: Derived day state

    private var pendingTaskCount: Int { focusTasks.filter { !$0.isDone }.count }
    private var pendingHabitCount: Int { scheduledHabits.filter { !$0.isCompleted() }.count }

    private var taskPriorityByID: [UUID: TaskPriority] {
        Dictionary(
            taskMetas.map { ($0.taskID, $0.priority) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// ترتيب الأولويات: غير المنجز أولاً، ثم الأولوية الصريحة، ثم المتأخر، ثم الأقدم.
    private var prioritizedFocusTasks: [DailyTask] {
        focusTasks.sorted { lhs, rhs in
            if lhs.isDone != rhs.isDone { return !lhs.isDone }
            let leftPriority = taskPriorityByID[lhs.id]?.rawValue ?? 0
            let rightPriority = taskPriorityByID[rhs.id]?.rawValue ?? 0
            if leftPriority != rightPriority { return leftPriority > rightPriority }
            if lhs.isOverdue() != rhs.isOverdue() { return lhs.isOverdue() }
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            return lhs.createdAt < rhs.createdAt
        }
    }

    private var priorityPins: DailyPriorityStore.Pins { DailyPriorityStore.decode(priorityData) }

    /// أولويات اليوم = مهام وعادات وُسمت صراحةً من نماذج الإضافة.
    /// غير المنجز أولاً، ثم المهام حسب أهليتها، ثم العادات حسب وقت تذكيرها.
    private var priorityItems: [DashboardPriorityItem] {
        let pins = priorityPins
        let pinnedTasks = prioritizedFocusTasks.filter { pins.taskIDs.contains($0.id) }
        let pinnedHabits = scheduledHabits
            .filter { pins.habitIDs.contains($0.id) }
            .sorted { lhs, rhs in
                let left = lhs.reminderMinutes ?? Int.max
                let right = rhs.reminderMinutes ?? Int.max
                if left != right { return left < right }
                return lhs.createdAt < rhs.createdAt
            }

        let pending =
            pinnedTasks.filter { !$0.isDone }.map(DashboardPriorityItem.task)
            + pinnedHabits.filter { !$0.isCompleted() }.map(DashboardPriorityItem.habit)
        let done =
            pinnedTasks.filter(\.isDone).map(DashboardPriorityItem.task)
            + pinnedHabits.filter { $0.isCompleted() }.map(DashboardPriorityItem.habit)
        return pending + done
    }

    private var pendingPriorityCount: Int {
        priorityItems.filter { !$0.isDone }.count
    }

    private var combinedProgress: DailyProgress {
        let habitProgress = habits.dailyProgress()
        let taskProgress = tasks.progress()
        return DailyProgress(
            done: habitProgress.done + taskProgress.done,
            total: habitProgress.total + taskProgress.total
        )
    }

    private var last7CombinedSummaries: [TodayHeroCard.DaySummary] {
        let today = DayKey.today(calendar: .gregorian())
        return (0..<7).reversed().map { offset in
            let day = today.adding(days: -offset)
            let habitProgress = habits.dailyProgress(on: day)
            let date = day.date()
            let dayTasks = tasks.filter { $0.isDue(on: date) }
            return TodayHeroCard.DaySummary(
                day: day,
                done: habitProgress.done + dayTasks.filter(\.isDone).count,
                total: habitProgress.total + dayTasks.count
            )
        }
    }

    private var weeklyCompletionPercent: Int {
        let summaries = last7CombinedSummaries
        let done = summaries.reduce(0) { $0 + $1.done }
        let total = summaries.reduce(0) { $0 + $1.total }
        guard total > 0 else { return 0 }
        return Int((Double(done) / Double(total) * 100).rounded())
    }

    private var iPhoneGreeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<12: return "صباح الخير"
        case 12..<17: return "نهارك سعيد"
        case 17..<22: return "مساء الخير"
        default: return "ليلة هادئة"
        }
    }

    private var executionSummary: String {
        if pendingTaskCount == 0 && pendingHabitCount == 0 {
            return focusTasks.isEmpty && scheduledHabits.isEmpty
                ? "لا مهام أو عادات لهذا اليوم"
                : "كل التزامات اليوم مكتملة"
        }
        return "المهام \(pendingTaskCount) · العادات \(pendingHabitCount)"
    }

    // MARK: Composition

    private var iPhoneCockpit: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(theme.visibleDashboardCards) { card in
                iPhoneDashboardCard(card)
            }
        }
    }

    @ViewBuilder
    private func iPhoneDashboardCard(_ card: DashboardCardID) -> some View {
        switch card {
        case .dayDeck:
            iPhoneDayDeck
        case .priorities:
            iPhonePrioritiesDeck
        case .execution:
            iPhoneExecutionSurface
        case .finance:
            DashboardFinanceSummaryCard(
                transactions: financeTransactions,
                categories: financeCategories,
                accounts: financeAccounts,
                incomePatternRaw: financePatternRaw,
                onOpenFinance: { router.select(.finance) },
                onAddIncome: { sheet = .financeIncome },
                onAddExpense: { sheet = .financeExpense }
            )
        case .goalRunway:
            iPhoneGoalRunway
        case .insights:
            iPhoneInsightGrid
        case .sleep:
            DashboardSleepSummaryCard(
                logs: sleepLogs,
                schedules: sleepSchedules,
                onOpenSleep: { router.select(.sleep) },
                onLogSleep: { sheet = .sleep }
            )
        }
    }

    /// Starting canvas shown only before the first habit, task, or goal exists.
    private var iPhoneEmptyCanvas: some View {
        VStack(alignment: .leading, spacing: 16) {
            iPhoneDayDeck
            iPhoneLaunchpad
            iPhoneHowItWorks
        }
    }

    // MARK: Settings button (the page-name island lives in AppRootView)

    private var iPhoneTopIsland: some View {
        HStack {
            Button {
                shell.showsSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(AppColors.accent)
                    .frame(width: 44, height: 44)
                    .modifier(DashboardGlassSurface(shape: Circle()))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("الإعدادات")

            Spacer()
        }
        .padding(.horizontal, AppSpacing.screenPadding)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(alignment: .top) {
            LinearGradient(
                colors: [AppColors.screenBackground, AppColors.screenBackground.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 84)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
    }

    // MARK: Day Deck — progress, context, and the single next action

    private var iPhoneDayDeck: some View {
        let progress = combinedProgress
        let allDone = progress.isComplete
        let remaining = max(progress.total - progress.done, 0)
        let action = HabitSmartEngine.nextBestAction(habits: habits, tasks: tasks)

        return VStack(alignment: .leading, spacing: 14) {
            dayDeckHeader

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 14) {
                    dayDeckMetrics(progress: progress, allDone: allDone)
                    dayDeckRing(progress: progress, allDone: allDone, remaining: remaining)
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    dayDeckMetrics(progress: progress, allDone: allDone)
                    Spacer(minLength: 0)
                    dayDeckRing(progress: progress, allDone: allDone, remaining: remaining)
                }
            }

            if action.kind != .allDone {
                Divider().opacity(0.55)
                nextActionRow(action)
            } else if progress.total > 0 {
                Divider().opacity(0.55)
                allDoneRow
            }
        }
        .padding(16)
        .background { dayDeckBackground }
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            AppColors.accent.opacity(0.22),
                            AppColors.cardStroke,
                            AppColors.cardStroke
                        ],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    ),
                    lineWidth: 1
                )
        }
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.04), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("ملخص اليوم")
        .accessibilityValue("\(progress.done) من \(progress.total)")
    }

    private var dayDeckHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Date.now, format: .dateTime.weekday(.wide).day().month(.abbreviated).locale(AppLocale.current))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text(iPhoneGreeting)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                }

                Spacer(minLength: 0)

                if !dynamicTypeSize.isAccessibilitySize {
                    dayDeckChips
                }
            }

            if dynamicTypeSize.isAccessibilitySize {
                dayDeckChips
            }
        }
    }

    private var dayDeckChips: some View {
        HStack(spacing: 6) {
            if bestCurrentStreak > 0 {
                streakChip
            }

            if gamificationEnabled {
                rewardsChip
            }
        }
    }

    private func dayDeckMetrics(progress: DailyProgress, allDone: Bool) -> some View {
        let remaining = max(progress.total - progress.done, 0)
        let taskProgress = tasks.progress()
        let habitProgress = habits.dailyProgress()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(progress.done)")
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .foregroundStyle(allDone ? AppColors.emerald : Color.primary)
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)

                Text("/\(progress.total)")
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppColors.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .environment(\.layoutDirection, .leftToRight)

            Text(dayStatusLine(progress, remaining: remaining, allDone: allDone))
                .font(.footnote.weight(.medium))
                .foregroundStyle(allDone ? AppColors.emerald : AppColors.secondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                miniDomainProgress(
                    title: "المهام",
                    done: taskProgress.done,
                    total: taskProgress.total,
                    tint: AppColors.electricIndigo
                )
                miniDomainProgress(
                    title: "العادات",
                    done: habitProgress.done,
                    total: habitProgress.total,
                    tint: AppColors.brightTeal
                )
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func dayDeckRing(progress: DailyProgress, allDone: Bool, remaining: Int) -> some View {
        let tint: Color = allDone ? AppColors.emerald : AppColors.accent

        if progress.total == 0 {
            CountdownRing(
                progress: 0,
                tint: tint,
                lineWidth: 8,
                centerValue: "—",
                centerSubtitle: "ابدأ"
            )
            .frame(width: 82, height: 82)
            .accessibilityHidden(true)
        } else {
            CountdownRing(
                progress: progress.fraction,
                tint: tint,
                lineWidth: 8,
                centerValue: allDone ? "✓" : "\(remaining)",
                centerSubtitle: allDone ? nil : "باقي"
            )
            .frame(width: 82, height: 82)
            .accessibilityHidden(true)
        }
    }

    private func miniDomainProgress(title: String, done: Int, total: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(done)/\(total)")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(total > 0 && done == total ? AppColors.emerald : Color.primary)
                    .contentTransition(.numericText())
                    .environment(\.layoutDirection, .leftToRight)
            }

            ProgressBar(
                fraction: total == 0 ? 0 : Double(done) / Double(total),
                tint: tint,
                height: 3
            )
        }
        .frame(maxWidth: 112, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(done) من \(total)")
    }

    private var streakChip: some View {
        Label("\(bestCurrentStreak)", systemImage: "flame.fill")
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(AppColors.luminousAmber)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(AppColors.luminousAmber.opacity(0.13), in: Capsule())
            .accessibilityLabel("أفضل سلسلة \(ArabicCount.streakDays(bestCurrentStreak))")
    }

    private var rewardsChip: some View {
        Button {
            showsRewardsCenter = true
        } label: {
            Label("\(rewardSummary.level.level)", systemImage: "rosette")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(AppColors.electricIndigo)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(minHeight: 30)
                .background(AppColors.electricIndigo.opacity(0.12), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("المستوى \(rewardSummary.level.level)، \(rewardSummary.totalXP) نقطة")
    }

    private func dayStatusLine(_ progress: DailyProgress, remaining: Int, allDone: Bool) -> String {
        if progress.total == 0 {
            return "أضف أول مهمة أو عادة ليبدأ يومك"
        }
        if allDone {
            return "أغلقت حلقة اليوم، أحسنت"
        }
        return "باقي \(remaining) من \(progress.total) لإغلاق اليوم"
    }

    private func nextActionRow(_ action: HabitSmartEngine.NextBestAction) -> some View {
        let tint = HabitColor(rawValue: action.tintName)?.color ?? AppColors.accent

        return Button {
            switch action.kind {
            case .atRiskHabit, .pendingToday: router.select(.habits)
            case .overdueTasks: router.select(.tasks)
            case .activeRoutine: router.select(.goals)
            case .allDone: break
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: action.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .background(tint.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("التالي")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(tint)
                    Text(action.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(action.subtitle)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.forward")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("ينتقل إلى القسم المناسب")
    }

    private var allDoneRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.emerald)
                .frame(width: 32, height: 32)
                .background(AppColors.emerald.opacity(0.13), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("أنجزت كل التزامات اليوم")
                    .font(.subheadline.weight(.semibold))
                Text("خذ لحظة للاحتفال قبل أن تبدأ الغد")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }

            Spacer(minLength: 0)
        }
    }

    private var dayDeckBackground: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(AppColors.cardBackground)

            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            AppColors.accent.opacity(colorScheme == .dark ? 0.20 : 0.12),
                            AppColors.signalTeal.opacity(colorScheme == .dark ? 0.06 : 0.035),
                            Color.clear
                        ],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    )
                )

            Circle()
                .strokeBorder(AppColors.accent.opacity(colorScheme == .dark ? 0.10 : 0.07), lineWidth: 18)
                .frame(width: 190, height: 190)
                .offset(x: 78, y: -92)
                .allowsHitTesting(false)
        }
        .environment(\.layoutDirection, .leftToRight)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: Today's Priorities — the one deck the day leans on

    private var iPhonePrioritiesDeck: some View {
        let items = priorityItems
        let done = items.count - pendingPriorityCount

        return VStack(spacing: 0) {
            prioritiesDeckHeader(done: done, total: items.count)

            if items.isEmpty {
                prioritiesDeckEmptyState
            } else {
                priorityProgressBar(done: done, total: items.count)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)

                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    priorityDeckRow(item)
                    if index < items.count - 1 {
                        Divider().padding(.leading, 56)
                    }
                }

                if pendingPriorityCount == 0 {
                    prioritiesAllDoneFooter
                }
            }
        }
        .background {
            ZStack {
                AppColors.cardBackground
                LinearGradient(
                    colors: [
                        AppColors.electricIndigo.opacity(colorScheme == .dark ? 0.16 : 0.09),
                        Color.clear
                    ],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            AppColors.electricIndigo.opacity(colorScheme == .dark ? 0.45 : 0.30),
                            AppColors.cardStroke
                        ],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    ),
                    lineWidth: 1
                )
        }
    }

    private func prioritiesDeckHeader(done: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                HStack(alignment: .center, spacing: 10) {
                    prioritiesFlagIcon
                    prioritiesTitleBlock(done: done, total: total)
                    Spacer(minLength: 0)
                }

                HStack(spacing: 10) {
                    if total > 0 {
                        prioritiesRing(done: done, total: total)
                    }
                    Spacer(minLength: 0)
                    prioritiesAddMenu
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    prioritiesFlagIcon
                    prioritiesTitleBlock(done: done, total: total)
                    Spacer(minLength: 4)

                    if total > 0 {
                        prioritiesRing(done: done, total: total)
                    }

                    prioritiesAddMenu
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var prioritiesFlagIcon: some View {
        Image(systemName: "flag.fill")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            .background(
                LinearGradient(
                    colors: [AppColors.electricIndigo, AppColors.electricIndigo.opacity(0.72)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .shadow(color: AppColors.electricIndigo.opacity(0.28), radius: 7, y: 3)
            .accessibilityHidden(true)
    }

    private func prioritiesTitleBlock(done: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text("أولويات اليوم")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)

                if pendingPriorityCount > 0 {
                    Text("\(pendingPriorityCount)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.electricIndigo)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(AppColors.electricIndigo.opacity(0.13), in: Capsule())
                        .contentTransition(.numericText())
                }
            }

            Text(prioritiesDeckSubtitle(done: done, total: total))
                .font(.footnote)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func prioritiesRing(done: Int, total: Int) -> some View {
        ZStack {
            ProgressRing(
                progress: Double(done) / Double(total),
                lineWidth: 4,
                tint: pendingPriorityCount == 0 ? AppColors.emerald : AppColors.electricIndigo,
                showsPercentage: false
            )

            Text("\(done)/\(total)")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(pendingPriorityCount == 0 ? AppColors.emerald : AppColors.electricIndigo)
                .environment(\.layoutDirection, .leftToRight)
        }
        .frame(width: 42, height: 42)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("تقدّم أولويات اليوم")
        .accessibilityValue("\(done) من \(total)")
    }

    private var prioritiesAddMenu: some View {
        Menu {
            Button("مهمة أولوية", systemImage: "checklist") { openTaskSheet(priority: true) }
            Button("عادة أولوية", systemImage: "repeat") { openHabitSheet(priority: true) }
        } label: {
            Image(systemName: "plus")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(AppColors.electricIndigo, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("إضافة إلى أولويات اليوم")
    }

    private func prioritiesDeckSubtitle(done: Int, total: Int) -> String {
        guard total > 0 else {
            return "حدّد ما يجب إنجازه أولاً — مهمة أو عادة"
        }
        if pendingPriorityCount == 0 {
            return "أنجزت كل أولويات اليوم"
        }
        if done == 0 {
            return "لم تبدأ بعد — ابدأ بالأولى الآن"
        }
        return "أنجزت \(done) من \(total) — أكمل الباقي"
    }

    private func priorityProgressBar(done: Int, total: Int) -> some View {
        let fraction = total == 0 ? 0 : Double(done) / Double(total)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AppColors.electricIndigo.opacity(0.12))

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [AppColors.electricIndigo, AppColors.emerald],
                            startPoint: .trailing,
                            endPoint: .leading
                        )
                    )
                    .frame(width: max(proxy.size.width * fraction, fraction > 0 ? 6 : 0))
            }
        }
        .frame(height: 6)
        .animation(.snappy, value: fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("تقدّم أولويات اليوم")
        .accessibilityValue("\(done) من \(total)")
    }

    private var prioritiesDeckEmptyState: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "flag.slash.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppColors.electricIndigo)
                    .frame(width: 32, height: 32)
                    .background(AppColors.electricIndigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("لا أولويات محددة بعد")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("عند إضافة مهمة أو عادة، فعّل «من أولويات اليوم» لتظهر هنا.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    priorityQuickAddButton("مهمة أولوية", systemImage: "checklist", tint: AppColors.electricIndigo) {
                        openTaskSheet(priority: true)
                    }
                    priorityQuickAddButton("عادة أولوية", systemImage: "repeat", tint: AppColors.brightTeal) {
                        openHabitSheet(priority: true)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    priorityQuickAddButton("مهمة أولوية", systemImage: "checklist", tint: AppColors.electricIndigo) {
                        openTaskSheet(priority: true)
                    }
                    priorityQuickAddButton("عادة أولوية", systemImage: "repeat", tint: AppColors.brightTeal) {
                        openHabitSheet(priority: true)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private func priorityQuickAddButton(
        _ title: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(tint.opacity(0.11), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("يفتح النموذج مع تفعيل خيار أولويات اليوم")
    }

    private var prioritiesAllDoneFooter: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.seal.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(AppColors.emerald)

            Text("أنجزت كل أولويات اليوم — أنت في المقدمة")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.emerald)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(AppColors.emerald.opacity(0.08))
    }

    @ViewBuilder
    private func priorityDeckRow(_ item: DashboardPriorityItem) -> some View {
        switch item {
        case .task(let task):
            priorityTaskRow(task)
        case .habit(let habit):
            priorityHabitRow(habit)
        }
    }

    private func priorityTaskRow(_ task: DailyTask) -> some View {
        let done = task.isDone
        let overdue = task.isOverdue()
        let linkedGoal = GoalLinkService.goal(for: task, goals: goals, links: goalLinks)
        let tint: Color = overdue ? AppColors.crimson : AppColors.electricIndigo
        let priority = taskPriorityByID[task.id] ?? .none

        return HStack(alignment: .top, spacing: 10) {
            CompletionButton(isDone: done, tint: tint) {
                withAnimation(.snappy) { task.toggle() }
                try? context.save()
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.headline.weight(.semibold))
                    .strikethrough(done, color: AppColors.secondaryText)
                    .foregroundStyle(done ? AppColors.secondaryText : Color.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    priorityTypeBadge("مهمة", systemImage: "checklist", tint: AppColors.electricIndigo)

                    if priority != .none {
                        Text(priority.title)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(priority.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(priority.color.opacity(0.11), in: Capsule())
                    }

                    if overdue {
                        DeadlinePill(text: "متأخرة", systemImage: nil, tone: .overdue)
                    }

                    if let linkedGoal {
                        Label(linkedGoal.title, systemImage: "target")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(AppColors.electricIndigo)
                            .lineLimit(1)
                    }

                    if done, let completedAt = task.completedAt {
                        Text(completedAt.formatted(.dateTime.hour().minute().locale(AppLocale.arabic)))
                            .font(.caption2.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColors.emerald)
                            .environment(\.layoutDirection, .leftToRight)
                    }

                    Spacer(minLength: 0)
                }
                .lineLimit(1)
            }

            priorityRowMenu(taskTitle: task.title) {
                Button("إزالة من أولويات اليوم", systemImage: "flag.slash") {
                    unpinTask(task.id)
                }
                Button("عرض كل المهام", systemImage: "checklist") {
                    router.select(.tasks)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private func priorityHabitRow(_ habit: Habit) -> some View {
        let done = habit.isCompleted()
        let streak = habit.currentStreak()
        let timeText = habit.reminderMinutes.map {
            HabitReminder.formatted(minutes: $0, locale: AppLocale.arabic)
        }
        let cue = habit.cue.trimmingCharacters(in: .whitespacesAndNewlines)
        let identity = habit.identity.trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(alignment: .top, spacing: 10) {
            HabitCheckControl(habit: habit, done: done)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(habit.name)
                    .font(.headline.weight(.semibold))
                    .strikethrough(done, color: AppColors.secondaryText)
                    .foregroundStyle(done ? AppColors.secondaryText : Color.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    priorityTypeBadge("عادة", systemImage: "repeat", tint: AppColors.brightTeal)

                    if let timeText {
                        habitTimeBadge(timeText, tint: habit.color, dimmed: done)
                    }

                    if streak > 0 {
                        Label(ArabicCount.streakDays(streak), systemImage: "flame.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }
                .lineLimit(1)

                if !cue.isEmpty {
                    Label(cue, systemImage: "link")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(done ? AppColors.secondaryText : habit.color)
                        .lineLimit(1)
                }

                if !identity.isEmpty {
                    Label(identity, systemImage: "person.fill")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
            }

            priorityRowMenu(taskTitle: habit.name) {
                Button("إزالة من أولويات اليوم", systemImage: "flag.slash") {
                    unpinHabit(habit.id)
                }
                Button("عرض كل العادات", systemImage: "repeat") {
                    router.select(.habits)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private func priorityTypeBadge(_ title: String, systemImage: String, tint: Color) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.11), in: Capsule())
    }

    private func priorityRowMenu<Content: View>(
        taskTitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Menu(content: content) {
            Image(systemName: "ellipsis")
                .font(.footnote.weight(.bold))
                .foregroundStyle(AppColors.secondaryText)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("خيارات \(taskTitle)")
    }

    // MARK: Priority sheet + pin helpers

    private func openTaskSheet(priority: Bool = false) {
        newItemIsPriority = priority
        sheet = .task
    }

    private func openHabitSheet(priority: Bool = false) {
        newItemIsPriority = priority
        sheet = .habit
    }

    private func pinTask(_ taskID: UUID) {
        var data = priorityData
        DailyPriorityStore.setTask(taskID, pinned: true, in: &data)
        withAnimation(.snappy) { priorityData = data }
    }

    private func unpinTask(_ taskID: UUID) {
        var data = priorityData
        DailyPriorityStore.setTask(taskID, pinned: false, in: &data)
        withAnimation(.snappy) { priorityData = data }
    }

    private func pinHabit(_ habitID: UUID) {
        var data = priorityData
        DailyPriorityStore.setHabit(habitID, pinned: true, in: &data)
        withAnimation(.snappy) { priorityData = data }
    }

    private func unpinHabit(_ habitID: UUID) {
        var data = priorityData
        DailyPriorityStore.setHabit(habitID, pinned: false, in: &data)
        withAnimation(.snappy) { priorityData = data }
    }

    // MARK: Execution Surface — tasks and habits in one continuous plan

    private var iPhoneExecutionSurface: some View {
        VStack(spacing: 0) {
            executionHeader

            taskZone
            zoneDivider
            habitZone
        }
        .background(AppColors.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
    }

    private var executionHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("خطة اليوم")
                .font(AppTypography.sectionTitle)
                .foregroundStyle(.primary)
            Text(executionSummary)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var zoneDivider: some View {
        Rectangle()
            .fill(AppColors.cardStroke.opacity(0.7))
            .frame(height: 1)
            .padding(.horizontal, 12)
    }

    @ViewBuilder
    private var taskZone: some View {
        let pending = focusTasks.filter { !$0.isDone }
        let allDone = !focusTasks.isEmpty && pending.isEmpty
        let source = expandsDoneTasks ? focusTasks : pending
        let limit = expandsDoneTasks ? source.count : 4
        let shown = Array(source.prefix(limit))

        VStack(spacing: 0) {
            executionZoneHeader(
                title: "مهام اليوم",
                systemImage: "checklist",
                tint: AppColors.electricIndigo,
                count: pendingTaskCount,
                onShowAll: { router.select(.tasks) },
                onAdd: { openTaskSheet() }
            )

            if showsQuickAdd {
                quickTaskRow
                Divider().padding(.leading, 52)
            }

            if focusTasks.isEmpty {
                emptyZoneRow(
                    text: tasks.isEmpty ? "لا توجد مهام بعد." : "لا مهام متبقية لليوم.",
                    systemImage: "checkmark.seal.fill",
                    tint: AppColors.emerald
                )
            } else if allDone && !expandsDoneTasks {
                collapsedZoneRow(
                    text: "كل المهام مكتملة (\(focusTasks.count))",
                    tint: AppColors.emerald
                ) {
                    withAnimation(.snappy) { expandsDoneTasks = true }
                }
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, task in
                    iPhoneTaskRow(task)
                    if index < shown.count - 1 {
                        Divider().padding(.leading, 52)
                    }
                }

                if !expandsDoneTasks && pending.count > shown.count {
                    Divider().padding(.leading, 52)
                    zoneFooter(text: "عرض كل المهام (\(pending.count))", tint: AppColors.electricIndigo) {
                        router.select(.tasks)
                    }
                }

                if expandsDoneTasks && !pending.isEmpty {
                    hideDoneRow("إخفاء المكتملة") {
                        withAnimation(.snappy) { expandsDoneTasks = false }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var habitZone: some View {
        let limit = expandsDoneHabits ? scheduledHabits.count : 3
        let shown = Array(scheduledHabits.prefix(limit))
        let allDone = !scheduledHabits.isEmpty && pendingHabitCount == 0

        VStack(spacing: 0) {
            executionZoneHeader(
                title: "عادات اليوم",
                systemImage: "repeat",
                tint: AppColors.brightTeal,
                count: pendingHabitCount,
                showsBusyToggle: true,
                onShowAll: { router.select(.habits) },
                onAdd: { sheet = .habit }
            )

            if shown.isEmpty {
                emptyZoneRow(
                    text: habits.isEmpty ? "لا توجد عادات بعد." : "لا عادات مجدولة لليوم.",
                    systemImage: "moon.zzz.fill",
                    tint: habits.isEmpty ? AppColors.brightTeal : AppColors.secondaryText
                )
            } else if allDone && !expandsDoneHabits {
                collapsedZoneRow(
                    text: "كل العادات مكتملة (\(scheduledHabits.count))",
                    tint: AppColors.brightTeal
                ) {
                    withAnimation(.snappy) { expandsDoneHabits = true }
                }
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, habit in
                    iPhoneHabitRow(habit)
                    if index < shown.count - 1 {
                        Divider().padding(.leading, 52)
                    }
                }

                if scheduledHabits.count > limit {
                    Divider().padding(.leading, 52)
                    zoneFooter(text: "عرض كل العادات (\(scheduledHabits.count))", tint: AppColors.brightTeal) {
                        router.select(.habits)
                    }
                }

                if allDone {
                    hideDoneRow("إخفاء المكتملة") {
                        withAnimation(.snappy) { expandsDoneHabits = false }
                    }
                }
            }
        }
    }

    private func executionZoneHeader(
        title: String,
        systemImage: String,
        tint: Color,
        count: Int,
        showsBusyToggle: Bool = false,
        onShowAll: @escaping () -> Void,
        onAdd: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 7) {
            Button(action: onShowAll) {
                HStack(spacing: 7) {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    if count > 0 {
                        Text("\(count)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(tint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(tint.opacity(0.13), in: Capsule())
                            .contentTransition(.numericText())
                    }

                    Image(systemName: "chevron.forward")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(AppColors.secondaryText)
                        .opacity(0.75)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("عرض كل \(title)")

            Spacer(minLength: 4)

            if showsBusyToggle && !scheduledHabits.isEmpty {
                Button {
                    withAnimation(.snappy) { busyBinding.wrappedValue.toggle() }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: isBusyDay ? "bolt.fill" : "bolt")
                        if !dynamicTypeSize.isAccessibilitySize {
                            Text("مزدحم")
                                .lineLimit(1)
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isBusyDay ? AppColors.luminousAmber : AppColors.secondaryText)
                    .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 8 : 9)
                    .padding(.vertical, 5)
                    .background(
                        isBusyDay ? AppColors.luminousAmber.opacity(0.15) : AppColors.secondarySurface,
                        in: Capsule()
                    )
                    .frame(minHeight: 32)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("وضع اليوم المزدحم")
                .accessibilityValue(isBusyDay ? "مفعل" : "غير مفعل")
            }

            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(tint.opacity(0.13), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إضافة")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .background(AppColors.cardBackground)
    }

    private func iPhoneTaskRow(_ task: DailyTask) -> some View {
        let linkedGoal = GoalLinkService.goal(for: task, goals: goals, links: goalLinks)
        let overdue = task.isOverdue()
        let tint: Color = overdue ? AppColors.crimson : AppColors.electricIndigo

        return HStack(spacing: 6) {
            CompletionButton(isDone: task.isDone, tint: tint) {
                withAnimation(.snappy) { task.toggle() }
                try? context.save()
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(task.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(task.isDone ? AppColors.secondaryText : Color.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if overdue || linkedGoal != nil || task.isDone {
                    HStack(spacing: 6) {
                        if overdue {
                            DeadlinePill(
                                text: "متأخرة · \(task.day.formatted(.relative(presentation: .named)))",
                                systemImage: nil,
                                tone: .overdue
                            )
                        }
                        if let linkedGoal {
                            Label(linkedGoal.title, systemImage: "target")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(AppColors.electricIndigo)
                                .lineLimit(1)
                        }
                        if task.isDone, let completedAt = task.completedAt {
                            Text("أُنجزت \(completedAt.formatted(.dateTime.hour().minute().locale(AppLocale.arabic)))")
                                .font(.caption2.weight(.medium).monospacedDigit())
                                .foregroundStyle(AppColors.emerald)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.trailing, 12)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .contextMenu {
            let pinned = priorityPins.taskIDs.contains(task.id)
            Button(
                pinned ? "إزالة من أولويات اليوم" : "إضافة إلى أولويات اليوم",
                systemImage: pinned ? "flag.slash" : "flag"
            ) {
                if pinned {
                    unpinTask(task.id)
                } else {
                    pinTask(task.id)
                }
            }
        }
    }

    private func iPhoneHabitRow(_ habit: Habit) -> some View {
        let done = habit.isCompleted()
        let streak = habit.currentStreak()
        let atRisk = !done && habit.isAtRisk()
        let displayTitle = isBusyDay ? habit.minimumText : habit.name
        let cue = habit.cue.trimmingCharacters(in: .whitespacesAndNewlines)
        let identity = habit.identity.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeText = habit.reminderMinutes.map {
            HabitReminder.formatted(minutes: $0, locale: AppLocale.arabic)
        }
        let showsMeta = !identity.isEmpty || streak > 0 || done || atRisk
            || (isBusyDay && !habit.minimumVersion.isEmpty)

        return HStack(alignment: .top, spacing: 8) {
            HabitCheckControl(habit: habit, done: done)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(displayTitle)
                        .font(.subheadline.weight(.medium))
                        .strikethrough(done, color: AppColors.secondaryText)
                        .foregroundStyle(done ? AppColors.secondaryText : Color.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 6)

                    if let timeText {
                        habitTimeBadge(timeText, tint: habit.color, dimmed: done)
                    }
                }

                if !cue.isEmpty {
                    Label(cue, systemImage: "link")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(done ? AppColors.secondaryText : habit.color)
                        .lineLimit(1)
                }

                if showsMeta {
                    HStack(spacing: 8) {
                        if !identity.isEmpty {
                            Label(identity, systemImage: "person.fill")
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        if isBusyDay && !habit.minimumVersion.isEmpty {
                            Label("مصغّرة", systemImage: "bolt.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(AppColors.luminousAmber)
                                .lineLimit(1)
                        }

                        if streak > 0 {
                            Label(ArabicCount.streakDays(streak), systemImage: "flame.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppColors.luminousAmber)
                                .lineLimit(1)
                        }

                        if done {
                            Text("تم")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(AppColors.emerald)
                        }

                        if atRisk, let missed = habit.lastMissedScheduledDay() {
                            Button {
                                withAnimation(.snappy) { habit.toggle(on: missed, in: context) }
                                try? context.save()
                                Task { await HabitReminder.refresh(habit: habit) }
                            } label: {
                                Label("عوّض", systemImage: "arrow.uturn.backward")
                                    .labelStyle(.titleAndIcon)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.luminousAmber)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("تعويض \(habit.name) يوم \(Weekday.fullName(missed.weekday))")
                        }
                    }
                    .lineLimit(1)
                }
            }
        }
        .padding(.trailing, 12)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .contextMenu {
            let pinned = priorityPins.habitIDs.contains(habit.id)
            Button(
                pinned ? "إزالة من أولويات اليوم" : "إضافة إلى أولويات اليوم",
                systemImage: pinned ? "flag.slash" : "flag"
            ) {
                if pinned {
                    unpinHabit(habit.id)
                } else {
                    pinHabit(habit.id)
                }
            }
        }
    }

    private func habitTimeBadge(_ text: String, tint: Color, dimmed: Bool) -> some View {
        Label(text, systemImage: "clock")
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(dimmed ? AppColors.secondaryText : tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background((dimmed ? AppColors.secondaryText : tint).opacity(0.11), in: Capsule())
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityLabel("الوقت \(text)")
    }

    private var quickTaskRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill")
                .font(.subheadline)
                .foregroundStyle(AppColors.electricIndigo)

            TextField("أضف مهمة سريعة لليوم…", text: $quickTaskTitle)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .submitLabel(.done)
                .focused($quickAddFocused)
                .onSubmit(submitIPhoneQuickAdd)
                .onAppear { quickAddFocused = true }

            Button(action: dismissIPhoneQuickAdd) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إغلاق الإضافة السريعة")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(AppColors.electricIndigo.opacity(0.055))
        .id("dashboardQuickAdd")
    }

    private func emptyZoneRow(text: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 28)

            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppColors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    private func collapsedZoneRow(text: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)

                Text(text)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppColors.secondaryText)

                Spacer(minLength: 0)

                Text("عرض")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func zoneFooter(text: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(text)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(maxWidth: .infinity, minHeight: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func hideDoneRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)
                .frame(maxWidth: .infinity, minHeight: 38)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Quick add lifecycle

    private func startIPhoneQuickAdd() {
        withAnimation(.snappy) { showsQuickAdd = true }
        quickAddFocused = true
    }

    private func submitIPhoneQuickAdd() {
        if quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            dismissIPhoneQuickAdd()
        } else {
            addQuickDashboardTask()
        }
    }

    private func dismissIPhoneQuickAdd() {
        quickAddFocused = false
        withAnimation(.snappy) {
            quickTaskTitle = ""
            showsQuickAdd = false
        }
    }

    // MARK: Goal Runway — one goal, its progress, and the next linked task

    private var iPhoneGoalRunway: some View {
        VStack(spacing: 0) {
            executionZoneHeader(
                title: "مسار الهدف",
                systemImage: "target",
                tint: AppColors.goalPlum,
                count: activeGoals.count,
                onShowAll: { router.select(.goals) },
                onAdd: { sheet = .newGoal }
            )

            if let goal = nearestGoal {
                iPhoneGoalRunwayBody(goal)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: goals.isEmpty ? "target" : "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppColors.goalPlum)
                        .frame(width: 30, height: 30)
                        .background(AppColors.goalPlum.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(goals.isEmpty ? "حدّد هدفاً طويل المدى" : "كل الأهداف مكتملة")
                            .font(.subheadline.weight(.semibold))
                        Text(goals.isEmpty ? "اربط مهامك بهدف لترى التقدّم هنا." : "أضف هدفاً جديداً عندما تكون جاهزاً.")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            }
        }
        .background(AppColors.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
    }

    private func iPhoneGoalRunwayBody(_ goal: Goal) -> some View {
        let progress = goal.progress(tasks: tasks, links: goalLinks)
        let linkedPending = GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: goalLinks)
            .filter { !$0.isDone }
            .sorted { $0.day < $1.day }
        let days = goal.daysUntilTarget()
        let tint: Color = goal.isTargetOverdue() ? AppColors.crimson : AppColors.goalPlum

        return VStack(spacing: 10) {
            Button { router.select(.goals) } label: {
                HStack(spacing: 12) {
                    CountdownRing(
                        progress: progress.fraction,
                        tint: tint,
                        lineWidth: 5,
                        centerValue: days.map { "\(abs($0))" } ?? "\(Int((progress.fraction * 100).rounded()))٪",
                        centerSubtitle: days.map { _ in goal.isTargetOverdue() ? "تأخير" : "يوم" }
                    )
                    .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(goal.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            if let target = goal.targetDate {
                                DeadlinePill(
                                    text: target.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.arabic)),
                                    systemImage: "calendar",
                                    tone: goal.isTargetOverdue() ? .overdue : ((days ?? 99) <= 3 ? .approaching : .normal)
                                )
                            }

                            if progress.total > 0 {
                                Text("\(progress.done)/\(progress.total)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(AppColors.secondaryText)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if progress.total > 0 {
                ProgressBar(fraction: progress.fraction, tint: tint, height: 4)
            }

            if let nextTask = linkedPending.first {
                Divider().opacity(0.7)

                HStack(spacing: 6) {
                    CompletionButton(isDone: nextTask.isDone, tint: tint) {
                        withAnimation(.snappy) { nextTask.toggle() }
                        try? context.save()
                    }

                    Text(nextTask.title)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    Text("مهمة مرتبطة")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: Insight Grid — weekly rhythm and the deadline horizon

    @ViewBuilder
    private var iPhoneInsightGrid: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                weekRhythmTile
                deadlinesTile
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                weekRhythmTile
                deadlinesTile
            }
        }
    }

    private var weekRhythmTile: some View {
        let summaries = last7CombinedSummaries
        let average = weeklyCompletionPercent
        let done = summaries.reduce(0) { $0 + $1.done }
        let total = summaries.reduce(0) { $0 + $1.total }

        return Button {
            router.select(.habits)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "chart.bar.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.accent)
                    Text("إيقاع الأسبوع")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(average)٪")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.accent)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(AppColors.secondaryText)
                }

                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(summaries) { item in
                        let isToday = item.id == summaries.last?.id
                        VStack(spacing: 4) {
                            Capsule()
                                .fill(
                                    item.done > 0
                                        ? AppColors.accent.opacity(max(0.35, item.fraction))
                                        : AppColors.secondarySurface
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: max(5, CGFloat(item.fraction) * 38))

                            Text(Weekday.shortName(item.day.weekday).prefix(1))
                                .font(.system(size: 9, weight: isToday ? .bold : .medium))
                                .foregroundStyle(isToday ? AppColors.accent : AppColors.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 52, alignment: .bottom)

                Spacer(minLength: 0)

                Text(total == 0 ? "لا نشاط بعد" : "\(done) من \(total) هذا الأسبوع")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(insightTileBackground)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityLabel("إيقاع الأسبوع \(average) بالمئة")
    }

    private var deadlinesTile: some View {
        let overdue = overdueTasks.count
        let upcoming = upcomingTasks.count

        return Button {
            router.select(.tasks)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.luminousAmber)
                    Text("المواعيد")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(AppColors.secondaryText)
                }

                VStack(alignment: .leading, spacing: 7) {
                    deadlineMetric(title: "متأخرة", count: overdue, tint: AppColors.crimson)
                    deadlineMetric(title: "قادمة", count: upcoming, tint: AppColors.electricIndigo)
                }

                Spacer(minLength: 0)

                if overdue == 0 && upcoming == 0 {
                    Label("لا مواعيد معلّقة", systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.emerald)
                } else {
                    Text(overdue > 0 ? "ابدأ بالأقدم أولاً" : "جدولك تحت السيطرة")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(insightTileBackground)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityLabel("المواعيد: \(overdue) متأخرة، \(upcoming) قادمة")
    }

    private func deadlineMetric(title: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint.opacity(0.18))
                .frame(width: 6, height: 6)

            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)

            Spacer(minLength: 4)

            Text("\(count)")
                .font(.system(.callout, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(count > 0 ? tint : AppColors.secondaryText)
                .contentTransition(.numericText())
        }
    }

    private var insightTileBackground: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(AppColors.cardBackground)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(AppColors.cardStroke, lineWidth: 1)
            }
    }

    // MARK: Empty-state launchpad

    private var iPhoneLaunchpad: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("ابدأ بثلاث لبنات")
                    .font(AppTypography.sectionTitle)
                Text("اختر ما تريد متابعته، وستتجمّع لوحة يومك تلقائياً.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 96), spacing: 10)],
                spacing: 10
            ) {
                quickStartTile(
                    title: "مهمة",
                    subtitle: "لليوم",
                    systemImage: "checklist",
                    tint: AppColors.electricIndigo
                ) {
                    sheet = .task
                }

                quickStartTile(
                    title: "عادة",
                    subtitle: "تتكرر",
                    systemImage: "repeat",
                    tint: AppColors.brightTeal
                ) {
                    sheet = .habit
                }

                quickStartTile(
                    title: "هدف",
                    subtitle: "طويل المدى",
                    systemImage: "target",
                    tint: AppColors.goalPlum
                ) {
                    sheet = .newGoal
                }
            }
        }
        .padding(16)
        .background(AppColors.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
    }

    private func quickStartTile(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .background(tint.opacity(0.055), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(tint.opacity(0.16), lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(CardButtonStyle())
    }

    private var iPhoneHowItWorks: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("كيف تعمل اللوحة", systemImage: "sparkles")
                .font(.headline)

            howItWorksStep(
                number: "١",
                title: "أضف والتقط",
                subtitle: "مهمة سريعة، عادة يومية، أو هدف طويل المدى."
            )
            howItWorksStep(
                number: "٢",
                title: "نفّذ من الأعلى",
                subtitle: "اللوحة ترتّب الأهم أولاً وتتيح الإنجاز بلمسة."
            )
            howItWorksStep(
                number: "٣",
                title: "أغلق الحلقة",
                subtitle: "تابع الإيقاع الأسبوعي ومسار هدفك من نفس المكان."
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
    }

    private func howItWorksStep(number: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(AppColors.accent)
                .frame(width: 24, height: 24)
                .background(AppColors.accent.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    #endif

    // MARK: - macOS Spatial Command Canvas

    #if os(macOS)
    private func macOSTelemetryStrip(sizeClass: MacWorkspaceSizeClass) -> some View {
        let habitProg = habits.dailyProgress()
        let taskProg = tasks.progress()
        let done = habitProg.done + taskProg.done
        let total = habitProg.total + taskProg.total
        let fraction = total == 0 ? 0 : Double(done) / Double(total)
        let percent = Int((fraction * 100).rounded())
        let avgMomentum = habits.isEmpty ? 0 : habits.map { HabitSmartEngine.momentumScore(for: $0) }.reduce(0, +) / habits.count

        let minTileWidth: CGFloat = sizeClass == .compact ? 220 : 200

        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minTileWidth), spacing: AppSpacing.md)],
            spacing: AppSpacing.md
        ) {
            // 1. Unified Today Completion Ring + Quick Busy Day Toggle
            HStack(spacing: AppSpacing.md) {
                CountdownRing(
                    progress: fraction,
                    tint: (total > 0 && done == total) ? AppColors.emerald : AppColors.accent,
                    lineWidth: 7,
                    centerValue: "\(percent)٪"
                )
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 3) {
                    Text(Date.now, format: .dateTime.weekday(.wide).day().month(.abbreviated).locale(AppLocale.current))
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    Text(total == 0 ? "يومك جاهز" : "\(done) / \(total) اليوم")
                        .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    Text(overdueTasks.isEmpty ? "إيقاع متزن" : "\(overdueTasks.count) مهام متأخرة")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(overdueTasks.isEmpty ? AppColors.accent : AppColors.crimson)
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
            .appCard(padding: 14)

            // 2. Momentum Score
            Button { router.select(.habits) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("درجة الزخم", systemImage: "bolt.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.brightTeal)
                        Spacer()
                        Text("\(avgMomentum)/100")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }

                    HStack(spacing: 4) {
                        ForEach(0..<8, id: \.self) { idx in
                            let threshold = Double(idx + 1) / 8.0 * 100.0
                            Capsule()
                                .fill(Double(avgMomentum) >= threshold - 6 ? AppColors.brightTeal : AppColors.secondarySurface)
                                .frame(height: 6)
                        }
                    }

                    Text(bestCurrentStreak > 0 ? "أفضل سلسلة: \(ArabicCount.streakDays(bestCurrentStreak))" : "ابدأ بسلسلة اليوم")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .appCard(padding: 14)
            }
            .buttonStyle(CardButtonStyle())

            // 3. 7-Day Rhythm Mini Bar Chart
            Button { router.select(.habits) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("إيقاع الأسبوع", systemImage: "chart.bar.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.electricIndigo)
                        Spacer()
                        Text("\(habitProg.done)/\(habitProg.total)")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(last7DaySummaries) { item in
                            VStack(spacing: 2) {
                                Capsule()
                                    .fill(item.done > 0 ? AppColors.accent.opacity(max(0.4, item.fraction)) : AppColors.secondarySurface)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: max(5, CGFloat(item.fraction) * 26))
                                Text(Weekday.shortName(item.day.weekday).prefix(1))
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }
                    .frame(height: 40, alignment: .bottom)
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .appCard(padding: 14)
            }
            .buttonStyle(CardButtonStyle())

            // 4. Active Goals
            Button { router.select(.goals) } label: {
                let nearestProg = nearestGoal?.progress(tasks: tasks, links: goalLinks)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("الأهداف النشطة", systemImage: "target")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.goalPlum)
                        Spacer()
                        Text("\(activeGoals.count)")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(.primary)
                    }

                    ProgressBar(fraction: nearestProg?.fraction ?? 0, tint: AppColors.goalPlum, height: 6)

                    Text(nearestGoal?.title ?? "لا توجد أهداف نشطة")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .appCard(padding: 14)
            }
            .buttonStyle(CardButtonStyle())
        }
    }

    @ViewBuilder
    private func macOSAdaptiveWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let showsSleep = theme.isDashboardCardVisible(.sleep)
        let sleepPosition = theme.dashboardCardOrder.firstIndex(of: .sleep) ?? Int.max
        let sleepBeforeGoal = sleepPosition < (theme.dashboardCardOrder.firstIndex(of: .goalRunway) ?? 0)

        switch sizeClass {
        case .expanded:
            // 3-Column Spatial Canvas for Large & Full-Screen Mac Windows
            HStack(alignment: .top, spacing: AppSpacing.lg) {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    todayTasksSection(limit: 9, allowQuickAdd: true)
                    if theme.isDashboardCardVisible(.insights) {
                        upcomingDeadlinesSection
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    todayHabitsSection(limit: 9)
                    if theme.isDashboardCardVisible(.insights) {
                        macOSWeeklyMomentumCard
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    nextBestActionBanner
                    if showsSleep && sleepBeforeGoal {
                        DashboardSleepSummaryCard(
                            logs: sleepLogs,
                            schedules: sleepSchedules,
                            onOpenSleep: { router.select(.sleep) },
                            onLogSleep: { sheet = .sleep }
                        )
                    }
                    if theme.isDashboardCardVisible(.goalRunway) {
                        nearestGoalSection
                    }
                    if gamificationEnabled {
                        rewardSummaryCard
                    }
                    if showsSleep && !sleepBeforeGoal {
                        DashboardSleepSummaryCard(
                            logs: sleepLogs,
                            schedules: sleepSchedules,
                            onOpenSleep: { router.select(.sleep) },
                            onLogSleep: { sheet = .sleep }
                        )
                    }
                }
                .frame(width: 300, alignment: .topLeading)
            }

        case .medium:
            // 2-Column Balanced Workspace for Medium Mac Windows
            HStack(alignment: .top, spacing: AppSpacing.lg) {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    nextBestActionBanner
                    todayTasksSection(limit: 7, allowQuickAdd: true)
                    todayHabitsSection(limit: 7)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    if showsSleep && sleepBeforeGoal {
                        DashboardSleepSummaryCard(
                            logs: sleepLogs,
                            schedules: sleepSchedules,
                            onOpenSleep: { router.select(.sleep) },
                            onLogSleep: { sheet = .sleep }
                        )
                    }
                    if theme.isDashboardCardVisible(.goalRunway) {
                        nearestGoalSection
                    }
                    if gamificationEnabled {
                        rewardSummaryCard
                    }
                    if theme.isDashboardCardVisible(.insights) {
                        macOSWeeklyMomentumCard
                        upcomingDeadlinesSection
                    }
                    if showsSleep && !sleepBeforeGoal {
                        DashboardSleepSummaryCard(
                            logs: sleepLogs,
                            schedules: sleepSchedules,
                            onOpenSleep: { router.select(.sleep) },
                            onLogSleep: { sheet = .sleep }
                        )
                    }
                }
                .frame(width: 300, alignment: .topLeading)
            }

        case .compact:
            // Single-Column Fluid Stack for Compact Mac Windows
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                ForEach(theme.visibleDashboardCards) { card in
                    switch card {
                    case .dayDeck:
                        nextBestActionBanner
                    case .priorities:
                        EmptyView()
                    case .execution:
                        VStack(alignment: .leading, spacing: AppSpacing.md) {
                            todayTasksSection(limit: 6, allowQuickAdd: true)
                            todayHabitsSection(limit: 6)
                        }
                    case .goalRunway:
                        nearestGoalSection
                    case .finance:
                        DashboardFinanceSummaryCard(
                            transactions: financeTransactions,
                            categories: financeCategories,
                            accounts: financeAccounts,
                            incomePatternRaw: financePatternRaw,
                            onOpenFinance: { router.select(.finance) },
                            onAddIncome: { sheet = .financeIncome },
                            onAddExpense: { sheet = .financeExpense }
                        )
                    case .insights:
                        VStack(alignment: .leading, spacing: AppSpacing.md) {
                            if gamificationEnabled {
                                rewardSummaryCard
                            }
                            upcomingDeadlinesSection
                        }
                    case .sleep:
                        DashboardSleepSummaryCard(
                            logs: sleepLogs,
                            schedules: sleepSchedules,
                            onOpenSleep: { router.select(.sleep) },
                            onLogSleep: { sheet = .sleep }
                        )
                    }
                }
            }
        }
    }

    private var macOSWeeklyMomentumCard: some View {
        let points = last7DaySummaries
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack {
                Label("اتجاه الإنجاز الأسبوعي", systemImage: "chart.xyaxis.line")
                    .font(AppTypography.rowTitle)
                Spacer()
                Text("آخر 7 أيام")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            }

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let coords = points.enumerated().map { idx, pt in
                    CGPoint(
                        x: points.count > 1 ? w * CGFloat(idx) / CGFloat(points.count - 1) : w / 2,
                        y: h * (1 - min(max(pt.fraction, 0), 1))
                    )
                }

                ZStack {
                    ForEach([0.0, 0.5, 1.0], id: \.self) { level in
                        Path { p in
                            let y = h * (1 - level)
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: w, y: y))
                        }
                        .stroke(Color.primary.opacity(0.07), style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                    }

                    if coords.count >= 2 {
                        Path { p in
                            p.move(to: CGPoint(x: coords[0].x, y: h))
                            p.addLine(to: coords[0])
                            for c in coords.dropFirst() { p.addLine(to: c) }
                            if let last = coords.last { p.addLine(to: CGPoint(x: last.x, y: h)) }
                            p.closeSubpath()
                        }
                        .fill(
                            LinearGradient(
                                colors: [AppColors.accent.opacity(0.24), AppColors.accent.opacity(0.01)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        Path { p in
                            p.move(to: coords[0])
                            for c in coords.dropFirst() { p.addLine(to: c) }
                        }
                        .stroke(AppColors.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                        ForEach(Array(coords.enumerated()), id: \.offset) { _, c in
                            Circle()
                                .fill(AppColors.cardBackground)
                                .frame(width: 8, height: 8)
                                .overlay { Circle().stroke(AppColors.accent, lineWidth: 2) }
                                .position(c)
                        }
                    }
                }
            }
            .frame(height: 116)

            HStack {
                ForEach(points) { pt in
                    Text(Weekday.shortName(pt.day.weekday))
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .appCard()
    }
    #endif

    // MARK: - Shared Interactive Sections

    private func todayTasksSection(limit: Int, allowQuickAdd: Bool) -> some View {
        let shown = Array(focusTasks.prefix(limit))
        let pendingCount = focusTasks.filter { !$0.isDone }.count

        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack {
                SectionHeader(
                    title: "أولويات اليوم والمهام",
                    systemImage: "checklist",
                    tint: AppColors.electricIndigo,
                    count: pendingCount > 0 ? pendingCount : nil
                )

                Spacer()

                Button("عرض الكل") { router.select(.tasks) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                    .buttonStyle(.borderless)
            }

            VStack(spacing: 0) {
                if allowQuickAdd {
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(AppColors.electricIndigo)
                            .font(.subheadline)
                        TextField("أضف مهمة سريعة لليوم…", text: $quickTaskTitle)
                            .textFieldStyle(.plain)
                            .font(.subheadline)
                            .submitLabel(.done)
                            .onSubmit(addQuickDashboardTask)
                        if !quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("إضافة", action: addQuickDashboardTask)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.mini)
                        }
                    }
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.vertical, 10)

                    if !shown.isEmpty {
                        Divider()
                    }
                }

                if shown.isEmpty {
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(AppColors.emerald)
                        Text(tasks.isEmpty ? "لا توجد مهام بعد. أضف مهمتك الأولى." : "لا مهام متبقية لليوم.")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                    }
                    .padding(AppSpacing.md)
                } else {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, task in
                        dashboardTaskRow(task)
                        if index < shown.count - 1 {
                            Divider().padding(.leading, 48)
                        }
                    }

                    if focusTasks.count > limit {
                        Divider()
                        Button {
                            router.select(.tasks)
                        } label: {
                            HStack {
                                Text("عرض كل المهام (\(focusTasks.count))")
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.forward")
                                    .font(.caption2)
                            }
                            .foregroundStyle(AppColors.accent)
                            .padding(.horizontal, AppSpacing.md)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .appGroupedContainer()
        }
    }

    private func addQuickDashboardTask() {
        let trimmed = quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(.snappy) {
            context.insert(DailyTask(title: trimmed, day: .now))
            quickTaskTitle = ""
        }
        try? context.save()
    }

    private func dashboardTaskRow(_ task: DailyTask) -> some View {
        let linkedGoal = GoalLinkService.goal(for: task, goals: goals, links: goalLinks)

        return HStack(spacing: AppSpacing.sm) {
            CompletionButton(
                isDone: task.isDone,
                tint: task.isOverdue() ? AppColors.crimson : AppColors.electricIndigo
            ) {
                withAnimation(.snappy) { task.toggle() }
                try? context.save()
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(task.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(task.isDone ? AppColors.secondaryText : .primary)
                    .lineLimit(1)

                if task.isOverdue() || linkedGoal != nil {
                    HStack(spacing: 6) {
                        if task.isOverdue() {
                            DeadlinePill(
                                text: "متأخرة · \(task.day.formatted(.relative(presentation: .named)))",
                                systemImage: nil,
                                tone: .overdue
                            )
                        }
                        if let linkedGoal {
                            Label(linkedGoal.title, systemImage: "target")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(AppColors.electricIndigo)
                                .lineLimit(1)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 4)
    }

    private func todayHabitsSection(limit: Int) -> some View {
        let shown = Array(scheduledHabits.prefix(limit))
        let pendingCount = scheduledHabits.filter { !$0.isCompleted() }.count

        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack {
                SectionHeader(
                    title: "عادات اليوم",
                    systemImage: "checkmark.circle.fill",
                    tint: AppColors.brightTeal,
                    count: pendingCount > 0 ? pendingCount : nil
                )

                Spacer()

                if !scheduledHabits.isEmpty {
                    Button {
                        withAnimation(.snappy) {
                            busyBinding.wrappedValue.toggle()
                        }
                    } label: {
                        Label("يوم مزدحم", systemImage: isBusyDay ? "bolt.fill" : "bolt")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isBusyDay ? AppColors.luminousAmber : AppColors.secondaryText)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                isBusyDay ? AppColors.luminousAmber.opacity(0.14) : AppColors.secondarySurface,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("وضع اليوم المزدحم")
                    .accessibilityValue(isBusyDay ? "مفعل" : "غير مفعل")
                }

                Button("عرض الكل") { router.select(.habits) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                    .buttonStyle(.borderless)
            }

            if shown.isEmpty {
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: "moon.zzz.fill")
                        .foregroundStyle(AppColors.secondaryText)
                    Text(habits.isEmpty ? "لا توجد عادات بعد." : "لا توجد عادات مجدولة لليوم.")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                    Spacer()
                }
                .padding(AppSpacing.md)
                .appGroupedContainer()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, habit in
                        dashboardHabitRow(habit)
                        if index < shown.count - 1 {
                            Divider().padding(.leading, 48)
                        }
                    }

                    if scheduledHabits.count > limit {
                        Divider()
                        Button {
                            router.select(.habits)
                        } label: {
                            HStack {
                                Text("عرض كل العادات (\(scheduledHabits.count))")
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.forward")
                                    .font(.caption2)
                            }
                            .foregroundStyle(AppColors.accent)
                            .padding(.horizontal, AppSpacing.md)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .appGroupedContainer()
            }
        }
    }

    private func dashboardHabitRow(_ habit: Habit) -> some View {
        let done = habit.isCompleted()
        let streak = habit.currentStreak()
        let atRisk = !done && habit.isAtRisk()
        let displayTitle = isBusyDay ? habit.minimumText : habit.name

        return HStack(spacing: AppSpacing.sm) {
            HabitCheckControl(habit: habit, done: done)

            VStack(alignment: .leading, spacing: 2) {
                Text(displayTitle)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(done, color: AppColors.secondaryText)
                    .foregroundStyle(done ? AppColors.secondaryText : .primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if isBusyDay && !habit.minimumVersion.isEmpty {
                        Text("النسخة المصغّرة")
                            .font(.caption2)
                            .foregroundStyle(AppColors.luminousAmber)
                    }
                    if streak > 0 {
                        Label(ArabicCount.streakDays(streak), systemImage: "flame.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
                    }
                }
            }

            Spacer(minLength: 0)

            if atRisk, let missed = habit.lastMissedScheduledDay() {
                Button {
                    withAnimation(.snappy) { habit.toggle(on: missed, in: context) }
                    try? context.save()
                    Task { await HabitReminder.refresh(habit: habit) }
                } label: {
                    Text("عوّض \(Weekday.shortName(missed.weekday))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppColors.luminousAmber.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: habit.icon)
                    .font(.caption)
                    .foregroundStyle(habit.color)
                    .frame(width: 26, height: 26)
                    .background(habit.color.opacity(0.12), in: Circle())
            }
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 4)
    }

    private var nearestGoalSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack {
                SectionHeader(
                    title: "أقرب هدف",
                    systemImage: "target",
                    tint: AppColors.goalPlum
                )
                Spacer()
                Button("الكل") { router.select(.goals) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                    .buttonStyle(.borderless)
            }

            if let goal = nearestGoal {
                let prog = goal.progress(tasks: tasks, links: goalLinks)
                let linkedPending = GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: goalLinks)
                    .filter { !$0.isDone }
                    .sorted { $0.day < $1.day }
                let days = goal.daysUntilTarget()
                let tint: Color = goal.isTargetOverdue() ? AppColors.crimson : AppColors.goalPlum

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Button { router.select(.goals) } label: {
                        HStack(spacing: AppSpacing.sm) {
                            CountdownRing(
                                progress: prog.fraction,
                                tint: tint,
                                lineWidth: 5,
                                centerValue: days.map { "\(abs($0))" } ?? "\(Int((prog.fraction * 100).rounded()))٪",
                                centerSubtitle: days.map { _ in goal.isTargetOverdue() ? "تأخير" : "يوم" }
                            )
                            .frame(width: 50, height: 50)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(goal.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)

                                HStack(spacing: 6) {
                                    if let target = goal.targetDate {
                                        DeadlinePill(
                                            text: target.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.arabic)),
                                            systemImage: "calendar",
                                            tone: goal.isTargetOverdue() ? .overdue : ((days ?? 99) <= 3 ? .approaching : .normal)
                                        )
                                    }
                                    if prog.total > 0 {
                                        Text("\(prog.done)/\(prog.total)")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(AppColors.secondaryText)
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(.plain)

                    if prog.total > 0 {
                        ProgressBar(fraction: prog.fraction, tint: tint, height: 5)
                    }

                    if !linkedPending.isEmpty {
                        Divider()
                        ForEach(linkedPending.prefix(3)) { task in
                            HStack(spacing: 6) {
                                CompletionButton(isDone: task.isDone, tint: tint) {
                                    withAnimation(.snappy) { task.toggle() }
                                    try? context.save()
                                }
                                .scaleEffect(0.82)
                                .frame(width: 28, height: 28)

                                Text(task.title)
                                    .font(.caption)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
                .appCard(padding: 12)
            } else {
                HStack {
                    Text(goals.isEmpty ? "حدّد هدفاً لمتابعته هنا." : "كل الأهداف مكتملة!")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    Spacer()
                    Button("جديد") { sheet = .newGoal }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }
                .padding(AppSpacing.md)
                .appGroupedContainer()
            }
        }
    }

    #if os(macOS)
    private var upcomingDeadlinesSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            SectionHeader(
                title: "المواعيد القادمة",
                systemImage: "calendar",
                tint: AppColors.signalTeal
            )

            if upcomingTasks.isEmpty {
                Text("لا توجد مهام مجدولة للأيام القادمة.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .padding(AppSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .appGroupedContainer()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(upcomingTasks.prefix(5).enumerated()), id: \.element.id) { index, task in
                        HStack {
                            Text(task.title)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            Text(task.day.formatted(.relative(presentation: .named)))
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.vertical, 9)

                        if index < min(upcomingTasks.count, 5) - 1 {
                            Divider()
                        }
                    }
                }
                .appGroupedContainer()
            }
        }
    }
    #endif

    private var rewardSummaryCard: some View {
        let summary = rewardSummary
        let unlockedCount = summary.badges.filter(\.isUnlocked).count

        return Button {
            showsRewardsCenter = true
        } label: {
            HStack(spacing: AppSpacing.md) {
                ZStack {
                    Circle()
                        .fill(AppColors.electricIndigo.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Text("\(summary.level.level)")
                        .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(AppColors.electricIndigo)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("المستوى \(summary.level.level) · \(summary.level.title)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(summary.totalXP) XP")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(AppColors.electricIndigo)
                    }

                    ProgressBar(fraction: summary.level.progressFraction, tint: AppColors.electricIndigo, height: 5)

                    HStack(spacing: 8) {
                        Label("\(unlockedCount)/\(summary.badges.count) شارات", systemImage: "rosette")
                        if virtualGardenEnabled {
                            Label(summary.gardenStage.title, systemImage: summary.gardenStage.systemImage)
                                .foregroundStyle(AppColors.emerald)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                }
            }
            .appCard(padding: 12)
        }
        .buttonStyle(CardButtonStyle())
    }

    private var nextBestActionBanner: some View {
        let action = HabitSmartEngine.nextBestAction(habits: habits, tasks: tasks)
        let tint = HabitColor(rawValue: action.tintName)?.color ?? AppColors.accent

        return Button {
            switch action.kind {
            case .atRiskHabit, .pendingToday: router.select(.habits)
            case .overdueTasks: router.select(.tasks)
            case .activeRoutine: router.select(.goals)
            case .allDone: break
            }
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: action.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .background(tint.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(action.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(action.subtitle)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                if action.kind != .allDone {
                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
            .padding(11)
            .appGroupedContainer()
        }
        .buttonStyle(.plain)
    }

    private var getStartedCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("ابدأ يومك الأول", systemImage: "sparkles")
                .font(AppTypography.rowTitle)

            Text("أضف عادة يومية أو مهمة أو هدفاً، وستظهر هنا كلوحة قيادة موحدة ليومك.")
                .font(.subheadline)
                .foregroundStyle(AppColors.secondaryText)

            HStack(spacing: AppSpacing.sm) {
                Button("إضافة مهمة") { sheet = .task }
                    .buttonStyle(PrimaryButtonStyle())
                Button("إضافة عادة") { sheet = .habit }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.top, AppSpacing.xs)
        }
        .appCard()
    }
}

extension Notification.Name {
    /// يُرسل من قائمة (+) العائمة لفتح حقل المهمة السريعة في الرئيسية.
    static let dashboardQuickTaskRequested = Notification.Name("dashboardQuickTaskRequested")
}

// MARK: - iPhone chrome (glass island instead of the system navigation bar)

private extension View {
    @ViewBuilder
    func dashboardChrome<Island: View>(island: Island) -> some View {
        #if os(iOS)
        self
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .top) { island }
        #else
        self
        #endif
    }

    @ViewBuilder
    func dashboardTopInset() -> some View {
        #if os(iOS)
        self.contentMargins(.top, 56, for: .scrollContent)
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct DashboardGlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                }
        }
    }
}
#endif
