import SwiftUI
import SwiftData

private enum HabitFilter: String, CaseIterable, Identifiable {
    case today = "اليوم"
    case all = "الكل"
    case unscheduled = "غير مجدولة"

    var id: String { rawValue }
}

private enum HabitDayStatusFilter: String, CaseIterable, Identifiable {
    case all = "الكل"
    case remaining = "المتبقية"
    case completed = "المكتملة"

    var id: String { rawValue }
}

private enum HabitSortOption: String, CaseIterable, Identifiable {
    case reminderTime = "الوقت"
    case streak = "السلسلة"
    case name = "الاسم"
    case newest = "الأحدث"

    var id: String { rawValue }
}

private enum HabitViewMode: String, CaseIterable, Identifiable {
    case timeline = "timeline"
    case list = "list"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .timeline: "الخط الزمني"
        case .list: "القائمة"
        }
    }

    var systemImage: String {
        switch self {
        case .timeline: "calendar.day.timeline.leading"
        case .list: "list.bullet"
        }
    }
}

private enum HabitsSectionMode: String, CaseIterable, Identifiable {
    case habits = "العادات"
    case routines = "الروتين"
    var id: String { rawValue }
}

struct HabitsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \ItemGroup.sortOrder) private var groups: [ItemGroup]

    @AppStorage("habits.viewMode") private var viewModeRaw: String = HabitViewMode.timeline.rawValue
    @State private var sectionMode: HabitsSectionMode = .habits
    @State private var showsRoutineEditor = false
    @State private var editingRoutine: Routine? = nil
    @State private var routineStoreRevision = UUID()
    @State private var selectedDay: DayKey = DayKey.today(calendar: .gregorian())
    @State private var dayStatusFilter: HabitDayStatusFilter = .all
    @State private var sortOption: HabitSortOption = .reminderTime
    @State private var selectedGroupFilterID: UUID?
    @State private var showsArchived = false
    @State private var archiveRevision = 0
    @State private var showCompletedSection = false
    @AppStorage(AppSettingsKeys.macHabitsInspectorVisible) private var showsInspector = true

    @State private var activeSheet: HabitSheet?
    @State private var habitToDelete: Habit?
    @State private var habitHistory: Habit?
    @State private var focusHabit: Habit?
    @State private var showCelebration = false
    @State private var showsGroups = false
    @State private var showsReport = false
    @State private var showsAdhkar = false
    @State private var showsLibrary = false
    @State private var detailReportHabit: Habit?
    @State private var bookReaderHabit: Habit?
    @State private var bookProgressHabit: Habit?
    @State private var sosHabit: Habit?
    @State private var adhkarHabit: Habit?
    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var searchTask: Task<Void, Never>?
    @State private var filter: HabitFilter = .today
    @State private var selectedHabitID: UUID?
    @State private var deletedHabit: DeletedHabitSnapshot?
    @State private var hideUndoTask: Task<Void, Never>?
    #if os(macOS)
    @AppStorage(AppSettingsKeys.macHabitsViewMode) private var macHabitsViewModeRaw = MacHabitsDisplayMode.list.rawValue
    @State private var tableSelection: Set<UUID> = []
    @State private var tableSortOrder: [KeyPathComparator<HabitTableRowModel>] = [
        .init(\.todayStatusRank, order: .forward)
    ]
    @State private var visibleTableColumns: Set<HabitsTableColumn> = TableColumnPreferencesStore.load(
        forKey: AppSettingsKeys.macHabitsTableColumns,
        defaultColumns: HabitsTableColumn.defaultVisible
    )
    @State private var tableStatusFilter: HabitTableStatusFilter = .all
    @State private var pendingBulkArchive: Bool?
    #endif

    private var viewMode: HabitViewMode {
        HabitViewMode(rawValue: viewModeRaw) ?? .timeline
    }

    private var todayKey: DayKey {
        DayKey.today(calendar: .gregorian())
    }

    private var activeHabits: [Habit] {
        _ = archiveRevision
        return habits.filter { !HabitManagementPersistence.isArchived($0.id) }
    }

    private var archivedHabits: [Habit] {
        _ = archiveRevision
        return habits.filter { HabitManagementPersistence.isArchived($0.id) }
    }

    private var filteredActiveHabits: [Habit] {
        guard let selectedGroupFilterID else { return activeHabits }
        return activeHabits.filter { $0.groupID == selectedGroupFilterID }
    }

    private var scheduledForSelectedDay: [Habit] {
        filteredActiveHabits.filter { $0.existed(on: selectedDay) && $0.isScheduled(on: selectedDay) }
    }

    private var unscheduledForSelectedDay: [Habit] {
        filteredActiveHabits.filter { !$0.isScheduled(on: selectedDay) }
    }

    private var timelineHabits: [Habit] {
        let filtered: [Habit] = switch dayStatusFilter {
        case .all:
            scheduledForSelectedDay
        case .remaining:
            scheduledForSelectedDay.filter { !$0.isCompleted(on: selectedDay) }
        case .completed:
            scheduledForSelectedDay.filter { $0.isCompleted(on: selectedDay) }
        }
        return filtered.sorted { lhs, rhs in
            switch sortOption {
            case .reminderTime:
                switch (lhs.reminderMinutes, rhs.reminderMinutes) {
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
            case .streak:
                let ls = lhs.currentStreak()
                let rs = rhs.currentStreak()
                if ls != rs { return ls > rs }
                return lhs.createdAt < rhs.createdAt
            case .name:
                return lhs.name.localizedCompare(rhs.name) == .orderedAscending
            case .newest:
                return lhs.createdAt > rhs.createdAt
            }
        }
    }

    private var todayHabits: [Habit] { habits.filter { $0.isScheduled() } }

    private var selectedHabit: Habit? {
        habits.first { $0.id == selectedHabitID } ?? todayHabits.first ?? habits.first
    }

    private var searchResults: [Habit] {
        let query = debouncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return habits.filter { $0.name.localizedStandardContains(query) }
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var nextScheduledHint: String {
        guard let next = habits.nextScheduledDay(after: selectedDay) else {
            return "لا توجد عادات مجدولة لهذا اليوم."
        }
        if next == selectedDay.adding(days: 1) {
            return "لا توجد عادات مجدولة لهذا اليوم — التالي غداً."
        }
        let formatted = next.date(in: Calendar.gregorian().timeZone)
            .formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLocale.arabic))
        return "لا توجد عادات مجدولة لهذا اليوم — التالي \(formatted)."
    }

    var body: some View {
        ScrollViewReader { proxy in
            Group {
                if habits.isEmpty {
                    emptyState
                } else {
                    #if os(macOS)
                    GeometryReader { geo in
                        macOSWorkspace(sizeClass: MacWorkspaceSizeClass(width: geo.size.width))
                    }
                    #else
                    iPhoneContent
                    #endif
                }
            }
            #if os(macOS)
            .searchable(text: $searchText, prompt: "ابحث في العادات")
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
            .task(id: shell.pendingTappedHabitID) {
                guard let targetID = shell.pendingTappedHabitID else { return }
                guard habits.contains(where: { $0.id == targetID }) else {
                    shell.pendingTappedHabitID = nil
                    return
                }
                searchText = ""
                selectedHabitID = targetID
                await Task.yield()
                withAnimation(.snappy) {
                    proxy.scrollTo(targetID, anchor: .center)
                }
                shell.pendingTappedHabitID = nil
            }
            .task(id: shell.pendingTappedBookHabitID) {
                guard let targetID = shell.pendingTappedBookHabitID else { return }
                guard let habit = habits.first(where: { $0.id == targetID }) else {
                    shell.pendingTappedBookHabitID = nil
                    return
                }
                searchText = ""
                selectedHabitID = targetID
                let smartProfile = HabitSmartPersistence.profile(for: habit.id)
                let hasPDF = smartProfile.bookConfig.hasPDF
                    && PDFBookStorage.exists(fileName: smartProfile.bookConfig.pdfFileName)
                if hasPDF {
                    bookReaderHabit = habit
                } else {
                    bookProgressHabit = habit
                }
                shell.pendingTappedBookHabitID = nil
            }
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.habits.title, displayMode: .inline)
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .topBarLeading) {
                Button { showsReport = true } label: {
                    Label("التقرير", systemImage: "chart.bar.xaxis")
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Picker("طريقة العرض", selection: $viewModeRaw) {
                        ForEach(HabitViewMode.allCases) { mode in
                            Label(mode.label, systemImage: mode.systemImage).tag(mode.rawValue)
                        }
                    }

                    Picker("الترتيب", selection: $sortOption) {
                        ForEach(HabitSortOption.allCases) { opt in
                            Text("ترتيب: \(opt.rawValue)").tag(opt)
                        }
                    }

                    if !groups.isEmpty {
                        Menu("المجموعة") {
                            Button("الكل") { selectedGroupFilterID = nil }
                            ForEach(groups) { group in
                                Button(group.name) { selectedGroupFilterID = group.id }
                            }
                        }
                    }

                    Divider()

                    Button("مكتبتي", systemImage: "books.vertical.fill") { showsLibrary = true }
                    Button("إدارة المجموعات", systemImage: "folder") { showsGroups = true }
                    Toggle("المؤرشفة (\(archivedHabits.count))", isOn: $showsArchived)
                } label: {
                    Label("خيارات", systemImage: "ellipsis.circle")
                }
            }
            #else
            ToolbarItemGroup(placement: .primaryAction) {
                Picker("وضع العرض", selection: $macHabitsViewModeRaw) {
                    ForEach(MacHabitsDisplayMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.systemImage)
                            .tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("التبديل بين القائمة والجدول")

                Button { showsLibrary = true } label: {
                    Label("مكتبتي", systemImage: "books.vertical.fill")
                }
                Button { showsAdhkar = true } label: {
                    Label("الأذكار", systemImage: "moon.stars.fill")
                }
                Button { showsReport = true } label: {
                    Label("التقرير", systemImage: "chart.bar.xaxis")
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
                    Label("إضافة عادة", systemImage: "plus")
                }
            }
            #endif
        }
        .habitSheetsCoordinator(
            habits: habits,
            groups: groups,
            selectedDay: selectedDay,
            activeSheet: $activeSheet,
            showsGroups: $showsGroups,
            habitHistory: $habitHistory,
            focusHabit: $focusHabit,
            showsReport: $showsReport,
            showsAdhkar: $showsAdhkar,
            showsLibrary: $showsLibrary,
            detailReportHabit: $detailReportHabit,
            bookReaderHabit: $bookReaderHabit,
            bookProgressHabit: $bookProgressHabit,
            sosHabit: $sosHabit,
            adhkarHabit: $adhkarHabit,
            showsRoutineEditor: $showsRoutineEditor,
            editingRoutine: $editingRoutine,
            routineStoreRevision: $routineStoreRevision
        )
        .onChange(of: dayProgress.isComplete) { oldValue, newValue in
            guard !oldValue && newValue && !scheduledForSelectedDay.isEmpty else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                showCelebration = true
            }
            Task {
                try? await Task.sleep(for: .seconds(2.4))
                withAnimation(.easeOut) { showCelebration = false }
            }
        }
        .overlay {
            if showCelebration {
                CelebrationBurstView()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .sensoryFeedback(.success, trigger: showCelebration)
        .confirmationDialog(
            "حذف العادة؟",
            isPresented: Binding(
                get: { habitToDelete != nil },
                set: { if !$0 { habitToDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: habitToDelete
        ) { habit in
            Button("حذف", role: .destructive) {
                delete(habit)
                habitToDelete = nil
            }
        } message: { _ in
            Text("سيتم حذف كل سجل إنجازاتها أيضاً.")
        }
        .overlay(alignment: .bottom) {
            if let snapshot = deletedHabit {
                UndoBanner(message: "حُذفت «\(snapshot.name)»") {
                    undoDelete(snapshot)
                } onDismiss: {
                    withAnimation(.snappy) { deletedHabit = nil }
                }
                .padding(.horizontal, AppSpacing.screenPadding)
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(2)
            }
        }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: .macToggleInspector)) { _ in
            withAnimation(.snappy) { showsInspector.toggle() }
        }
        .onChange(of: tableSelection) { _, newSelection in
            if newSelection.count == 1, let firstID = newSelection.first {
                selectedHabitID = firstID
            }
        }
        .onChange(of: visibleTableColumns) { _, newColumns in
            TableColumnPreferencesStore.save(newColumns, forKey: AppSettingsKeys.macHabitsTableColumns)
        }
        .confirmationDialog(
            pendingBulkArchive == true ? "أرشفة \(tableSelection.count) عادات؟" : "استعادة \(tableSelection.count) عادات؟",
            isPresented: Binding(
                get: { pendingBulkArchive != nil },
                set: { if !$0 { pendingBulkArchive = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let archive = pendingBulkArchive {
                Button(archive ? "تأكيد الأرشفة" : "تأكيد الاستعادة") {
                    HabitsTableEngine.applyBulkArchive(archive, habitIDs: tableSelection)
                    archiveRevision += 1
                    tableSelection.removeAll()
                    pendingBulkArchive = nil
                }
                Button("إلغاء", role: .cancel) {
                    pendingBulkArchive = nil
                }
            }
        } message: {
            Text("لن يتم تسجيل إنجاز أو منح نقاط XP عند الأرشفة أو الاستعادة.")
        }
        #endif
        .animation(.snappy, value: deletedHabit == nil)
    }

    // MARK: - iPhone Content (Unified Compact Week Dock + Timeline or List)

    #if os(iOS)
    @ViewBuilder
    private var iPhoneContent: some View {
        if isSearching {
            List {
                searchSection
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            #endif
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
        } else if viewMode == .timeline {
            iPhoneTimelineView
        } else {
            iPhoneList
        }
    }

    private var iPhoneTopHeaderBar: some View {
        let progress = dayProgress
        let ringColors = theme.colorIdentity.rainbowProgressColors

        return HStack(spacing: 12) {
            Button { showsReport = true } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: ringColors,
                            startPoint: .bottomLeading,
                            endPoint: .topTrailing
                        )
                    )
                    .frame(width: 40, height: 40)
                    .modifier(AppGlassSurface(shape: Circle(), interactive: true))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("التقرير")

            Button { showsAdhkar = true } label: {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(AppColors.emerald)
                    .frame(width: 40, height: 40)
                    .modifier(AppGlassSurface(shape: Circle(), interactive: true))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("أذكار الصباح والمساء")

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Text("العادات")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.primary)

                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: progress.total == 0 ? 0.25 : max(0.10, progress.fraction))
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
            .padding(.horizontal, 16)
            .frame(height: 40)
            .modifier(AppGlassSurface(shape: Capsule()))

            Spacer(minLength: 8)

            Menu {
                Picker("طريقة العرض", selection: $viewModeRaw) {
                    ForEach(HabitViewMode.allCases) { mode in
                        Label(mode.label, systemImage: mode.systemImage).tag(mode.rawValue)
                    }
                }

                Picker("الترتيب", selection: $sortOption) {
                    ForEach(HabitSortOption.allCases) { opt in
                        Text("ترتيب: \(opt.rawValue)").tag(opt)
                    }
                }

                if !groups.isEmpty {
                    Menu("المجموعة") {
                        Button("الكل") { selectedGroupFilterID = nil }
                        ForEach(groups) { group in
                            Button(group.name) { selectedGroupFilterID = group.id }
                        }
                    }
                }

                Divider()

                Button("مكتبتي", systemImage: "books.vertical.fill") { showsLibrary = true }
                Button("إدارة المجموعات", systemImage: "folder") { showsGroups = true }
                Toggle("المؤرشفة (\(archivedHabits.count))", isOn: $showsArchived)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 40, height: 40)
                    .modifier(AppGlassSurface(shape: Circle(), interactive: true))
            }
            .accessibilityLabel("خيارات العادات")
        }
    }



    private var iPhoneTimelineView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                iPhoneTopHeaderBar
                    .padding(.top, 2)

                habitsRoutineSwitcher

                if sectionMode == .routines {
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
                } else {
                    unifiedWeekAndProgressCard

                dayStatusAndModeBar

                if timelineHabits.isEmpty {
                    VStack(spacing: AppSpacing.sm) {
                        Image(systemName: dayStatusFilter == .remaining && !scheduledForSelectedDay.isEmpty ? "checkmark.seal.fill" : "calendar.badge.clock")
                            .font(.title2)
                            .foregroundStyle(dayStatusFilter == .remaining && !scheduledForSelectedDay.isEmpty ? AppColors.emerald : AppColors.secondaryText)
                        Text(
                            dayStatusFilter == .remaining && !scheduledForSelectedDay.isEmpty
                                ? "أنجزت كل عادات هذا اليوم!"
                                : (dayStatusFilter == .completed ? "لم تُنجز أي عادة في هذا اليوم بعد." : nextScheduledHint)
                        )
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                        .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.lg)
                    .appCard(padding: 16, cornerRadius: 22)
                } else {
                    let remainingCount = scheduledForSelectedDay.filter { !$0.isCompleted(on: selectedDay) }.count
                    VStack(spacing: 10) {
                        ForEach(Array(timelineHabits.enumerated()), id: \.element.id) { index, habit in
                            HabitTimelineRow(
                                habit: habit,
                                day: selectedDay,
                                isFirst: index == 0,
                                isLast: index == timelineHabits.count - 1,
                                isAlternate: index % 2 == 1,
                                onTap: { habitHistory = habit },
                                onDetailReport: { detailReportHabit = habit },
                                onOpenPDF: { bookReaderHabit = habit },
                                onUpdateBook: { bookProgressHabit = habit },
                                onSOS: { sosHabit = habit },
                                onOpenAdhkar: { adhkarHabit = habit },
                                onFocus: { focusHabit = habit },
                                onEdit: { activeSheet = .edit(habit) },
                                onSkip: { skip(habit, on: selectedDay) },
                                onArchive: { toggleArchive(habit) },
                                onDelete: { habitToDelete = habit }
                            )
                            .id(habit.id)
                        }

                        habitsRemainingFooter(remaining: remainingCount)
                    }
                }

                if !unscheduledForSelectedDay.isEmpty && dayStatusFilter == .all {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        SectionHeader(title: "ليست ضمن جدول هذا اليوم", count: unscheduledForSelectedDay.count)
                        VStack(spacing: 0) {
                            ForEach(Array(unscheduledForSelectedDay.enumerated()), id: \.element.id) { idx, habit in
                                HStack(spacing: AppSpacing.sm) {
                                    Image(systemName: habit.icon)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(habit.color)
                                        .frame(width: 24, height: 24)
                                        .background(habit.color.opacity(0.12), in: Circle())
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(habit.name)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(AppColors.secondaryText)
                                        Text(habit.scheduleDescription)
                                            .font(.caption2)
                                            .foregroundStyle(AppColors.secondaryText)
                                    }
                                    Spacer()
                                    Image(systemName: "moon.zzz")
                                        .font(.caption2)
                                        .foregroundStyle(AppColors.secondaryText)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                                .onTapGesture { habitHistory = habit }

                                if idx < unscheduledForSelectedDay.count - 1 {
                                    Divider()
                                }
                            }
                        }
                        .appCard(padding: 12, cornerRadius: 20)
                    }
                }

                if showsArchived && !archivedHabits.isEmpty {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        SectionHeader(title: "العادات المؤرشفة", count: archivedHabits.count)
                        VStack(spacing: 0) {
                            ForEach(Array(archivedHabits.enumerated()), id: \.element.id) { idx, habit in
                                HStack(spacing: AppSpacing.sm) {
                                    Image(systemName: habit.icon)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(habit.color)
                                        .frame(width: 24, height: 24)
                                        .background(habit.color.opacity(0.12), in: Circle())
                                    Text(habit.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(AppColors.secondaryText)
                                    Spacer()
                                    Button("استعادة") { toggleArchive(habit) }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppColors.accent)
                                        .buttonStyle(.plain)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                                .onTapGesture { habitHistory = habit }

                                if idx < archivedHabits.count - 1 {
                                    Divider()
                                }
                            }
                        }
                        .appCard(padding: 12, cornerRadius: 20)
                    }
                }
                }
            }
            .appScreenContent(maxWidth: 720)
        }
    }

    private func habitsRemainingFooter(remaining: Int) -> some View {
        let text: String = {
            if remaining == 0 { return "✓ أغلقت عادات اليوم!" }
            if remaining == 1 { return "متبقٍ عادة واحدة لإغلاق اليوم ⏳" }
            if remaining == 2 { return "متبقٍ عادتان لإغلاق اليوم ⏳" }
            return "متبقٍ \(remaining) عادات لإغلاق اليوم ⏳"
        }()

        return Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(remaining == 0 ? AppColors.emerald : AppColors.secondaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(AppColors.cardStroke.opacity(0.8), lineWidth: 0.8)
            }
    }

    private var weekAndProgressContent: some View {
        VStack(spacing: 12) {
            HabitWeekStripView(
                selectedDay: $selectedDay,
                todayKey: todayKey,
                habits: habits
            )
            Rectangle()
                .fill(AppColors.cardStroke.opacity(0.75))
                .frame(height: 1)
            compactProgressStrip
        }
    }

    private var unifiedWeekAndProgressCard: some View {
        weekAndProgressContent
            .appCard(padding: 14, cornerRadius: 24, glowTint: theme.colorIdentity.secondaryAccent)
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                theme.colorIdentity.secondaryAccent.opacity(0.32),
                                AppColors.cardStroke,
                                AppColors.goalPlum.opacity(0.24)
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        ),
                        lineWidth: 1
                    )
            }
    }

    private var dayStatusAndModeBar: some View {
        HStack(spacing: 8) {
            ForEach(HabitDayStatusFilter.allCases) { item in
                let isSelected = dayStatusFilter == item
                Button {
                    withAnimation(.snappy) { dayStatusFilter = item }
                } label: {
                    Text(item.rawValue)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isSelected ? Color.primary : AppColors.secondaryText)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(theme.colorIdentity.secondaryAccent.opacity(colorScheme == .dark ? 0.24 : 0.16))
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(theme.colorIdentity.secondaryAccent.opacity(0.85), lineWidth: 1.2)
                                    }
                                    .shadow(color: theme.colorIdentity.secondaryAccent.opacity(0.35), radius: 6, y: 1)
                            } else {
                                Capsule()
                                    .fill(AppColors.cardBackground)
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(AppColors.cardStroke, lineWidth: 0.9)
                                    }
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            if selectedGroupFilterID != nil {
                Button {
                    withAnimation(.snappy) { selectedGroupFilterID = nil }
                } label: {
                    Label("إلغاء المجموعة", systemImage: "xmark.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.emberCoral)
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .background(AppColors.emberCoral.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            Button {
                showsLibrary = true
            } label: {
                Label("مكتبتي", systemImage: "books.vertical.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(theme.colorIdentity.softTintText)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(theme.colorIdentity.accent.opacity(0.14), in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(theme.colorIdentity.accent.opacity(0.35), lineWidth: 0.9)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("فتح مكتبتي")

            Button {
                withAnimation(.snappy) {
                    viewModeRaw = (viewMode == .timeline ? HabitViewMode.list : .timeline).rawValue
                }
            } label: {
                Image(systemName: viewMode == .timeline ? HabitViewMode.list.systemImage : HabitViewMode.timeline.systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(width: 36, height: 36)
                    .background(AppColors.cardBackground, in: Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(AppColors.cardStroke, lineWidth: 0.9)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewMode == .timeline ? "التبديل إلى عرض القائمة" : "التبديل إلى الخط الزمني")
        }
    }

    // MARK: - iPhone List (Compact Inset-Grouped)

    private var iPhoneList: some View {
        List {
            Section {
                iPhoneTopHeaderBar
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            Section {
                weekAndProgressContent
                    .listRowInsets(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
                    .listRowBackground(AppColors.cardBackground)
            }

            let pending = scheduledForSelectedDay.filter { !$0.isCompleted(on: selectedDay) }
            let completed = scheduledForSelectedDay.filter { $0.isCompleted(on: selectedDay) }
            let buckets = GroupBucketing.buckets(pending, groups: groups) { $0.groupID }

            if scheduledForSelectedDay.isEmpty {
                Section {
                    Text(nextScheduledHint)
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                        .listRowBackground(AppColors.cardBackground)
                } header: {
                    SectionHeader(title: dayLabel, systemImage: "sun.max.fill", tint: AppColors.luminousAmber)
                }
            } else {
                ForEach(buckets) { bucket in
                    Section {
                        ForEach(bucket.items) { habit in
                            row(habit, isToday: true, day: selectedDay)
                        }
                    } header: {
                        GroupSectionHeader(group: bucket.group, hidesWhenOnlyUngrouped: buckets.count == 1)
                    }
                }

                if !completed.isEmpty {
                    Section {
                        DisclosureGroup(isExpanded: $showCompletedSection) {
                            ForEach(completed) { habit in
                                row(habit, isToday: true, day: selectedDay)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(AppColors.emerald)
                                Text("مكتملة (\(completed.count))")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                        .listRowBackground(AppColors.cardBackground)
                    }
                }
            }

            if !unscheduledForSelectedDay.isEmpty {
                Section {
                    ForEach(unscheduledForSelectedDay) { habit in
                        row(habit, isToday: false, day: selectedDay)
                    }
                } header: {
                    SectionHeader(title: "ليست ضمن جدول هذا اليوم", count: unscheduledForSelectedDay.count)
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
        .scrollDismissesKeyboard(.interactively)
    }
    #endif

    private var habitsRoutineSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(HabitsSectionMode.allCases) { mode in
                let isSelected = sectionMode == mode
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        sectionMode = mode
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(.subheadline.weight(isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : AppColors.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(theme.colorIdentity.accent.opacity(colorScheme == .dark ? 0.24 : 0.14))
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(theme.colorIdentity.accent.opacity(0.65), lineWidth: 1)
                                    }
                                    .shadow(color: theme.colorIdentity.accent.opacity(0.32), radius: 7, y: 2)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05),
            in: Capsule()
        )
        .overlay {
            Capsule()
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
    }

    // MARK: - macOS Adaptive 2-Pane Split Workspace

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 355 : 305
        let showSideInspector = showsInspector && sizeClass != .compact && selectedHabit != nil && sectionMode == .habits

        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: AppSpacing.sm) {
                    HStack(spacing: AppSpacing.md) {
                        habitsRoutineSwitcher
                            .frame(maxWidth: 260)

                        Spacer(minLength: 8)

                        Button { showsReport = true } label: {
                            Label("التقرير الشامل", systemImage: "chart.bar.xaxis")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppColors.softMintText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(theme.colorIdentity.accent.opacity(0.14), in: Capsule())
                                .overlay { Capsule().strokeBorder(theme.colorIdentity.accent.opacity(0.35), lineWidth: 0.8) }
                        }
                        .buttonStyle(.plain)
                    }

                    if sectionMode == .habits {
                        macOSHabitsAnalyticsStrip(sizeClass: sizeClass)

                        HabitWeekStripView(
                            selectedDay: $selectedDay,
                            todayKey: todayKey,
                            habits: habits
                        )
                        compactProgressStrip

                        HStack(spacing: AppSpacing.sm) {
                            Picker("تصفية", selection: $filter) {
                                ForEach(HabitFilter.allCases) { item in
                                    Text(item.rawValue).tag(item)
                                }
                            }
                            .pickerStyle(.segmented)

                            Picker("الترتيب", selection: $sortOption) {
                                ForEach(HabitSortOption.allCases) { opt in
                                    Text(opt.rawValue).tag(opt)
                                }
                            }
                            .frame(width: 110)
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, AppSpacing.sm)

                Divider()

                if sectionMode == .routines {
                    ScrollView {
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
                        .padding(AppSpacing.md)
                    }
                } else if macHabitsViewMode == .table {
                    macOSHabitsTableWorkspace
                } else {
                    List {
                        if isSearching {
                            searchSection
                        } else {
                            switch filter {
                            case .today:
                                let buckets = GroupBucketing.buckets(timelineHabits, groups: groups) { $0.groupID }
                                if buckets.isEmpty {
                                    Text(nextScheduledHint)
                                        .font(.subheadline)
                                        .foregroundStyle(AppColors.secondaryText)
                                } else {
                                    ForEach(buckets) { bucket in
                                        Section {
                                            ForEach(bucket.items) { habit in
                                                row(habit, isToday: true, day: selectedDay)
                                            }
                                        } header: {
                                            GroupSectionHeader(group: bucket.group, hidesWhenOnlyUngrouped: buckets.count == 1)
                                        }
                                    }
                                }
                            case .all:
                                if !scheduledForSelectedDay.isEmpty {
                                    Section {
                                        ForEach(scheduledForSelectedDay) { habit in
                                            row(habit, isToday: true, day: selectedDay)
                                        }
                                    } header: {
                                        SectionHeader(title: "مجدولة في هذا اليوم", count: scheduledForSelectedDay.count)
                                    }
                                }
                                if !unscheduledForSelectedDay.isEmpty {
                                    Section {
                                        ForEach(unscheduledForSelectedDay) { habit in
                                            row(habit, isToday: false, day: selectedDay)
                                        }
                                    } header: {
                                        SectionHeader(title: "أيام أخرى", count: unscheduledForSelectedDay.count)
                                    }
                                }
                            case .unscheduled:
                                if unscheduledForSelectedDay.isEmpty {
                                    Text("جميع عاداتك مجدولة في هذا اليوم.")
                                        .font(.subheadline)
                                        .foregroundStyle(AppColors.secondaryText)
                                } else {
                                    ForEach(unscheduledForSelectedDay) { habit in
                                        row(habit, isToday: false, day: selectedDay)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(minWidth: 360, maxWidth: .infinity)

            if showSideInspector, let habit = selectedHabit {
                Divider()
                macOSInspector(for: habit)
                    .frame(width: inspectorWidth)
                    .frame(maxHeight: .infinity)
                    .background(AppColors.secondarySurface)
            }
        }
    }

    private var macHabitsViewMode: MacHabitsDisplayMode {
        MacHabitsDisplayMode(rawValue: macHabitsViewModeRaw) ?? .list
    }

    private var filteredHabitTableRows: [HabitTableRowModel] {
        _ = archiveRevision
        let base = HabitsTableEngine.buildRows(
            habits: filteredActiveHabits + archivedHabits,
            today: selectedDay
        )
        let filtered = HabitsTableEngine.filter(
            base,
            statusFilter: tableStatusFilter,
            searchQuery: debouncedSearchText
        )
        return filtered.sorted(using: tableSortOrder)
    }

    private var macOSHabitsTableWorkspace: some View {
        let rows = filteredHabitTableRows

        return VStack(spacing: 0) {
            HStack(spacing: AppSpacing.sm) {
                Picker("الحالة", selection: $tableStatusFilter) {
                    ForEach(HabitTableStatusFilter.allCases) { st in
                        Text(st.rawValue).tag(st)
                    }
                }
                .labelsHidden()
                .frame(width: 150)

                Spacer()

                Menu {
                    ForEach(HabitsTableColumn.allCases) { col in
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

                    Button("أرشفة المحدد") {
                        pendingBulkArchive = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("استعادة من الأرشيف") {
                        pendingBulkArchive = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    if tableSelection.count == 1, let singleID = tableSelection.first {
                        Button("فتح التفاصيل") {
                            selectedHabitID = singleID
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
                TableColumn("العادة", value: \.name) { row in
                    HStack(spacing: 6) {
                        Image(systemName: row.isDoneToday ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(row.isDoneToday ? AppColors.emerald : AppColors.secondaryText)
                        Text(row.name)
                            .lineLimit(1)
                    }
                    .contextMenu {
                        if let habit = habits.first(where: { $0.id == row.id }) {
                            Button("فتح التفاصيل في Inspector", systemImage: "sidebar.right") {
                                selectedHabitID = habit.id
                                showsInspector = true
                            }
                            Button("سجل الإنجاز", systemImage: "calendar") {
                                habitHistory = habit
                            }
                            Button("تعديل", systemImage: "pencil") {
                                activeSheet = .edit(habit)
                            }
                        }
                    }
                }
                .width(min: 170, ideal: 230)

                if visibleTableColumns.contains(.schedule) {
                    TableColumn("التكرار / الجدول", value: \.scheduleDescription) { row in
                        Text(row.scheduleDescription)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(1)
                    }
                    .width(min: 110, ideal: 150)
                }

                if visibleTableColumns.contains(.todayStatus) {
                    TableColumn("حالة اليوم", value: \.todayStatusRank) { row in
                        Text(row.todayStatusTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(row.isDoneToday ? AppColors.emerald : AppColors.secondaryText)
                    }
                    .width(min: 85, ideal: 105)
                }

                if visibleTableColumns.contains(.consistency) {
                    TableColumn("الالتزام (14 يوماً)", value: \.consistencySortValue) { row in
                        Text(row.consistencyLabel)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(row.consistencyPercent == nil ? AppColors.secondaryText : AppColors.brightTeal)
                    }
                    .width(min: 100, ideal: 120)
                }

                if visibleTableColumns.contains(.recovery) {
                    TableColumn("مؤشر التعافي", value: \.recoveryRank) { row in
                        Text(row.recoveryTitle)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(row.recoveryRank <= 1 ? AppColors.emberCoral : AppColors.secondaryText)
                    }
                    .width(min: 95, ideal: 120)
                }
            }
        }
    }

    private func macOSHabitsAnalyticsStrip(sizeClass: MacWorkspaceSizeClass) -> some View {
        let prog = dayProgress
        let pct = prog.total == 0 ? 0 : Int((prog.fraction * 100).rounded())
        let activeStreaks = activeHabits.filter { $0.currentStreak() > 0 }.count
        let bestStreak = activeHabits.map { $0.currentStreak() }.max() ?? 0
        let last7: [(label: String, fraction: Double)] = (0..<7).reversed().map { offset in
            let day = todayKey.adding(days: -offset)
            let p = habits.dailyProgress(on: day)
            return (String(Weekday.shortName(day.weekday).prefix(2)), p.fraction)
        }

        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: sizeClass == .compact ? 210 : 195), spacing: AppSpacing.sm)],
            spacing: AppSpacing.sm
        ) {
            // 1. Day Ring
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: prog.total == 0 ? 0.08 : max(0.05, prog.fraction))
                        .stroke(
                            AngularGradient(
                                colors: theme.colorIdentity.rainbowProgressColors + [theme.colorIdentity.accent],
                                center: .center,
                                startAngle: .degrees(-90),
                                endAngle: .degrees(270)
                            ),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: theme.colorIdentity.secondaryAccent.opacity(0.45), radius: 5)
                    Text("\(pct)٪")
                        .font(.caption2.weight(.bold).monospacedDigit())
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 2) {
                    Text("إنجاز \(dayLabel)")
                        .font(.caption.weight(.bold))
                    Text("\(prog.done) من \(prog.total) عادات")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 12, cornerRadius: 16, glowTint: theme.colorIdentity.accent)

            // 2. 7-Day Habit Adherence Chart
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("الالتزام الأسبوعي", systemImage: "chart.bar.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.brightTeal)
                    Spacer()
                    Text("\(activeHabits.count) نشطة")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                }

                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(last7.enumerated()), id: \.offset) { _, item in
                        VStack(spacing: 2) {
                            Capsule()
                                .fill(
                                    item.fraction > 0
                                        ? LinearGradient(colors: [AppColors.brightTeal, AppColors.emerald], startPoint: .bottom, endPoint: .top)
                                        : LinearGradient(colors: [AppColors.secondarySurface, AppColors.secondarySurface], startPoint: .bottom, endPoint: .top)
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: max(5, CGFloat(item.fraction) * 26))
                            Text(item.label)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                }
                .frame(height: 38, alignment: .bottom)
            }
            .appCard(padding: 12, cornerRadius: 16, glowTint: AppColors.brightTeal)

            // 3. Streaks Snapshot
            HStack(spacing: 12) {
                IconTile(systemImage: "flame.fill", tint: AppColors.luminousAmber, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("أعلى سلسلة: \(ArabicCount.streakDays(bestStreak))")
                        .font(.caption.weight(.bold))
                    Text("\(activeStreaks) عادات بسلسلة نشطة")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .appCard(padding: 12, cornerRadius: 16, glowTint: AppColors.luminousAmber)
        }
    }

    private func macOSInspector(for habit: Habit) -> some View {
        let done = habit.isCompleted(on: selectedDay)
        let kind = HabitProgressService.kind(for: habit.id, in: context)
        let currentCount = HabitProgressService.count(for: habit.id, on: selectedDay, in: context)
        let targetCount = HabitProgressService.target(for: habit.id, in: context) ?? 1
        let streak = habit.currentStreak()
        let best = habit.bestStreak()
        let summary7 = habit.completionSummary(lastDays: 7, endingOn: todayKey)
        let summary30 = habit.completionSummary(lastDays: 30, endingOn: todayKey)
        let recoveryReport = HabitRecoveryEngine.analyze(
            habit: habit,
            allHabits: habits,
            today: selectedDay,
            calendar: .gregorian()
        )
        let squares = (0..<49).reversed().map { offset -> ActivitySquare in
            let day = todayKey.adding(days: -offset)
            let date = day.date(in: Calendar.gregorian().timeZone)
            if !habit.existed(on: day) || !habit.isScheduled(on: day) {
                return ActivitySquare(date: date, intensity: nil)
            }
            return ActivitySquare(date: date, intensity: habit.isCompleted(on: day) ? 1 : 0)
        }

        return MacInspectorShell(
            title: "تفاصيل العادة",
            subtitle: habit.scheduleDescription,
            systemImage: habit.icon,
            onClose: { withAnimation(.snappy) { showsInspector = false } }
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(spacing: AppSpacing.sm) {
                    IconTile(systemImage: habit.icon, tint: habit.color, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name)
                            .font(AppTypography.sectionTitle)
                            .lineLimit(2)
                        Text(habit.scheduleDescription)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    Spacer(minLength: 0)
                }

                if habit.isScheduled(on: selectedDay) {
                    HStack(spacing: AppSpacing.sm) {
                        if kind == .counted {
                            Button {
                                withAnimation(.snappy) {
                                    let next = currentCount + 1
                                    HabitProgressService.setCount(next, for: habit, on: selectedDay, in: context)
                                    try? context.save()
                                }
                            } label: {
                                Label("+1 (\(currentCount)/\(targetCount))", systemImage: "plus.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        } else {
                            Button {
                                withAnimation(.snappy) {
                                    _ = ActivityProgressEngine.toggleHabit(habit, on: selectedDay, source: "habitsInspector", in: context)
                                }
                                try? context.save()
                                Task { await HabitReminder.refresh(habit: habit) }
                            } label: {
                                Label(
                                    done ? "تم الإنجاز" : "تسجيل الإنجاز",
                                    systemImage: done ? "checkmark.circle.fill" : "circle"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        }

                        Button {
                            focusHabit = habit
                        } label: {
                            Image(systemName: "timer")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .help("بدء جلسة تركيز")
                    }

                    if !done && !habit.minimumVersion.isEmpty {
                        Button {
                            withAnimation(.snappy) {
                                if !habit.isCompleted(on: selectedDay) {
                                    _ = ActivityProgressEngine.markHabitCompleted(habit, on: selectedDay, source: "minimumVersion", in: context)
                                }
                                HabitProgressService.setNote("أُنجزت بالنسخة الصغيرة: \(habit.minimumVersion)", for: habit.id, on: selectedDay, in: context)
                                try? context.save()
                            }
                        } label: {
                            Label("النسخة الصغيرة: \(habit.minimumVersion)", systemImage: "bolt.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColors.emerald)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(AppColors.emerald.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: AppSpacing.sm) {
                    inspectorStatTile(
                        title: "السلسلة الحالية",
                        value: "\(streak)",
                        tint: AppColors.luminousAmber,
                        icon: "flame.fill"
                    )
                    inspectorStatTile(
                        title: "أفضل سلسلة",
                        value: "\(best)",
                        tint: AppColors.brightTeal,
                        icon: "trophy.fill"
                    )
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack {
                        Text("التزام آخر 7 أيام")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                        Text("\(Int((summary7.fraction * 100).rounded()))٪")
                            .font(.caption.monospacedDigit().weight(.bold))
                    }
                    ProgressBar(fraction: summary7.fraction, tint: habit.color, height: 6)

                    HStack {
                        Text("التزام آخر 30 يوماً")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                        Text("\(Int((summary30.fraction * 100).rounded()))٪")
                            .font(.caption.monospacedDigit().weight(.bold))
                    }
                    ProgressBar(fraction: summary30.fraction, tint: habit.color, height: 6)
                }
                .appCard(padding: 12, glowTint: habit.color)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("النشاط (آخر 7 أسابيع)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                    ActivitySquaresGrid(squares: squares, tint: habit.color, size: 15, spacing: 4)
                }
                .appCard(padding: 12, glowTint: habit.color)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("مؤشرات التعافي", systemImage: "heart.text.square")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                        Text(recoveryReport.state.title)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(recoveryTint(for: recoveryReport.state))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(recoveryTint(for: recoveryReport.state).opacity(0.14), in: Capsule())
                    }
                    Text(recoveryReport.summaryText)
                        .font(.caption)
                        .foregroundStyle(.primary)
                    if let plan = recoveryReport.plan {
                        Text("الخطوة الأولى: \(plan.firstActionStep)")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
                .appCard(padding: 12, glowTint: recoveryTint(for: recoveryReport.state))

                if !habit.identity.isEmpty || !habit.cue.isEmpty || !habit.minimumVersion.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        if !habit.identity.isEmpty {
                            LabeledContent("الهوية", value: habit.identity)
                        }
                        if !habit.cue.isEmpty {
                            LabeledContent("الإشارة", value: habit.cue)
                        }
                        if !habit.minimumVersion.isEmpty {
                            LabeledContent("النسخة المصغرة", value: habit.minimumVersion)
                        }
                    }
                    .font(.caption)
                    .appCard(padding: 12)
                }

                HStack(spacing: AppSpacing.sm) {
                    Button("السجل الكامل") { habitHistory = habit }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("تعديل") { activeSheet = .edit(habit) }
                        .buttonStyle(SecondaryButtonStyle())
                }

                Button("حذف العادة", role: .destructive) {
                    habitToDelete = habit
                }
                .font(.caption)
                .foregroundStyle(AppColors.danger)
                .buttonStyle(.borderless)
            }
            .padding(AppSpacing.md)
        }
    }

    private func recoveryTint(for state: HabitRecoveryEngine.RecoveryState) -> Color {
        switch state {
        case .onTrack, .recovered: return AppColors.emerald
        case .recovering, .paused: return AppColors.brightTeal
        case .atRisk: return AppColors.luminousAmber
        case .missed, .recoverySuggested: return AppColors.emberCoral
        case .insufficientData: return AppColors.secondaryText
        }
    }

    private func inspectorStatTile(title: String, value: String, tint: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            Text(value)
                .font(AppTypography.metric)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 10, glowTint: tint)
    }
    #endif

    // MARK: - Shared Compact Strip & Rows

    private var dayProgress: DailyProgress {
        let scheduled = scheduledForSelectedDay
        let done = scheduled.filter { $0.isCompleted(on: selectedDay) }.count
        return DailyProgress(done: done, total: scheduled.count)
    }

    private var dayLabel: String {
        selectedDay == todayKey ? "اليوم" : selectedDay.date(in: Calendar.gregorian().timeZone)
            .formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(AppLocale.arabic))
    }

    private var compactProgressStrip: some View {
        let progress = dayProgress
        let isComplete = progress.isComplete && !scheduledForSelectedDay.isEmpty
        let tint = isComplete ? AppColors.emerald : theme.colorIdentity.secondaryAccent

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if isComplete {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(AppColors.emerald)
                }
                Text(
                    scheduledForSelectedDay.isEmpty
                        ? "لا توجد عادات مجدولة"
                        : (isComplete
                            ? "أنجزت كل عادات \(dayLabel) — سلسلتك محفوظة!"
                            : "إنجاز \(dayLabel): \(progress.done) من \(progress.total)")
                )
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isComplete ? AppColors.emerald : Color.primary)

                Spacer()

                if !scheduledForSelectedDay.isEmpty {
                    Text("\(Int((progress.fraction * 100).rounded()))%")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(tint)
                }
            }

            if !scheduledForSelectedDay.isEmpty {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08))
                        if progress.fraction > 0 {
                            Capsule()
                                .fill(AppGradient.rainbowProgress)
                                .frame(width: max(8, proxy.size.width * progress.fraction))
                                .shadow(color: tint.opacity(0.50), radius: 5)
                        }
                    }
                }
                .frame(height: 6)
            }
        }
    }

    @ViewBuilder
    private var searchSection: some View {
        if searchResults.isEmpty {
            SearchEmptyStateView(query: searchText) {
                searchText = ""
            }
            .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(searchResults) { habit in
                    row(habit, isToday: habit.isScheduled(on: selectedDay), day: selectedDay)
                }
            } header: {
                Text("نتائج البحث")
                    .textCase(nil)
            }
        }
    }

    private func row(_ habit: Habit, isToday: Bool, day: DayKey) -> some View {
        HabitRow(
            habit: habit,
            isToday: isToday,
            day: day,
            isSelected: showsRowSelection(selectedHabit?.id == habit.id)
        )
        .id(habit.id)
        .onTapGesture {
            #if os(macOS)
            selectedHabitID = habit.id
            #else
            habitHistory = habit
            #endif
        }
        .contextMenu {
            Button("جلسة تركيز", systemImage: "timer") { focusHabit = habit }
            Button("سجل الإنجاز", systemImage: "calendar") { habitHistory = habit }
            Button("تعديل", systemImage: "pencil") { activeSheet = .edit(habit) }
            if habit.isPaused(on: day) {
                Button("استئناف", systemImage: "play.circle") { resume(habit) }
            } else {
                if habit.isScheduled(on: day) && !habit.isCompleted(on: day) {
                    Button("تخطي اليوم", systemImage: "forward.end") { skip(habit, on: day) }
                }
                Button("إيقاف مؤقت", systemImage: "pause.circle") { pause(habit) }
            }
            let archived = HabitManagementPersistence.isArchived(habit.id)
            Button(archived ? "إلغاء الأرشفة" : "أرشفة", systemImage: archived ? "tray.and.arrow.up" : "archivebox") {
                toggleArchive(habit)
            }
            Button("حذف", systemImage: "trash", role: .destructive) { habitToDelete = habit }
        } preview: {
            habitPreviewCard(habit, day: day)
        }
        .swipeActions(edge: .leading) {
            Button { habitHistory = habit } label: {
                Label("السجل", systemImage: "calendar")
            }
            .tint(.teal)

            if habit.isScheduled(on: day) && !habit.isCompleted(on: day) {
                Button { skip(habit, on: day) } label: {
                    Label("تخطي", systemImage: "forward.end.fill")
                }
                .tint(.orange)
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { habitToDelete = habit } label: {
                Label("حذف", systemImage: "trash")
            }
            Button { activeSheet = .edit(habit) } label: {
                Label("تعديل", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }

    private func habitPreviewCard(_ habit: Habit, day: DayKey) -> some View {
        let summary7 = habit.completionSummary(lastDays: 7, endingOn: todayKey)
        let streak = habit.currentStreak()
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                IconTile(systemImage: habit.icon, tint: habit.color, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(habit.name)
                        .font(AppTypography.rowTitle)
                        .lineLimit(2)
                    Text(habit.scheduleDescription)
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
                Spacer(minLength: 0)
            }

            HStack {
                Label(streak > 0 ? ArabicCount.streakDays(streak) : "بدون سلسلة", systemImage: "flame.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(streak > 0 ? AppColors.luminousAmber : AppColors.secondaryText)
                Spacer()
                Text("٧ أيام: \(Int((summary7.fraction * 100).rounded()))٪")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(habit.color)
            }

            ProgressBar(fraction: summary7.fraction, tint: habit.color, height: 6)
        }
        .padding(AppSpacing.md)
        .frame(width: 280)
        .background(AppColors.cardBackground)
    }

    private var emptyState: some View {
        EmptyStateView(
            title: "لا توجد عادات بعد",
            systemImage: "checkmark.circle",
            description: "العادات الصغيرة المتكررة تصنع فرقاً كبيراً. ابدأ بواحدة.",
            actionTitle: "إضافة عادة",
            action: { activeSheet = .add }
        )
    }

    private func showsRowSelection(_ selected: Bool) -> Bool {
        #if os(macOS)
        selected
        #else
        false
        #endif
    }

    private func pause(_ habit: Habit) {
        habit.pause(from: todayKey, in: context)
        afterScheduleChange(habit)
    }

    private func toggleArchive(_ habit: Habit) {
        let next = !HabitManagementPersistence.isArchived(habit.id)
        withAnimation(.snappy) {
            HabitManagementPersistence.setArchived(next, for: habit.id)
            archiveRevision += 1
        }
        Task {
            if next {
                await HabitReminder.removePending(for: habit.id)
            } else {
                await HabitReminder.refresh(habit: habit)
            }
        }
    }

    private func resume(_ habit: Habit) {
        habit.resume(on: todayKey, in: context)
        afterScheduleChange(habit)
    }

    private func skip(_ habit: Habit, on day: DayKey) {
        habit.skip(day: day, in: context)
        afterScheduleChange(habit)
    }

    private func afterScheduleChange(_ habit: Habit) {
        try? context.save()
        Task { await HabitReminder.refresh(habit: habit) }
    }

    private func delete(_ habit: Habit) {
        let snapshot = DeletedHabitSnapshot(habit, context: context)
        let pdfFile = HabitSmartPersistence.profile(for: habit.id).bookConfig.pdfFileName
        withAnimation(.snappy) {
            HabitProgressService.deleteData(for: habit.id, in: context)
            HabitSmartPersistence.deleteData(for: habit.id)
            BadHabitRecoveryPersistence.deleteData(for: habit.id)
            PDFBookStorage.removePDF(fileName: pdfFile)
            ActivityProgressEngine.cleanupOrphansForDeletedHabit(id: habit.id, in: context)
            context.delete(habit)
            deletedHabit = snapshot
        }
        try? context.save()
        WidgetSync.refresh(in: context)
        Task { await HabitReminder.removePending(for: habit.id) }

        hideUndoTask?.cancel()
        hideUndoTask = Task {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { deletedHabit = nil }
        }
    }

    private func undoDelete(_ snapshot: DeletedHabitSnapshot) {
        hideUndoTask?.cancel()
        let restored = snapshot.restore(in: context)
        try? context.save()
        withAnimation(.snappy) { deletedHabit = nil }
        Task { await HabitReminder.refresh(habit: restored) }
    }
}

// MARK: - Week Strip

private struct HabitWeekStripView: View {
    @Binding var selectedDay: DayKey
    let todayKey: DayKey
    let habits: [Habit]

    @State private var weekOffset: Int = 0

    private var weekDays: [DayKey] {
        let base = todayKey.adding(days: weekOffset * 7)
        let cal = Calendar.gregorian(firstWeekday: Calendar.current.firstWeekday)
        let baseDate = base.date(in: cal.timeZone)
        let weekday = cal.component(.weekday, from: baseDate)
        let distanceFromStart = (weekday - cal.firstWeekday + 7) % 7
        let start = base.adding(days: -distanceFromStart)
        return (0..<7).map { start.adding(days: $0) }
    }

    private var monthYearTitle: String {
        let date = selectedDay.date(in: Calendar.gregorian().timeZone)
        return date.formatted(.dateTime.month(.wide).year().locale(AppLocale.arabic))
    }

    var body: some View {
        VStack(spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                Text(monthYearTitle)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)

                if selectedDay != todayKey {
                    Button {
                        withAnimation(.snappy) {
                            weekOffset = 0
                            selectedDay = todayKey
                        }
                    } label: {
                        Text("اليوم")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.emberCoral)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AppColors.emberCoral.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                HStack(spacing: 4) {
                    Button {
                        withAnimation(.snappy) {
                            weekOffset -= 1
                            selectedDay = selectedDay.adding(days: -7)
                        }
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 28, height: 28)
                            .background(Color.primary.opacity(0.08), in: Circle())
                            .overlay {
                                Circle().strokeBorder(AppColors.cardStroke, lineWidth: 0.8)
                            }
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.snappy) {
                            weekOffset += 1
                            selectedDay = selectedDay.adding(days: 7)
                        }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 28, height: 28)
                            .background(Color.primary.opacity(0.08), in: Circle())
                            .overlay {
                                Circle().strokeBorder(AppColors.cardStroke, lineWidth: 0.8)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                ForEach(weekDays, id: \.self) { day in
                    let isSelected = day == selectedDay
                    let isToday = day == todayKey
                    let dayDate = day.date(in: Calendar.gregorian().timeZone)
                    let dayNumber = Calendar.gregorian().component(.day, from: dayDate)
                    let scheduled = habits.filter { $0.existed(on: day) && $0.isScheduled(on: day) }

                    Button {
                        withAnimation(.snappy) { selectedDay = day }
                    } label: {
                        VStack(spacing: 5) {
                            Text(Weekday.shortName(day.weekday))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(isSelected ? AppColors.emberCoral : AppColors.secondaryText)
                                .lineLimit(1)

                            Text("\(dayNumber)")
                                .font(.system(.subheadline, design: .rounded, weight: isSelected || isToday ? .bold : .medium).monospacedDigit())
                                .foregroundStyle(isSelected ? Color.white : (isToday ? AppColors.emberCoral : Color.primary))
                                .frame(width: 32, height: 32)
                                .background {
                                    if isSelected {
                                        Circle()
                                            .fill(AppColors.emberCoral)
                                            .shadow(color: AppColors.emberCoral.opacity(0.55), radius: 7)
                                    } else if isToday {
                                        Circle().strokeBorder(AppColors.emberCoral.opacity(0.45), lineWidth: 1.5)
                                    }
                                }

                            HStack(spacing: 3) {
                                ForEach(Array(scheduled.prefix(4)), id: \.id) { habit in
                                    let done = habit.isCompleted(on: day)
                                    Circle()
                                        .fill(done ? habit.color : habit.color.opacity(0.45))
                                        .frame(width: 4.5, height: 4.5)
                                }
                            }
                            .frame(height: 6)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Timeline Row

private struct HabitTimelineRow: View {
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme

    let habit: Habit
    let day: DayKey
    let isFirst: Bool
    let isLast: Bool
    var isAlternate: Bool = false
    let onTap: () -> Void
    let onDetailReport: () -> Void
    let onOpenPDF: () -> Void
    let onUpdateBook: () -> Void
    let onSOS: () -> Void
    let onOpenAdhkar: () -> Void
    let onFocus: () -> Void
    let onEdit: () -> Void
    let onSkip: () -> Void
    let onArchive: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let done = habit.isCompleted(on: day)
        let streak = habit.currentStreak()
        let kind = HabitProgressService.kind(for: habit.id, in: context)
        let weekly = HabitProgressService.weeklyProgress(for: habit, endingOn: day)
        let smartProfile = HabitSmartPersistence.profile(for: habit.id)
        let isBookMode = smartProfile.executionMode == .bookPages
        let hasPDF = smartProfile.bookConfig.hasPDF && PDFBookStorage.exists(fileName: smartProfile.bookConfig.pdfFileName)
        let isRecovery = smartProfile.executionMode == .recovery || kind == .negative
        let isAdhkar = smartProfile.executionMode == .adhkar || AdhkarPeriod.isAdhkarHabit(name: habit.name)
        let badgeGradient: [Color] = isAlternate
            ? [AppColors.luminousAmber, AppColors.emberCoral]
            : [theme.colorIdentity.secondaryAccent, AppColors.electricIndigo]

        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: done ? [habit.color.opacity(0.25), habit.color.opacity(0.15)] : badgeGradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 40, height: 40)
                    .shadow(color: (done ? habit.color : (badgeGradient.first ?? habit.color)).opacity(done ? 0.1 : 0.45), radius: 6)

                Image(systemName: habit.icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(done ? habit.color : Color.white)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 4) {
                Text(habit.name)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(done ? AppColors.secondaryText : Color.primary)
                    .strikethrough(done, color: AppColors.secondaryText)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(timeOrScheduleLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppColors.secondaryText)

                    if streak > 0 {
                        Text(kind == .negative ? "🔥 \(streak) يوم نظيف" : "🔥 \(ArabicCount.streakDays(streak))")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.luminousAmber)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(AppColors.luminousAmber.opacity(0.15), in: Capsule())
                    }

                    if kind == .negative {
                        Text("تجنب")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.emberCoral)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(AppColors.emberCoral.opacity(0.12), in: Capsule())
                    }

                    if let weekly {
                        Text("\(weekly.done)/\(weekly.target) أسبوعياً")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(weekly.done >= weekly.target ? AppColors.emerald : habit.color)
                    }
                }

                if !habit.cue.isEmpty {
                    Label(habit.cue, systemImage: "clock.arrow.circlepath")
                        .font(.caption2)
                        .foregroundStyle(theme.colorIdentity.softTintText)
                        .lineLimit(1)
                } else if !habit.identity.isEmpty {
                    Text(habit.identity)
                        .font(.caption2)
                        .foregroundStyle(habit.color.opacity(0.85))
                        .lineLimit(1)
                }

                HabitCountCaption(habit: habit, day: day)

                // أزرار سريعة ذكية للأذكار / الكتاب / PDF / وضع الطوارئ
                if isAdhkar || isBookMode || hasPDF || isRecovery {
                    HStack(spacing: 6) {
                        if isAdhkar {
                            Button(action: onOpenAdhkar) {
                                Label("قائمة الأذكار", systemImage: "moon.stars.fill")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.emerald)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppColors.emerald.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        if isRecovery {
                            Button(action: onSOS) {
                                Label("طوارئ", systemImage: "shield.lefthalf.filled")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.emberCoral)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppColors.emberCoral.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        if hasPDF {
                            Button(action: onOpenPDF) {
                                Label("اقرأ PDF", systemImage: "doc.text.fill")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppColors.accent.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        if isBookMode {
                            Button(action: onUpdateBook) {
                                Label("ص \(smartProfile.bookConfig.currentPage)", systemImage: "book.pages.fill")
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(AppColors.luminousAmber)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(AppColors.luminousAmber.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !done && !habit.minimumVersion.isEmpty {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                            if !habit.isCompleted(on: day) {
                                _ = ActivityProgressEngine.markHabitCompleted(habit, on: day, source: "minimumVersion", in: context)
                            }
                            HabitProgressService.setNote("أُنجزت بالنسخة الصغيرة: \(habit.minimumVersion)", for: habit.id, on: day, in: context)
                            try? context.save()
                            Task { await HabitReminder.refresh(habit: habit) }
                        }
                    } label: {
                        Label("النسخة الصغيرة: \(habit.minimumVersion)", systemImage: "bolt.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.emerald)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AppColors.emerald.opacity(0.13), in: Capsule())
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)

            HabitCheckControl(habit: habit, done: done, day: day, onStartTimer: onFocus)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
        .contextMenu {
            if isAdhkar {
                Button("فتح قائمة الأذكار", systemImage: "moon.stars.fill", action: onOpenAdhkar)
            }
            Button("تقرير العادة التفصيلي", systemImage: "chart.line.uptrend.xyaxis", action: onDetailReport)
            if hasPDF {
                Button("فتح الكتاب (PDF)", systemImage: "doc.text.fill", action: onOpenPDF)
            }
            if isBookMode {
                Button("تحديث صفحة الكتاب", systemImage: "book.pages.fill", action: onUpdateBook)
            }
            if isRecovery {
                Button("وضع الطوارئ والتعافي", systemImage: "shield.lefthalf.filled", action: onSOS)
            }
            Button("جلسة تركيز", systemImage: "timer", action: onFocus)
            Button("سجل الإنجاز", systemImage: "calendar", action: onTap)
            Button("تعديل", systemImage: "pencil", action: onEdit)
            if kind == .negative && done {
                Button("بداية جديدة (تصفير لطيف)", systemImage: "arrow.counterclockwise.heart") {
                    withAnimation(.snappy) {
                        _ = ActivityProgressEngine.toggleHabit(habit, on: day, source: "negativeReset", in: context)
                        HabitProgressService.setNote("بداية جديدة لطيفة — كل يوم فرصة جديدة", for: habit.id, on: day, in: context)
                        try? context.save()
                    }
                }
            }
            if !done {
                Button("تخطي اليوم", systemImage: "forward.end", action: onSkip)
            }
            Button("أرشفة", systemImage: "archivebox", action: onArchive)
            Button("حذف", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }

    private var timeOrScheduleLabel: String {
        if let minutes = habit.reminderMinutes {
            var comps = DateComponents()
            comps.hour = minutes / 60
            comps.minute = minutes % 60
            if let date = Calendar.gregorian().date(from: comps) {
                return date.formatted(.dateTime.hour().minute().locale(AppLocale.arabic))
            }
        }
        return habit.scheduleDescription
    }
}

// MARK: - Celebration Burst

private struct CelebrationBurstView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    private let colors: [Color] = [
        AppColors.emerald,
        AppColors.luminousAmber,
        AppColors.emberCoral,
        AppColors.electricIndigo,
        AppColors.brightTeal
    ]

    var body: some View {
        ZStack {
            if !reduceMotion {
                ForEach(0..<18, id: \.self) { index in
                    let angle = Double(index) * (360.0 / 18.0) * .pi / 180.0
                    let radius: CGFloat = animate ? 150 : 12
                    Circle()
                        .fill(colors[index % colors.count])
                        .frame(width: 9, height: 9)
                        .offset(x: cos(angle) * radius, y: sin(angle) * radius)
                        .opacity(animate ? 0 : 1)
                }
            }

            VStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(AppColors.emerald)
                Text("أنجزت يومك بالكامل!")
                    .font(.subheadline.weight(.bold))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .scaleEffect(animate ? 1 : 0.85)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.4)) {
                animate = true
            }
        }
    }
}

