import SwiftUI
import SwiftData

private enum GoalSheet: Identifiable {
    case add
    case edit(Goal)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let goal): goal.id.uuidString
        }
    }
}

private enum GoalHorizon: String, CaseIterable, Identifiable {
    case overdue = "متأخرة"
    case thisWeek = "هذا الأسبوع"
    case thisMonth = "هذا الشهر"
    case later = "لاحقاً"
    case undated = "بلا موعد محدد"

    var id: String { rawValue }

    var tint: Color {
        switch self {
        case .overdue: AppColors.crimson
        case .thisWeek: AppColors.luminousAmber
        case .thisMonth: AppColors.brightTeal
        case .later: AppColors.electricIndigo
        case .undated: AppColors.secondaryText
        }
    }

    var spineState: TimelineSpineNode.State {
        switch self {
        case .overdue: .overdue
        case .thisWeek: .active
        case .thisMonth, .later, .undated: .upcoming
        }
    }
}

private enum GoalsTabMode: String, CaseIterable, Identifiable {
    case goals = "الأهداف"
    case routines = "الروتين"

    var id: String { rawValue }
}

struct GoalsView: View {
    var showsCloseButton: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query private var links: [GoalTaskLink]

    @State private var tabMode: GoalsTabMode = .goals
    @State private var activeSheet: GoalSheet?
    @State private var goalToDelete: Goal?
    @State private var selectedGoalID: UUID?
    @State private var goalForTaskPicker: Goal?
    @State private var showsInspector = true
    @State private var showsRoutineEditor = false
    @State private var editingRoutine: Routine? = nil
    @State private var routineStoreRevision = UUID()

