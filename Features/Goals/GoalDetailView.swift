import SwiftUI
import SwiftData
public import Combine

/// تفاصيل الهدف: حلقة تقدّم، هدف قابل للقياس، معالم، عادات ومهام مرتبطة، وسجل الهدف.
struct GoalDetailView: View {
    @Environment(\.modelContext) private var context

    let goal: Goal

    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query private var links: [GoalTaskLink]

    @AppStorage(AppSettingsKeys.pinnedMainGoalID) private var pinnedMainGoalIDRaw = ""
    @State private var showsTaskPicker = false
    @State private var showsEditor = false
    @State private var showsFocusTimer = false
    @State private var showsReflectionSheet = false

    private var isPinnedMainGoal: Bool {
        pinnedMainGoalIDRaw == goal.id.uuidString
    }
    @State private var newMilestoneTitle = ""
    @State private var extended: GoalExtendedData = GoalExtendedData()
    @State private var weights: GoalSignalWeights = .default
    @State private var presentationStore = IntelligencePresentationStore()
    @State private var recommendationVersion = 0
    @State private var pendingRecommendationConfirmation: GoalRecommendationConfirmation?

    private var linkedTasks: [DailyTask] {
        GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: links)
            .sorted { $0.day < $1.day }
    }

    private var linkedHabits: [Habit] {
        habits.filter { extended.linkedHabitIDs.contains($0.id) }
    }

    private var goalPresentation: GoalPresentation {
        presentationStore.goalPresentation(
            for: goal,
            allGoals: [goal],
            tasks: tasks,
            links: links,
            habits: habits,
            extended: extended
        )
    }

    private var visibleGoalRecommendations: [UnifiedRecommendation] {
        _ = recommendationVersion
        return Array(
            RecommendationStateStore.filterVisible(
                goalPresentation.recommendations,
                validEntityIDs: [goal.id]
            ).prefix(2)
        )
    }

    private var combinedFraction: Double {
        GoalIntelligenceEngine.weightedFraction(
            for: goal,
            tasks: tasks,
            links: links,
            habits: habits,
            extended: extended,
            weights: weights
        )
    }

    private var forecast: GoalCompletionForecast {
        GoalIntelligenceEngine.forecast(
            for: goal,
            tasks: tasks,
            links: links,
            habits: habits,
            extended: extended,
            weights: weights
        )
    }

    private var accentTint: Color {
        if goal.isCompleted || combinedFraction >= 1 { return AppColors.emerald }
        if goal.isPaused { return AppColors.luminousAmber }
        if goal.isTargetOverdue() { return AppColors.crimson }
        return AppColors.brightTeal
    }

    private var targetText: String? {
        guard let target = goal.targetDate else { return nil }
        return target.formatted(
            .dateTime.day().month(.wide).year().locale(AppLocale.arabic)
        )
    }

    var body: some View {
        Group {
            #if os(macOS)
            GeometryReader { geo in
                let sizeClass = MacWorkspaceSizeClass(width: geo.size.width)
                ScrollView {
                    if sizeClass == .compact {
                        VStack(alignment: .leading, spacing: AppSpacing.lg) {
                            heroHeader.appCard()
                            forecastCard
                            if !visibleGoalRecommendations.isEmpty { goalRecommendationsCard }
                            if let target = extended.target { measurableCard(target) }
                            milestonesCard
                            tasksTimelineCard
                            if !extended.history.isEmpty { historyCard }
                        }
                        .appScreenContent(maxWidth: .infinity)
                    } else {
                        HStack(alignment: .top, spacing: AppSpacing.lg) {
                            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                heroHeader.appCard()
                                forecastCard
                                if !visibleGoalRecommendations.isEmpty { goalRecommendationsCard }
                                if let target = extended.target { measurableCard(target) }
                                milestonesCard
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)

                            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                tasksTimelineCard
                                if !extended.history.isEmpty { historyCard }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                        .appScreenContent(maxWidth: .infinity)
                    }
                }
            }
            #else
            List {
                Section {
                    heroHeader
                        .listRowInsets(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
                        .listRowBackground(AppColors.cardBackground)
                }

                forecastSection

                if !visibleGoalRecommendations.isEmpty {
                    goalRecommendationsSection
                }

                if let target = extended.target {
                    measurableTargetSection(target)
                }

                milestonesSection

                tasksTimelineSection

                if !extended.history.isEmpty {
                    historySection
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            #endif
        }
        .appScreenBackground()
        .navigationTitle(goal.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("ربط مهام", systemImage: "link") {
                        showsTaskPicker = true
                    }
                    Button(
                        isPinnedMainGoal ? "إلغاء التثبيت كهدف رئيسي" : "تثبيت كهدف رئيسي",
                        systemImage: isPinnedMainGoal ? "pin.slash.fill" : "pin.fill"
                    ) {
                        pinnedMainGoalIDRaw = isPinnedMainGoal ? "" : goal.id.uuidString
                    }
                    Button("تسجيل سبب التعثر / التأجيل", systemImage: "text.bubble") {
                        showsReflectionSheet = true
                    }
                    Button("تعديل الهدف", systemImage: "pencil") {
                        showsEditor = true
                    }
                    Divider()
                    ForEach(GoalStatus.allCases) { statusOption in
                        Button(statusOption.title, systemImage: statusOption == goal.status ? "checkmark" : "circle") {
                            setStatus(statusOption)
                        }
                    }
                } label: {
                    Label("خيارات الهدف", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showsTaskPicker) {
            GoalTaskPickerView(goal: goal)
        }
        .sheet(isPresented: $showsEditor, onDismiss: reloadExtended) {
            GoalEditorView(goal: goal)
        }
        .sheet(isPresented: $showsReflectionSheet) {
            ExecutionReflectionSheet(
                entityID: goal.id,
                entityTitle: goal.title,
                domain: .goal,
                dayKey: DayKey.today(calendar: .gregorian()).rawValue,
                initialState: .deferred
            )
            .appSheetPresentation()
        }
        .sheet(isPresented: $showsFocusTimer) {
            GoalCourseTimerSheet(goalTitle: goal.title, unit: extended.target?.unit ?? "") { minutes, incrementOne in
                if incrementOne {
                    adjustTarget(by: 1)
                }
                GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
                    ext.history.insert(GoalHistoryEvent(title: "جلسة تركيز على الهدف (\(minutes) دقيقة)"), at: 0)
                }
                reloadExtended()
            }
            .appSheetPresentation()
        }
        .onAppear(perform: reloadExtended)
        .confirmationDialog(
            "تأكيد الإجراء",
            isPresented: Binding(
                get: { pendingRecommendationConfirmation != nil },
                set: { if !$0 { pendingRecommendationConfirmation = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pending = pendingRecommendationConfirmation {
                Button(pending.descriptor.title) {
                    commitGoalRecommendation(pending.recommendation)
                    pendingRecommendationConfirmation = nil
                }
                Button("إلغاء", role: .cancel) {
                    pendingRecommendationConfirmation = nil
                }
            }
        } message: {
            if let pending = pendingRecommendationConfirmation, let impact = pending.descriptor.impactSummary {
                Text(impact)
            }
        }
    }

    private var heroHeader: some View {
        let percent = Int((combinedFraction * 100).rounded())
        let days = goal.daysUntilTarget()

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.md) {
                CountdownRing(
                    progress: goal.isCompleted ? 1 : combinedFraction,
                    tint: accentTint,
                    lineWidth: 6,
                    centerValue: "\(percent)٪",
                    centerSubtitle: days.map { goal.isTargetOverdue() ? "تأخير \(abs($0))ي" : "متبقي \($0)ي" }
                )
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 4) {
                    Text(goal.title)
                        .font(AppTypography.sectionTitle)
                        .strikethrough(goal.isCompleted, color: AppColors.secondaryText)
                        .foregroundStyle(goal.isCompleted ? AppColors.secondaryText : Color.primary)

                    if !goal.details.isEmpty {
                        Text(goal.details)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    HStack(spacing: 6) {
                        if goal.status != .active {
                            DeadlinePill(
                                text: goal.status.title,
                                systemImage: goal.isCompleted ? "checkmark.seal.fill" : "pause.circle.fill",
                                tone: goal.isCompleted ? .completed : .approaching
                            )
                        }
                        if let targetText, !goal.isCompleted {
                            DeadlinePill(
                                text: targetText,
                                systemImage: "calendar",
                                tone: goal.isTargetOverdue() ? .overdue : ((days ?? 99) <= 3 ? .approaching : .normal)
                            )
                        }
                    }
                }

                Spacer(minLength: 0)
            }

            ProgressBar(fraction: combinedFraction, tint: accentTint, height: 6)
        }
    }

    #if os(macOS)
    private func measurableCard(_ target: GoalMeasurableTarget) -> some View {
        let unitLabel = target.unit.isEmpty ? "" : " \(target.unit)"
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "الهدف القابل للقياس", systemImage: "chart.bar.fill", tint: accentTint)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Int(target.currentValue)) من \(Int(target.targetValue))\(unitLabel)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                    ProgressBar(fraction: target.fraction, tint: accentTint, height: 5)
                }
                Spacer(minLength: AppSpacing.sm)
                HStack(spacing: 6) {
                    Button { showsFocusTimer = true } label: {
                        Image(systemName: "timer")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accentTint)
                            .frame(width: 28, height: 28)
                            .background(accentTint.opacity(0.14), in: Circle())
                    }.buttonStyle(.plain)
                    Button { adjustTarget(by: -1) } label: {
                        Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(AppColors.secondaryText)
                    }.buttonStyle(.plain)
                    Button { adjustTarget(by: 1) } label: {
                        Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(accentTint)
                    }.buttonStyle(.plain)
                }
            }
        }
        .appCard()
    }

    private var milestonesCard: some View {
        let doneCount = extended.milestones.filter(\.isCompleted).count
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: "المعالم والخطوات",
                systemImage: "flag.fill",
                tint: AppColors.electricIndigo,
                count: extended.milestones.isEmpty ? nil : doneCount
            )
            HStack(spacing: AppSpacing.sm) {
                TextField("أضف معلماً أو خطوة صغيرة…", text: $newMilestoneTitle)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .onSubmit(addMilestone)
                if !newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("إضافة", action: addMilestone)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.mini)
                }
            }
            .padding(8)
            .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            if extended.milestones.isEmpty {
                Button { generateSmallSteps() } label: {
                    Label("تقسيم تلقائي إلى خطوات صغيرة", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppColors.accent)
                }
                .buttonStyle(.borderless)
            } else {
                ForEach(extended.milestones) { milestone in
                    HStack(spacing: AppSpacing.sm) {
                        Button { toggleMilestone(milestone.id) } label: {
                            Image(systemName: milestone.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(milestone.isCompleted ? AppColors.emerald : AppColors.secondaryText)
                        }
                        .buttonStyle(.plain)
                        Text(milestone.title)
                            .font(.subheadline)
                            .strikethrough(milestone.isCompleted, color: AppColors.secondaryText)
                            .foregroundStyle(milestone.isCompleted ? AppColors.secondaryText : Color.primary)
                        Spacer()
                        Button { deleteMilestone(milestone.id) } label: {
                            Image(systemName: "trash").font(.caption).foregroundStyle(AppColors.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .appCard()
    }

    private var linkedHabitsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "العادات المرتبطة", systemImage: "repeat", tint: AppColors.brightTeal, count: linkedHabits.count)
            ForEach(linkedHabits) { habit in
                let prog = habit.completion(lastDays: 7)
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: habit.icon).foregroundStyle(habit.color).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name).font(.subheadline.weight(.medium))
                        Text("التزام آخر 7 أيام: \(prog.done) من \(prog.total)")
                            .font(.caption2).foregroundStyle(AppColors.secondaryText)
                    }
                    Spacer()
                    Text("\(Int((prog.fraction * 100).rounded()))٪")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(habit.color)
                }
                .padding(.vertical, 2)
            }
        }
        .appCard()
    }

    private var tasksTimelineCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(title: "الخط الزمني للمهام", systemImage: "timeline.selection", tint: AppColors.brightTeal, count: linkedTasks.count)
                Spacer()
                Button("ربط مهام", systemImage: "plus.circle.fill") { showsTaskPicker = true }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
            }
            if linkedTasks.isEmpty {
                Text("لا توجد مهام مرتبطة بعد. اربط مهامك اليومية لتظهر على الخط الزمني للهدف.")
                    .font(.subheadline)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(Array(linkedTasks.enumerated()), id: \.element.id) { index, task in
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        TimelineSpineNode(
                            state: task.isDone ? .completed : (task.isOverdue() ? .overdue : .active),
                            isLast: index == linkedTasks.count - 1
                        )
                        .padding(.top, 12)
                        TaskRow(task: task, showsDate: true)
                    }
                }
            }
        }
        .appCard()
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "سجل الهدف", systemImage: "clock.arrow.circlepath", tint: AppColors.secondaryText)
            ForEach(extended.history.prefix(10)) { event in
                HStack {
                    Image(systemName: "clock.fill").font(.caption2).foregroundStyle(AppColors.secondaryText)
                    Text(event.title).font(.caption)
                    Spacer()
                    Text(event.date, format: .dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
                        .font(.caption2).foregroundStyle(AppColors.secondaryText)
                }
            }
        }
        .appCard()
    }
    #endif

    #if os(macOS)
    private var forecastCard: some View {
        forecastContent
            .appCard()
    }
    #endif

    private var forecastSection: some View {
        Section {
            forecastContent
                .listRowBackground(AppColors.cardBackground)
        } header: {
            SectionHeader(title: "توقّع الإنجاز والأوزان", systemImage: forecast.paceStatus.systemImage, tint: forecast.paceStatus.tint)
        }
    }

    private var forecastContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: 8) {
                Label(forecast.paceStatus.title, systemImage: forecast.paceStatus.systemImage)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(forecast.paceStatus.tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(forecast.paceStatus.tint.opacity(0.14), in: Capsule())

                Spacer()

                if let estDays = forecast.estimatedDaysRemaining, estDays > 0 {
                    Text("~\(estDays) يوم")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                }
            }

            Text(forecast.summaryText)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)

            HStack(spacing: 6) {
                Text("وزن التقدم:")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                weightPresetChip("الذكي", preset: .default)
                weightPresetChip("متوازن", preset: .equal)
                weightPresetChip("التنفيذ", preset: .executionFocused)
            }
        }
    }

    private func weightPresetChip(_ title: String, preset: GoalSignalWeights) -> some View {
        let isSelected = weights == preset
        return Button {
            withAnimation(.snappy) {
                weights = preset
                GoalIntelligenceStore.saveWeights(preset, for: goal.id)
            }
        } label: {
            Text(title)
                .font(.caption2.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Color.white : AppColors.secondaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(isSelected ? accentTint : AppColors.secondarySurface, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func measurableTargetSection(_ target: GoalMeasurableTarget) -> some View {
        let unitLabel = target.unit.isEmpty ? "" : " \(target.unit)"
        return Section {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(Int(target.currentValue)) من \(Int(target.targetValue))\(unitLabel)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                    ProgressBar(fraction: target.fraction, tint: accentTint, height: 5)
                }

                Spacer(minLength: AppSpacing.sm)

                HStack(spacing: 8) {
                    Button {
                        showsFocusTimer = true
                    } label: {
                        Image(systemName: "timer")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accentTint)
                            .frame(width: 28, height: 28)
                            .background(accentTint.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("بدء مؤقت جلسة تعلم")

                    Button {
                        adjustTarget(by: -1)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .buttonStyle(.plain)

                    Button {
                        adjustTarget(by: 1)
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(accentTint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listRowBackground(AppColors.cardBackground)
        } header: {
            SectionHeader(title: "الهدف القابل للقياس", systemImage: "chart.bar.fill", tint: accentTint)
        }
    }

    private var milestonesSection: some View {
        Section {
            HStack(spacing: AppSpacing.sm) {
                TextField("أضف معلماً أو خطوة صغيرة…", text: $newMilestoneTitle)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .onSubmit(addMilestone)

                if !newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("إضافة", action: addMilestone)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.mini)
                }
            }
            .listRowBackground(AppColors.cardBackground)

            if extended.milestones.isEmpty {
                Button {
                    generateSmallSteps()
                } label: {
                    Label("تقسيم تلقائي إلى خطوات صغيرة", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppColors.accent)
                }
                .listRowBackground(AppColors.cardBackground)
            } else {
                ForEach(extended.milestones) { milestone in
                    Button {
                        toggleMilestone(milestone.id)
                    } label: {
                        HStack(spacing: AppSpacing.sm) {
                            Image(systemName: milestone.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(milestone.isCompleted ? AppColors.emerald : AppColors.secondaryText)
                            Text(milestone.title)
                                .font(.subheadline)
                                .strikethrough(milestone.isCompleted, color: AppColors.secondaryText)
                                .foregroundStyle(milestone.isCompleted ? AppColors.secondaryText : Color.primary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(AppColors.cardBackground)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            deleteMilestone(milestone.id)
                        } label: {
                            Label("حذف", systemImage: "trash")
                        }
                    }
                }
            }
        } header: {
            let doneCount = extended.milestones.filter(\.isCompleted).count
            SectionHeader(
                title: "المعالم والخطوات",
                systemImage: "flag.fill",
                tint: AppColors.electricIndigo,
                count: extended.milestones.isEmpty ? nil : doneCount
            )
        }
    }

    private var linkedHabitsSection: some View {
        Section {
            ForEach(linkedHabits) { habit in
                let prog = habit.completion(lastDays: 7)
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: habit.icon)
                        .foregroundStyle(habit.color)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name)
                            .font(.subheadline.weight(.medium))
                        Text("التزام آخر 7 أيام: \(prog.done) من \(prog.total)")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    Spacer()
                    Text("\(Int((prog.fraction * 100).rounded()))٪")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(habit.color)
                }
                .listRowBackground(AppColors.cardBackground)
            }
        } header: {
            SectionHeader(title: "العادات المرتبطة", systemImage: "repeat", tint: AppColors.brightTeal, count: linkedHabits.count)
        }
    }

    private var tasksTimelineSection: some View {
        Section {
            if linkedTasks.isEmpty {
                Text("لا توجد مهام مرتبطة بعد. اربط مهامك اليومية لتظهر على الخط الزمني للهدف.")
                    .font(.subheadline)
                    .foregroundStyle(AppColors.secondaryText)
                    .listRowBackground(AppColors.cardBackground)
            } else {
                ForEach(Array(linkedTasks.enumerated()), id: \.element.id) { index, task in
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        TimelineSpineNode(
                            state: task.isDone ? .completed : (task.isOverdue() ? .overdue : .active),
                            isLast: index == linkedTasks.count - 1
                        )
                        .padding(.top, 12)

                        TaskRow(task: task, showsDate: true)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            unlink(task)
                        } label: {
                            Label("فك الارتباط", systemImage: "link.badge.plus")
                        }
                    }
                }
            }
        } header: {
            HStack(spacing: AppSpacing.xs) {
                SectionHeader(
                    title: "الخط الزمني للمهام",
                    systemImage: "timeline.selection",
                    tint: AppColors.brightTeal,
                    count: linkedTasks.count
                )

                Spacer()

                Button("ربط مهام", systemImage: "plus.circle.fill") {
                    showsTaskPicker = true
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
            }
            .textCase(nil)
        }
    }

    private var historySection: some View {
        Section {
            ForEach(extended.history.prefix(10)) { event in
                HStack {
                    Image(systemName: "clock.fill")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    Text(event.title)
                        .font(.caption)
                    Spacer()
                    Text(event.date, format: .dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                .listRowBackground(AppColors.cardBackground)
            }
        } header: {
            SectionHeader(title: "سجل الهدف", systemImage: "clock.arrow.circlepath", tint: AppColors.secondaryText)
        }
    }

    // MARK: - Actions

    private func reloadExtended() {
        extended = GoalRoutinePersistence.extendedData(for: goal.id)
        weights = GoalIntelligenceStore.weights(for: goal.id)
    }

    private func adjustTarget(by delta: Double) {
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            guard var t = ext.target else { return }
            t.currentValue = min(max(t.currentValue + delta, 0), t.targetValue)
            ext.target = t
            if delta > 0 {
                ext.history.insert(GoalHistoryEvent(title: "تحديث التقدم: \(Int(t.currentValue))/\(Int(t.targetValue))"), at: 0)
            }
        }
        reloadExtended()
    }

    private func addMilestone() {
        let trimmed = newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        newMilestoneTitle = ""
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            ext.milestones.append(GoalMilestone(title: trimmed))
            ext.history.insert(GoalHistoryEvent(title: "إضافة معلم: \(trimmed)"), at: 0)
        }
        reloadExtended()
    }

    private func generateSmallSteps() {
        let steps = GoalSmartEngine.smallStepBreakdown(for: goal.title)
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            ext.milestones.append(contentsOf: steps)
            ext.history.insert(GoalHistoryEvent(title: "تقسيم الهدف إلى 4 خطوات صغيرة"), at: 0)
        }
        reloadExtended()
    }

    private func toggleMilestone(_ id: UUID) {
        _ = ActivityProgressEngine.toggleGoalMilestone(id, for: goal.id)
        reloadExtended()
    }

    private func deleteMilestone(_ id: UUID) {
        _ = ActivityProgressEngine.deleteGoalMilestone(id, for: goal.id)
        reloadExtended()
    }

    private func setStatus(_ newStatus: GoalStatus) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            _ = ActivityProgressEngine.setGoalStatus(goal, to: newStatus, in: context)
        }
        try? context.save()
        reloadExtended()
    }

    private func unlink(_ task: DailyTask) {
        _ = withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            GoalLinkService.removeLinks(forTaskID: task.id, from: links, in: context)
        }
        try? context.save()
    }

    // MARK: - Goal Recommendations (D4-B)

    private var goalRecommendationsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "توصيات الهدف", systemImage: "sparkles", tint: accentTint)
            ForEach(visibleGoalRecommendations) { rec in
                goalRecommendationCardView(rec)
            }
        }
    }

    private var goalRecommendationsSection: some View {
        Section {
            ForEach(visibleGoalRecommendations) { rec in
                goalRecommendationCardView(rec)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
            }
        } header: {
            SectionHeader(title: "توصيات الهدف", systemImage: "sparkles", tint: accentTint)
        }
    }

    private func goalRecommendationCardView(_ rec: UnifiedRecommendation) -> some View {
        let descriptor = RecommendationActionService.describeAction(
            for: rec,
            tasks: tasks,
            habits: habits,
            goals: [goal]
        )
        return UnifiedRecommendationCard(
            recommendation: rec,
            lifecycleState: RecommendationStateStore.lifecycleState(for: rec),
            actionTitle: descriptor.title,
            isCompact: true,
            onAccept: {
                withAnimation(.snappy) {
                    RecommendationStateStore.accept(rec)
                    recommendationVersion += 1
                }
            },
            onSnooze: { option in
                withAnimation(.snappy) {
                    RecommendationStateStore.snooze(rec, option: option)
                    recommendationVersion += 1
                }
            },
            onDismiss: {
                withAnimation(.snappy) {
                    RecommendationStateStore.dismiss(rec)
                    recommendationVersion += 1
                }
            },
            onExecute: descriptor.requiresConfirmation ? {
                pendingRecommendationConfirmation = GoalRecommendationConfirmation(
                    recommendation: rec,
                    descriptor: descriptor
                )
            } : nil
        )
    }

    private func commitGoalRecommendation(_ rec: UnifiedRecommendation) {
        let outcome = RecommendationActionService.execute(
            rec,
            tasks: tasks,
            habits: habits,
            goals: [goal],
            context: context
        )
        if case .executed = outcome {
            withAnimation(.snappy) {
                recommendationVersion += 1
                presentationStore.invalidateAll()
                reloadExtended()
            }
        }
    }
}

