import SwiftUI
import SwiftData

/// تفاصيل الهدف: حلقة تقدّم، هدف قابل للقياس، معالم، عادات ومهام مرتبطة، وسجل الهدف.
struct GoalDetailView: View {
    @Environment(\.modelContext) private var context

    let goal: Goal

    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query private var links: [GoalTaskLink]

    @State private var showsTaskPicker = false
    @State private var showsEditor = false
    @State private var newMilestoneTitle = ""
    @State private var extended: GoalExtendedData = GoalExtendedData()

    private var linkedTasks: [DailyTask] {
        GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: links)
            .sorted { $0.day < $1.day }
    }

    private var linkedHabits: [Habit] {
        habits.filter { extended.linkedHabitIDs.contains($0.id) }
    }

    private var combinedFraction: Double {
        GoalSmartEngine.combinedFraction(
            for: goal,
            tasks: tasks,
            links: links,
            habits: habits,
            extended: extended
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
                            if let target = extended.target { measurableCard(target) }
                            milestonesCard
                            if !linkedHabits.isEmpty { linkedHabitsCard }
                            tasksTimelineCard
                            if !extended.history.isEmpty { historyCard }
                        }
                        .appScreenContent(maxWidth: .infinity)
                    } else {
                        HStack(alignment: .top, spacing: AppSpacing.lg) {
                            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                heroHeader.appCard()
                                if let target = extended.target { measurableCard(target) }
                                milestonesCard
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)

                            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                if !linkedHabits.isEmpty { linkedHabitsCard }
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

                if let target = extended.target {
                    measurableTargetSection(target)
                }

                milestonesSection

                if !linkedHabits.isEmpty {
                    linkedHabitsSection
                }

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
        .onAppear(perform: reloadExtended)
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

                HStack(spacing: 6) {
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
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            guard let idx = ext.milestones.firstIndex(where: { $0.id == id }) else { return }
            ext.milestones[idx].isCompleted.toggle()
            ext.milestones[idx].completedAt = ext.milestones[idx].isCompleted ? .now : nil
            if ext.milestones[idx].isCompleted {
                ext.history.insert(GoalHistoryEvent(title: "إنجاز معلم: \(ext.milestones[idx].title)"), at: 0)
            }
        }
        reloadExtended()
    }

    private func deleteMilestone(_ id: UUID) {
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            ext.milestones.removeAll { $0.id == id }
        }
        reloadExtended()
    }

    private func setStatus(_ newStatus: GoalStatus) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            goal.status = newStatus
            goal.completedAt = newStatus == .completed ? .now : nil
        }
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            ext.history.insert(GoalHistoryEvent(title: "تغيير الحالة إلى «\(newStatus.title)»"), at: 0)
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
}
