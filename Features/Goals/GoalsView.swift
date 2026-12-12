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

private enum GoalStatsFilter: Equatable {
    case all
    case active
    case overdue
    case completed
}

struct GoalsView: View {
    var showsCloseButton: Bool = false

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query private var links: [GoalTaskLink]

    @State private var statsFilter: GoalStatsFilter = .all
    @State private var activeSheet: GoalSheet? = nil
    @State private var goalToDelete: Goal?
    @State private var selectedGoalID: UUID?
    @State private var deepLinkedGoal: Goal?
    @State private var goalForTaskPicker: Goal?
    @AppStorage(AppSettingsKeys.macGoalsInspectorVisible) private var showsInspector = true
    @State private var goalStoreRevision = UUID()
    #if os(macOS)
    @AppStorage(AppSettingsKeys.macGoalsViewMode) private var macViewModeRaw = MacGoalsDisplayMode.timeline.rawValue
    @State private var searchText = ""
    @State private var tableSelection: Set<UUID> = []
    @State private var tableSortOrder: [KeyPathComparator<GoalTableRowModel>] = [
        .init(\.deadlineSortKey, order: .forward)
    ]
    @State private var visibleTableColumns: Set<GoalsTableColumn> = TableColumnPreferencesStore.load(
        forKey: AppSettingsKeys.macGoalsTableColumns,
        defaultColumns: GoalsTableColumn.defaultVisible
    )
    @State private var tableStatusFilter: GoalTableStatusFilter = .all
    @State private var tableOnlyOverdue = false
    @State private var pendingBulkStatus: GoalStatus?
    #endif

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
            #if os(iOS)
            iPhoneGoalsHeaderBar
            #endif

            if goals.isEmpty {
                EmptyStateView(
                    title: "لا توجد أهداف بعد",
                    systemImage: "target",
                    description: "حدّد هدفاً طويل المدى، ثم اربط به المهام لتتابعه على الخط الزمني.",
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
        #if os(macOS)
        .appNativeNavigation("الأهداف", displayMode: .inline)
        #else
        .toolbar(showsCloseButton ? .visible : .hidden, for: .navigationBar)
        #endif
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button("تم") { dismiss() }
                }
            }

