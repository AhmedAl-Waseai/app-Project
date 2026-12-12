import SwiftUI
import SwiftData

private enum TaskSheet: Identifiable {
    case add
    case edit(DailyTask)
    case planner

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let task): task.id.uuidString
        case .planner: "planner"
        }
    }
}

#if os(macOS)
private enum TaskBulkAction: Identifiable {
    case rescheduleToday(Set<UUID>)
    case rescheduleTomorrow(Set<UUID>)
    case setPriority(TaskPriority, Set<UUID>)

    var id: String {
        switch self {
        case .rescheduleToday(let ids): "today-\(ids.count)"
        case .rescheduleTomorrow(let ids): "tomorrow-\(ids.count)"
        case .setPriority(let p, let ids): "prio-\(p.rawValue)-\(ids.count)"
        }
    }

    var title: String {
        switch self {
        case .rescheduleToday(let ids): "ترحيل \(ids.count) مهام إلى اليوم؟"
        case .rescheduleTomorrow(let ids): "ترحيل \(ids.count) مهام إلى غداً؟"
        case .setPriority(let p, let ids): "تعيين أولوية «\(p.title)» لـ \(ids.count) مهام؟"
        }
    }

    var message: String {
        "سيتم تحديث المواعيد أو الأولويات المحددة فقط دون تسجيل إنجاز أو منح نقاط XP."
    }
}
#endif

private enum TaskScope: String, CaseIterable, Identifiable {
    case today = "اليوم"
    case overdue = "متأخرة"
    case upcoming = "قادمة"
    case completed = "منجزة"
    case all = "الكل"

    var id: String { rawValue }
}

private enum TaskSortOrder: String, CaseIterable, Identifiable {
    case dueDate = "الموعد"
    case newest = "الأحدث"

    var id: String { rawValue }
}