private struct GoalRecommendationConfirmation: Identifiable {
    var id: String { recommendation.id }
    let recommendation: UnifiedRecommendation
    let descriptor: RecommendationActionDescriptor
}

private struct GoalCourseTimerSheet: View {
    let goalTitle: String
    let unit: String
    let onComplete: (_ minutes: Int, _ incrementOne: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedMinutes = 25
    @State private var remainingSeconds = 25 * 60
    @State private var isRunning = false
    @State private var incrementOne = true

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var progress: Double {
        let total = max(selectedMinutes * 60, 1)
        return min(max(Double(total - remainingSeconds) / Double(total), 0), 1)
    }

    private var formattedTime: String {
        String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: AppSpacing.lg) {
                Spacer()
                Text(goalTitle)
                    .font(AppTypography.sectionTitle)
                    .multilineTextAlignment(.center)

                CountdownRing(
                    progress: progress,
                    tint: AppColors.brightTeal,
                    lineWidth: 12,
                    centerValue: formattedTime,
                    centerSubtitle: isRunning ? "جارٍ التعلم" : "جاهز"
                )
                .frame(width: 190, height: 190)

                HStack(spacing: 8) {
                    ForEach([15, 25, 45], id: \.self) { mins in
                        Button("\(mins) د") {
                            isRunning = false
                            selectedMinutes = mins
                            remainingSeconds = mins * 60
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(selectedMinutes == mins ? AppColors.brightTeal : AppColors.secondarySurface, in: Capsule())
                        .foregroundStyle(selectedMinutes == mins ? .white : .primary)
                        .buttonStyle(.plain)
                    }
                }

                Toggle("إضافة +1 \(unit.isEmpty ? "إنجاز" : unit) عند الحفظ", isOn: $incrementOne)
                    .tint(AppColors.emerald)
                    .appCard(padding: 12, cornerRadius: 16)

                HStack(spacing: AppSpacing.md) {
                    Button {
                        isRunning.toggle()
                    } label: {
                        Label(isRunning ? "إيقاف مؤقت" : "ابدأ", systemImage: isRunning ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        let elapsedMins = max((selectedMinutes * 60 - remainingSeconds) / 60, selectedMinutes)
                        onComplete(elapsedMins, incrementOne)
                        dismiss()
                    } label: {
                        Label("إتمام", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                Spacer()
            }
            .padding(AppSpacing.lg)
            .appScreenBackground()
            .appIslandInformationalHeader("مؤقت التعلم", onClose: { dismiss() })
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
            }
            #endif
            .onReceive(timer) { _ in
                guard isRunning else { return }
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 {
                        isRunning = false
                        onComplete(selectedMinutes, incrementOne)
                        dismiss()
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 500)
        #endif
    }
}