            #if os(macOS)
            if !goals.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Picker("وضع العرض", selection: $macViewModeRaw) {
                        ForEach(MacGoalsDisplayMode.allCases) { mode in
                            Label(mode.title, systemImage: mode.systemImage)
                                .tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("التبديل بين الخط الزمني والجدول")
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withAnimation(.snappy) { showsInspector.toggle() }
                    } label: {
                        Label("التفاصيل", systemImage: "sidebar.right")
                    }
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    activeSheet = .add
                } label: {
                    Label("هدف جديد", systemImage: "plus")
                }
            }
            #endif
        }
        #if os(macOS)
        .searchable(text: $searchText, prompt: "ابحث في الأهداف")
        .onChange(of: tableSelection) { _, newSelection in
            if newSelection.count == 1, let firstID = newSelection.first {
                selectedGoalID = firstID
            }
        }
        .onChange(of: visibleTableColumns) { _, newColumns in
            TableColumnPreferencesStore.save(newColumns, forKey: AppSettingsKeys.macGoalsTableColumns)
        }
        .confirmationDialog(
            pendingBulkStatus.map { "تغيير حالة \(tableSelection.count) أهداف إلى «\($0.title)»؟" } ?? "",
            isPresented: Binding(
                get: { pendingBulkStatus != nil },
                set: { if !$0 { pendingBulkStatus = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let status = pendingBulkStatus {
                Button("تأكيد") {
                    GoalsTableEngine.applySafeBulkStatus(status, to: tableSelection, goals: goals, in: context)
                    tableSelection.removeAll()
                    pendingBulkStatus = nil
                }
                Button("إلغاء", role: .cancel) {
                    pendingBulkStatus = nil
                }
            }
        } message: {
            Text("سيتم تحديث حالة الأهداف المحددة فقط دون منح نقاط XP أو تغيير التقدم المحسوب.")
        }
        #endif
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
        #if os(iOS)
        .navigationDestination(item: $deepLinkedGoal) { goal in
            GoalDetailView(goal: goal)
        }
        #endif
        .task(id: shell.pendingTappedGoalID) {
            guard let targetID = shell.pendingTappedGoalID else { return }
            shell.pendingTappedGoalID = nil
            guard let goal = goals.first(where: { $0.id == targetID }) else { return }
            #if os(macOS)
            selectedGoalID = goal.id
            #else
            deepLinkedGoal = goal
            #endif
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
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: .macToggleInspector)) { _ in
            withAnimation(.snappy) { showsInspector.toggle() }
        }
        #endif
    }

    // MARK: - iPhone Vertical Horizon Timeline

    private var overallActiveProgress: Double {
        guard !activeGoals.isEmpty else { return completedGoals.isEmpty ? 0 : 1 }
        let sum = activeGoals.reduce(0.0) { acc, goal in
            let ext = GoalRoutinePersistence.extendedData(for: goal.id)
            return acc + GoalIntelligenceEngine.weightedFraction(for: goal, tasks: tasks, links: links, habits: habits, extended: ext)
        }
        return sum / Double(activeGoals.count)
    }

    #if os(iOS)
    private var iPhoneGoalsHeaderBar: some View {
        let ringColors = theme.colorIdentity.rainbowProgressColors
        return HStack(spacing: 12) {
            Button {
                activeSheet = .add
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.colorIdentity.softTintText)
                    .frame(width: 40, height: 40)
                    .modifier(AppGlassSurface(shape: Circle(), interactive: true))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("هدف جديد")

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Text("الأهداف")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.primary)

                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: max(overallActiveProgress, 0.12))
                        .stroke(
                            AngularGradient(
                                colors: ringColors + [ringColors.first ?? AppColors.accent],
                                center: .center,
                                startAngle: .degrees(-90),
                                endAngle: .degrees(270)
                            ),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: theme.colorIdentity.accent.opacity(0.5), radius: 4)
                }
                .frame(width: 22, height: 22)
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            .modifier(AppGlassSurface(shape: Capsule()))

            Spacer(minLength: 8)

            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.top, 2)
        .padding(.bottom, AppSpacing.sm)
    }
    #endif

    private var unlinkedActiveGoal: Goal? {
        _ = goalStoreRevision
        return activeGoals.first { goal in
            let prog = goal.progress(tasks: tasks, links: links)
            let ext = GoalRoutinePersistence.extendedData(for: goal.id)
            return prog.total == 0 && ext.milestones.isEmpty && ext.target == nil
        }
    }

    private var iPhoneVerticalTimeline: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                iPhoneOverviewStrip

                if statsFilter == .all || statsFilter == .active || statsFilter == .overdue {
                    ForEach(GoalHorizon.allCases) { horizon in
                        let shouldShow = statsFilter != .overdue || horizon == .overdue
                        let bucket = shouldShow ? goals(in: horizon) : []
                        if !bucket.isEmpty {
                            iPhoneSectionHeader(
                                title: horizon.rawValue,
                                systemImage: horizon == .overdue ? "exclamationmark.triangle.fill" : "calendar",
                                tint: horizon.tint,
                                count: bucket.count
                            )
                            ForEach(bucket) { goal in
                                goalGlassCard(goal, glowTint: horizon.tint)
                            }
                        }
                    }
                }

                if statsFilter == .all && !pausedGoals.isEmpty {
                    iPhoneSectionHeader(title: "متوقفة مؤقتاً", systemImage: "pause.circle.fill", tint: AppColors.luminousAmber, count: pausedGoals.count)
                    ForEach(pausedGoals) { goal in
                        goalGlassCard(goal, glowTint: AppColors.luminousAmber)
                    }
                }

                if (statsFilter == .all || statsFilter == .completed) && !completedGoals.isEmpty {
                    iPhoneSectionHeader(
                        title: "مكتملة",
                        systemImage: "checkmark.seal.fill",
                        tint: AppColors.emerald,
                        count: completedGoals.count
                    )
                    ForEach(completedGoals) { goal in
                        goalGlassCard(goal, glowTint: AppColors.emerald)
                    }
                }

                if statsFilter == .all && !archivedGoals.isEmpty {
                    iPhoneSectionHeader(title: "مؤرشفة", systemImage: "archivebox.fill", tint: AppColors.secondaryText, count: archivedGoals.count)
                    ForEach(archivedGoals) { goal in
                        goalGlassCard(goal, glowTint: AppColors.secondaryText)
                    }
                }

                if let unlinkedGoal = unlinkedActiveGoal, statsFilter == .all {
                    smartBreakdownBanner(for: unlinkedGoal)
                }

                if hasNoGoalsForCurrentFilter {
                    iPhoneEmptyFilterCard
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.top, AppSpacing.xs)
            .padding(.bottom, 100)
        }
    }

    private func iPhoneSectionHeader(title: String, systemImage: String, tint: Color, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.primary)

            Text("\(count)")
                .font(.caption2.monospacedDigit().weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(tint.opacity(0.16), in: Circle())

            Spacer()
        }
        .padding(.top, 4)
    }

    private func smartBreakdownBanner(for goal: Goal) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "wand.and.stars")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.luminousAmber)
                .frame(width: 34, height: 34)
                .background(AppColors.luminousAmber.opacity(0.16), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("خطوات ذكية لـ «\(goal.title)»")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.primary)
                Text("هذا الهدف بلا مهام أو معالم — قسّمه تلقائياً إلى 4 خطوات عملية")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            Button("تقسيم ذكي") {
                generateSmartMilestones(for: goal)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.colorIdentity.accent, in: Capsule())
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(goalsCardBackground(glowTint: AppColors.luminousAmber))
    }

    private func goalsCardBackground(glowTint: Color) -> some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(colorScheme == .dark ? Color.white.opacity(0.05) : AppColors.cardBackground)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [glowTint.opacity(0.55), AppColors.cardStroke, glowTint.opacity(0.25)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
            .shadow(color: glowTint.opacity(colorScheme == .dark ? 0.16 : 0.06), radius: 12, y: 4)
    }

    private var iPhoneOverviewStrip: some View {
        HStack(spacing: AppSpacing.sm) {
            overviewMetric(title: "نشطة", value: "\(activeGoals.count)", tint: theme.colorIdentity.softTintText, filter: .active)
            Divider().frame(height: 26)
            overviewMetric(title: "متأخرة", value: "\(overdueGoals.count)", tint: AppColors.luminousAmber, filter: .overdue)
            Divider().frame(height: 26)
            overviewMetric(title: "مكتملة", value: "\(completedGoals.count)", tint: AppColors.emerald, filter: .completed)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(goalsCardBackground(glowTint: theme.colorIdentity.accent))
    }

    private func overviewMetric(title: String, value: String, tint: Color, filter: GoalStatsFilter) -> some View {
        let isSelected = statsFilter == filter
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                statsFilter = isSelected ? .all : filter
            }
        } label: {
            VStack(spacing: 3) {
                Text(value)
                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? tint : AppColors.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tint.opacity(0.14))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(value)")
        .accessibilityHint(isSelected ? "اضغط لإلغاء التصفية" : "اضغط لتصفية الأهداف حسب \(title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var hasNoGoalsForCurrentFilter: Bool {
        switch statsFilter {
        case .all:
            return false
        case .active:
            return activeGoals.isEmpty
        case .overdue:
            return overdueGoals.isEmpty
        case .completed:
            return completedGoals.isEmpty
        }
    }

    private var iPhoneEmptyFilterCard: some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.title2)
                .foregroundStyle(AppColors.secondaryText)
            Text("لا توجد أهداف ضمن هذا التصنيف")
                .font(.subheadline.weight(.semibold))
            Button("عرض كل الأهداف") {
                withAnimation(.snappy) { statsFilter = .all }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(theme.colorIdentity.accent, in: Capsule())
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppSpacing.lg)
        .background(goalsCardBackground(glowTint: theme.colorIdentity.accent))
    }

    // MARK: - macOS Adaptive Visual Timeline + Live Inspector

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 345 : 300
        let showSideInspector = showsInspector && sizeClass != .compact && selectedGoal != nil

        return HStack(spacing: 0) {
            Group {
                if macViewMode == .table {
                    macOSGoalsTableWorkspace
                } else {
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
                }
            }
            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)

            if showSideInspector, let goal = selectedGoal {
                Divider()
                GoalInspectorPane(
                    goal: goal,
                    tasks: tasks,
                    habits: habits,
                    links: links,
                    onEdit: { activeSheet = .edit(goal) },
                    onLinkTasks: { goalForTaskPicker = goal },
                    onToggleComplete: { setCompletion(!goal.isCompleted, for: goal) },
                    onDelete: { goalToDelete = goal },
                    onClose: { withAnimation(.snappy) { showsInspector = false } }
                )
                .frame(width: inspectorWidth)
                .frame(maxHeight: .infinity)
                .background(AppColors.secondarySurface)
            }
        }
    }

    private var macViewMode: MacGoalsDisplayMode {
        MacGoalsDisplayMode(rawValue: macViewModeRaw) ?? .timeline
    }

    private var filteredGoalTableRows: [GoalTableRowModel] {
        _ = goalStoreRevision
        let base = GoalsTableEngine.buildRows(
            goals: goals,
            tasks: tasks,
            links: links,
            habits: habits
        )
        let filtered = GoalsTableEngine.filter(
            base,
            statusFilter: tableStatusFilter,
            onlyOverdue: tableOnlyOverdue,
            searchQuery: searchText
        )
        return filtered.sorted(using: tableSortOrder)
    }

    private var macOSGoalsTableWorkspace: some View {
        let rows = filteredGoalTableRows

        return VStack(spacing: 0) {
            HStack(spacing: AppSpacing.sm) {
                Picker("الحالة", selection: $tableStatusFilter) {
                    ForEach(GoalTableStatusFilter.allCases) { st in
                        Text(st.rawValue).tag(st)
                    }
                }
                .labelsHidden()
                .frame(width: 130)

                Toggle("المتأخرة فقط", isOn: $tableOnlyOverdue)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Spacer()

                Menu {
                    ForEach(GoalsTableColumn.allCases) { col in
                        Toggle(col.title, isOn: Binding(
                            get: { visibleTableColumns.contains(col) },
                            set: { isVisible in
                                if col.isRequired { return }
                                if isVisible {
                                    visibleTableColumns.insert(col)
                                } else {
                                    visibleTableColumns.remove(col)
                                }
                            }
                        ))
                        .disabled(col.isRequired)
                    }
                } label: {
                    Label("الأعمدة", systemImage: "viewfinder.rectangular")
                        .font(.caption.weight(.semibold))
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 8)
            .background(AppColors.secondarySurface.opacity(0.6))

            if !tableSelection.isEmpty {
                Divider()
                HStack(spacing: AppSpacing.sm) {
                    Text("تم تحديد \(tableSelection.count)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.accent)

                    Button("تنشيط") {
                        pendingBulkStatus = .active
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("إيقاف مؤقت") {
                        pendingBulkStatus = .paused
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("أرشفة") {
                        pendingBulkStatus = .archived
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    if tableSelection.count == 1, let singleID = tableSelection.first {
                        Button("فتح التفاصيل") {
                            selectedGoalID = singleID
                            showsInspector = true
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    Button("إلغاء التحديد") {
                        tableSelection.removeAll()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, 6)
                .background(AppColors.accent.opacity(0.08))
            }

            Divider()

            Table(rows, selection: $tableSelection, sortOrder: $tableSortOrder) {
                TableColumn("اسم الهدف", value: \.title) { row in
                    HStack(spacing: 6) {
                        Image(systemName: "target")
                            .foregroundStyle(row.isOverdue ? AppColors.crimson : AppColors.goalPlum)
                        Text(row.title)
                            .lineLimit(1)
                    }
                    .contextMenu {
                        if let goal = goals.first(where: { $0.id == row.id }) {
                            Button("فتح التفاصيل في Inspector", systemImage: "sidebar.right") {
                                selectedGoalID = goal.id
                                showsInspector = true
                            }
                            Button("ربط مهام", systemImage: "checklist") {
                                goalForTaskPicker = goal
                            }
                            Button("تعديل", systemImage: "pencil") {
                                activeSheet = .edit(goal)
                            }
                        }
                    }
                }
                .width(min: 180, ideal: 240)

                if visibleTableColumns.contains(.status) {
                    TableColumn("الحالة", value: \.statusRaw) { row in
                        Text(row.statusTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(row.isOverdue ? AppColors.crimson : AppColors.secondaryText)
                    }
                    .width(min: 75, ideal: 95)
                }

                if visibleTableColumns.contains(.progress) {
                    TableColumn("التقدم الفعلي", value: \.actualProgress) { row in
                        HStack(spacing: 6) {
                            ProgressBar(fraction: row.actualProgress, tint: AppColors.goalPlum, height: 5)
                                .frame(width: 60)
                            Text(row.progressLabel)
                                .font(.caption2.monospacedDigit().weight(.bold))
                        }
                    }
                    .width(min: 100, ideal: 120)
                }

                if visibleTableColumns.contains(.targetValue) {
                    TableColumn("القيمة المستهدفة", value: \.targetSortValue) { row in
                        Text(row.targetValueLabel)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .width(min: 95, ideal: 120)
                }

                if visibleTableColumns.contains(.deadline) {
                    TableColumn("الموعد النهائي", value: \.deadlineSortKey) { row in
                        if let deadline = row.deadline {
                            Text(deadline, format: .dateTime.day().month(.abbreviated).year().locale(AppLocale.arabic))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(row.isOverdue ? AppColors.crimson : AppColors.secondaryText)
                        } else {
                            Text("—")
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                    .width(min: 90, ideal: 115)
                }

                if visibleTableColumns.contains(.milestones) {
                    TableColumn("المعالم", value: \.milestonesDoneCount) { row in
                        Text(row.milestonesCount == 0 ? "—" : "\(row.milestonesDoneCount)/\(row.milestonesCount)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .width(min: 65, ideal: 80)
                }
            }
        }
    }

    private var macOSOverviewStrip: some View {
        let avgPct = Int((overallActiveProgress * 100).rounded())
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: AppSpacing.md)], spacing: AppSpacing.md) {
            overviewTile(title: "أهداف نشطة", value: "\(activeGoals.count)", tint: AppColors.electricIndigo, icon: "target")
            overviewTile(title: "متوسط التقدم", value: "\(avgPct)٪", tint: theme.colorIdentity.secondaryAccent, icon: "chart.pie.fill")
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
        .appCard(padding: 12, glowTint: tint)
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
            .appCard(padding: 14, glowTint: AppColors.emberCoral)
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
                                        healthLabel: goalHealth(for: goal),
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

    private func goalGlassCard(_ goal: Goal, glowTint: Color) -> some View {
        _ = goalStoreRevision
        let prog = goal.progress(tasks: tasks, links: links)
        let ext = GoalRoutinePersistence.extendedData(for: goal.id)
        let combined = GoalIntelligenceEngine.weightedFraction(for: goal, tasks: tasks, links: links, habits: habits, extended: ext)

        return NavigationLink {
            GoalDetailView(goal: goal)
        } label: {
            GoalRow(
                goal: goal,
                progress: prog,
                extended: ext,
                combinedFraction: combined,
                healthLabel: goalHealth(for: goal),
                showsChevron: true,
                onLinkTasks: { goalForTaskPicker = goal }
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(goalsCardBackground(glowTint: glowTint))
        }
        .buttonStyle(.plain)
        .contextMenu {
            goalContextMenu(goal)
        } preview: {
            goalPreviewCard(goal)
        }
    }

    private func goalHealth(for goal: Goal) -> (text: String, tint: Color)? {
        guard !goal.isCompleted, goal.status == .active else { return nil }
        let linked = GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: links)
        guard !linked.isEmpty else { return nil }
        let twoWeeksAgo = Calendar.gregorian().date(byAdding: .day, value: -14, to: .now) ?? .now
        let oneWeekAgo = Calendar.gregorian().date(byAdding: .day, value: -7, to: .now) ?? .now
        let hasRecentProgress = linked.contains { ($0.completedAt ?? .distantPast) >= twoWeeksAgo }
        if !hasRecentProgress && goal.createdAt <= oneWeekAgo {
            return ("متوقف", AppColors.luminousAmber)
        }
        if let target = goal.targetDate {
            let totalSpan = max(1, target.timeIntervalSince(goal.createdAt))
            let elapsed = max(0, Date.now.timeIntervalSince(goal.createdAt))
            let elapsedRatio = min(1.0, elapsed / totalSpan)
            let prog = goal.progress(tasks: tasks, links: links).fraction
            if elapsedRatio > 0.25 && prog + 0.15 < elapsedRatio {
                return ("يحتاج تسريع", AppColors.emberCoral)
            }
            return ("على المسار", AppColors.emerald)
        }
        return nil
    }

    private func goalNavigationRow(_ goal: Goal) -> some View {
        let ext = GoalRoutinePersistence.extendedData(for: goal.id)
        let combined = GoalIntelligenceEngine.weightedFraction(for: goal, tasks: tasks, links: links, habits: habits, extended: ext)
        return NavigationLink {
            GoalDetailView(goal: goal)
        } label: {
            GoalRow(goal: goal, progress: goal.progress(tasks: tasks, links: links), extended: ext, combinedFraction: combined)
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
        Button("ربط مهام", systemImage: "checklist") { goalForTaskPicker = goal }
        if GoalRoutinePersistence.extendedData(for: goal.id).milestones.isEmpty {
            Button("تقسيم ذكي لمعالم", systemImage: "wand.and.stars") {
                generateSmartMilestones(for: goal)
            }
        }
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

    private func generateSmartMilestones(for goal: Goal) {
        let generated = GoalSmartEngine.smallStepBreakdown(for: goal.title)
        GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
            ext.milestones.append(contentsOf: generated)
            ext.history.insert(GoalHistoryEvent(title: "تقسيم ذكي إلى \(generated.count) معالم"), at: 0)
        }
        goalStoreRevision = UUID()
    }

    private func setStatus(_ newStatus: GoalStatus, for goal: Goal) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            _ = ActivityProgressEngine.setGoalStatus(goal, to: newStatus, in: context)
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
        ActivityProgressEngine.cleanupOrphansForDeletedGoal(id: goal.id)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            context.delete(goal)
        }
        try? context.save()
        WidgetSync.refresh(in: context)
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
    let habits: [Habit]
    let links: [GoalTaskLink]
    let onEdit: () -> Void
    let onLinkTasks: () -> Void
    let onToggleComplete: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void

    @State private var extended: GoalExtendedData = GoalExtendedData()
    @State private var newMilestoneTitle = ""

    private var progress: GoalProgress {
        goal.progress(tasks: tasks, links: links)
    }

    private var linkedTasks: [DailyTask] {
        GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: links).sorted { $0.day < $1.day }
    }

    private var linkedHabits: [Habit] {
        let ids = Set(extended.linkedHabitIDs)
        return habits.filter { ids.contains($0.id) }
    }

    private var tint: Color {
        goal.isCompleted
            ? AppColors.emerald
            : (goal.isTargetOverdue() ? AppColors.crimson : AppColors.goalPlum)
    }

    var body: some View {
        let days = goal.daysUntilTarget()

        MacInspectorShell(
            title: "تفاصيل الهدف",
            subtitle: goal.status.title,
            systemImage: "target",
            onClose: onClose
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack {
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
                                        withAnimation(.snappy) { _ = ActivityProgressEngine.toggleTask(task, in: context) }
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

                if !linkedHabits.isEmpty {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text("العادات المرتبطة (\(linkedHabits.count))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)

                        VStack(spacing: 0) {
                            ForEach(Array(linkedHabits.enumerated()), id: \.element.id) { index, habit in
                                HStack(spacing: 8) {
                                    HabitCheckControl(habit: habit, done: habit.isCompleted())
                                    Text(habit.name)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)

                                if index < linkedHabits.count - 1 {
                                    Divider()
                                }
                            }
                        }
                        .appGroupedContainer()
                    }
                }

                if !extended.history.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("سجل النشاط")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                        ForEach(extended.history.prefix(4)) { event in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(tint.opacity(0.7))
                                    .frame(width: 5, height: 5)
                                Text(event.title)
                                    .font(.caption2)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                                Text(event.date, format: .dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
                                    .font(.system(size: 10))
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }
                    .appCard(padding: 12)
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
        newMilestoneTitle = ""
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
        _ = ActivityProgressEngine.toggleGoalMilestone(id, for: goal.id)
        reload()
    }
}
#endif