    private var activeGoals: [Goal] {
        goals
            .filter { $0.status == .active }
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

    private var pausedGoals: [Goal] { goals.filter(\.isPaused) }
    private var archivedGoals: [Goal] { goals.filter(\.isArchived) }
    private var completedGoals: [Goal] {
        goals
            .filter(\.isCompleted)
            .sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
    }
    private var overdueGoals: [Goal] { activeGoals.filter { $0.isTargetOverdue() } }
    private var onTrackGoals: [Goal] {
        activeGoals.filter { !$0.isTargetOverdue() && $0.progress(tasks: tasks, links: links).fraction >= 0.5 }
    }

    private var selectedGoal: Goal? {
        goals.first { $0.id == selectedGoalID } ?? activeGoals.first ?? completedGoals.first
    }

    private func goals(in horizon: GoalHorizon) -> [Goal] {
        activeGoals.filter { goal in
            guard let days = goal.daysUntilTarget() else { return horizon == .undated }
            if days < 0 { return horizon == .overdue }
            if days <= 7 { return horizon == .thisWeek }
            if days <= 30 { return horizon == .thisMonth }
            return horizon == .later
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("الوضع", selection: $tabMode) {
                ForEach(GoalsTabMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.xs)
            .frame(maxWidth: 420)

            if tabMode == .routines {
                RoutinesWorkspaceView(
                    habits: habits,
                    revision: $routineStoreRevision,
                    onCreate: {
                        editingRoutine = nil
                        showsRoutineEditor = true
                    },
                    onEdit: { routine in
                        editingRoutine = routine
                        showsRoutineEditor = true
                    }
                )
            } else if goals.isEmpty {
                EmptyStateView(
                    title: "لا توجد أهداف بعد",
                    systemImage: "target",
                    description: "حدّد هدفاً طويل المدى، ثم اربط به المهام أو العادات لتتابعه على الخط الزمني.",
                    actionTitle: "هدف جديد",
                    action: { activeSheet = .add }
                )
            } else {
                #if os(macOS)
                GeometryReader { geo in
                    macOSWorkspace(sizeClass: MacWorkspaceSizeClass(width: geo.size.width))
                }
                #else
                iPhoneVerticalTimeline
                #endif
            }
        }
        .appScreenBackground()
        .appNativeNavigation(tabMode == .goals ? "الأهداف" : "الروتين", displayMode: .inline)
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button("تم") { dismiss() }
                }
            }

            #if os(macOS)
            if tabMode == .goals && !goals.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withAnimation(.snappy) { showsInspector.toggle() }
                    } label: {
                        Label("التفاصيل", systemImage: "sidebar.right")
                    }
                }
            }
            #endif

            #if os(macOS)
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if tabMode == .goals {
                        activeSheet = .add
                    } else {
                        editingRoutine = nil
                        showsRoutineEditor = true
                    }
                } label: {
                    Label(tabMode == .goals ? "هدف جديد" : "روتين جديد", systemImage: "plus")
                }
            }
            #endif
        }
        .sheet(isPresented: $showsRoutineEditor, onDismiss: { routineStoreRevision = UUID() }) {
            RoutineEditorView(routine: editingRoutine, habits: habits) {
                routineStoreRevision = UUID()
            }
            .appSheetPresentation()
        }
        .sheet(item: $activeSheet) { sheet in
            Group {
                switch sheet {
                case .add: GoalEditorView()
                case .edit(let goal): GoalEditorView(goal: goal)
                }
            }
            .appSheetPresentation()
        }
        .sheet(item: $goalForTaskPicker) { goal in
            GoalTaskPickerView(goal: goal)
                .appSheetPresentation()
        }
        .onAppear(perform: pruneOrphans)
        .confirmationDialog(
            "حذف الهدف؟",
            isPresented: Binding(
                get: { goalToDelete != nil },
                set: { if !$0 { goalToDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: goalToDelete
        ) { goal in
            Button("حذف", role: .destructive) {
                delete(goal)
                goalToDelete = nil
            }
        } message: { _ in
            Text("ستبقى المهام المرتبطة كما هي، وسيُفك ارتباطها بالهدف فقط.")
        }
    }

    // MARK: - iPhone Vertical Horizon Timeline

    private var iPhoneVerticalTimeline: some View {
        List {
            Section {
                iPhoneOverviewStrip
                    .listRowInsets(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
                    .listRowBackground(AppColors.cardBackground)
            }

            ForEach(GoalHorizon.allCases) { horizon in
                let bucket = goals(in: horizon)
                if !bucket.isEmpty {
                    Section {
                        ForEach(Array(bucket.enumerated()), id: \.element.id) { index, goal in
                            HStack(alignment: .top, spacing: AppSpacing.sm) {
                                TimelineSpineNode(
                                    state: horizon.spineState,
                                    isLast: index == bucket.count - 1
                                )
                                .padding(.top, 16)

                                goalNavigationRow(goal)
                            }
                        }
                    } header: {
                        SectionHeader(
                            title: horizon.rawValue,
                            systemImage: horizon == .overdue ? "exclamationmark.triangle.fill" : "calendar",
                            tint: horizon.tint,
                            count: bucket.count
                        )
                    }
                }
            }

            if !pausedGoals.isEmpty {
                Section {
                    ForEach(pausedGoals) { goal in
                        goalNavigationRow(goal)
                    }
                } header: {
                    SectionHeader(title: "متوقفة مؤقتاً", systemImage: "pause.circle.fill", tint: AppColors.luminousAmber, count: pausedGoals.count)
                }
            }

            if !completedGoals.isEmpty {
                Section {
                    ForEach(Array(completedGoals.enumerated()), id: \.element.id) { index, goal in
                        HStack(alignment: .top, spacing: AppSpacing.sm) {
                            TimelineSpineNode(
                                state: .completed,
                                isLast: index == completedGoals.count - 1
                            )
                            .padding(.top, 16)

                            goalNavigationRow(goal)
                        }
                    }
                } header: {
                    SectionHeader(
                        title: "مكتملة",
                        systemImage: "checkmark.seal.fill",
                        tint: AppColors.emerald,
                        count: completedGoals.count
                    )
                }
            }

            if !archivedGoals.isEmpty {
                Section {
                    ForEach(archivedGoals) { goal in
                        goalNavigationRow(goal)
                    }
                } header: {
                    SectionHeader(title: "مؤرشفة", systemImage: "archivebox.fill", tint: AppColors.secondaryText, count: archivedGoals.count)
                }
            }

            let recs = GoalSmartEngine.recommendedGoals(from: habits, existingGoals: goals)
            if !recs.isEmpty {
                Section {
                    ForEach(recs) { rec in
                        HStack(spacing: AppSpacing.sm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rec.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(rec.details)
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            Spacer()
                            Button("إضافة") {
                                adoptRecommendation(rec)
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.borderedProminent)
                            .controlSize(.mini)
                        }
                        .listRowBackground(AppColors.cardBackground)
                    }
                } header: {
                    SectionHeader(title: "اقتراحات ذكية من عاداتك", systemImage: "sparkles", tint: AppColors.accent)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        #else
        .listStyle(.inset)
        #endif
        .scrollContentBackground(.hidden)
    }

    private var iPhoneOverviewStrip: some View {
        HStack(spacing: AppSpacing.md) {
            overviewMetric(title: "نشطة", value: "\(activeGoals.count)", tint: AppColors.electricIndigo)
            Divider().frame(height: 24)
            overviewMetric(title: "متأخرة", value: "\(overdueGoals.count)", tint: overdueGoals.isEmpty ? AppColors.secondaryText : AppColors.crimson)
            Divider().frame(height: 24)
            overviewMetric(title: "مكتملة", value: "\(completedGoals.count)", tint: AppColors.emerald)
        }
    }

    private func overviewMetric(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(AppTypography.metric)
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - macOS Adaptive Visual Timeline + Live Inspector

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 345 : 300
        let showSideInspector = showsInspector && sizeClass != .compact && selectedGoal != nil

        return HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    macOSOverviewStrip

                    if !activeGoals.isEmpty {
                        macOSVisualTimeline
                    }

                    macOSGroupedGoalsList
                }
                .padding(AppSpacing.lg)
            }
            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)

            if showSideInspector, let goal = selectedGoal {
                Divider()
                GoalInspectorPane(
                    goal: goal,
                    tasks: tasks,
                    links: links,
                    onEdit: { activeSheet = .edit(goal) },
                    onLinkTasks: { goalForTaskPicker = goal },
                    onToggleComplete: { setCompletion(!goal.isCompleted, for: goal) },
                    onDelete: { goalToDelete = goal }
                )
                .frame(width: inspectorWidth)
                .frame(maxHeight: .infinity)
                .background(AppColors.secondarySurface)
            }
        }
    }

    private var macOSOverviewStrip: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: AppSpacing.md)], spacing: AppSpacing.md) {
            overviewTile(title: "أهداف نشطة", value: "\(activeGoals.count)", tint: AppColors.electricIndigo, icon: "target")
            overviewTile(title: "متأخرة", value: "\(overdueGoals.count)", tint: overdueGoals.isEmpty ? AppColors.secondaryText : AppColors.crimson, icon: "exclamationmark.triangle.fill")
            overviewTile(title: "تتقدم جيداً", value: "\(onTrackGoals.count)", tint: AppColors.brightTeal, icon: "chart.line.uptrend.xyaxis")
            overviewTile(title: "مكتملة", value: "\(completedGoals.count)", tint: AppColors.emerald, icon: "checkmark.seal.fill")
        }
    }

    private func overviewTile(title: String, value: String, tint: Color, icon: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            IconTile(systemImage: icon, tint: tint, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(AppTypography.metric)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .appCard(padding: 12)
    }

    private var macOSVisualTimeline: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                SectionHeader(
                    title: "الخط الزمني للأهداف",
                    systemImage: "calendar.day.timeline.leading",
                    tint: AppColors.emberCoral
                )
                Spacer()
                DeadlinePill(text: "خط اليوم", systemImage: "line.diagonal", tone: .overdue)
            }

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack {
                    Text("متأخر")
                        .foregroundStyle(AppColors.crimson)
                    Spacer()
                    Text("اليوم")
                        .fontWeight(.bold)
                        .foregroundStyle(AppColors.emberCoral)
                    Spacer()
                    Text("هذا الأسبوع")
                    Spacer()
                    Text("هذا الشهر")
                    Spacer()
                    Text("+30 يوم")
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)

                GeometryReader { geo in
                    let totalWidth = max(geo.size.width, 260)
                    let todayX = totalWidth * 0.22

                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(AppColors.emberCoral.opacity(0.85))
                            .frame(width: 2)
                            .offset(x: todayX)

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(activeGoals) { goal in
                                timelineBar(goal: goal, totalWidth: totalWidth)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .frame(height: CGFloat(activeGoals.count) * 44 + 8)
            }
            .appCard(padding: 14)
        }
    }

    private func timelineBar(goal: Goal, totalWidth: CGFloat) -> some View {
        let prog = goal.progress(tasks: tasks, links: links)
        let days = goal.daysUntilTarget()
        let isSelected = selectedGoal?.id == goal.id
        let barColor: Color = {
            if goal.isTargetOverdue() { return AppColors.crimson }
            if let days, days <= 7 { return AppColors.luminousAmber }
            return AppColors.brightTeal
        }()

        let spanRatio: Double = {
            guard let days else { return 0.50 }
            if days < 0 { return 0.22 }
            if days <= 7 { return 0.32 + Double(days) * 0.025 }
            if days <= 30 { return 0.50 + Double(days - 7) * 0.012 }
            return min(0.78 + Double(days - 30) * 0.004, 0.98)
        }()

        let barWidth = min(max(totalWidth * spanRatio, min(150, totalWidth)), totalWidth)

        return Button {
            withAnimation(.snappy) { selectedGoalID = goal.id }
        } label: {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(barColor.opacity(0.16))

                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(barColor.opacity(0.32))
                    .frame(width: barWidth * max(prog.fraction, 0.04))

                HStack(spacing: 8) {
                    Image(systemName: "target")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(barColor)

                    Text(goal.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if let days {
                        Text(days < 0 ? "-\(abs(days))ي" : "\(days)ي")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(barColor)
                    }

                    if prog.total > 0 {
                        Text("\(prog.done)/\(prog.total)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
                .padding(.horizontal, 10)
            }
            .frame(width: barWidth, height: 36, alignment: .leading)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? barColor : barColor.opacity(0.35), lineWidth: isSelected ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
        .contextMenu { goalContextMenu(goal) }
    }

    private var macOSGroupedGoalsList: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(GoalHorizon.allCases) { horizon in
                let bucket = goals(in: horizon)
                if !bucket.isEmpty {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        SectionHeader(title: horizon.rawValue, tint: horizon.tint, count: bucket.count)

                        VStack(spacing: 0) {
                            ForEach(Array(bucket.enumerated()), id: \.element.id) { index, goal in
                                Button { selectedGoalID = goal.id } label: {
                                    GoalRow(
                                        goal: goal,
                                        progress: goal.progress(tasks: tasks, links: links),
                                        isSelected: selectedGoal?.id == goal.id
                                    )
                                    .padding(.horizontal, AppSpacing.sm)
                                }
                                .buttonStyle(.plain)
                                .contextMenu { goalContextMenu(goal) }

                                if index < bucket.count - 1 {
                                    Divider().padding(.leading, 64)
                                }
                            }
                        }
                        .appGroupedContainer()
                    }
                }
            }

            if !completedGoals.isEmpty {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    SectionHeader(title: "مكتملة", systemImage: "checkmark.seal.fill", tint: AppColors.emerald, count: completedGoals.count)
                    VStack(spacing: 0) {
                        ForEach(Array(completedGoals.enumerated()), id: \.element.id) { index, goal in
                            Button { selectedGoalID = goal.id } label: {
                                GoalRow(
                                    goal: goal,
                                    progress: goal.progress(tasks: tasks, links: links),
                                    isSelected: selectedGoal?.id == goal.id
                                )
                                .padding(.horizontal, AppSpacing.sm)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { goalContextMenu(goal) }

                            if index < completedGoals.count - 1 {
                                Divider().padding(.leading, 64)
                            }
                        }
                    }
                    .appGroupedContainer()
                }
            }
        }
    }
    #endif

    // MARK: - Helpers

    private func goalNavigationRow(_ goal: Goal) -> some View {
        NavigationLink {
            GoalDetailView(goal: goal)
        } label: {
            GoalRow(goal: goal, progress: goal.progress(tasks: tasks, links: links))
        }
        .contextMenu {
            goalContextMenu(goal)
        } preview: {
            goalPreviewCard(goal)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { goalToDelete = goal } label: {
                Label("حذف", systemImage: "trash")
            }
            Button { activeSheet = .edit(goal) } label: {
                Label("تعديل", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }

    private func goalPreviewCard(_ goal: Goal) -> some View {
        let prog = goal.progress(tasks: tasks, links: links)
        let tint: Color = goal.isCompleted ? AppColors.emerald : (goal.isTargetOverdue() ? AppColors.crimson : AppColors.goalPlum)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                CountdownRing(
                    progress: goal.isCompleted ? 1 : prog.fraction,
                    tint: tint,
                    lineWidth: 5,
                    centerValue: goal.isCompleted ? "✓" : "\(Int((prog.fraction * 100).rounded()))٪"
                )
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title)
                        .font(AppTypography.rowTitle)
                        .lineLimit(2)
                    if let targetDate = goal.targetDate {
                        Text(targetDate, format: .dateTime.day().month(.wide).locale(AppLocale.arabic))
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }
            if prog.total > 0 {
                ProgressBar(fraction: prog.fraction, tint: tint, height: 6)
            }
        }
        .padding(AppSpacing.md)
        .frame(width: 280, alignment: .leading)
        .background(AppColors.cardBackground)
    }

    @ViewBuilder
    private func goalContextMenu(_ goal: Goal) -> some View {
        Button("تعديل", systemImage: "pencil") { activeSheet = .edit(goal) }
        Divider()
        ForEach(GoalStatus.allCases) { st in
            Button(st.title, systemImage: goal.status == st ? "checkmark" : "circle") {
                setStatus(st, for: goal)
            }
        }
        Divider()
        Button("حذف", systemImage: "trash", role: .destructive) { goalToDelete = goal }
    }

    private func setStatus(_ newStatus: GoalStatus, for goal: Goal) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            goal.status = newStatus
            goal.completedAt = newStatus == .completed ? .now : nil
        }
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            ext.history.insert(GoalHistoryEvent(title: "تغيير الحالة إلى «\(newStatus.title)»"), at: 0)
        }
        try? context.save()
    }

    private func setCompletion(_ completed: Bool, for goal: Goal) {
        setStatus(completed ? .completed : .active, for: goal)
    }

    private func adoptRecommendation(_ rec: GoalRecommendation) {
        let created = Goal(title: rec.title, details: rec.details)
        context.insert(created)
        GoalRoutinePersistence.updateExtendedData(for: created.id) { ext in
            ext.target = rec.suggestedTarget
            if let habitID = rec.linkedHabitID {
                ext.linkedHabitIDs = [habitID]
            }
            ext.history.insert(GoalHistoryEvent(title: "إنشاء من التوصيات الذكية"), at: 0)
        }
        try? context.save()
    }

    private func delete(_ goal: Goal) {
        GoalLinkService.removeLinks(forGoalID: goal.id, from: links, in: context)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            context.delete(goal)
        }
        try? context.save()
    }

    private func pruneOrphans() {
        let removed = GoalLinkService.pruneOrphans(
            goals: goals,
            tasks: tasks,
            links: links,
            in: context
        )
        guard removed > 0 else { return }
        try? context.save()
    }
}

