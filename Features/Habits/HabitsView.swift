import SwiftUI
import SwiftData

private enum HabitSheet: Identifiable {
    case add
    case edit(Habit)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let habit): habit.id.uuidString
        }
    }
}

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

struct HabitsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppShell.self) private var shell
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \ItemGroup.sortOrder) private var groups: [ItemGroup]

    @AppStorage("habits.viewMode") private var viewModeRaw: String = HabitViewMode.timeline.rawValue
    @State private var selectedDay: DayKey = DayKey.today(calendar: .gregorian())
    @State private var dayStatusFilter: HabitDayStatusFilter = .all
    @State private var sortOption: HabitSortOption = .reminderTime
    @State private var selectedGroupFilterID: UUID?
    @State private var showsArchived = false
    @State private var archiveRevision = 0
    @State private var showCompletedSection = false
    @State private var showsInspector = true

    @State private var activeSheet: HabitSheet?
    @State private var habitToDelete: Habit?
    @State private var habitHistory: Habit?
    @State private var focusHabit: Habit?
    @State private var showCelebration = false
    @State private var showsGroups = false
    @State private var showsReport = false
    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var searchTask: Task<Void, Never>?
    @State private var filter: HabitFilter = .today
    @State private var selectedHabitID: UUID?
    @State private var deletedHabit: DeletedHabitSnapshot?
    @State private var hideUndoTask: Task<Void, Never>?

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
            .searchable(text: $searchText, prompt: "ابحث في العادات")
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
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.habits.title, displayMode: .inline)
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

                    Button("إدارة المجموعات", systemImage: "folder") { showsGroups = true }
                    Toggle("المؤرشفة (\(archivedHabits.count))", isOn: $showsArchived)
                } label: {
                    Label("خيارات", systemImage: "ellipsis.circle")
                }
            }
            #else
            ToolbarItemGroup(placement: .primaryAction) {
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
        .sheet(item: $activeSheet) { sheet in
            Group {
                switch sheet {
                case .add: AddEditHabitView()
                case .edit(let habit): AddEditHabitView(habit: habit)
                }
            }
            .appSheetPresentation()
        }
        .sheet(isPresented: $showsGroups) {
            GroupsManagerView()
                .appSheetPresentation()
        }
        .sheet(item: $habitHistory) { habit in
            HabitHistoryView(habit: habit)
                .appSheetPresentation()
        }
        .sheet(item: $focusHabit) { habit in
            HabitFocusTimerSheet(habit: habit, day: selectedDay)
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsReport) {
            HabitReportView(habits: habits, groups: groups)
                .appSheetPresentation()
        }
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
        .animation(.snappy, value: deletedHabit == nil)
    }

    // MARK: - iPhone Content (Unified Compact Week Dock + Timeline or List)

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

    private var iPhoneTimelineView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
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
                    .appCard(padding: 16)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(timelineHabits.enumerated()), id: \.element.id) { index, habit in
                            HabitTimelineRow(
                                habit: habit,
                                day: selectedDay,
                                isFirst: index == 0,
                                isLast: index == timelineHabits.count - 1,
                                onTap: { habitHistory = habit },
                                onFocus: { focusHabit = habit },
                                onEdit: { activeSheet = .edit(habit) },
                                onSkip: { skip(habit, on: selectedDay) },
                                onArchive: { toggleArchive(habit) },
                                onDelete: { habitToDelete = habit }
                            )
                            .id(habit.id)
                        }
                    }
                    .appCard(padding: 14)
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
                        .appCard(padding: 12)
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
                        .appCard(padding: 12)
                    }
                }
            }
            .appScreenContent(maxWidth: 720)
        }
    }

    private var weekAndProgressContent: some View {
        VStack(spacing: AppSpacing.sm) {
            HabitWeekStripView(
                selectedDay: $selectedDay,
                todayKey: todayKey,
                habits: habits
            )
            Divider()
            compactProgressStrip
        }
    }

    private var unifiedWeekAndProgressCard: some View {
        weekAndProgressContent
            .appCard(padding: 12)
    }

    private var dayStatusAndModeBar: some View {
        HStack(spacing: AppSpacing.xs) {
            ForEach(HabitDayStatusFilter.allCases) { item in
                let isSelected = dayStatusFilter == item
                Button {
                    withAnimation(.snappy) { dayStatusFilter = item }
                } label: {
                    Text(item.rawValue)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : AppColors.secondaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? AppColors.accent : AppColors.secondarySurface,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            Button {
                withAnimation(.snappy) {
                    viewModeRaw = (viewMode == .timeline ? HabitViewMode.list : .timeline).rawValue
                }
            } label: {
                Image(systemName: HabitViewMode.list.systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(width: 30, height: 30)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("التبديل إلى عرض القائمة")
        }
    }

    // MARK: - iPhone List (Compact Inset-Grouped)

    private var iPhoneList: some View {
        List {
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

    // MARK: - macOS Adaptive 2-Pane Split Workspace

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 340 : 296
        let showSideInspector = showsInspector && sizeClass != .compact && selectedHabit != nil

        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: AppSpacing.sm) {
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
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, AppSpacing.sm)

                Divider()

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
            .frame(minWidth: 340, maxWidth: .infinity)

            if showSideInspector, let habit = selectedHabit {
                Divider()
                macOSInspector(for: habit)
                    .frame(width: inspectorWidth)
                    .frame(maxHeight: .infinity)
                    .background(AppColors.secondarySurface)
            }
        }
    }

    private func macOSInspector(for habit: Habit) -> some View {
        let done = habit.isCompleted(on: selectedDay)
        let streak = habit.currentStreak()
        let best = habit.bestStreak()
        let summary7 = habit.completionSummary(lastDays: 7, endingOn: todayKey)
        let summary30 = habit.completionSummary(lastDays: 30, endingOn: todayKey)
        let squares = (0..<49).reversed().map { offset -> ActivitySquare in
            let day = todayKey.adding(days: -offset)
            let date = day.date(in: Calendar.gregorian().timeZone)
            if !habit.existed(on: day) || !habit.isScheduled(on: day) {
                return ActivitySquare(date: date, intensity: nil)
            }
            return ActivitySquare(date: date, intensity: habit.isCompleted(on: day) ? 1 : 0)
        }

        return ScrollView {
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
                        Button {
                            withAnimation(.snappy) { habit.toggle(on: selectedDay, in: context) }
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

                        Button {
                            focusHabit = habit
                        } label: {
                            Image(systemName: "timer")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .help("بدء جلسة تركيز")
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
                .appCard(padding: 12)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("النشاط (آخر 7 أسابيع)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                    ActivitySquaresGrid(squares: squares, tint: habit.color, size: 15, spacing: 4)
                }
                .appCard(padding: 12)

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
        .appCard(padding: 10)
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
        let tint = isComplete ? AppColors.emerald : AppColors.brightTeal

        return VStack(alignment: .leading, spacing: 6) {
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
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isComplete ? AppColors.emerald : Color.primary)

                Spacer()

                if !scheduledForSelectedDay.isEmpty {
                    Text("\(Int((progress.fraction * 100).rounded()))٪")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(tint)
                }
            }

            if !scheduledForSelectedDay.isEmpty {
                ProgressBar(fraction: progress.fraction, tint: tint, height: 5)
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
        withAnimation(.snappy) {
            HabitProgressService.deleteData(for: habit.id, in: context)
            context.delete(habit)
            deletedHabit = snapshot
        }
        try? context.save()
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
                            .frame(width: 26, height: 26)
                            .background(AppColors.secondarySurface, in: Circle())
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
                            .frame(width: 26, height: 26)
                            .background(AppColors.secondarySurface, in: Circle())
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
                                .foregroundStyle(isSelected ? .white : (isToday ? AppColors.emberCoral : .primary))
                                .frame(width: 32, height: 32)
                                .background {
                                    if isSelected {
                                        Circle().fill(AppColors.emberCoral)
                                    } else if isToday {
                                        Circle().strokeBorder(AppColors.emberCoral.opacity(0.45), lineWidth: 1.5)
                                    }
                                }

                            HStack(spacing: 3) {
                                ForEach(Array(scheduled.prefix(4)), id: \.id) { habit in
                                    let done = habit.isCompleted(on: day)
                                    Circle()
                                        .fill(done ? habit.color : habit.color.opacity(0.32))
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

    let habit: Habit
    let day: DayKey
    let isFirst: Bool
    let isLast: Bool
    let onTap: () -> Void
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

        HStack(alignment: .center, spacing: AppSpacing.md) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(isFirst ? Color.clear : habit.color.opacity(0.28))
                    .frame(width: 2, height: 12)

                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(done ? habit.color.opacity(0.20) : habit.color)
                        .frame(width: 34, height: 34)

                    Image(systemName: habit.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(done ? habit.color : .white)
                }

                Rectangle()
                    .fill(isLast ? Color.clear : habit.color.opacity(0.28))
                    .frame(width: 2, height: 12)
            }
            .frame(width: 34)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(timeOrScheduleLabel)
                        .font(.caption2.weight(.medium).monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)

                    if streak > 0 {
                        Label(ArabicCount.streakDays(streak), systemImage: "flame.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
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

                Text(habit.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(done ? AppColors.secondaryText : Color.primary)
                    .strikethrough(done, color: AppColors.secondaryText)
                    .lineLimit(1)

                if !habit.identity.isEmpty {
                    Text(habit.identity)
                        .font(.caption2)
                        .foregroundStyle(habit.color.opacity(0.85))
                        .lineLimit(1)
                }

                HabitCountCaption(habit: habit, day: day)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)

            HabitCheckControl(habit: habit, done: done, day: day)
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("جلسة تركيز", systemImage: "timer", action: onFocus)
            Button("سجل الإنجاز", systemImage: "calendar", action: onTap)
            Button("تعديل", systemImage: "pencil", action: onEdit)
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

// MARK: - Focus Timer Sheet

private struct HabitFocusTimerSheet: View {
    let habit: Habit
    let day: DayKey

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var totalSeconds: Int = 15 * 60
    @State private var remainingSeconds: Int = 15 * 60
    @State private var isRunning = false
    @State private var timerTask: Task<Void, Never>?

    private let presets = [5, 15, 25, 45]

    private var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return 1 - (Double(remainingSeconds) / Double(totalSeconds))
    }

    private var formattedRemaining: String {
        let m = remainingSeconds / 60
        let s = remainingSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: AppSpacing.lg) {
                HStack(spacing: AppSpacing.sm) {
                    IconTile(systemImage: habit.icon, tint: habit.color, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name)
                            .font(AppTypography.sectionTitle)
                        if !habit.identity.isEmpty {
                            Text(habit.identity)
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                    Spacer()
                }
                .appCard(padding: 12)

                ZStack {
                    Circle()
                        .stroke(habit.color.opacity(0.16), lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(habit.color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.4), value: progress)

                    VStack(spacing: 4) {
                        Text(formattedRemaining)
                            .font(.system(size: 42, weight: .bold, design: .rounded).monospacedDigit())
                        Text(isRunning ? "قيد التركيز" : "جاهز للبدء")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
                .frame(width: 210, height: 210)
                .padding(.vertical, AppSpacing.sm)

                HStack(spacing: AppSpacing.xs) {
                    ForEach(presets, id: \.self) { mins in
                        let selected = totalSeconds == mins * 60
                        Button {
                            setDuration(minutes: mins)
                        } label: {
                            Text("\(mins) د")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? .white : AppColors.secondaryText)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(selected ? habit.color : AppColors.secondarySurface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: AppSpacing.md) {
                    Button {
                        toggleTimer()
                    } label: {
                        Label(isRunning ? "إيقاف مؤقت" : "بدء الجلسة", systemImage: isRunning ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        completeAndDismiss()
                    } label: {
                        Label("إنجاز", systemImage: "checkmark")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Spacer(minLength: 0)
            }
            .padding(AppSpacing.md)
            .navigationTitle("جلسة تركيز")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") {
                        timerTask?.cancel()
                        dismiss()
                    }
                }
            }
            .onDisappear { timerTask?.cancel() }
        }
    }

    private func setDuration(minutes: Int) {
        timerTask?.cancel()
        isRunning = false
        totalSeconds = minutes * 60
        remainingSeconds = minutes * 60
    }

    private func toggleTimer() {
        if isRunning {
            timerTask?.cancel()
            isRunning = false
        } else {
            isRunning = true
            timerTask = Task {
                while !Task.isCancelled && remainingSeconds > 0 {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { break }
                    if remainingSeconds > 0 {
                        remainingSeconds -= 1
                    }
                    if remainingSeconds == 0 {
                        completeAndDismiss()
                        break
                    }
                }
            }
        }
    }

    private func completeAndDismiss() {
        timerTask?.cancel()
        if !habit.isCompleted(on: day) {
            withAnimation(.snappy) { habit.toggle(on: day, in: context) }
            try? context.save()
            Task { await HabitReminder.refresh(habit: habit) }
        }
        dismiss()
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
