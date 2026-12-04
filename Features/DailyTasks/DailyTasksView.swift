import SwiftUI
import SwiftData

private enum TaskSheet: Identifiable {
    case add
    case edit(DailyTask)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let task): task.id.uuidString
        }
    }
}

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
    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query(sort: \ItemGroup.sortOrder) private var groups: [ItemGroup]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var goalLinks: [GoalTaskLink]
    @Query private var taskMetas: [TaskMeta]

    @AppStorage(DailyPriorityStore.storageKey) private var priorityData: Data = Data()

    @State private var quickTitle = ""
    @State private var activeSheet: TaskSheet?
    @State private var showsGroups = false
    @State private var showsGoals = false
    @State private var showsInspector = true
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
    @Namespace private var scopeNamespace
    @FocusState private var quickAddFocused: Bool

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
            if tasks.isEmpty {
                emptyState
            } else {
                #if os(macOS)
                GeometryReader { geo in
                    macOSWorkspace(sizeClass: MacWorkspaceSizeClass(width: geo.size.width))
                }
                #else
                iPhoneWorkspace
                #endif
            }
        }
        .searchable(text: $searchText, prompt: "ابحث في المهام")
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
        .appScreenBackground()
        .appNativeNavigation(AppSection.tasks.title, displayMode: .inline)
        .toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .topBarLeading) {
                Button { showsGoals = true } label: {
                    Label("الأهداف", systemImage: "target")
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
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
                } label: {
                    Label("تصفية", systemImage: (onlyGoalLinked || selectedGroupID != nil) ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
            }
            #else
            ToolbarItemGroup(placement: .primaryAction) {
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

                Button { activeSheet = .add } label: {
                    Label("مهمة جديدة", systemImage: "plus")
                }
            }
            #endif
        }
        .sheet(item: $activeSheet) { sheet in
            Group {
                switch sheet {
                case .add: AddEditTaskView()
                case .edit(let task): AddEditTaskView(task: task)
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

    private var iPhoneWorkspace: some View {
        VStack(spacing: 0) {
            taskCommandDeck
                .padding(.horizontal, AppSpacing.md)
                .padding(.top, 6)
                .padding(.bottom, 8)

            if hasActiveFilters {
                activeFilterRail
                    .padding(.bottom, 6)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            List {
                iPhoneListContent
            }
            .listStyle(.plain)
            .listSectionSpacing(.compact)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .animation(.snappy, value: hasActiveFilters)
        }
    }

    /// سطح أوامر واحد: إضافة سريعة، نطاقات، وتقدّم — بدل ثلاث بطاقات منفصلة.
    private var taskCommandDeck: some View {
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
                        .environment(\.layoutDirection, .leftToRight)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            if !isSearching {
                Rectangle()
                    .fill(AppColors.cardStroke.opacity(0.8))
                    .frame(height: 1)
                    .padding(.horizontal, 12)

                iPhoneScopeRail
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
            }

            if progress.total > 0 {
                ProgressBar(fraction: progress.fraction, tint: tint, height: 3)
                    .clipShape(Capsule())
            }
        }
        .background(AppColors.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
        .animation(.snappy(duration: 0.2), value: trimmedQuickTitle.isEmpty)
        .animation(.snappy, value: isSearching)
    }

    private var iPhoneScopeRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(TaskScope.allCases) { item in
                    let isSelected = scope == item
                    let count = scopeCount(for: item)

                    Button {
                        withAnimation(.snappy(duration: 0.24)) { scope = item }
                    } label: {
                        HStack(spacing: 5) {
                            Text(item.rawValue)
                                .font(.caption.weight(.semibold))

                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .foregroundStyle(
                                        isSelected
                                            ? Color.white.opacity(0.85)
                                            : (item == .overdue ? AppColors.crimson : AppColors.secondaryText)
                                    )
                            }
                        }
                        .foregroundStyle(isSelected ? .white : AppColors.secondaryText)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(AppColors.accent)
                                    .matchedGeometryEffect(id: "taskScopeSelection", in: scopeNamespace)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4)
        }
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
            .padding(.horizontal, AppSpacing.screenPadding)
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
                    ForEach(searchResults) { task in
                        iPhoneTaskRow(task, showsDate: !task.isDue())
                    }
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
                ForEach(overdue) { task in
                    iPhoneTaskRow(task, showsDate: true)
                }
            } header: {
                iPhoneSectionHeader(
                    title: "متأخرة",
                    systemImage: "exclamationmark.circle.fill",
                    tint: AppColors.crimson,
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
                    message: overdue.isEmpty ? "أضف مهمة واحدة وابدأ." : "المهام المتأخرة أعلاه تنتظرك.",
                    systemImage: overdue.isEmpty ? "sun.max.fill" : "checkmark.seal.fill",
                    tint: overdue.isEmpty ? AppColors.electricIndigo : AppColors.emerald
                )
            } else {
                ForEach(pendingToday) { task in
                    iPhoneTaskRow(task)
                }
            }
        } header: {
            iPhoneSectionHeader(
                title: "اليوم",
                systemImage: "sun.max.fill",
                tint: AppColors.electricIndigo,
                count: pendingToday.count
            )
        }

        if !doneToday.isEmpty {
            Section {
                Button {
                    withAnimation(.snappy) { showsDoneToday.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(AppColors.emerald)

                        Text("\(doneToday.count) مهام منجزة اليوم")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppColors.secondaryText)

                        Spacer(minLength: 4)

                        Text(showsDoneToday ? "إخفاء" : "عرض")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppColors.emerald)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

                if showsDoneToday {
                    ForEach(doneToday) { task in
                        iPhoneTaskRow(task)
                    }
                }
            }
        }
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
                ForEach(overdue) { task in
                    iPhoneTaskRow(task, showsDate: true)
                }
            }
        } header: {
            iPhoneSectionHeader(
                title: "متأخرة",
                systemImage: "exclamationmark.circle.fill",
                tint: AppColors.crimson,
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
                    tint: AppColors.signalTeal
                )
            } header: {
                iPhoneSectionHeader(
                    title: "قادمة",
                    systemImage: "calendar",
                    tint: AppColors.signalTeal,
                    count: 0
                )
            }
        } else {
            ForEach(days, id: \.self) { day in
                let dayTasks = buckets[day] ?? []
                Section {
                    ForEach(dayTasks) { task in
                        iPhoneTaskRow(task)
                    }
                } header: {
                    iPhoneSectionHeader(
                        title: upcomingDayTitle(day),
                        systemImage: "calendar",
                        tint: AppColors.signalTeal,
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
                ForEach(completedTasks) { task in
                    iPhoneTaskRow(task, showsDate: true)
                }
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
                ForEach(allFilteredTasks) { task in
                    iPhoneTaskRow(task, showsDate: !task.isDue())
                }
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
            SectionHeader(
                title: title,
                systemImage: systemImage,
                tint: tint,
                count: count
            )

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
        .padding(.top, 10)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.screenBackground)
        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 16))
    }

    private func iPhoneEmptyScopeRow(
        title: String,
        message: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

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
        .padding(.vertical, 12)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private func iPhoneTaskRow(_ task: DailyTask, showsDate: Bool = false) -> some View {
        let done = task.isDone
        let overdue = task.isOverdue()
        let goalTitle = GoalLinkService.goal(for: task, goals: goals, links: goalLinks)?.title
        let group = task.groupID.flatMap { id in groups.first { $0.id == id } }
        let pinned = priorityPins.taskIDs.contains(task.id)
        let tint: Color = done
            ? AppColors.emerald
            : (overdue ? AppColors.crimson : (goalTitle != nil ? AppColors.electricIndigo : AppColors.brightTeal))
        let showsDatePill = showsDate || overdue
        let hasMeta = showsDatePill || goalTitle != nil || group != nil || done

        return VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                CompletionButton(isDone: done, tint: tint) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                        task.toggle()
                    }
                    try? context.save()
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(task.title)
                            .font(.subheadline.weight(.semibold))
                            .strikethrough(done, color: AppColors.secondaryText)
                            .foregroundStyle(done ? AppColors.secondaryText : Color.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        if pinned {
                            Image(systemName: "flag.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(AppColors.electricIndigo)
                                .accessibilityLabel("من أولويات اليوم")
                        }

                        Spacer(minLength: 0)
                    }

                    if hasMeta {
                        HStack(spacing: 6) {
                            if showsDatePill {
                                DeadlinePill(
                                    text: task.day.formatted(
                                        .relative(presentation: .named).locale(AppLocale.arabic)
                                    ),
                                    systemImage: "calendar",
                                    tone: done ? .completed : (overdue ? .overdue : .normal)
                                )
                            }

                            if let group {
                                HStack(spacing: 3) {
                                    Image(systemName: group.icon)
                                        .font(.caption2)
                                    Text(group.name)
                                        .font(.caption2.weight(.medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(group.color)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(group.color.opacity(0.10), in: Capsule())
                            }

                            if let goalTitle {
                                HStack(spacing: 3) {
                                    Image(systemName: "target")
                                        .font(.caption2.weight(.semibold))
                                    Text(goalTitle)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(AppColors.electricIndigo)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(AppColors.electricIndigo.opacity(0.10), in: Capsule())
                            }

                            if done, let completedAt = task.completedAt {
                                Text(completedAt.formatted(
                                    .dateTime.hour().minute().locale(AppLocale.arabic)
                                ))
                                .font(.caption2.weight(.medium).monospacedDigit())
                                .foregroundStyle(AppColors.emerald)
                                .environment(\.layoutDirection, .leftToRight)
                            }

                            Spacer(minLength: 0)
                        }
                        .lineLimit(1)
                    }
                }

                Image(systemName: "chevron.forward")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AppColors.secondaryText.opacity(0.45))
                    .padding(.top, 14)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            #if os(iOS)
            .onTapGesture { activeSheet = .edit(task) }
            #endif

            Rectangle()
                .fill(AppColors.cardStroke.opacity(0.7))
                .frame(height: 1)
                .padding(.leading, 52)
        }
        .contextMenu {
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
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .sensoryFeedback(.selection, trigger: task.isDone)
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

    private var priorityPins: DailyPriorityStore.Pins {
        DailyPriorityStore.decode(priorityData)
    }

    private func setTaskPriorityPin(for taskID: UUID, pinned: Bool) {
        var data = priorityData
        DailyPriorityStore.setTask(taskID, pinned: pinned, in: &data)
        withAnimation(.snappy) { priorityData = data }
    }

    // MARK: - macOS Adaptive 2-Pane Split Workspace

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 340 : 296
        let showSideInspector = showsInspector && sizeClass != .compact && selectedTask != nil

        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: AppSpacing.sm) {
                    unifiedQuickAddAndProgress
                    HStack(spacing: AppSpacing.sm) {
                        scrollableScopeRail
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

                List {
                    listContent
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
            .frame(minWidth: 360, maxWidth: .infinity)

            if showSideInspector, let task = selectedTask {
                Divider()
                TaskInspectorPane(
                    task: task,
                    goals: goals,
                    goalLinks: goalLinks,
                    currentPriority: priorityByTaskID[task.id] ?? .none,
                    onEdit: { activeSheet = .edit(task) },
                    onDelete: { delete(task) }
                )
                .frame(width: inspectorWidth)
                .frame(maxHeight: .infinity)
                .background(AppColors.secondarySurface)
            }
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
            if scope == .upcoming {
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

    private func row(_ task: DailyTask, showsDate: Bool = false) -> some View {
        TaskRow(
            task: task,
            showsDate: showsDate,
            goalTitle: GoalLinkService.goal(for: task, goals: goals, links: goalLinks)?.title,
            priority: priorityByTaskID[task.id] ?? .none,
            isSelected: showsRowSelection(selectedTask?.id == task.id)
        )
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
            context.delete(task)
            deletedTask = snapshot
        }
        try? context.save()

        hideUndoTask?.cancel()
        hideUndoTask = Task {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { deletedTask = nil }
        }
    }

    private func undoDelete(_ snapshot: DeletedTaskSnapshot) {
        hideUndoTask?.cancel()
        let restored = snapshot.restore(in: context)
        if let goalID = snapshot.goalID {
            context.insert(GoalTaskLink(goalID: goalID, taskID: restored.id))
        }
        try? context.save()
        withAnimation(.snappy) { deletedTask = nil }
    }
}

#if os(macOS)
private struct TaskInspectorPane: View {
    @Environment(\.modelContext) private var context
    let task: DailyTask
    let goals: [Goal]
    let goalLinks: [GoalTaskLink]
    let currentPriority: TaskPriority
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var showsGoalPicker = false
    @State private var goalAssignment = TaskGoalAssignment(originalGoalID: nil)

    private var linkedGoal: Goal? {
        GoalLinkService.goal(for: task, goals: goals, links: goalLinks)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack {
                    Text("تفاصيل المهمة")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                    Spacer()
                    Button("تعديل", action: onEdit)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }

                Text(task.title)
                    .font(AppTypography.sectionTitle)
                    .strikethrough(task.isDone, color: AppColors.secondaryText)

                Button {
                    withAnimation(.snappy) { task.toggle() }
                    try? context.save()
                } label: {
                    Label(
                        task.isDone ? "منجزة" : "إكمال المهمة",
                        systemImage: task.isDone ? "checkmark.circle.fill" : "circle"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())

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
                        HStack {
                            Image(systemName: "target")
                                .foregroundStyle(AppColors.electricIndigo)
                            Text(linkedGoal.title)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(2)
                            Spacer()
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