#if os(macOS)
private struct GoalInspectorPane: View {
    @Environment(\.modelContext) private var context
    let goal: Goal
    let tasks: [DailyTask]
    let links: [GoalTaskLink]
    let onEdit: () -> Void
    let onLinkTasks: () -> Void
    let onToggleComplete: () -> Void
    let onDelete: () -> Void

    @State private var extended: GoalExtendedData = GoalExtendedData()
    @State private var newMilestoneTitle = ""

    private var progress: GoalProgress {
        goal.progress(tasks: tasks, links: links)
    }

    private var linkedTasks: [DailyTask] {
        GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: links).sorted { $0.day < $1.day }
    }

    private var tint: Color {
        goal.isCompleted
            ? AppColors.emerald
            : (goal.isTargetOverdue() ? AppColors.crimson : AppColors.goalPlum)
    }

    var body: some View {
        let days = goal.daysUntilTarget()

        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack {
                    Text("تفاصيل الهدف")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                    Spacer()
                    Button("تعديل", action: onEdit)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }

                Text(goal.title)
                    .font(AppTypography.sectionTitle)

                HStack(spacing: AppSpacing.md) {
                    CountdownRing(
                        progress: goal.isCompleted ? 1 : progress.fraction,
                        tint: tint,
                        lineWidth: 7,
                        centerValue: goal.isCompleted ? "✓" : "\(Int((progress.fraction * 100).rounded()))٪",
                        centerSubtitle: days.map { goal.isTargetOverdue() ? "تأخير \(abs($0))ي" : "متبقي \($0)ي" }
                    )
                    .frame(width: 72, height: 72)

                    VStack(alignment: .leading, spacing: 4) {
                        if let targetDate = goal.targetDate {
                            Text(targetDate, format: .dateTime.day().month(.wide).year().locale(AppLocale.arabic))
                                .font(.caption.weight(.semibold))
                        } else {
                            Text("بدون موعد نهائي")
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                        }

                        Text(progress.total == 0 ? "لا مهام مرتبطة" : "\(progress.done) من \(progress.total) مهام")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)

                        ProgressBar(fraction: progress.fraction, tint: tint, height: 5)
                    }
                }
                .appCard(padding: 12)

                if let target = extended.target {
                    let unitLabel = target.unit.isEmpty ? "" : " \(target.unit)"
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(Int(target.currentValue)) / \(Int(target.targetValue))\(unitLabel)")
                                .font(.caption.weight(.bold).monospacedDigit())
                            Spacer()
                            HStack(spacing: 6) {
                                Button { adjustTarget(by: -1) } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(AppColors.secondaryText)
                                }
                                .buttonStyle(.plain)
                                Button { adjustTarget(by: 1) } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(tint)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        ProgressBar(fraction: target.fraction, tint: tint, height: 5)
                    }
                    .appCard(padding: 12)
                }

                if !goal.details.isEmpty {
                    Text(goal.details)
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }

                // Inline Milestones
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("المعالم (\(extended.milestones.filter(\.isCompleted).count)/\(extended.milestones.count))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)

                    HStack(spacing: 6) {
                        TextField("معلم جديد…", text: $newMilestoneTitle)
                            .textFieldStyle(.plain)
                            .font(.caption)
                            .onSubmit(addMilestone)
                        if !newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("إضافة", action: addMilestone)
                                .font(.caption2.weight(.semibold))
                                .buttonStyle(.borderedProminent)
                                .controlSize(.mini)
                        }
                    }
                    .padding(8)
                    .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    ForEach(extended.milestones.prefix(5)) { milestone in
                        Button {
                            toggleMilestone(milestone.id)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: milestone.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .font(.caption)
                                    .foregroundStyle(milestone.isCompleted ? AppColors.emerald : AppColors.secondaryText)
                                Text(milestone.title)
                                    .font(.caption)
                                    .strikethrough(milestone.isCompleted)
                                    .foregroundStyle(milestone.isCompleted ? AppColors.secondaryText : .primary)
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .appCard(padding: 12)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    HStack {
                        Text("المهام المرتبطة")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                        Button("ربط مهام", action: onLinkTasks)
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.borderless)
                    }

                    if linkedTasks.isEmpty {
                        Text("لا توجد مهام مرتبطة بعد.")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                            .padding(AppSpacing.sm)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(linkedTasks.prefix(5).enumerated()), id: \.element.id) { index, task in
                                HStack(spacing: 6) {
                                    CompletionButton(isDone: task.isDone, tint: tint) {
                                        withAnimation(.snappy) { task.toggle() }
                                        try? context.save()
                                    }
                                    .scaleEffect(0.82)
                                    .frame(width: 28, height: 28)

                                    Text(task.title)
                                        .font(.caption)
                                        .strikethrough(task.isDone, color: AppColors.secondaryText)
                                        .foregroundStyle(task.isDone ? AppColors.secondaryText : .primary)
                                        .lineLimit(1)

                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)

                                if index < min(linkedTasks.count, 5) - 1 {
                                    Divider()
                                }
                            }
                        }
                        .appGroupedContainer()
                    }
                }

                NavigationLink {
                    GoalDetailView(goal: goal)
                } label: {
                    Label("فتح صفحة الهدف الكاملة", systemImage: "arrow.up.left.square")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())

                HStack(spacing: AppSpacing.sm) {
                    Button(goal.isCompleted ? "إعادة فتح" : "إكمال الهدف", action: onToggleComplete)
                        .buttonStyle(SecondaryButtonStyle())

                    Button("حذف", role: .destructive, action: onDelete)
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(AppSpacing.md)
        }
        .onAppear(perform: reload)
        .onChange(of: goal.id) { _, _ in reload() }
    }

    private func reload() {
        extended = GoalRoutinePersistence.extendedData(for: goal.id)
    }

    private func adjustTarget(by delta: Double) {
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            guard var t = ext.target else { return }
            t.currentValue = min(max(t.currentValue + delta, 0), t.targetValue)
            ext.target = t
        }
        reload()
    }

    private func addMilestone() {
        let trimmed = newMilestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        newMilestoneTitle = ""
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            ext.milestones.append(GoalMilestone(title: trimmed))
        }
        reload()
    }

    private func toggleMilestone(_ id: UUID) {
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            guard let idx = ext.milestones.firstIndex(where: { $0.id == id }) else { return }
            ext.milestones[idx].isCompleted.toggle()
            ext.milestones[idx].completedAt = ext.milestones[idx].isCompleted ? .now : nil
        }
        reload()
    }
}
#endif