struct DailyTasksView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query(sort: \ItemGroup.sortOrder) private var groups: [ItemGroup]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var goalLinks: [GoalTaskLink]
    @Query private var taskMetas: [TaskMeta]

    @AppStorage(DailyPriorityStore.storageKey) private var priorityData: Data = Data()
    @AppStorage(TaskIconStore.storageKey) private var iconData: Data = Data()

    @State private var quickTitle = ""
    @State private var activeSheet: TaskSheet?
    @State private var showsGroups = false
    @State private var showsGoals = false
    @State private var showsIntentionsInbox = false
    @State private var reflectionTargetTask: DailyTask? = nil
    @AppStorage(AppSettingsKeys.macTasksInspectorVisible) private var showsInspector = true
    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var searchTask: Task<Void, Never>?
    @State private var scope: TaskScope = .today
    @State private var selectedGroupID: UUID? = nil
    @State private var onlyGoalLinked = false
    @State private var sortOrder: TaskSortOrder = .dueDate
    @State private var selectedTaskID: UUID?
    @State private var deletedTask: DeletedTaskSnapshot?
    @State private var hideUndoTask: Task<Void, Never>?
    @State private var showsDoneToday = false
    @State private var quickAddTomorrow = false
    @Namespace private var scopeNamespace
    @FocusState private var quickAddFocused: Bool
    #if os(macOS)
    @AppStorage(AppSettingsKeys.macTasksViewMode) private var macViewModeRaw = MacTasksDisplayMode.list.rawValue
    @State private var tableSelection: Set<UUID> = []
    @State private var tableSortOrder: [KeyPathComparator<TaskTableRowModel>] = [
        .init(\.dueDate, order: .forward)
    ]
    @State private var visibleTableColumns: Set<TasksTableColumn> = TableColumnPreferencesStore.load(
        forKey: AppSettingsKeys.macTasksTableColumns,
        defaultColumns: TasksTableColumn.defaultVisible
    )
    @State private var tableStatusFilter: TaskTableStatusFilter = .all
    @State private var tablePriorityFilter: TaskPriority? = nil
    @State private var tableDateFilter: TaskTableDateFilter = .all
    @State private var pendingBulkAction: TaskBulkAction?
    #endif

    private var overdue: [DailyTask] {
        applySecondaryFilters(tasks.filter { $0.isOverdue() })
    }

    private var today: [DailyTask] {
        let dayTasks = tasks.filter { $0.isDue() }
        let filtered = applySecondaryFilters(dayTasks)
        return filtered.filter { !$0.isDone } + filtered.filter { $0.isDone }
    }

    private var upcoming: [DailyTask] {
        applySecondaryFilters(tasks.filter { $0.isUpcoming() })
    }

    private var completedTasks: [DailyTask] {
        applySecondaryFilters(tasks.filter(\.isDone))
            .sorted { ($0.completedAt ?? $0.day) > ($1.completedAt ?? $1.day) }
    }

    private var allFilteredTasks: [DailyTask] {
        applySecondaryFilters(tasks)
    }

    private var selectedTask: DailyTask? {
        tasks.first { $0.id == selectedTaskID }
            ?? overdue.first
            ?? today.first
            ?? upcoming.first
            ?? tasks.first
    }

    private var trimmedQuickTitle: String {
        quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var searchResults: [DailyTask] {
        let query = debouncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return applySecondaryFilters(tasks.filter { $0.title.localizedStandardContains(query) })
    }

    private func scopeCount(for item: TaskScope) -> Int {
        switch item {
        case .today: today.filter { !$0.isDone }.count + overdue.count
        case .overdue: overdue.count
        case .upcoming: upcoming.count
        case .completed: completedTasks.count
        case .all: allFilteredTasks.count
        }
    }

    var body: some View {
        Group {
            #if os(macOS)
            if tasks.isEmpty {
                emptyState
            } else {
                GeometryReader { geo in
                    macOSWorkspace(sizeClass: MacWorkspaceSizeClass(width: geo.size.width))
                }
            }
            #else
            iPhoneWorkspace
            #endif
        }
        #if os(macOS)
        .searchable(text: $searchText, prompt: "ابحث في المهام")
        #endif
        .onChange(of: searchText) { _, newQuery in
            searchTask?.cancel()
            let trimmed = newQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                debouncedSearchText = ""
                return
            }
            searchTask = Task {
                do {
                    try await Task.sleep(for: .milliseconds(140))
                } catch {
                    return
                }
                guard !Task.isCancelled, searchText == newQuery else { return }
                debouncedSearchText = newQuery
            }
        }
        .onDisappear { searchTask?.cancel() }
        .task(id: shell.pendingTappedTaskID) {
            guard let targetID = shell.pendingTappedTaskID else { return }
            shell.pendingTappedTaskID = nil
            guard let task = tasks.first(where: { $0.id == targetID }) else { return }
            #if os(macOS)
            selectedTaskID = task.id
            #else
            activeSheet = .edit(task)
            #endif
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.tasks.title, displayMode: .inline)
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .automatic) { EmptyView() }
            #else
            ToolbarItemGroup(placement: .primaryAction) {
                Picker("وضع العرض", selection: $macViewModeRaw) {
                    ForEach(MacTasksDisplayMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.systemImage)
                            .tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("التبديل بين عرض القائمة وعرض الجدول")

                Menu {
                    Picker("الترتيب", selection: $sortOrder) {
                        ForEach(TaskSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }

                    Divider()

                    Toggle("المرتبطة بأهداف فقط", isOn: $onlyGoalLinked)

                    if !groups.isEmpty {
                        Menu("المجموعة") {
                            Button("كل المجموعات") { selectedGroupID = nil }
                            ForEach(groups) { group in
                                Button(group.name) { selectedGroupID = group.id }
                            }
                        }
                    }
                } label: {
                    Label("تصفية", systemImage: (onlyGoalLinked || selectedGroupID != nil) ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }

                Button { showsGroups = true } label: {
                    Label("المجموعات", systemImage: "folder")
                }

                Button {
                    withAnimation(.snappy) { showsInspector.toggle() }
                } label: {
                    Label("التفاصيل", systemImage: "sidebar.right")
                }

                Button { showsIntentionsInbox = true } label: {
                    Label("صندوق النوايا", systemImage: "lightbulb")
                }

                Button { activeSheet = .planner } label: {
                    Label("المخطط اليومي", systemImage: "calendar.day.timeline.left")
                }

                Button { activeSheet = .add } label: {
                    Label("مهمة جديدة", systemImage: "plus")
                }
            }
            #endif
        }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: .macToggleInspector)) { _ in
            withAnimation(.snappy) { showsInspector.toggle() }
        }
        .onChange(of: tableSelection) { _, newSelection in
            if newSelection.count == 1, let firstID = newSelection.first {
                selectedTaskID = firstID
            }
        }
        .onChange(of: visibleTableColumns) { _, newColumns in
            TableColumnPreferencesStore.save(newColumns, forKey: AppSettingsKeys.macTasksTableColumns)
        }
        .confirmationDialog(
            pendingBulkAction?.title ?? "",
            isPresented: Binding(
                get: { pendingBulkAction != nil },
                set: { if !$0 { pendingBulkAction = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let action = pendingBulkAction {
                Button("تأكيد التنفيذ") {
                    executeBulkAction(action)
                    pendingBulkAction = nil
                }
                Button("إلغاء", role: .cancel) {
                    pendingBulkAction = nil
                }
            }
        } message: {
            if let action = pendingBulkAction {
                Text(action.message)
            }
        }
        #endif
        .sheet(item: $activeSheet) { sheet in
            Group {
                switch sheet {
                case .add: AddEditTaskView()
                case .edit(let task): AddEditTaskView(task: task)
                case .planner: DailyPlannerView()
                }
            }
            .appSheetPresentation()
        }
        .sheet(isPresented: $showsGroups) {
            GroupsManagerView()
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsGoals) {
            NavigationStack {
                GoalsView(showsCloseButton: true)
            }
            .appSheetPresentation()
        }
        .sheet(isPresented: $showsIntentionsInbox) {
            NavigationStack {
                IntentionsInboxView()
                    .navigationTitle("صندوق النوايا")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("إغلاق") { showsIntentionsInbox = false }
                        }
                    }
            }
            .appSheetPresentation()
        }
        .sheet(item: $reflectionTargetTask) { task in
            ExecutionReflectionSheet(
                entityID: task.id,
                entityTitle: task.title,
                domain: .task,
                dayKey: DayKey(date: task.day, calendar: .gregorian()).rawValue,
                initialState: .deferred
            )
            .appSheetPresentation()
        }
        .overlay(alignment: .bottom) {
            if let snapshot = deletedTask {
                UndoBanner(message: "حُذفت «\(snapshot.title)»") {
                    undoDelete(snapshot)
                } onDismiss: {
                    withAnimation(.snappy) { deletedTask = nil }
                }
                .padding(.horizontal, AppSpacing.screenPadding)
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(2)
            }
        }
        .animation(.snappy, value: deletedTask == nil)
    }

    // MARK: - iPhone Workspace

    #if os(iOS)
    private var iPhoneWorkspace: some View {
        List {
            iPhoneListContent
        }
        .listStyle(.plain)
        #if os(iOS)
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        #endif
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 10) {
                iPhoneTopHeaderBar
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.top, 4)

                iPhoneSearchBar
                    .padding(.horizontal, AppSpacing.md)

                iPhoneQuickAddBar
                    .padding(.horizontal, AppSpacing.md)

                if !isSearching {
                    iPhoneScopeRail
                        .padding(.horizontal, AppSpacing.md)
                }

                if hasActiveFilters {
                    activeFilterRail
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.bottom, 10)
            .background(
                AppColors.screenBackground.opacity(0.92)
                    .background(.ultraThinMaterial)
                    .ignoresSafeArea(edges: .top)
            )
            .animation(.snappy, value: hasActiveFilters)
            .animation(.snappy, value: isSearching)
        }
    }

    private var iPhoneTopHeaderBar: some View {
        let progress = tasks.progress()
        let ringColors = theme.colorIdentity.rainbowProgressColors

        return HStack(spacing: 12) {
            Button { showsGroups = true } label: {
                Image(systemName: "folder")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 40, height: 40)
                    .modifier(AppGlassSurface(shape: Circle(), interactive: true))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("المجموعات")

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Text("المهام")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.primary)

                if progress.total > 0 {
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10), lineWidth: 3)
                        Circle()
                            .trim(from: 0, to: max(0.08, progress.fraction))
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
                            .shadow(color: theme.colorIdentity.secondaryAccent.opacity(0.55), radius: 4)
                    }
                    .frame(width: 22, height: 22)
                    .accessibilityLabel("تم إنجاز \(progress.done) من \(progress.total)")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            .modifier(AppGlassSurface(shape: Capsule()))

            Spacer(minLength: 8)

            iPhoneFilterMenu {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 40, height: 40)
                    .modifier(AppGlassSurface(shape: Circle(), interactive: true))
            }
            .accessibilityLabel("خيارات المهام")
        }
    }

    private var iPhoneSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)

            TextField("ابحث في المهام...", text: $searchText)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(.primary)

            if !searchText.isEmpty {
                Button {
                    withAnimation(.snappy) { searchText = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("مسح البحث")
            }

            iPhoneFilterMenu {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(hasActiveFilters ? theme.colorIdentity.secondaryAccent : AppColors.secondaryText)
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel("تصفية وترتيب")
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(AppColors.cardBackground, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
    }

    private var iPhoneQuickAddBar: some View {
        HStack(spacing: 8) {
            Button {
                if trimmedQuickTitle.isEmpty {
                    activeSheet = .add
                } else {
                    addQuickTask()
                }
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(trimmedQuickTitle.isEmpty ? Color.primary : Color.white)
                    .frame(width: 28, height: 28)
                    .background(
                        trimmedQuickTitle.isEmpty
                            ? Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)
                            : theme.colorIdentity.accent,
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(trimmedQuickTitle.isEmpty ? "مهمة جديدة" : "إضافة المهمة")

            TextField(
                quickAddTomorrow ? "أضف مهمة سريعة لغداً..." : "أضف مهمة سريعة لليوم...",
                text: $quickTitle
            )
            .textFieldStyle(.plain)
            .font(.subheadline)
            .focused($quickAddFocused)
            .submitLabel(.done)
            .onSubmit(addQuickTask)

            Menu {
                Button {
                    quickAddTomorrow = false
                    quickAddFocused = true
                } label: {
                    Label("اليوم", systemImage: quickAddTomorrow ? "calendar" : "checkmark.circle.fill")
                }

                Button {
                    quickAddTomorrow = true
                    quickAddFocused = true
                } label: {
                    Label("غداً", systemImage: quickAddTomorrow ? "checkmark.circle.fill" : "calendar.badge.plus")
                }

                Divider()

                Button("تحديد موعد وتفاصيل...", systemImage: "slider.horizontal.3") {
                    activeSheet = .add
                }
            } label: {
                Image(systemName: quickAddTomorrow ? "calendar.badge.plus" : "calendar")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(quickAddTomorrow ? theme.colorIdentity.secondaryAccent : AppColors.secondaryText)
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel("اختيار موعد الإضافة السريعة")

            Button {
                if quickAddFocused && trimmedQuickTitle.isEmpty {
                    activeSheet = .add
                } else {
                    quickAddFocused = true
                }
            } label: {
                Image(systemName: "mic")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إضافة سريعة")
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .background(AppColors.cardBackground, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
        .animation(.snappy(duration: 0.2), value: trimmedQuickTitle.isEmpty)
    }

    private func iPhoneFilterMenu<LabelContent: View>(@ViewBuilder label: () -> LabelContent) -> some View {
        Menu {
            Picker("الترتيب", selection: $sortOrder) {
                ForEach(TaskSortOrder.allCases) { order in
                    Text(order.rawValue).tag(order)
                }
            }

            Divider()

            Toggle("المرتبطة بأهداف فقط", isOn: $onlyGoalLinked)

            if !groups.isEmpty {
                Menu("المجموعة") {
                    Button("كل المجموعات") { selectedGroupID = nil }
                    ForEach(groups) { group in
                        Button(group.name) { selectedGroupID = group.id }
                    }
                }
            }

            Divider()

            Button("إدارة المجموعات", systemImage: "folder") { showsGroups = true }
            Button("الانتقال إلى المخطط اليومي", systemImage: "calendar.day.timeline.left") {
                withAnimation(.snappy) { shell.selectedPlanTab = .timeline }
            }
        } label: {
            label()
        }
    }

    private var iPhoneScopeRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TaskScope.allCases) { item in
                    let isSelected = scope == item
                    let count = scopeCount(for: item)
                    let pillTint = scopePillTint(for: item)

                    Button {
                        withAnimation(.snappy(duration: 0.24)) { scope = item }
                    } label: {
                        HStack(spacing: 5) {
                            Text(item.rawValue)
                                .font(.caption.weight(.bold))

                            switch item {
                            case .today:
                                if count > 0 {
                                    scopeCountBadge(count, tint: theme.colorIdentity.accent, isSelected: isSelected)
                                }
                            case .overdue:
                                Image(systemName: "hourglass")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AppColors.luminousAmber)
                            case .upcoming:
                                Image(systemName: "calendar")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AppColors.electricIndigo)
                            case .completed:
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                }
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                            case .all:
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(AppColors.secondaryText)
                                }
                            }
                        }
                        .foregroundStyle(isSelected ? .primary : scopeLabelColor(for: item))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(pillTint.opacity(colorScheme == .dark ? 0.28 : 0.18))
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(pillTint.opacity(0.85), lineWidth: 1.2)
                                    }
                                    .shadow(color: pillTint.opacity(0.35), radius: 6, y: 1)
                                    .matchedGeometryEffect(id: "taskScopeSelection", in: scopeNamespace)
                            } else {
                                Capsule()
                                    .fill(pillTint.opacity(colorScheme == .dark ? 0.14 : 0.08))
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(pillTint.opacity(0.28), lineWidth: 0.9)
                                    }
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func scopePillTint(for item: TaskScope) -> Color {
        switch item {
        case .today: theme.colorIdentity.accent
        case .overdue: AppColors.luminousAmber
        case .upcoming: AppColors.electricIndigo
        case .completed: AppColors.emerald
        case .all: AppColors.secondaryText
        }
    }

    private func scopeLabelColor(for item: TaskScope) -> Color {
        switch item {
        case .today: AppColors.softMintText
        case .overdue: AppColors.luminousAmber
        case .upcoming: AppColors.electricIndigo
        case .completed: AppColors.emerald
        case .all: AppColors.secondaryText
        }
    }

    private func scopeCountBadge(_ count: Int, tint: Color, isSelected: Bool) -> some View {
        Text("\(count)")
            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(isSelected ? .white : tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(isSelected ? 0.92 : 0.16), in: Capsule())
    }

    private var hasActiveFilters: Bool {
        onlyGoalLinked || selectedGroupID != nil || sortOrder != .dueDate
    }

    private var selectedGroup: ItemGroup? {
        groups.first { $0.id == selectedGroupID }
    }

    private var activeFilterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if onlyGoalLinked {
                    filterChip(title: "مرتبطة بهدف", systemImage: "target", tint: AppColors.electricIndigo) {
                        withAnimation(.snappy) { onlyGoalLinked = false }
                    }
                }

                if let selectedGroup {
                    filterChip(title: selectedGroup.name, systemImage: selectedGroup.icon, tint: selectedGroup.color) {
                        withAnimation(.snappy) { selectedGroupID = nil }
                    }
                }

                if sortOrder != .dueDate {
                    filterChip(title: sortOrder.rawValue, systemImage: "arrow.up.arrow.down", tint: AppColors.brightTeal) {
                        withAnimation(.snappy) { sortOrder = .dueDate }
                    }
                }

                Button {
                    withAnimation(.snappy) {
                        onlyGoalLinked = false
                        selectedGroupID = nil
                        sortOrder = .dueDate
                    }
                } label: {
                    Text("إعادة تعيين")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppSpacing.md)
        }
    }

    private func filterChip(
        title: String,
        systemImage: String,
        tint: Color,
        onRemove: @escaping () -> Void
    ) -> some View {
        Button(action: onRemove) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.caption2)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .opacity(0.7)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(tint.opacity(0.11), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("إزالة فلتر \(title)")
    }

    // MARK: iPhone task list

    @ViewBuilder
    private var iPhoneListContent: some View {
        if isSearching {
            if searchResults.isEmpty {
                SearchEmptyStateView(query: searchText) {
                    searchText = ""
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                Section {
                    taskRows(searchResults)
                } header: {
                    iPhoneSectionHeader(
                        title: "نتائج البحث",
                        systemImage: "magnifyingglass",
                        tint: AppColors.accent,
                        count: searchResults.count
                    )
                }
            }
        } else {
            switch scope {
            case .today:
                iPhoneTodayContent
            case .overdue:
                iPhoneOverdueContent
            case .upcoming:
                iPhoneUpcomingContent
            case .completed:
                iPhoneCompletedContent
            case .all:
                iPhoneAllContent
            }
        }
    }

    @ViewBuilder
    private var iPhoneTodayContent: some View {
        let pendingToday = today.filter { !$0.isDone }
        let doneToday = today.filter(\.isDone)

        if !overdue.isEmpty {
            Section {
                taskRows(overdue)
            } header: {
                iPhoneSectionHeader(
                    title: "متأخرة",
                    systemImage: "hourglass",
                    tint: AppColors.luminousAmber,
                    count: overdue.count,
                    actionTitle: "ترحيل الكل",
                    action: rolloverOverdue
                )
            }
        }

        Section {
            if pendingToday.isEmpty {
                iPhoneEmptyScopeRow(
                    title: overdue.isEmpty ? "لا مهام لليوم" : "لا مهام أخرى لليوم",
                    message: overdue.isEmpty ? "أضف مهمة سريعة من الأعلى لتبدأ يومك." : "المهام المتأخرة أعلاه تنتظرك.",
                    systemImage: overdue.isEmpty ? "sun.max.fill" : "checkmark.seal.fill",
                    tint: overdue.isEmpty ? AppColors.luminousAmber : AppColors.emerald
                )
            } else {
                taskRows(pendingToday)
            }

            if let nextUpcoming = upcoming.first {
                iPhoneTaskCapsuleRow(
                    nextUpcoming,
                    showsDate: true,
                    isUpcomingPreview: true
                )
            }
        } header: {
            iPhoneSectionHeader(
                title: "اليوم",
                systemImage: "sun.max.fill",
                tint: AppColors.luminousAmber,
                count: pendingToday.count
            )
        }

        if !doneToday.isEmpty || !completedTasks.isEmpty {
            let summaryCount = !doneToday.isEmpty ? doneToday.count : completedTasks.count
            let summaryTitle = !doneToday.isEmpty
                ? "\(summaryCount) مهام منجزة اليوم"
                : "\(summaryCount) مهام منجزة"

            Section {
                iPhoneCompletedSummaryBar(title: summaryTitle, hasTodayDone: !doneToday.isEmpty)

                if showsDoneToday && !doneToday.isEmpty {
                    taskRows(doneToday)
                }
            }
        }
    }

    private func iPhoneCompletedSummaryBar(title: String, hasTodayDone: Bool) -> some View {
        let progress = tasks.progress()
        let fraction = progress.total > 0 ? progress.fraction : 1.0

        return Button {
            if hasTodayDone {
                withAnimation(.snappy) { showsDoneToday.toggle() }
            } else {
                withAnimation(.snappy) { scope = .completed }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(AppColors.emerald)

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [AppColors.emerald, theme.colorIdentity.secondaryAccent],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(12, proxy.size.width * fraction))
                                .shadow(color: AppColors.emerald.opacity(0.45), radius: 4)
                        }
                    }
                    .frame(height: 5)
                }

                HStack(spacing: 3) {
                    Text(hasTodayDone && showsDoneToday ? "إخفاء" : "عرض الكل")
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 10, weight: .bold))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(AppColors.emerald.opacity(0.24), lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 8, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    private var iPhoneOverdueContent: some View {
        Section {
            if overdue.isEmpty {
                iPhoneEmptyScopeRow(
                    title: "لا مهام متأخرة",
                    message: "أنت على المسار — لا شيء ينتظر الترحيل.",
                    systemImage: "checkmark.seal.fill",
                    tint: AppColors.emerald
                )
            } else {
                taskRows(overdue)
            }
        } header: {
            iPhoneSectionHeader(
                title: "متأخرة",
                systemImage: "hourglass",
                tint: AppColors.luminousAmber,
                count: overdue.count,
                actionTitle: overdue.isEmpty ? nil : "ترحيل الكل",
                action: { rolloverOverdue() }
            )
        }
    }

    @ViewBuilder
    private var iPhoneUpcomingContent: some View {
        let buckets = Dictionary(grouping: upcoming) {
            Calendar.current.startOfDay(for: $0.day)
        }
        let days = buckets.keys.sorted()

        if days.isEmpty {
            Section {
                iPhoneEmptyScopeRow(
                    title: "لا مهام قادمة",
                    message: "خطط مبكراً وأضف مهمة بتاريخ لاحق.",
                    systemImage: "calendar",
                    tint: AppColors.electricIndigo
                )
            } header: {
                iPhoneSectionHeader(
                    title: "قادمة",
                    systemImage: "calendar",
                    tint: AppColors.electricIndigo,
                    count: 0
                )
            }
        } else {
            ForEach(days, id: \.self) { day in
                let dayTasks = buckets[day] ?? []
                Section {
                    taskRows(dayTasks)
                } header: {
                    iPhoneSectionHeader(
                        title: upcomingDayTitle(day),
                        systemImage: "calendar",
                        tint: AppColors.electricIndigo,
                        count: dayTasks.count
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var iPhoneCompletedContent: some View {
        Section {
            if completedTasks.isEmpty {
                iPhoneEmptyScopeRow(
                    title: "لا مهام منجزة بعد",
                    message: "أنجز أول مهمة وسيظهر سجلها هنا.",
                    systemImage: "checkmark.circle",
                    tint: AppColors.emerald
                )
            } else {
                taskRows(completedTasks)
            }
        } header: {
            iPhoneSectionHeader(
                title: "منجزة",
                systemImage: "checkmark.seal.fill",
                tint: AppColors.emerald,
                count: completedTasks.count
            )
        }
    }

    @ViewBuilder
    private var iPhoneAllContent: some View {
        Section {
            if allFilteredTasks.isEmpty {
                iPhoneEmptyScopeRow(
                    title: "لا مهام مطابقة",
                    message: hasActiveFilters ? "غيّر الفلاتر أو أعد تعيينها." : "أضف أول مهمة لتبدأ.",
                    systemImage: "line.3.horizontal.decrease.circle",
                    tint: AppColors.secondaryText
                )
            } else {
                taskRows(allFilteredTasks)
            }
        } header: {
            iPhoneSectionHeader(
                title: "كل المهام",
                systemImage: "tray.full.fill",
                tint: AppColors.secondaryText,
                count: allFilteredTasks.count
            )
        }
    }

    private func iPhoneSectionHeader(
        title: String,
        systemImage: String,
        tint: Color,
        count: Int? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)

            Text(count.map { "\(title) (\($0))" } ?? title)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                    .buttonStyle(.plain)
            }
        }
        .textCase(nil)
        .padding(.horizontal, 4)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }

    private func iPhoneEmptyScopeRow(
        title: String,
        message: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    private func taskRows(_ items: [DailyTask]) -> some View {
        ForEach(items) { task in
            iPhoneTaskCapsuleRow(
                task,
                showsDate: !task.isDue()
            )
        }
    }

    private func iPhoneTaskCapsuleRow(
        _ task: DailyTask,
        showsDate: Bool = false,
        isUpcomingPreview: Bool = false
    ) -> some View {
        let done = task.isDone
        let overdue = task.isOverdue()
        let goalTitle = GoalLinkService.goal(for: task, goals: goals, links: goalLinks)?.title
        let group = task.groupID.flatMap { id in groups.first { $0.id == id } }
        let priority = priorityByTaskID[task.id] ?? .none
        let pinned = priorityPins.taskIDs.contains(task.id)
        let visual = TaskVisualResolver.visual(for: task, groups: groups, overrides: taskIcons)
        let ringTint: Color = {
            if done { return AppColors.emerald }
            if overdue || priority == .high { return AppColors.crimson }
            if priority == .medium { return AppColors.luminousAmber }
            if priority == .low { return AppColors.electricIndigo }
            return theme.colorIdentity.accent
        }()
        let timeLabel: String = {
            if isUpcomingPreview {
                return task.day.formatted(.relative(presentation: .named).locale(AppLocale.arabic))
            }
            if let completedAt = task.completedAt, done {
                return completedAt.formatted(.dateTime.hour().minute().locale(AppLocale.arabic))
            }
            if showsDate || overdue {
                return task.day.formatted(.relative(presentation: .named).locale(AppLocale.arabic))
            }
            return task.createdAt.formatted(.dateTime.hour().minute().locale(AppLocale.arabic))
        }()

        return HStack(spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                    _ = ActivityProgressEngine.toggleTask(task, in: context)
                }
                try? context.save()
            } label: {
                ZStack {
                    if done {
                        Circle()
                            .fill(AppColors.emerald)
                            .frame(width: 24, height: 24)
                            .shadow(color: AppColors.emerald.opacity(0.45), radius: 5)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                    } else if isUpcomingPreview {
                        Circle()
                            .stroke(AppColors.secondaryText.opacity(0.65), style: StrokeStyle(lineWidth: 1.8, dash: [3, 3]))
                            .frame(width: 24, height: 24)
                    } else {
                        Circle()
                            .stroke(ringTint, lineWidth: 2.2)
                            .frame(width: 24, height: 24)
                            .shadow(color: ringTint.opacity(0.50), radius: 5)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "إلغاء إكمال \(task.title)" : "إكمال \(task.title)")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if !isUpcomingPreview {
                        Image(systemName: visual.symbol)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(done ? AppColors.secondaryText : visual.tint)
                    }

                    Text(isUpcomingPreview ? "مهمة قادمة: \(task.title)" : task.title)
                        .font(.subheadline.weight(.semibold))
                        .strikethrough(done, color: AppColors.secondaryText)
                        .foregroundStyle(done || isUpcomingPreview ? AppColors.secondaryText : Color.primary)
                        .lineLimit(1)

                    if pinned {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AppColors.electricIndigo)
                    }
                }

                HStack(spacing: 5) {
                    if priority != .none && !done {
                        Circle()
                            .fill(priority.color)
                            .frame(width: 6, height: 6)
                        Text(priority.title)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(priority.color)
                        Text("•")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    } else if isUpcomingPreview {
                        Text("قادمة")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                        Text("•")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    HStack(spacing: 2) {
                        Image(systemName: "clock")
                            .font(.system(size: 9.5))
                        Text(timeLabel)
                            .monospacedDigit()
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(overdue && !done ? AppColors.crimson : AppColors.secondaryText)
                    .environment(\.layoutDirection, .leftToRight)

                    if let group {
                        Text("•")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                        Text(group.name)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(group.color)
                            .lineLimit(1)
                    }

                    if let goalTitle {
                        Text("•")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                        Label(goalTitle, systemImage: "target")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.electricIndigo)
                            .lineLimit(1)
                    }
                }
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            if done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(AppColors.emerald)
            } else {
                Menu {
                    Button("تعديل", systemImage: "pencil") { activeSheet = .edit(task) }

                    Button(
                        pinned ? "إزالة من أولويات اليوم" : "إضافة إلى أولويات اليوم",
                        systemImage: pinned ? "flag.slash" : "flag"
                    ) {
                        setTaskPriorityPin(for: task.id, pinned: !pinned)
                    }

                    if !task.isDue() {
                        Button("ترحيل إلى اليوم", systemImage: "arrow.uturn.forward") {
                            withAnimation(.snappy) { task.carryOver() }
                            try? context.save()
                        }
                    }

                    Button("تسجيل سبب عدم التنفيذ / التأجيل", systemImage: "text.bubble") {
                        reflectionTargetTask = task
                    }

                    Divider()

                    Button("حذف", systemImage: "trash", role: .destructive) { delete(task) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.secondaryText)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .accessibilityLabel("خيارات \(task.title)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minHeight: 54)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(AppColors.cardBackground)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    isUpcomingPreview
                        ? AppColors.cardStroke.opacity(0.65)
                        : ringTint.opacity(done ? 0.20 : (colorScheme == .dark ? 0.30 : 0.34)),
                    lineWidth: 1
                )
        }
        .shadow(
            color: colorScheme == .dark ? .clear : ringTint.opacity(0.08),
            radius: 6,
            y: 2
        )
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        #if os(iOS)
        .onTapGesture { activeSheet = .edit(task) }
        #endif
        .contextMenu {
            Button("تعديل", systemImage: "pencil") { activeSheet = .edit(task) }

            Menu("الأيقونة", systemImage: visual.symbol) {
                ForEach(TaskIconLibrary.options) { option in
                    Button(option.title, systemImage: option.symbol) {
                        setTaskIcon(option.symbol, for: task.id)
                    }
                }
                Divider()
                Button("تلقائي حسب الاسم", systemImage: "wand.and.stars") {
                    setTaskIcon(nil, for: task.id)
                }
            }

            Button(
                pinned ? "إزالة من أولويات اليوم" : "إضافة إلى أولويات اليوم",
                systemImage: pinned ? "flag.slash" : "flag"
            ) {
                setTaskPriorityPin(for: task.id, pinned: !pinned)
            }
            if !task.isDue() {
                Button("ترحيل إلى اليوم", systemImage: "arrow.uturn.forward") {
                    withAnimation(.snappy) { task.carryOver() }
                    try? context.save()
                }
            }
            Divider()
            Button("حذف", systemImage: "trash", role: .destructive) { delete(task) }
        } preview: {
            taskPreviewCard(task)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { delete(task) } label: {
                Label("حذف", systemImage: "trash")
            }
            Button { activeSheet = .edit(task) } label: {
                Label("تعديل", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .swipeActions(edge: .leading) {
            Button {
                setTaskPriorityPin(for: task.id, pinned: !pinned)
            } label: {
                Label(pinned ? "إزالة" : "أولويات", systemImage: pinned ? "flag.slash" : "flag")
            }
            .tint(AppColors.electricIndigo)

            if !task.isDue() {
                Button {
                    withAnimation(.snappy) { task.carryOver() }
                    try? context.save()
                } label: {
                    Label("إلى اليوم", systemImage: "arrow.uturn.forward")
                }
                .tint(.orange)
            }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .sensoryFeedback(.selection, trigger: task.isDone)
        .accessibilityAction(named: "تعديل المهمة") {
            activeSheet = .edit(task)
        }
    }

    private func upcomingDayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInTomorrow(day) { return "غداً" }
        if let dayAfter = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: .now)),
           calendar.isDate(day, inSameDayAs: dayAfter) {
            return "بعد غد"
        }
        return day.formatted(
            .dateTime.weekday(.wide).day().month(.abbreviated).locale(AppLocale.arabic)
        )
    }

    private func rolloverOverdue() {
        withAnimation(.snappy) { overdue.forEach { $0.carryOver() } }
        try? context.save()
    }
    #endif

    private var priorityPins: DailyPriorityStore.Pins {
        DailyPriorityStore.decode(priorityData)
    }

    private var taskIcons: [UUID: String] {
        TaskIconStore.decode(iconData)
    }

    private func setTaskIcon(_ symbol: String?, for taskID: UUID) {
        var data = iconData
        TaskIconStore.setIcon(symbol, for: taskID, in: &data)
        withAnimation(.snappy) { iconData = data }
    }

    private func setTaskPriorityPin(for taskID: UUID, pinned: Bool) {
        var data = priorityData
        DailyPriorityStore.setTask(taskID, pinned: pinned, in: &data)
        withAnimation(.snappy) { priorityData = data }
    }

    // MARK: - macOS Adaptive 2-Pane Split Workspace

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 350 : 300
        let showSideInspector = showsInspector && sizeClass != .compact && selectedTask != nil

        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: AppSpacing.sm) {
                    macOSTasksAnalyticsStrip(sizeClass: sizeClass)
                    unifiedQuickAddAndProgress
                    HStack(spacing: AppSpacing.sm) {
                        scrollableScopeRail

                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                            TextField("بحث…", text: $searchText)
                                .textFieldStyle(.plain)
                                .font(.caption)
                            if !searchText.isEmpty {
                                Button {
                                    searchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption2)
                                        .foregroundStyle(AppColors.secondaryText)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .frame(width: 170)
                        .background(AppColors.secondarySurface, in: Capsule())
                        .overlay { Capsule().strokeBorder(AppColors.cardStroke, lineWidth: 0.8) }

                        if selectedGroupID != nil || onlyGoalLinked {
                            Button("إعادة تعيين") {
                                selectedGroupID = nil
                                onlyGoalLinked = false
                            }
                            .font(.caption)
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, AppSpacing.sm)

                Divider()

                if macViewMode == .table {
                    macOSTasksTableWorkspace
                } else {
                    // Multi-column table header
                    HStack(spacing: AppSpacing.sm) {
                        Text("الحالة")
                            .frame(width: 44, alignment: .center)
                        Text("المهمة")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("الهدف / الفئة")
                            .frame(width: 130, alignment: .leading)
                        Text("الاستحقاق")
                            .frame(width: 90, alignment: .trailing)
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.secondaryText)
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.vertical, 6)
                    .background(AppColors.secondarySurface.opacity(0.6))

                    Divider()

                    List {
                        listContent
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity)

            if showSideInspector, let task = selectedTask {
                Divider()
                TaskInspectorPane(
                    task: task,
                    allTasks: tasks,
                    goals: goals,
                    goalLinks: goalLinks,
                    currentPriority: priorityByTaskID[task.id] ?? .none,
                    isPinnedPriority: priorityPins.taskIDs.contains(task.id),
                    onTogglePriorityPin: {
                        let pinned = priorityPins.taskIDs.contains(task.id)
                        setTaskPriorityPin(for: task.id, pinned: !pinned)
                    },
                    onEdit: { activeSheet = .edit(task) },
                    onDelete: { delete(task) },
                    onClose: { withAnimation(.snappy) { showsInspector = false } }
                )
                .frame(width: inspectorWidth)
                .frame(maxHeight: .infinity)
                .background(AppColors.secondarySurface)
            }
        }
    }

    private var macViewMode: MacTasksDisplayMode {
        MacTasksDisplayMode(rawValue: macViewModeRaw) ?? .list
    }

    private var filteredTableRows: [TaskTableRowModel] {
        let base = TasksTableEngine.buildRows(
            tasks: applySecondaryFilters(tasks),
            goals: goals,
            links: goalLinks,
            priorities: priorityByTaskID
        )
        let filtered = TasksTableEngine.filter(
            base,
            statusFilter: tableStatusFilter,
            priorityFilter: tablePriorityFilter,
            dateFilter: tableDateFilter,
            searchQuery: debouncedSearchText
        )
        return filtered.sorted(using: tableSortOrder)
    }

    private var macOSTasksTableWorkspace: some View {
        let rows = filteredTableRows

        return VStack(spacing: 0) {
            HStack(spacing: AppSpacing.sm) {
                Picker("الحالة", selection: $tableStatusFilter) {
                    ForEach(TaskTableStatusFilter.allCases) { status in
                        Text(status.rawValue).tag(status)
                    }
                }
                .labelsHidden()
                .frame(width: 130)

                Picker("الأولوية", selection: $tablePriorityFilter) {
                    Text("كل الأولويات").tag(Optional<TaskPriority>.none)
                    ForEach(TaskPriority.allCases) { p in
                        Text(p.title).tag(Optional(p))
                    }
                }
                .labelsHidden()
                .frame(width: 120)

                Picker("التاريخ", selection: $tableDateFilter) {
                    ForEach(TaskTableDateFilter.allCases) { df in
                        Text(df.rawValue).tag(df)
                    }
                }
                .labelsHidden()
                .frame(width: 130)

                Spacer()

                Menu {
                    ForEach(TasksTableColumn.allCases) { col in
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

                    Button("ترحيل لليوم") {
                        pendingBulkAction = .rescheduleToday(tableSelection)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("ترحيل لغداً") {
                        pendingBulkAction = .rescheduleTomorrow(tableSelection)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Menu("تعيين الأولوية") {
                        ForEach(TaskPriority.allCases) { p in
                            Button(p.title) {
                                pendingBulkAction = .setPriority(p, tableSelection)
                            }
                        }
                    }
                    .controlSize(.small)

                    Spacer()

                    if tableSelection.count == 1, let singleID = tableSelection.first {
                        Button("فتح التفاصيل") {
                            selectedTaskID = singleID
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
                TableColumn("العنوان", value: \.title) { row in
                    HStack(spacing: 6) {
                        Image(systemName: row.isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(row.isDone ? AppColors.emerald : AppColors.secondaryText)
                        Text(row.title)
                            .strikethrough(row.isDone, color: AppColors.secondaryText)
                            .lineLimit(1)
                    }
                    .draggable(PlannerDragPayload(
                        entityID: row.id,
                        kind: .task,
                        title: row.title,
                        knownDurationMinutes: row.knownDurationMinutes,
                        currentStartMinute: row.scheduledStartMinute,
                        isDone: row.isDone
                    ))
                    .contextMenu {
                        if let task = tasks.first(where: { $0.id == row.id }) {
                            Button("فتح التفاصيل في Inspector", systemImage: "sidebar.right") {
                                selectedTaskID = task.id
                                showsInspector = true
                            }
                            Button("تعديل", systemImage: "pencil") {
                                activeSheet = .edit(task)
                            }
                            if !task.isDue() {
                                Button("ترحيل إلى اليوم", systemImage: "arrow.uturn.forward") {
                                    withAnimation(.snappy) { task.carryOver() }
                                    try? context.save()
                                }
                            }
                        }
                    }
                }
                .width(min: 180, ideal: 260)

                if visibleTableColumns.contains(.status) {
                    TableColumn("الحالة", value: \.statusRank) { row in
                        Text(row.statusTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(row.isDone ? AppColors.emerald : (row.isOverdue ? AppColors.crimson : AppColors.secondaryText))
                    }
                    .width(min: 80, ideal: 100)
                }

                if visibleTableColumns.contains(.priority) {
                    TableColumn("الأولوية", value: \.priorityRaw) { row in
                        let p = TaskPriority(rawValue: row.priorityRaw) ?? .none
                        Text(row.priorityTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(p == .none ? AppColors.secondaryText : p.color)
                    }
                    .width(min: 70, ideal: 90)
                }

                if visibleTableColumns.contains(.dueDate) {
                    TableColumn("تاريخ الاستحقاق", value: \.dueDate) { row in
                        Text(row.dueDate, format: .dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(row.isOverdue ? AppColors.crimson : AppColors.secondaryText)
                    }
                    .width(min: 90, ideal: 110)
                }

                if visibleTableColumns.contains(.linkedGoal) {
                    TableColumn("الهدف المرتبط", value: \.linkedGoalTitle) { row in
                        Text(row.linkedGoalTitle)
                            .font(.caption)
                            .foregroundStyle(row.linkedGoalTitle == "—" ? AppColors.secondaryText : AppColors.electricIndigo)
                            .lineLimit(1)
                    }
                    .width(min: 110, ideal: 150)
                }

                if visibleTableColumns.contains(.createdAt) {
                    TableColumn("تاريخ الإنشاء", value: \.createdAt) { row in
                        Text(row.createdAt, format: .dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    .width(min: 90, ideal: 110)
                }
            }
        }
    }

    private func executeBulkAction(_ action: TaskBulkAction) {
        switch action {
        case .rescheduleToday(let ids):
            TasksTableEngine.applyBulkReschedule(
                to: Calendar.current.startOfDay(for: .now),
                taskIDs: ids,
                tasks: tasks,
                in: context
            )
        case .rescheduleTomorrow(let ids):
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
            TasksTableEngine.applyBulkReschedule(
                to: tomorrow,
                taskIDs: ids,
                tasks: tasks,
                in: context
            )
        case .setPriority(let priority, let ids):
            TasksTableEngine.applyBulkPriority(priority, to: ids, in: context)
        }
        tableSelection.removeAll()
    }

    private func macOSTasksAnalyticsStrip(sizeClass: MacWorkspaceSizeClass) -> some View {
        let progress = tasks.progress()
        let pct = progress.total == 0 ? 0 : Int((progress.fraction * 100).rounded())
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: .now)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: todayStart) ?? todayStart
        let scheduledThisWeek = tasks.filter { !$0.isDone && $0.day >= todayStart && $0.day <= weekEnd }.count
        let highCount = tasks.filter { !$0.isDone && (priorityByTaskID[$0.id] == .high) }.count
        let medCount = tasks.filter { !$0.isDone && (priorityByTaskID[$0.id] == .medium) }.count
        let goalLinkedCount = Set(goalLinks.map(\.taskID)).intersection(Set(tasks.filter { !$0.isDone }.map(\.id))).count
        let completedTodayCount = today.filter(\.isDone).count

        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: sizeClass == .compact ? 160 : 145), spacing: AppSpacing.sm)],
            spacing: AppSpacing.sm
        ) {
            // 1. Today Completion Ring
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: progress.total == 0 ? 0.08 : max(0.05, progress.fraction))
                        .stroke(
                            AngularGradient(
                                colors: theme.colorIdentity.rainbowProgressColors + [theme.colorIdentity.accent],
                                center: .center,
                                startAngle: .degrees(-90),
                                endAngle: .degrees(270)
                            ),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Text("\(pct)٪")
                        .font(.caption2.weight(.bold).monospacedDigit())
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 1) {
                    Text("إنجاز اليوم")
                        .font(.caption.weight(.bold))
                    Text("\(progress.done)/\(progress.total)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 10, cornerRadius: 14, glowTint: theme.colorIdentity.accent)

            // 2. Priority Distribution
            HStack(spacing: 10) {
                IconTile(systemImage: "flag.fill", tint: AppColors.luminousAmber, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("عالية \(highCount) · متوسطة \(medCount)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .lineLimit(1)
                    Text("توزيع الأولويات")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 10, cornerRadius: 14, glowTint: AppColors.luminousAmber)

            // 3. Linked to Goals
            HStack(spacing: 10) {
                IconTile(systemImage: "target", tint: AppColors.goalPlum, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(goalLinkedCount)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                    Text("مرتبطة بالأهداف")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 10, cornerRadius: 14, glowTint: AppColors.goalPlum)

            // 4. Scheduled This Week
            HStack(spacing: 10) {
                IconTile(systemImage: "calendar", tint: AppColors.electricIndigo, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(scheduledThisWeek)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                    Text("مجدولة هذا الأسبوع")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 10, cornerRadius: 14, glowTint: AppColors.electricIndigo)

            // 5. Overdue Tasks with Rollover Action
            HStack(spacing: 8) {
                IconTile(systemImage: "exclamationmark.circle.fill", tint: overdue.isEmpty ? AppColors.secondaryText : AppColors.crimson, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(overdue.count)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(overdue.isEmpty ? .primary : AppColors.crimson)
                    if overdue.isEmpty {
                        Text("متأخرة")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    } else {
                        Button("ترحيل لليوم") {
                            withAnimation(.snappy) { overdue.forEach { $0.carryOver() } }
                            try? context.save()
                        }
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppColors.crimson)
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 10, cornerRadius: 14, glowTint: overdue.isEmpty ? AppColors.secondaryText : AppColors.crimson)

            // 6. Completed Today
            HStack(spacing: 10) {
                IconTile(systemImage: "checkmark.seal.fill", tint: AppColors.emerald, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(completedTodayCount)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.emerald)
                    Text("مكتملة اليوم")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 10, cornerRadius: 14, glowTint: AppColors.emerald)
        }
    }
    #endif

    // MARK: - Shared List Content

    @ViewBuilder
    private var listContent: some View {
        if isSearching {
            if searchResults.isEmpty {
                SearchEmptyStateView(query: searchText) {
                    searchText = ""
                }
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(searchResults) { task in
                        row(task, showsDate: !task.isDue())
                    }
                } header: {
                    Text("نتائج البحث").textCase(nil)
                }
            }
        } else {
            switch scope {
            case .today:
                if !overdue.isEmpty {
                    Section {
                        ForEach(overdue) { task in
                            row(task, showsDate: true)
                        }
                    } header: {
                        HStack {
                            SectionHeader(
                                title: "متأخرة",
                                systemImage: "exclamationmark.circle.fill",
                                tint: AppColors.crimson,
                                count: overdue.count
                            )
                            Spacer()
                            Button("ترحيل لليوم") {
                                withAnimation(.snappy) { overdue.forEach { $0.carryOver() } }
                                try? context.save()
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.borderless)
                        }
                        .textCase(nil)
                    }
                }

                let buckets = GroupBucketing.buckets(today, groups: groups) { $0.groupID }
                if buckets.isEmpty {
                    Section {
                        Text("لا توجد مهام لليوم ضمن هذا الفلتر.")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                    } header: {
                        SectionHeader(title: "اليوم", systemImage: "sun.max.fill", tint: AppColors.electricIndigo)
                    }
                } else {
                    ForEach(buckets) { bucket in
                        Section {
                            ForEach(bucket.items) { task in
                                row(task)
                            }
                        } header: {
                            GroupSectionHeader(group: bucket.group, hidesWhenOnlyUngrouped: buckets.count == 1)
                        }
                    }
                }

            case .overdue:
                if overdue.isEmpty {
                    Section {
                        Text("لا توجد مهام متأخرة.")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                } else {
                    Section {
                        ForEach(overdue) { task in
                            row(task, showsDate: true)
                        }
                    } header: {
                        HStack {
                            SectionHeader(title: "متأخرة", tint: AppColors.crimson, count: overdue.count)
                            Spacer()
                            Button("ترحيل الكل لليوم") {
                                withAnimation(.snappy) { overdue.forEach { $0.carryOver() } }
                                try? context.save()
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.borderless)
                        }
                    }
                }

            case .upcoming:
                if upcoming.isEmpty {
                    Section {
                        Text("لا توجد مهام قادمة.")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                } else {
                    Section {
                        ForEach(upcoming) { task in
                            row(task, showsDate: true)
                        }
                    } header: {
                        SectionHeader(title: "قادمة", systemImage: "calendar", tint: AppColors.signalTeal, count: upcoming.count)
                    }
                }

            case .completed:
                if completedTasks.isEmpty {
                    Section {
                        Text("لا توجد مهام منجزة بعد.")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                } else {
                    Section {
                        ForEach(completedTasks) { task in
                            row(task, showsDate: true)
                        }
                    } header: {
                        SectionHeader(title: "منجزة", systemImage: "checkmark.seal.fill", tint: AppColors.emerald, count: completedTasks.count)
                    }
                }

            case .all:
                if allFilteredTasks.isEmpty {
                    Section {
                        Text("لا توجد مهام مطابقة للتصفية.")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                } else {
                    let buckets = GroupBucketing.buckets(allFilteredTasks, groups: groups) { $0.groupID }
                    ForEach(buckets) { bucket in
                        Section {
                            ForEach(bucket.items) { task in
                                row(task, showsDate: !task.isDue())
                            }
                        } header: {
                            GroupSectionHeader(group: bucket.group, hidesWhenOnlyUngrouped: buckets.count == 1)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Unified Quick Add + Progress + Scope Rail

    private var unifiedQuickAddAndProgress: some View {
        let progress = tasks.progress()
        let tint = progress.isComplete ? AppColors.emerald : AppColors.electricIndigo

        return VStack(spacing: 0) {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: "plus.circle.fill")
                    .font(.body)
                    .foregroundStyle(AppColors.accent)

                TextField("أضف مهمة سريعة لليوم…", text: $quickTitle)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .focused($quickAddFocused)
                    .submitLabel(.done)
                    .onSubmit(addQuickTask)

                if !trimmedQuickTitle.isEmpty {
                    Button("إضافة", action: addQuickTask)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.mini)
                        .transition(.scale.combined(with: .opacity))
                } else if progress.total > 0 {
                    Text("\(progress.done)/\(progress.total)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(tint)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            if progress.total > 0 {
                ProgressBar(fraction: progress.fraction, tint: tint, height: 3)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
            }
        }
        .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
        .animation(.snappy(duration: 0.2), value: trimmedQuickTitle.isEmpty)
    }

    private var scrollableScopeRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(TaskScope.allCases) { item in
                    let isSelected = scope == item
                    let count = scopeCount(for: item)
                    let badgeColor: Color = (item == .overdue && count > 0) ? AppColors.crimson : (isSelected ? .white.opacity(0.9) : AppColors.secondaryText)

                    Button {
                        withAnimation(.snappy) { scope = item }
                    } label: {
                        HStack(spacing: 5) {
                            Text(item.rawValue)
                                .font(.caption.weight(.semibold))
                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .foregroundStyle(badgeColor)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(
                                        isSelected ? Color.white.opacity(0.22) : AppColors.cardBackground,
                                        in: Capsule()
                                    )
                            }
                        }
                        .foregroundStyle(isSelected ? .white : AppColors.secondaryText)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? AppColors.accent : AppColors.secondarySurface,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Helpers

    private func applySecondaryFilters(_ input: [DailyTask]) -> [DailyTask] {
        var result = input
        if let selectedGroupID {
            result = result.filter { $0.groupID == selectedGroupID }
        }
        if onlyGoalLinked {
            let linkedIDs = Set(goalLinks.map(\.taskID))
            result = result.filter { linkedIDs.contains($0.id) }
        }
        let priorities = priorityByTaskID
        switch sortOrder {
        case .dueDate:
            result.sort {
                if $0.day != $1.day { return $0.day < $1.day }
                let left = priorities[$0.id]?.rawValue ?? 0
                let right = priorities[$1.id]?.rawValue ?? 0
                if left != right { return left > right }
                return $0.createdAt < $1.createdAt
            }
        case .newest:
            result.sort { $0.createdAt > $1.createdAt }
        }
        return result
    }

    private var priorityByTaskID: [UUID: TaskPriority] {
        Dictionary(
            taskMetas.map { ($0.taskID, $0.priority) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private func showsRowSelection(_ selected: Bool) -> Bool {
        #if os(macOS)
        selected
        #else
        false
        #endif
    }

    private func addQuickTask() {
        guard !trimmedQuickTitle.isEmpty else { return }
        let targetDay: Date = {
            if scope == .upcoming || quickAddTomorrow {
                return Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
            }
            return .now
        }()
        withAnimation(.snappy) {
            let task = DailyTask(title: trimmedQuickTitle, day: targetDay, groupID: selectedGroupID)
            context.insert(task)
            selectedTaskID = task.id
            quickTitle = ""
        }
        try? context.save()
        quickAddFocused = true
    }

    private func taskDragPayload(for task: DailyTask) -> PlannerDragPayload {
        let meta = TaskPlanMetaStore.load(for: task.id)
        return PlannerDragPayload(
            entityID: task.id,
            kind: .task,
            title: task.title,
            knownDurationMinutes: meta.estimatedMinutes,
            currentStartMinute: meta.reminderMinutes,
            isDone: task.isDone
        )
    }

    private func row(_ task: DailyTask, showsDate: Bool = false) -> some View {
        TaskRow(
            task: task,
            showsDate: showsDate,
            goalTitle: GoalLinkService.goal(for: task, goals: goals, links: goalLinks)?.title,
            priority: priorityByTaskID[task.id] ?? .none,
            isSelected: showsRowSelection(selectedTask?.id == task.id)
        )
        #if os(macOS)
        .draggable(taskDragPayload(for: task))
        #endif
        .onTapGesture {
            #if os(macOS)
            selectedTaskID = task.id
            #else
            activeSheet = .edit(task)
            #endif
        }
        .contextMenu {
            Button("تعديل", systemImage: "pencil") { activeSheet = .edit(task) }
            if !task.isDue() {
                Button("ترحيل إلى اليوم", systemImage: "arrow.uturn.forward") {
                    withAnimation(.snappy) { task.carryOver() }
                    try? context.save()
                }
            }
            Button("تسجيل سبب عدم التنفيذ / التأجيل", systemImage: "text.bubble") {
                reflectionTargetTask = task
            }
            Button("حذف", systemImage: "trash", role: .destructive) { delete(task) }
        } preview: {
            taskPreviewCard(task)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { delete(task) } label: {
                Label("حذف", systemImage: "trash")
            }
            Button { activeSheet = .edit(task) } label: {
                Label("تعديل", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .swipeActions(edge: .leading) {
            if !task.isDue() {
                Button {
                    withAnimation(.snappy) { task.carryOver() }
                    try? context.save()
                } label: {
                    Label("إلى اليوم", systemImage: "arrow.uturn.forward")
                }
                .tint(.orange)
            }
        }
    }

    private func taskPreviewCard(_ task: DailyTask) -> some View {
        let goalTitle = GoalLinkService.goal(for: task, goals: goals, links: goalLinks)?.title
        let priority = priorityByTaskID[task.id] ?? .none
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.isDone ? AppColors.emerald : AppColors.electricIndigo)
                Text(task.title)
                    .font(AppTypography.rowTitle)
                    .lineLimit(3)
            }
            HStack(spacing: 8) {
                DeadlinePill(
                    text: task.day.formatted(.relative(presentation: .named)),
                    systemImage: "calendar",
                    tone: task.isDone ? .completed : (task.isOverdue() ? .overdue : .normal)
                )
                if priority != .none {
                    Label(priority.title, systemImage: priority.systemImage)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(priority.color)
                }
            }
            if let goalTitle {
                Label(goalTitle, systemImage: "target")
                    .font(.caption)
                    .foregroundStyle(AppColors.electricIndigo)
            }
        }
        .padding(AppSpacing.md)
        .frame(width: 280, alignment: .leading)
        .background(AppColors.cardBackground)
    }

    private var emptyState: some View {
        EmptyStateView(
            title: "لا توجد مهام بعد",
            systemImage: "checklist",
            description: "ابدأ بمهمة صغيرة واحدة، وأنجزها اليوم.",
            actionTitle: "إضافة مهمة",
            action: { activeSheet = .add }
        )
    }

    private func delete(_ task: DailyTask) {
        let goalID = GoalLinkService.goalID(for: task, in: goalLinks)
        let snapshot = DeletedTaskSnapshot(
            task,
            goalID: goalID,
            priority: TaskPriorityService.priority(for: task.id, in: context)
        )

        withAnimation(.snappy) {
            GoalLinkService.removeLinks(forTaskID: task.id, from: goalLinks, in: context)
            TaskPriorityService.remove(for: task.id, in: context)
            ActivityProgressEngine.cleanupOrphansForDeletedTask(id: task.id)
            context.delete(task)
            deletedTask = snapshot
        }
        try? context.save()
        WidgetSync.refresh(in: context)

        hideUndoTask?.cancel()
        hideUndoTask = Task {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { deletedTask = nil }
        }
    }

    private func undoDelete(_ snapshot: DeletedTaskSnapshot) {
        hideUndoTask?.cancel()
        _ = snapshot.restore(in: context)
        try? context.save()
        withAnimation(.snappy) { deletedTask = nil }
    }
}

#if os(macOS)
private struct TaskInspectorPane: View {
    @Environment(\.modelContext) private var context
    let task: DailyTask
    let allTasks: [DailyTask]
    let goals: [Goal]
    let goalLinks: [GoalTaskLink]
    let currentPriority: TaskPriority
    let isPinnedPriority: Bool
    let onTogglePriorityPin: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void

    @State private var showsGoalPicker = false
    @State private var goalAssignment = TaskGoalAssignment(originalGoalID: nil)

    private var linkedGoal: Goal? {
        GoalLinkService.goal(for: task, goals: goals, links: goalLinks)
    }

    var body: some View {
        MacInspectorShell(
            title: "تفاصيل المهمة",
            subtitle: task.isDone ? "منجزة" : (task.isOverdue() ? "متأخرة" : "قيد التنفيذ"),
            systemImage: "checklist",
            onClose: onClose
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack {
                    Spacer()
                    Button("تعديل", action: onEdit)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }

                Text(task.title)
                    .font(AppTypography.sectionTitle)
                    .strikethrough(task.isDone, color: AppColors.secondaryText)

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy) {
                            _ = ActivityProgressEngine.toggleTask(task, in: context)
                        }
                        try? context.save()
                    } label: {
                        Label(
                            task.isDone ? "منجزة" : "إكمال المهمة",
                            systemImage: task.isDone ? "checkmark.circle.fill" : "circle"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button(action: onTogglePriorityPin) {
                        Image(systemName: isPinnedPriority ? "flag.fill" : "flag")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(isPinnedPriority ? AppColors.luminousAmber : AppColors.secondaryText)
                            .frame(width: 38, height: 36)
                            .background(
                                isPinnedPriority ? AppColors.luminousAmber.opacity(0.16) : AppColors.secondarySurface,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(isPinnedPriority ? "إزالة من أولويات اليوم" : "تثبيت في أولويات اليوم")
                }

                // Priority Quick Picker
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("الأولوية")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)

                    HStack(spacing: 6) {
                        ForEach(TaskPriority.allCases) { p in
                            let selected = currentPriority.rawValue == p.rawValue
                            Button {
                                TaskPriorityService.set(p, for: task.id, in: context)
                                try? context.save()
                            } label: {
                                Text(p.title)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(selected ? .white : AppColors.secondaryText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(selected ? p.color : AppColors.secondarySurface, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .appCard(padding: 12)

                // Schedule & Quick Reschedule
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    LabeledContent("الموعد") {
                        Text(task.day, format: .dateTime.weekday(.abbreviated).day().month(.wide).locale(AppLocale.arabic))
                            .font(.caption.weight(.semibold))
                    }

                    HStack(spacing: 6) {
                        rescheduleChip("اليوم", offsetDays: 0)
                        rescheduleChip("غداً", offsetDays: 1)
                        rescheduleChip("الأسبوع القادم", offsetDays: 7)
                    }
                }
                .appCard(padding: 12)

                // Goal Link
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Text("الهدف المرتبط")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)

                    if let linkedGoal {
                        let goalProg = linkedGoal.progress(tasks: allTasks, links: goalLinks)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: "target")
                                    .foregroundStyle(AppColors.electricIndigo)
                                Text(linkedGoal.title)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(2)
                                Spacer()
                                if goalProg.total > 0 {
                                    Text("\(goalProg.done)/\(goalProg.total)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(AppColors.electricIndigo)
                                }
                            }
                            if goalProg.total > 0 {
                                ProgressBar(fraction: goalProg.fraction, tint: AppColors.electricIndigo, height: 5)
                            }
                        }
                    } else {
                        Text("غير مرتبطة بهدف")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    if !goals.isEmpty {
                        Button(linkedGoal == nil ? "ربط بهدف" : "تغيير أو فك الربط") {
                            let current = GoalLinkService.goalID(for: task, in: goalLinks)
                            goalAssignment = TaskGoalAssignment(originalGoalID: current)
                            showsGoalPicker = true
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
                .appCard(padding: 12)

                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("أُنشئت") {
                        Text(task.createdAt, format: .dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
                    }
                    if let completedAt = task.completedAt {
                        LabeledContent("أُنجزت") {
                            Text(completedAt, format: .dateTime.day().month(.abbreviated).locale(AppLocale.arabic))
                        }
                    }
                }
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
                .appCard(padding: 12)

                Button("حذف المهمة", role: .destructive, action: onDelete)
                    .font(.caption)
                    .foregroundStyle(AppColors.danger)
                    .buttonStyle(.borderless)
            }
            .padding(AppSpacing.md)
        }
        .onChange(of: task.id) { _, _ in
            showsGoalPicker = false
        }
        .sheet(isPresented: $showsGoalPicker) {
            GoalPickerView(assignment: $goalAssignment, taskTitle: task.title)
                .onDisappear {
                    if goalAssignment.hasChanges {
                        GoalLinkService.setGoal(
                            goalAssignment.selectedGoalID,
                            for: task,
                            in: context,
                            links: goalLinks
                        )
                        try? context.save()
                    }
                }
        }
    }

    private func rescheduleChip(_ title: String, offsetDays: Int) -> some View {
        Button {
            withAnimation(.snappy) {
                task.day = Calendar.current.date(byAdding: .day, value: offsetDays, to: .now) ?? .now
            }
            try? context.save()
        } label: {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AppColors.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(AppColors.accent.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
#endif

#if os(iOS)
private struct TasksGlassSurface<S: InsettableShape>: ViewModifier {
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