// MARK: - Routines Workspace & Editor

private struct RoutinesWorkspaceView: View {
    @Environment(\.modelContext) private var context
    let habits: [Habit]
    @Binding var revision: UUID
    let onCreate: () -> Void
    let onEdit: (Routine) -> Void

    private var todayKey: DayKey { DayKey.today(calendar: .gregorian()) }

    private var storeState: GoalRoutineStoreState {
        _ = revision
        return GoalRoutinePersistence.load()
    }

    private var activeRoutines: [Routine] {
        storeState.routines.filter { !$0.isTemplate }
    }

    private var userTemplates: [Routine] {
        storeState.routines.filter(\.isTemplate)
    }

    var body: some View {
        #if os(macOS)
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if activeRoutines.isEmpty {
                    emptyRoutinesCard
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: AppSpacing.md, alignment: .top)], spacing: AppSpacing.md) {
                        ForEach(activeRoutines) { routine in
                            routineCard(routine)
                                .appCard(padding: 14)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SectionHeader(title: "قوالب روتين جاهزة", systemImage: "wand.and.stars", tint: AppColors.electricIndigo)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
                        ForEach(RoutineEngine.builtInTemplates + userTemplates) { tpl in
                            templateRow(tpl)
                                .appCard(padding: 12)
                        }
                    }
                }
            }
            .appScreenContent(maxWidth: .infinity)
        }
        #else
        List {
            if activeRoutines.isEmpty {
                Section {
                    emptyRoutinesCard
                        .listRowBackground(AppColors.cardBackground)
                }
            } else {
                ForEach(RoutineKind.allCases) { kind in
                    let bucket = activeRoutines.filter { $0.kind == kind }
                    if !bucket.isEmpty {
                        Section {
                            ForEach(bucket) { routine in
                                routineCard(routine)
                                    .listRowBackground(AppColors.cardBackground)
                            }
                        } header: {
                            SectionHeader(title: "روتين \(kind.title)", systemImage: kind.systemImage, tint: AppColors.brightTeal, count: bucket.count)
                        }
                    }
                }
            }

            Section {
                ForEach(RoutineEngine.builtInTemplates + userTemplates) { tpl in
                    templateRow(tpl)
                        .listRowBackground(AppColors.cardBackground)
                }
            } header: {
                SectionHeader(title: "قوالب روتين جاهزة", systemImage: "wand.and.stars", tint: AppColors.electricIndigo)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        #endif
    }

    private var emptyRoutinesCard: some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: "sunrise.fill")
                .font(.title2)
                .foregroundStyle(AppColors.luminousAmber)
            Text("لا يوجد روتين مخصص بعد")
                .font(.subheadline.weight(.semibold))
            Text("أنشئ روتيناً صباحياً أو مسائياً أو اختر من القوالب الجاهزة.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
                .multilineTextAlignment(.center)
            Button("إنشاء روتين", action: onCreate)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppSpacing.md)
    }

    private func templateRow(_ tpl: Routine) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: tpl.kind.systemImage)
                .foregroundStyle(AppColors.accent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(tpl.title)
                    .font(.subheadline.weight(.medium))
                Text("\(tpl.steps.count) خطوات · \(tpl.totalDurationMinutes) دقيقة")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            Spacer()
            Button("استخدام") {
                adoptTemplate(tpl)
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
    }

    private func routineCard(_ routine: Routine) -> some View {
        let logKey = GoalRoutinePersistence.logKey(routineID: routine.id, day: todayKey)
        let log = storeState.routineLogs[logKey] ?? RoutineDayLog()
        let fraction = log.fraction(for: routine)
        let isScheduledToday = routine.isScheduled(on: todayKey)

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(routine.title)
                        .font(.subheadline.weight(.bold))
                    Text("\(routine.totalDurationMinutes) دقيقة · \(isScheduledToday ? "مجدول اليوم" : "يوم راحة")")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer()
                Text("\(Int((fraction * 100).rounded()))٪")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(log.isComplete(for: routine) ? AppColors.emerald : AppColors.accent)
            }

            ProgressBar(fraction: fraction, tint: log.isComplete(for: routine) ? AppColors.emerald : AppColors.accent, height: 5)

            ForEach(routine.steps) { step in
                let isDone = log.completedStepIDs.contains(step.id)
                let isSkipped = log.skippedStepIDs.contains(step.id)

                HStack(spacing: AppSpacing.sm) {
                    Button {
                        _ = RoutineEngine.toggleStep(step.id, in: routine, on: todayKey)
                        if !isDone, let habitID = step.linkedHabitID,
                           let linkedHabit = habits.first(where: { $0.id == habitID }),
                           !linkedHabit.isCompleted(on: todayKey) {
                            linkedHabit.toggle(on: todayKey, in: context)
                            try? context.save()
                        }
                        revision = UUID()
                    } label: {
                        Image(systemName: isDone ? "checkmark.circle.fill" : (isSkipped ? "forward.circle.fill" : "circle"))
                            .foregroundStyle(isDone ? AppColors.emerald : (isSkipped ? AppColors.luminousAmber : AppColors.secondaryText))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(step.title)
                            .font(.caption.weight(.medium))
                            .strikethrough(isDone || isSkipped)
                            .foregroundStyle((isDone || isSkipped) ? AppColors.secondaryText : Color.primary)
                        Text("\(step.durationMinutes) د")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Spacer()

                    if !isDone {
                        Button(isSkipped ? "تراجع" : "تخطي") {
                            _ = RoutineEngine.skipStep(step.id, in: routine, on: todayKey)
                            revision = UUID()
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                        .buttonStyle(.borderless)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("تعديل", systemImage: "pencil") { onEdit(routine) }
            Button("حفظ كقالب", systemImage: "square.on.square") {
                RoutineEngine.saveAsTemplate(routine)
                revision = UUID()
            }
            Button("حذف", systemImage: "trash", role: .destructive) {
                deleteRoutine(routine)
            }
        }
    }

    private func adoptTemplate(_ tpl: Routine) {
        var state = GoalRoutinePersistence.load()
        var copy = tpl
        copy.id = UUID()
        copy.isTemplate = false
        copy.createdAt = .now
        state.routines.append(copy)
        GoalRoutinePersistence.save(state)
        revision = UUID()
    }

    private func deleteRoutine(_ routine: Routine) {
        var state = GoalRoutinePersistence.load()
        state.routines.removeAll { $0.id == routine.id }
        GoalRoutinePersistence.save(state)
        revision = UUID()
    }
}

private struct RoutineEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let routine: Routine?
    let habits: [Habit]
    let onSave: () -> Void

    @State private var title: String
    @State private var kind: RoutineKind
    @State private var weekdays: Set<Int>
    @State private var steps: [RoutineStep]
    @State private var newStepTitle = ""
    @State private var newStepDuration = 5
    @State private var newStepHabitID: UUID? = nil

    init(routine: Routine?, habits: [Habit], onSave: @escaping () -> Void) {
        self.routine = routine
        self.habits = habits
        self.onSave = onSave
        _title = State(initialValue: routine?.title ?? "")
        _kind = State(initialValue: routine?.kind ?? .morning)
        _weekdays = State(initialValue: Set(routine?.weekdays ?? Array(1...7)))
        _steps = State(initialValue: routine?.steps ?? [])
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !steps.isEmpty && !weekdays.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("الروتين") {
                    TextField("مثال: روتين الصباح", text: $title)
                    Picker("النوع", selection: $kind) {
                        ForEach(RoutineKind.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("الخطوات (\(steps.count))") {
                    ForEach(steps) { step in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.title)
                                    .font(.subheadline)
                                Text("\(step.durationMinutes) دقيقة")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            Spacer()
                            if let hid = step.linkedHabitID, let h = habits.first(where: { $0.id == hid }) {
                                Label(h.name, systemImage: h.icon)
                                    .font(.caption2)
                                    .foregroundStyle(h.color)
                            }
                        }
                    }
                    .onMove { from, to in
                        steps.move(fromOffsets: from, toOffset: to)
                    }
                    .onDelete { offsets in
                        steps.remove(atOffsets: offsets)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        TextField("عنوان الخطوة الجديدة", text: $newStepTitle)
                        Stepper("المدة: \(newStepDuration) دقيقة", value: $newStepDuration, in: 1...120)
                        if !habits.isEmpty {
                            Picker("ربط بعادة (Habit Stacking)", selection: $newStepHabitID) {
                                Text("بدون ربط").tag(UUID?.none)
                                ForEach(habits) { habit in
                                    Text(habit.name).tag(UUID?.some(habit.id))
                                }
                            }
                        }
                        Button("إضافة الخطوة") {
                            let clean = newStepTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            steps.append(RoutineStep(title: clean, durationMinutes: newStepDuration, linkedHabitID: newStepHabitID))
                            newStepTitle = ""
                            newStepDuration = 5
                            newStepHabitID = nil
                        }
                        .disabled(newStepTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("التكرار الأسبوعي") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
                        ForEach(Weekday.ordered(), id: \.self) { day in
                            let selected = weekdays.contains(day)
                            Button {
                                if selected { weekdays.remove(day) } else { weekdays.insert(day) }
                            } label: {
                                Text(Weekday.shortName(day))
                                    .font(.caption)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity)
                                    .background(selected ? AppColors.accent : AppColors.secondarySurface, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(routine == nil ? "روتين جديد" : "تعديل الروتين")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        saveRoutine()
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(!canSave)
                }
            }
        }
    }

    private func saveRoutine() {
        var state = GoalRoutinePersistence.load()
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = routine, let idx = state.routines.firstIndex(where: { $0.id == existing.id }) {
            state.routines[idx].title = cleanTitle
            state.routines[idx].kind = kind
            state.routines[idx].weekdays = weekdays.sorted()
            state.routines[idx].steps = steps
        } else {
            state.routines.append(Routine(title: cleanTitle, kind: kind, weekdays: weekdays.sorted(), steps: steps))
        }
        GoalRoutinePersistence.save(state)
    }
}
