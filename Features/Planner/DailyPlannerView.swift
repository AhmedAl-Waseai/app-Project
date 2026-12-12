import SwiftUI
import SwiftData

/// نوع العرض داخل مساحة التخطيط: الجدول الزمني اليومي أو التقويم الموحد متعدد المجالات.
enum PlannerDisplayMode: String, CaseIterable, Identifiable {
    case timeline = "المخطط اليومي"
    case calendar = "التقويم الموحد"

    var id: String { rawValue }
}

private enum CalendarSubmode: String, CaseIterable, Identifiable {
    case monthly = "شهري"
    case weekly = "أسبوعي"
    case daily = "يومي"
    case agenda = "الأجندة"

    var id: String { rawValue }
}

/// مساحة التخطيط اليومي والتقويم الموحد (Time-Blocking + Unified Multi-Domain Calendar).
struct DailyPlannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \DailyTask.day) private var tasks: [DailyTask]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var goalLinks: [GoalTaskLink]
    @Query(sort: \FinanceObligation.dueDate) private var obligations: [FinanceObligation]
    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var sleepLogs: [SleepLog]

    @AppStorage(AppSettingsKeys.busyDayKey) private var busyDayKey: String = ""
    @AppStorage(AppSettingsKeys.macPlannerInspectorVisible) private var macInspectorVisible: Bool = true
    @AppStorage(AppSettingsKeys.weekStartWeekdayOverride) private var weekStartWeekdayOverride: Int = 0
    @State private var calendarSubmode: CalendarSubmode = .monthly
    @State private var showsWeeklyPlanningSheet: Bool = false
    @State private var plannerUndoMessage: String? = nil
    @State private var plannerUndoAction: (() -> Void)? = nil

    @State private var mode: PlannerDisplayMode
    @State private var selectedDay: DayKey
    @State private var displayedMonth: Date
    @State private var scheduleTarget: ScheduleTarget?
    @State private var refreshToken = UUID()
    @State private var presentationStore = IntelligencePresentationStore()

    // MARK: - macOS Productivity State
    @State private var selectedSelection: PlannerSelection?
    @State private var targetedHour: Int?
    @State private var isUnscheduledDropTargeted: Bool = false
    @State private var pendingDrop: PendingDropConfirmation?
    @State private var rebalanceProposal: RebalanceProposal?
    @State private var recommendationVersion = 0
    @State private var pendingRecommendationConfirmation: PlannerRecommendationConfirmation?

    let showsModePicker: Bool
    let showsCloseButton: Bool
    let onOpenTimeline: (() -> Void)?

    init(
        initialMode: PlannerDisplayMode = .timeline,
        initialDay: DayKey = DayKey.today(calendar: .gregorian()),
        showsModePicker: Bool = true,
        showsCloseButton: Bool = true,
        onOpenTimeline: (() -> Void)? = nil
    ) {
        _mode = State(initialValue: initialMode)
        _selectedDay = State(initialValue: initialDay)
        _displayedMonth = State(initialValue: initialDay.date())
        self.showsModePicker = showsModePicker
        self.showsCloseButton = showsCloseButton
        self.onOpenTimeline = onOpenTimeline
    }

    private var todayKey: DayKey { DayKey.today(calendar: .gregorian()) }
    private var isToday: Bool { selectedDay == todayKey }
    private var isBusyDayToday: Bool { busyDayKey == todayKey.rawValue }

    private var dayPlanPresentation: DailyPlanPresentation {
        _ = refreshToken
        return presentationStore.dailyPlanPresentation(
            for: selectedDay,
            tasks: tasks,
            habits: habits,
            goals: goals,
            links: goalLinks,
            sleepLogs: sleepLogs
        )
    }

    private var dayPlan: DayPlanSummary {
        dayPlanPresentation.dayPlanSummary
    }

    private var monthSummaries: [DayCalendarSummary] {
        DailyPlannerEngine.buildMonthCalendar(
            for: displayedMonth,
            tasks: tasks,
            habits: habits,
            obligations: obligations,
            sleepLogs: sleepLogs
        )
    }

    var body: some View {
        NavigationStack {
            #if os(macOS)
            macOSWorkspaceBody
            #else
            iOSWorkspaceBody
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: .plannerScheduleDidChange)) { _ in
            refreshToken = UUID()
        }
        .onReceive(NotificationCenter.default.publisher(for: .macToggleInspector)) { _ in
            #if os(macOS)
            withAnimation(.snappy) { macInspectorVisible.toggle() }
            #endif
        }
        .confirmationDialog(
            "تأكيد الجدولة رغم التنبيه",
            isPresented: Binding(
                get: { pendingDrop != nil },
                set: { if !$0 { pendingDrop = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pending = pendingDrop {
                Button("جدولة في \(DailyPlannerEngine.formattedTime(pending.evaluation.targetStartMinute)) على أي حال") {
                    commitDrop(payload: pending.payload, startMinute: pending.evaluation.targetStartMinute)
                    pendingDrop = nil
                }
                Button("إلغاء", role: .cancel) {
                    pendingDrop = nil
                }
            }
        } message: {
            if let pending = pendingDrop {
                Text(pending.evaluation.warningSummary ?? "يوجد تداخل زمني أو وقوع ضمن ساعات الراحة.")
            }
        }
        .sheet(isPresented: $showsWeeklyPlanningSheet) {
            WeeklyPlanDraftSheet(
                startDay: selectedDay,
                tasks: tasks,
                habits: habits,
                goals: goals,
                goalLinks: goalLinks,
                sleepLogs: sleepLogs
            ) {
                refreshToken = UUID()
            }
            .appSheetPresentation()
        }
        .overlay(alignment: .bottom) {
            if let msg = plannerUndoMessage {
                UndoBanner(
                    message: msg,
                    onUndo: {
                        plannerUndoAction?()
                        withAnimation(.snappy) {
                            plannerUndoMessage = nil
                            plannerUndoAction = nil
                        }
                    },
                    onDismiss: {
                        withAnimation(.snappy) {
                            plannerUndoMessage = nil
                            plannerUndoAction = nil
                        }
                    }
                )
                .padding(.horizontal, AppSpacing.md)
                .padding(.bottom, AppSpacing.md)
            }
        }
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
                    commitPlannerRecommendation(pending.recommendation)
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

    // MARK: - iOS Body (Preserved)

    private var iOSWorkspaceBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if showsModePicker {
                    modePicker
                }

                if mode == .timeline {
                    timelineWorkspace
                } else {
                    unifiedCalendarWorkspace
                }
            }
            .appScreenContent(maxWidth: 820)
        }
        .appScreenBackground()
        .navigationTitle(showsModePicker ? "المخطط والتقويم" : (mode == .timeline ? "المخطط اليومي" : "التقويم الموحد"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
            }

            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 8) {
                    Button {
                        showsWeeklyPlanningSheet = true
                    } label: {
                        Label("الأسبوع", systemImage: "calendar.badge.plus")
                    }
                    if isToday {
                    Button {
                        withAnimation(.snappy) {
                            busyDayKey = isBusyDayToday ? "" : todayKey.rawValue
                            refreshToken = UUID()
                        }
                    } label: {
                        Label(
                            isBusyDayToday ? "يوم عادي" : "يوم مزدحم",
                            systemImage: isBusyDayToday ? "bolt.fill" : "bolt"
                        )
                        .foregroundStyle(isBusyDayToday ? AppColors.luminousAmber : AppColors.secondaryText)
                    }
                    }
                }
            }
        }
        .sheet(item: $scheduleTarget) { target in
            PlannerSlotPickerSheet(target: target) { startMinute, duration in
                applySchedule(target: target, startMinute: startMinute, durationMinutes: duration)
            } onUnschedule: {
                clearSchedule(target: target)
            }
            .appSheetPresentation()
        }
    }

    // MARK: - macOS Professional Multi-Pane Workspace

    #if os(macOS)
    private var macOSWorkspaceBody: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    HStack(spacing: AppSpacing.md) {
                        modePicker
                            .frame(maxWidth: 320)
                        Spacer()
                        dayNavigatorCompact
                    }

                    if mode == .timeline {
                        macOSTimelineWorkspace
                    } else {
                        unifiedCalendarWorkspace
                    }
                }
                .padding(AppSpacing.lg)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appScreenBackground()

            if macInspectorVisible && mode == .timeline {
                macPlannerInspector
            }
        }
        .navigationTitle("المخطط والتقويم")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if isToday {
                    Button {
                        withAnimation(.snappy) {
                            busyDayKey = isBusyDayToday ? "" : todayKey.rawValue
                            refreshToken = UUID()
                        }
                    } label: {
                        Label(
                            isBusyDayToday ? "يوم عادي" : "يوم مزدحم",
                            systemImage: isBusyDayToday ? "bolt.fill" : "bolt"
                        )
                    }
                    .help("تبديل وضع اليوم المزدحم")
                }

                Button {
                    showsWeeklyPlanningSheet = true
                } label: {
                    Label("تخطيط الأسبوع", systemImage: "calendar.badge.plus")
                }
                .help("توليد ومراجعة مسودة خطة الأسبوع")

                if mode == .timeline {
                    Button {
                        generateRebalanceProposal()
                    } label: {
                        Label("إعادة توازن اليوم", systemImage: "wand.and.stars")
                    }
                    .help("اقتراح إعادة ترتيب غير تلقائية للمهام المتبقية")

                    Button {
                        withAnimation(.snappy) { macInspectorVisible.toggle() }
                    } label: {
                        Label("التفاصيل", systemImage: "sidebar.trailing")
                    }
                    .help("إظهار أو إخفاء لوحة التفاصيل (⌥⌘I)")
                }
            }
        }
        .sheet(item: $scheduleTarget) { target in
            PlannerSlotPickerSheet(target: target) { startMinute, duration in
                applySchedule(target: target, startMinute: startMinute, durationMinutes: duration)
            } onUnschedule: {
                clearSchedule(target: target)
            }
            .appSheetPresentation()
        }
    }

    private var dayNavigatorCompact: some View {
        let date = selectedDay.date()
        return HStack(spacing: 8) {
            Button {
                withAnimation(.snappy) {
                    selectedDay = selectedDay.adding(days: -1)
                    displayedMonth = selectedDay.date()
                    rebalanceProposal = nil
                }
            } label: {
                Image(systemName: "chevron.backward")
                    .frame(width: 28, height: 28)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)

            Text(date, format: .dateTime.weekday(.wide).day().month(.wide).locale(AppLocale.current))
                .font(.subheadline.weight(.bold))

            if !isToday {
                Button("اليوم") {
                    withAnimation(.snappy) {
                        selectedDay = todayKey
                        displayedMonth = todayKey.date()
                        rebalanceProposal = nil
                    }
                }
                .font(.caption.weight(.bold))
                .buttonStyle(.bordered)
            }

            Button {
                withAnimation(.snappy) {
                    selectedDay = selectedDay.adding(days: 1)
                    displayedMonth = selectedDay.date()
                    rebalanceProposal = nil
                }
            } label: {
                Image(systemName: "chevron.forward")
                    .frame(width: 28, height: 28)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var macOSTimelineWorkspace: some View {
        let plan = dayPlan
        let presentation = dayPlanPresentation
        let analysis = presentation.analysisReport

        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            // Metrics strip including available capacity & workload
            HStack(spacing: 10) {
                metricTile(
                    title: "المخطط",
                    value: DailyPlannerEngine.formattedDuration(plan.plannedMinutes),
                    tint: AppColors.electricIndigo,
                    icon: "clock.fill"
                )
                metricTile(
                    title: "المنجز",
                    value: DailyPlannerEngine.formattedDuration(plan.completedMinutes),
                    tint: AppColors.emerald,
                    icon: "checkmark.circle.fill"
                )
                metricTile(
                    title: "الوقت المتاح",
                    value: DailyPlannerEngine.formattedDuration(analysis.plan.availableTime.remainingOpenMinutes),
                    tint: AppColors.brightTeal,
                    icon: "hourglass"
                )
                metricTile(
                    title: "غير مجدول",
                    value: "\(plan.unscheduled.count)",
                    tint: plan.unscheduled.isEmpty ? AppColors.secondaryText : AppColors.luminousAmber,
                    icon: "tray.full.fill"
                )
                metricTile(
                    title: "الحمل",
                    value: analysis.plan.workload.level.title,
                    tint: workloadTint(analysis.plan.workload.level),
                    icon: "gauge.medium"
                )
            }

            if !plan.conflicts.isEmpty {
                conflictsBanner(plan.conflicts)
            }

            if plan.isBusyDay {
                busyModeBanner
            }

            if let proposal = rebalanceProposal {
                rebalanceProposalCard(proposal)
            }

            HStack(alignment: .top, spacing: AppSpacing.md) {
                // Interactive Hour-by-Hour Timeline (Drop Targets + Draggable Blocks)
                macHourTimelineColumn(plan: plan, analysis: analysis)
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                // Right Column: Unscheduled Queue (Draggable) + Free Windows + Next Best Action
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    macUnscheduledDropQueue(plan: plan)
                    macAvailableTimeCard(analysis.plan.availableTime)
                    macNextBestActionCard(analysis.nextBestAction, recommendations: presentation.recommendations)
                }
                .frame(width: 320, alignment: .topLeading)
            }
        }
    }

    private func macHourTimelineColumn(plan: DayPlanSummary, analysis: DayAnalysisReport) -> some View {
        let hours = Array(6...22)
        let prefs = PlanningPreferencesStore.load()

        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack {
                SectionHeader(
                    title: "الخط الزمني التفاعلي",
                    systemImage: "calendar.day.timeline.left",
                    tint: theme.colorIdentity.accent,
                    count: plan.blocks.count
                )
                Spacer()
                Text("اسحب أي مهمة أو عادة وأفلتها على الساعة المناسبة")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }

            VStack(spacing: 4) {
                ForEach(hours, id: \.self) { hour in
                    let slotStart = hour * 60
                    let slotEnd = slotStart + 60
                    let blocksInHour = plan.blocks.filter { $0.startMinute >= slotStart && $0.startMinute < slotEnd }
                    let isQuietSlot = PlannerDropValidator.checkQuietOrSleepOverlap(
                        startMinute: slotStart,
                        endMinute: slotEnd,
                        day: selectedDay,
                        sleepLogs: sleepLogs,
                        preferences: prefs,
                        defaults: .standard
                    ).overlaps
                    let isFreeWindow = analysis.plan.availableTime.freeWindows.contains {
                        $0.startMinute < slotEnd && $0.endMinute > slotStart
                    }
                    let isTargeted = targetedHour == hour

                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(DailyPlannerEngine.formattedTime(slotStart))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(isQuietSlot ? AppColors.sleepIndigo : AppColors.secondaryText)
                                .environment(\.layoutDirection, .leftToRight)
                            if isQuietSlot {
                                Text("راحة")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(AppColors.sleepIndigo)
                            } else if blocksInHour.isEmpty && isFreeWindow {
                                Text("متاح")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(AppColors.brightTeal)
                            }
                        }
                        .frame(width: 56, alignment: .trailing)
                        .padding(.top, 6)

                        VStack(alignment: .leading, spacing: 6) {
                            if blocksInHour.isEmpty {
                                HStack {
                                    if isTargeted {
                                        Label("إفلات عند \(DailyPlannerEngine.formattedTime(slotStart))", systemImage: "arrow.down.circle.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(theme.colorIdentity.accent)
                                    } else {
                                        Text(isQuietSlot ? "فترة راحة / هدوء" : "فترة متاحة")
                                            .font(.caption2)
                                            .foregroundStyle(AppColors.secondaryText.opacity(0.65))
                                    }
                                    Spacer()
                                }
                                .frame(minHeight: 34)
                                .padding(.horizontal, 10)
                            } else {
                                ForEach(blocksInHour) { block in
                                    macDraggableBlockRow(block)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(
                                    isTargeted
                                    ? theme.colorIdentity.accent.opacity(0.14)
                                    : (isQuietSlot ? AppColors.sleepIndigo.opacity(0.06) : AppColors.secondarySurface.opacity(0.45))
                                )
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(
                                    isTargeted ? theme.colorIdentity.accent : AppColors.rowSeparator.opacity(0.5),
                                    style: StrokeStyle(lineWidth: isTargeted ? 1.5 : 0.7, dash: isTargeted ? [4, 3] : [])
                                )
                        }
                    }
                    .dropDestination(for: PlannerDragPayload.self) { items, _ in
                        guard let payload = items.first else { return false }
                        handleDrop(payload: payload, targetStartMinute: slotStart)
                        return true
                    } isTargeted: { hovering in
                        targetedHour = hovering ? hour : (targetedHour == hour ? nil : targetedHour)
                    }
                }
            }
            .appCard(padding: 12, cornerRadius: 18)
        }
    }

    private func macDraggableBlockRow(_ block: PlannerTimeBlock) -> some View {
        let tint: Color = block.isDone
            ? AppColors.emerald
            : (block.isOverdue ? AppColors.crimson : (block.kind == .task ? AppColors.electricIndigo : AppColors.brightTeal))
        let isSelected = selectedSelection?.entityID == block.entityID && selectedSelection?.kind == block.kind
        let knownDuration: Int? = block.kind == .task
            ? TaskPlanMetaStore.load(for: block.entityID).estimatedMinutes
            : DailyPlannerEngine.defaultHabitDurationMinutes
        let payload = PlannerDragPayload(
            entityID: block.entityID,
            kind: block.kind,
            title: block.title,
            knownDurationMinutes: knownDuration,
            currentStartMinute: block.startMinute,
            isDone: block.isDone
        )

        return HStack(spacing: 8) {
            CompletionButton(isDone: block.isDone, tint: tint, size: 20) {
                toggleBlock(block)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(block.title)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(block.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(block.isDone ? AppColors.secondaryText : .primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(DailyPlannerEngine.formattedTime(block.startMinute))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(tint)
                        .environment(\.layoutDirection, .leftToRight)
                    Text("·")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    Text(DailyPlannerEngine.formattedDuration(block.durationMinutes))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                    if block.isOverdue {
                        Text("· متأخرة")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.crimson)
                    }
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "line.3.horizontal")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText.opacity(0.6))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? tint.opacity(0.16) : AppColors.cardBackground)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isSelected ? tint : tint.opacity(0.28), lineWidth: isSelected ? 1.5 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedSelection = PlannerSelection(entityID: block.entityID, kind: block.kind)
            macInspectorVisible = true
        }
        .draggable(payload)
    }

    private func macUnscheduledDropQueue(plan: DayPlanSummary) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            SectionHeader(
                title: "بدون وقت محدد",
                systemImage: "tray.full",
                tint: AppColors.luminousAmber,
                count: plan.unscheduled.count
            )

            VStack(spacing: 6) {
                if plan.unscheduled.isEmpty {
                    Text("اسحب كتلة زمنية إلى هنا لإلغاء وقتها المحدد.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                } else {
                    ForEach(plan.unscheduled) { item in
                        macDraggableUnscheduledRow(item)
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isUnscheduledDropTargeted ? AppColors.luminousAmber.opacity(0.14) : AppColors.cardBackground)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isUnscheduledDropTargeted ? AppColors.luminousAmber : AppColors.rowSeparator.opacity(0.6),
                        lineWidth: isUnscheduledDropTargeted ? 1.5 : 0.8
                    )
            }
            .dropDestination(for: PlannerDragPayload.self) { items, _ in
                guard let payload = items.first, payload.currentStartMinute != nil else { return false }
                unscheduleDraggedItem(payload)
                return true
            } isTargeted: { hovering in
                isUnscheduledDropTargeted = hovering
            }
        }
    }

    private func macDraggableUnscheduledRow(_ item: UnscheduledPlannerItem) -> some View {
        let tint: Color = item.isDone
            ? AppColors.emerald
            : (item.isOverdue ? AppColors.crimson : (item.kind == .task ? AppColors.electricIndigo : AppColors.brightTeal))
        let isSelected = selectedSelection?.entityID == item.entityID && selectedSelection?.kind == item.kind
        let knownDuration: Int? = item.kind == .task
            ? TaskPlanMetaStore.load(for: item.entityID).estimatedMinutes
            : DailyPlannerEngine.defaultHabitDurationMinutes
        let payload = PlannerDragPayload(
            entityID: item.entityID,
            kind: item.kind,
            title: item.title,
            knownDurationMinutes: knownDuration,
            currentStartMinute: nil,
            isDone: item.isDone
        )

        return HStack(spacing: 8) {
            Image(systemName: item.icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.caption.weight(.semibold))
                    .strikethrough(item.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(item.isDone ? AppColors.secondaryText : .primary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(item.kind.title)
                        .foregroundStyle(tint)
                    if let knownDuration {
                        Text("· \(DailyPlannerEngine.formattedDuration(knownDuration))")
                            .foregroundStyle(AppColors.secondaryText)
                    } else {
                        Text("· مدة غير محددة")
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    if item.isOverdue {
                        Text("· متأخرة")
                            .foregroundStyle(AppColors.crimson)
                    }
                }
                .font(.caption2)
            }

            Spacer(minLength: 4)

            Image(systemName: "hand.draw")
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText.opacity(0.7))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? tint.opacity(0.14) : AppColors.secondarySurface.opacity(0.55))
        )
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(tint, lineWidth: 1.2)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedSelection = PlannerSelection(entityID: item.entityID, kind: item.kind)
            macInspectorVisible = true
        }
        .draggable(payload)
    }

    private func macAvailableTimeCard(_ available: AvailableTimeBreakdown) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("الفترات المتاحة والراحة", systemImage: "sparkles.rectangle.stack")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppColors.brightTeal)

            HStack {
                Text("الهامش الاحتياطي")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                Spacer()
                Text(DailyPlannerEngine.formattedDuration(available.reservedBufferMinutes))
                    .font(.caption2.weight(.bold).monospacedDigit())
            }

            HStack {
                Text("ساعات الراحة والنوم")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                Spacer()
                Text(DailyPlannerEngine.formattedDuration(available.sleepAndQuietMinutes))
                    .font(.caption2.weight(.bold).monospacedDigit())
            }

            if !available.freeWindows.isEmpty {
                Divider().opacity(0.35)
                ForEach(available.freeWindows.prefix(4), id: \.startMinute) { slot in
                    HStack {
                        Text("\(DailyPlannerEngine.formattedTime(slot.startMinute)) – \(DailyPlannerEngine.formattedTime(slot.endMinute))")
                            .font(.caption2.monospacedDigit())
                            .environment(\.layoutDirection, .leftToRight)
                        Spacer()
                        Text(DailyPlannerEngine.formattedDuration(slot.durationMinutes))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.brightTeal)
                    }
                }
            }
        }
        .appCard(padding: 12, cornerRadius: 16, glowTint: AppColors.brightTeal)
    }

    private func macNextBestActionCard(_ nextBest: DailyNextBestAction, recommendations: [UnifiedRecommendation]) -> some View {
        _ = recommendationVersion
        let validIDs = Set(tasks.map(\.id) + habits.map(\.id) + goals.map(\.id))
        let visibleRecs = RecommendationStateStore.filterVisible(recommendations, validEntityIDs: validIDs)

        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Label("الخطوة التالية المقترحة", systemImage: "arrow.forward.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.colorIdentity.accent)

                Text(nextBest.title)
                    .font(.subheadline.weight(.bold))
                Text(nextBest.reason)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            .appCard(padding: 12, cornerRadius: 16, glowTint: theme.colorIdentity.accent)

            if let topRec = visibleRecs.first {
                let descriptor = RecommendationActionService.describeAction(
                    for: topRec,
                    tasks: tasks,
                    habits: habits,
                    goals: goals
                )
                UnifiedRecommendationCard(
                    recommendation: topRec,
                    lifecycleState: RecommendationStateStore.lifecycleState(for: topRec),
                    actionTitle: descriptor.title,
                    isCompact: true,
                    onAccept: {
                        RecommendationStateStore.accept(topRec)
                        recommendationVersion += 1
                    },
                    onSnooze: { option in
                        RecommendationStateStore.snooze(topRec, option: option)
                        recommendationVersion += 1
                    },
                    onDismiss: {
                        RecommendationStateStore.dismiss(topRec)
                        recommendationVersion += 1
                    },
                    onExecute: {
                        if descriptor.requiresConfirmation {
                            pendingRecommendationConfirmation = PlannerRecommendationConfirmation(
                                recommendation: topRec,
                                descriptor: descriptor
                            )
                        } else {
                            commitPlannerRecommendation(topRec)
                        }
                    }
                )
            }
        }
    }

    private func rebalanceProposalCard(_ proposal: RebalanceProposal) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("مقترح إعادة التوازن (يدوي)", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.colorIdentity.accent)
                Spacer()
                Button("إغلاق") {
                    rebalanceProposal = nil
                }
                .font(.caption)
                .buttonStyle(.plain)
            }

            Text(proposal.summaryText)
                .font(.caption)
                .foregroundStyle(.primary)

            if !proposal.keepTodayItems.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("اقتراحات الجدولة اليوم:")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.secondaryText)

                    ForEach(proposal.keepTodayItems.prefix(4)) { item in
                        if let start = item.scheduledStartMinute {
                            HStack {
                                Text(item.title)
                                    .font(.caption)
                                    .lineLimit(1)
                                Spacer()
                                Text(DailyPlannerEngine.formattedTime(start))
                                    .font(.caption2.monospacedDigit())
                                    .environment(\.layoutDirection, .leftToRight)
                                Button("تطبيق") {
                                    applySuggestedTime(itemID: item.itemID, sourceType: item.sourceType, startMinute: start)
                                }
                                .font(.caption2.weight(.bold))
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
        }
        .appCard(padding: 12, cornerRadius: 16, glowTint: theme.colorIdentity.accent)
    }

    @ViewBuilder
    private var macPlannerInspector: some View {
        if let selection = selectedSelection {
            let block = dayPlan.blocks.first { $0.entityID == selection.entityID && $0.kind == selection.kind }
            let unscheduled = dayPlan.unscheduled.first { $0.entityID == selection.entityID && $0.kind == selection.kind }
            let title = block?.title ?? unscheduled?.title ?? "عنصر"
            let kindTitle = selection.kind.title

            MacInspectorShell(
                title: title,
                subtitle: kindTitle,
                systemImage: selection.kind == .task ? "checklist" : "flame.fill",
                onClose: { macInspectorVisible = false }
            ) {
                if let block {
                    VStack(alignment: .leading, spacing: 10) {
                        inspectorRow(label: "الحالة", value: block.isDone ? "مكتمل" : (block.isOverdue ? "متأخر" : "مجدول"))
                        inspectorRow(label: "الوقت", value: DailyPlannerEngine.formattedTime(block.startMinute))
                        inspectorRow(label: "المدة", value: DailyPlannerEngine.formattedDuration(block.durationMinutes))

                        Divider().opacity(0.35)

                        Button {
                            toggleBlock(block)
                        } label: {
                            Label(block.isDone ? "إلغاء الإكمال" : "تحديد كمكتمل", systemImage: block.isDone ? "arrow.uturn.backward" : "checkmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            scheduleTarget = ScheduleTarget(
                                entityID: block.entityID,
                                kind: block.kind,
                                title: block.title,
                                startMinute: block.startMinute,
                                durationMinutes: block.durationMinutes,
                                isAlreadyScheduled: true
                            )
                        } label: {
                            Label("تعديل الوقت والمدة", systemImage: "clock.arrow.2.circlepath")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button(role: .destructive) {
                            clearSchedule(target: ScheduleTarget(
                                entityID: block.entityID,
                                kind: block.kind,
                                title: block.title,
                                startMinute: block.startMinute,
                                durationMinutes: block.durationMinutes,
                                isAlreadyScheduled: true
                            ))
                        } label: {
                            Label("إزالة من الجدول الزمني", systemImage: "calendar.badge.minus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                } else if let unscheduled {
                    let metaDuration = unscheduled.kind == .task
                        ? TaskPlanMetaStore.load(for: unscheduled.entityID).estimatedMinutes
                        : DailyPlannerEngine.defaultHabitDurationMinutes

                    VStack(alignment: .leading, spacing: 10) {
                        inspectorRow(label: "الحالة", value: unscheduled.isOverdue ? "متأخر (غير مجدول)" : "غير مجدول")
                        inspectorRow(
                            label: "المدة",
                            value: metaDuration.map { DailyPlannerEngine.formattedDuration($0) } ?? "غير محددة"
                        )

                        Divider().opacity(0.35)

                        Button {
                            scheduleTarget = ScheduleTarget(
                                entityID: unscheduled.entityID,
                                kind: unscheduled.kind,
                                title: unscheduled.title,
                                startMinute: 9 * 60,
                                durationMinutes: unscheduled.estimatedMinutes,
                                isAlreadyScheduled: false
                            )
                        } label: {
                            Label("تحديد وقت في المخطط", systemImage: "calendar.badge.plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    Text("اختر أي عنصر من الخط الزمني أو قائمة الانتظار لعرض تفاصيله.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
        } else {
            MacInspectorShell(
                title: "تفاصيل المخطط",
                subtitle: "اختر عنصراً",
                systemImage: "calendar.day.timeline.left",
                onClose: { macInspectorVisible = false }
            ) {
                Text("اضغط على أي كتلة زمنية أو مهمة في المخطط لعرض تفاصيلها وإدارتها من هنا.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
    }

    private func inspectorRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
            Spacer()
            Text(value)
                .font(.caption.weight(.semibold))
        }
    }

    private func workloadTint(_ level: DailyWorkloadLevel) -> Color {
        switch level {
        case .light, .balanced: return AppColors.emerald
        case .heavy: return AppColors.luminousAmber
        case .overloaded: return AppColors.crimson
        case .insufficientData: return AppColors.secondaryText
        }
    }
    #endif

    // MARK: - Mode Picker

    private var modePicker: some View {
        Picker("العرض", selection: $mode) {
            ForEach(PlannerDisplayMode.allCases) { item in
                Text(item.rawValue).tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Daily Timeline Workspace (iOS)

    private var timelineWorkspace: some View {
        let plan = dayPlan

        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            dayNavigatorHeader(plan: plan)
            planMetricsStrip(plan: plan)

            if !plan.conflicts.isEmpty {
                conflictsBanner(plan.conflicts)
            }

            if plan.isBusyDay {
                busyModeBanner
            }

            scheduledBlocksSection(plan: plan)
            unscheduledQueueSection(plan: plan)
        }
    }

    private func dayNavigatorHeader(plan: DayPlanSummary) -> some View {
        let date = selectedDay.date()

        return HStack(spacing: 10) {
            Button {
                withAnimation(.snappy) {
                    selectedDay = selectedDay.adding(days: -1)
                    displayedMonth = selectedDay.date()
                }
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.subheadline.weight(.bold))
                    .frame(width: 36, height: 36)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("اليوم السابق")

            VStack(alignment: .leading, spacing: 2) {
                Text(date, format: .dateTime.weekday(.wide).day().month(.wide).locale(AppLocale.current))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
                Text(isToday ? "جدول اليوم" : "جدول مخصص")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            }

            Spacer(minLength: 4)

            if !isToday {
                Button("اليوم") {
                    withAnimation(.snappy) {
                        selectedDay = todayKey
                        displayedMonth = todayKey.date()
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(theme.colorIdentity.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.colorIdentity.accent.opacity(0.14), in: Capsule())
                .buttonStyle(.plain)
            }

            Button {
                withAnimation(.snappy) {
                    selectedDay = selectedDay.adding(days: 1)
                    displayedMonth = selectedDay.date()
                }
            } label: {
                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.bold))
                    .frame(width: 36, height: 36)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("اليوم التالي")
        }
        .appCard(padding: 12, cornerRadius: 18, glowTint: theme.colorIdentity.accent)
    }

    private func planMetricsStrip(plan: DayPlanSummary) -> some View {
        HStack(spacing: 10) {
            metricTile(
                title: "المخطط",
                value: DailyPlannerEngine.formattedDuration(plan.plannedMinutes),
                tint: AppColors.electricIndigo,
                icon: "clock.fill"
            )
            metricTile(
                title: "المنجز",
                value: DailyPlannerEngine.formattedDuration(plan.completedMinutes),
                tint: AppColors.emerald,
                icon: "checkmark.circle.fill"
            )
            metricTile(
                title: "غير مجدول",
                value: "\(plan.unscheduled.count)",
                tint: plan.unscheduled.isEmpty ? AppColors.secondaryText : AppColors.luminousAmber,
                icon: "tray.full.fill"
            )
        }
    }

    private func metricTile(title: String, value: String, tint: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AppColors.secondaryText)
            }
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 10, cornerRadius: 14, glowTint: tint)
    }

    private func conflictsBanner(_ conflicts: [PlannerConflict]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("تعارض زمني (\(conflicts.count))", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppColors.crimson)

            ForEach(conflicts.prefix(3)) { conflict in
                Text("تداخل بين «\(conflict.firstTitle)» و«\(conflict.secondTitle)» بمقدار \(conflict.overlapMinutes) دقيقة.")
                    .font(.caption2)
                    .foregroundStyle(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AppColors.crimson.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(AppColors.crimson.opacity(0.35), lineWidth: 1)
        }
    }

    private var busyModeBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .foregroundStyle(AppColors.luminousAmber)
            Text("وضع اليوم المزدحم مفعّل — يتم عرض النسخة المصغّرة للعادات لتخفيف الضغط.")
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(10)
        .background(AppColors.luminousAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func scheduledBlocksSection(plan: DayPlanSummary) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            SectionHeader(
                title: "الجدول الزمني",
                systemImage: "calendar.day.timeline.left",
                tint: theme.colorIdentity.accent,
                count: plan.blocks.count
            )

            if plan.blocks.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("لا توجد كتل زمنية مجدولة لهذا اليوم بعد.")
                        .font(.subheadline.weight(.medium))
                    Text("اختر أي مهمة أو عادة من قائمة الانتظار بالأسفل لتحديد وقتها.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .appCard(padding: 14, cornerRadius: 16)
            } else {
                VStack(spacing: 8) {
                    ForEach(plan.blocks) { block in
                        timelineBlockRow(block)
                    }
                }
            }
        }
    }

    private func timelineBlockRow(_ block: PlannerTimeBlock) -> some View {
        let tint: Color = block.isDone
            ? AppColors.emerald
            : (block.isOverdue ? AppColors.crimson : (block.kind == .task ? AppColors.electricIndigo : AppColors.brightTeal))

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DailyPlannerEngine.formattedTime(block.startMinute))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(tint)
                    .environment(\.layoutDirection, .leftToRight)
                Text(DailyPlannerEngine.formattedDuration(block.durationMinutes))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AppColors.secondaryText)
            }
            .frame(width: 64, alignment: .leading)

            Rectangle()
                .fill(tint)
                .frame(width: 3, height: 34)
                .clipShape(Capsule())

            CompletionButton(isDone: block.isDone, tint: tint, size: 24) {
                toggleBlock(block)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(block.title)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(block.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(block.isDone ? AppColors.secondaryText : .primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Label(block.kind.title, systemImage: block.icon)
                        .font(.caption2)
                        .foregroundStyle(tint)
                    if let subtitle = block.subtitle {
                        Text("· \(subtitle)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(block.isOverdue ? AppColors.crimson : AppColors.luminousAmber)
                    }
                }
            }

            Spacer(minLength: 4)

            Button {
                scheduleTarget = ScheduleTarget(
                    entityID: block.entityID,
                    kind: block.kind,
                    title: block.title,
                    startMinute: block.startMinute,
                    durationMinutes: block.durationMinutes,
                    isAlreadyScheduled: true
                )
            } label: {
                Image(systemName: "clock.arrow.2.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(width: 32, height: 32)
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تعديل وقت \(block.title)")
        }
        .appCard(padding: 12, cornerRadius: 16, glowTint: tint)
    }

    private func unscheduledQueueSection(plan: DayPlanSummary) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            SectionHeader(
                title: "قائمة الانتظار (بدون وقت)",
                systemImage: "tray.full",
                tint: AppColors.luminousAmber,
                count: plan.unscheduled.count
            )

            if plan.unscheduled.isEmpty {
                Text("جميع مهام وعادات هذا اليوم مجدولة أو منجزة.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .appCard(padding: 14, cornerRadius: 16)
            } else {
                VStack(spacing: 8) {
                    ForEach(plan.unscheduled) { item in
                        unscheduledRow(item)
                    }
                }
            }
        }
    }

    private func unscheduledRow(_ item: UnscheduledPlannerItem) -> some View {
        let tint: Color = item.isDone
            ? AppColors.emerald
            : (item.isOverdue ? AppColors.crimson : (item.kind == .task ? AppColors.electricIndigo : AppColors.brightTeal))

        return HStack(spacing: 10) {
            Image(systemName: item.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .strikethrough(item.isDone, color: AppColors.secondaryText)
                    .foregroundStyle(item.isDone ? AppColors.secondaryText : .primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(item.kind.title)
                        .font(.caption2)
                        .foregroundStyle(tint)
                    Text("·")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    Text(DailyPlannerEngine.formattedDuration(item.estimatedMinutes))
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                    if item.isOverdue {
                        Text("· متأخرة")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppColors.crimson)
                    }
                }
            }

            Spacer(minLength: 4)

            Button {
                scheduleTarget = ScheduleTarget(
                    entityID: item.entityID,
                    kind: item.kind,
                    title: item.title,
                    startMinute: 9 * 60,
                    durationMinutes: item.estimatedMinutes,
                    isAlreadyScheduled: false
                )
            } label: {
                Label("جدولة", systemImage: "calendar.badge.plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.colorIdentity.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .appCard(padding: 12, cornerRadius: 16)
    }

    // MARK: - Unified Multi-Domain Calendar Workspace

    private var unifiedCalendarWorkspace: some View {
        let cal = Calendar.gregorian()
        let firstWeekday = DailyPlannerEngine.effectiveFirstWeekday(calendar: cal)
        let comps = cal.dateComponents([.year, .month], from: displayedMonth)
        let monthStart = cal.date(from: comps) ?? displayedMonth
        let monthFirstWeekday = cal.component(.weekday, from: monthStart)
        let leadingEmpty = (monthFirstWeekday - firstWeekday + 7) % 7
        let weekdayHeaders = (0..<7).map { idx -> String in
            let wd = ((firstWeekday - 1 + idx) % 7) + 1
            return String(Weekday.shortName(wd).prefix(2))
        }
        let summaries = monthSummaries
        let selectedSummary = summaries.first { $0.dayKey == selectedDay }

        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.sm) {
                Picker("عرض التقويم", selection: $calendarSubmode) {
                    ForEach(CalendarSubmode.allCases) { sub in
                        Text(sub.rawValue).tag(sub)
                    }
                }
                .pickerStyle(.segmented)

                Button {
                    showsWeeklyPlanningSheet = true
                } label: {
                    Label("خطة الأسبوع", systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(theme.colorIdentity.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(theme.colorIdentity.accent.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            switch calendarSubmode {
            case .monthly:
                HStack {
                    Button {
                        withAnimation(.snappy) {
                            displayedMonth = cal.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
                        }
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 34, height: 34)
                            .background(AppColors.secondarySurface, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text(monthStart, format: .dateTime.month(.wide).year().locale(AppLocale.current))
                        .font(.headline.weight(.bold))

                    Spacer()

                    Button {
                        withAnimation(.snappy) {
                            displayedMonth = cal.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
                        }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 34, height: 34)
                            .background(AppColors.secondarySurface, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .appCard(padding: 12, cornerRadius: 18)

                VStack(spacing: 10) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
                        ForEach(Array(weekdayHeaders.enumerated()), id: \.offset) { _, header in
                            Text(header)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(AppColors.secondaryText)
                                .frame(maxWidth: .infinity)
                        }

                        ForEach(0..<leadingEmpty, id: \.self) { _ in
                            Color.clear.frame(height: 40)
                        }

                        ForEach(summaries) { day in
                            let isSelected = day.dayKey == selectedDay
                            let isCurrentDay = day.dayKey == todayKey

                            Button {
                                withAnimation(.snappy) { selectedDay = day.dayKey }
                            } label: {
                                VStack(spacing: 3) {
                                    Text("\(day.dayNumber)")
                                        .font(.caption.weight(isSelected || isCurrentDay ? .bold : .medium).monospacedDigit())
                                        .foregroundStyle(
                                            isSelected ? Color.white : (isCurrentDay ? theme.colorIdentity.accent : Color.primary)
                                        )
                                        .frame(width: 28, height: 28)
                                        .background {
                                            if isSelected {
                                                Circle().fill(theme.colorIdentity.accent)
                                            } else if isCurrentDay {
                                                Circle().strokeBorder(theme.colorIdentity.accent, lineWidth: 1.2)
                                            }
                                        }

                                    HStack(spacing: 2.5) {
                                        if day.tasksTotal > 0 {
                                            Circle().fill(AppColors.electricIndigo).frame(width: 4, height: 4)
                                        }
                                        if day.habitsTotal > 0 {
                                            Circle().fill(AppColors.brightTeal).frame(width: 4, height: 4)
                                        }
                                        if day.obligationsDue > 0 {
                                            Circle().fill(AppColors.luminousAmber).frame(width: 4, height: 4)
                                        }
                                        if (day.sleepMinutes ?? 0) > 0 {
                                            Circle().fill(AppColors.sleepIndigo).frame(width: 4, height: 4)
                                        }
                                    }
                                    .frame(height: 5)
                                }
                                .frame(height: 40)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 12) {
                        legendDot("مهام / مواعيد", tint: AppColors.electricIndigo)
                        legendDot("عادات", tint: AppColors.brightTeal)
                        legendDot("التزامات", tint: AppColors.luminousAmber)
                        legendDot("نوم / شخصي", tint: AppColors.sleepIndigo)
                    }
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                }
                .appCard(padding: 14, cornerRadius: 20)
                .id("cal-weekstart-\(weekStartWeekdayOverride)")

                if let summary = selectedSummary {
                    calendarDrilldownCard(summary)
                }

            case .weekly:
                weeklyCalendarStrip(firstWeekday: firstWeekday, calendar: cal)

            case .daily:
                if let summary = selectedSummary {
                    calendarDrilldownCard(summary)
                }
                scheduledBlocksSection(plan: dayPlan)
                unscheduledQueueSection(plan: dayPlan)

            case .agenda:
                agendaCalendarList
            }
        }
    }

    private func weeklyCalendarStrip(firstWeekday: Int, calendar: Calendar) -> some View {
        let currentWD = selectedDay.weekday
        let offsetToWeekStart = (currentWD - firstWeekday + 7) % 7
        let weekStart = selectedDay.adding(days: -offsetToWeekStart)
        let weekDays = (0..<7).map { weekStart.adding(days: $0) }

        return VStack(spacing: 8) {
            ForEach(weekDays, id: \.rawValue) { day in
                let plan = DailyPlannerEngine.buildDayPlan(for: day, tasks: tasks, habits: habits)
                let date = day.date(in: calendar.timeZone)
                let isSelected = day == selectedDay

                Button {
                    withAnimation(.snappy) { selectedDay = day }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(date, format: .dateTime.weekday(.wide).day().month(.abbreviated).locale(AppLocale.current))
                                .font(.subheadline.weight(isSelected ? .bold : .semibold))
                                .foregroundStyle(isSelected ? theme.colorIdentity.accent : .primary)
                            Text("ثابت: \(plan.blocks.count) · مرن: \(plan.unscheduled.count)")
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        Spacer()
                        Text(DailyPlannerEngine.formattedDuration(plan.plannedMinutes))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(AppColors.electricIndigo)
                    }
                    .appCard(padding: 12, cornerRadius: 14, glowTint: isSelected ? theme.colorIdentity.accent : nil)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var agendaCalendarList: some View {
        let upcomingDays = (0..<14).map { todayKey.adding(days: $0) }
        return VStack(spacing: 8) {
            ForEach(upcomingDays, id: \.rawValue) { day in
                let plan = DailyPlannerEngine.buildDayPlan(for: day, tasks: tasks, habits: habits)
                if !plan.blocks.isEmpty || !plan.unscheduled.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(day.date(), format: .dateTime.weekday(.wide).day().month(.abbreviated).locale(AppLocale.current))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(theme.colorIdentity.accent)
                        ForEach(plan.blocks) { block in
                            HStack(spacing: 8) {
                                DomainBadge(title: "ثابت", systemImage: "clock.fill", tint: AppColors.electricIndigo)
                                Text(DailyPlannerEngine.formattedTime(block.startMinute))
                                    .font(.caption2.monospacedDigit())
                                Text(block.title)
                                    .font(.caption.weight(.semibold))
                                Spacer()
                            }
                        }
                        ForEach(plan.unscheduled) { item in
                            HStack(spacing: 8) {
                                DomainBadge(
                                    title: item.kind == .habit ? "عادة" : "استحقاق",
                                    systemImage: item.icon,
                                    tint: item.kind == .habit ? AppColors.brightTeal : AppColors.luminousAmber
                                )
                                Text(item.title)
                                    .font(.caption)
                                Spacer()
                            }
                        }
                    }
                    .appCard(padding: 12, cornerRadius: 14)
                }
            }
        }
    }

    private func legendDot(_ title: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(title)
        }
    }

    private func calendarDrilldownCard(_ summary: DayCalendarSummary) -> some View {
        let date = summary.dayKey.date()

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(date, format: .dateTime.weekday(.wide).day().month(.wide).locale(AppLocale.current))
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button {
                    if let onOpenTimeline {
                        onOpenTimeline()
                    } else {
                        withAnimation(.snappy) { mode = .timeline }
                    }
                } label: {
                    Label("فتح في المخطط", systemImage: "calendar.day.timeline.left")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(theme.colorIdentity.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: 8
            ) {
                drilldownPill(
                    title: "المهام",
                    value: "\(summary.tasksDone)/\(summary.tasksTotal)",
                    tint: AppColors.electricIndigo
                )
                drilldownPill(
                    title: "العادات",
                    value: "\(summary.habitsDone)/\(summary.habitsTotal)",
                    tint: AppColors.brightTeal
                )
                drilldownPill(
                    title: "الالتزامات",
                    value: summary.obligationsDue == 0 ? "لا يوجد" : "\(summary.obligationsPaid)/\(summary.obligationsDue)",
                    tint: AppColors.luminousAmber
                )
                drilldownPill(
                    title: "النوم",
                    value: summary.sleepMinutes.map { SleepCalculationService.formattedDuration($0, isEnglish: false) } ?? "—",
                    tint: AppColors.sleepIndigo
                )
            }
        }
        .appCard(padding: 14, cornerRadius: 20, glowTint: theme.colorIdentity.accent)
    }

    private func drilldownPill(title: String, value: String, tint: Color) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
            Spacer()
            Text(value)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Actions & Drag-and-Drop Handlers

    private func handleDrop(payload: PlannerDragPayload, targetStartMinute: Int) {
        let evaluation = PlannerDropValidator.evaluateDrop(
            payload: payload,
            targetStartMinute: targetStartMinute,
            forDay: selectedDay,
            existingBlocks: dayPlan.blocks,
            preferences: PlanningPreferencesStore.load(),
            sleepLogs: sleepLogs
        )

        guard evaluation.isValid else { return }

        if evaluation.requiresConfirmation {
            pendingDrop = PendingDropConfirmation(payload: payload, evaluation: evaluation)
        } else {
            commitDrop(payload: payload, startMinute: evaluation.targetStartMinute)
        }
    }

    private func commitDrop(payload: PlannerDragPayload, startMinute: Int) {
        switch payload.kind {
        case .task:
            PlannerScheduleService.rescheduleTask(payload.entityID, toStartMinute: startMinute)
            if let task = tasks.first(where: { $0.id == payload.entityID }) {
                Task { await TaskReminderService.schedule(for: task, reminderMinutes: startMinute) }
            }
        case .habit:
            if let habit = habits.first(where: { $0.id == payload.entityID }) {
                PlannerScheduleService.rescheduleHabit(habit, toStartMinute: startMinute)
                try? context.save()
                Task { await HabitReminder.refresh(habit: habit) }
            }
        }
        selectedSelection = PlannerSelection(entityID: payload.entityID, kind: payload.kind)
        withAnimation(.snappy) { refreshToken = UUID() }
    }

    private func unscheduleDraggedItem(_ payload: PlannerDragPayload) {
        switch payload.kind {
        case .task:
            PlannerScheduleService.unscheduleTask(payload.entityID)
            TaskReminderService.cancel(for: payload.entityID)
        case .habit:
            if let habit = habits.first(where: { $0.id == payload.entityID }) {
                PlannerScheduleService.unscheduleHabit(habit)
                try? context.save()
                Task { await HabitReminder.refresh(habit: habit) }
            }
        }
        withAnimation(.snappy) { refreshToken = UUID() }
    }

    private func generateRebalanceProposal() {
        let cal = Calendar.gregorian()
        let nowMin = cal.component(.hour, from: .now) * 60 + cal.component(.minute, from: .now)
        let fromMin = isToday ? nowMin : PlanningPreferencesStore.load().dayStartMinute
        withAnimation(.snappy) {
            rebalanceProposal = DailyPlannerEngine.rebalanceDay(
                plan: dayPlanPresentation.analysisReport.plan,
                trigger: .activityDelayed,
                fromMinute: fromMin,
                preferences: PlanningPreferencesStore.load()
            )
        }
    }

    private func applySuggestedTime(itemID: UUID, sourceType: PlannedItemSourceType, startMinute: Int) {
        switch sourceType {
        case .task:
            PlannerScheduleService.rescheduleTask(itemID, toStartMinute: startMinute)
        case .habit:
            if let habit = habits.first(where: { $0.id == itemID }) {
                PlannerScheduleService.rescheduleHabit(habit, toStartMinute: startMinute)
                try? context.save()
            }
        default:
            break
        }
        withAnimation(.snappy) { refreshToken = UUID() }
    }

    private func toggleBlock(_ block: PlannerTimeBlock) {
        withAnimation(.snappy) {
            switch block.kind {
            case .task:
                if let task = tasks.first(where: { $0.id == block.entityID }) {
                    _ = ActivityProgressEngine.toggleTask(task, in: context)
                    try? context.save()
                }
            case .habit:
                if let habit = habits.first(where: { $0.id == block.entityID }) {
                    _ = ActivityProgressEngine.toggleHabit(habit, on: selectedDay, source: "planner", in: context)
                    try? context.save()
                }
            }
            refreshToken = UUID()
        }
    }

    private func applySchedule(target: ScheduleTarget, startMinute: Int, durationMinutes: Int) {
        switch target.kind {
        case .task:
            DailyPlannerEngine.scheduleTask(
                target.entityID,
                startMinute: startMinute,
                durationMinutes: durationMinutes
            )
            if let task = tasks.first(where: { $0.id == target.entityID }) {
                Task { await TaskReminderService.schedule(for: task, reminderMinutes: startMinute) }
            }
        case .habit:
            if let habit = habits.first(where: { $0.id == target.entityID }) {
                habit.reminderMinutes = startMinute
                try? context.save()
                Task { await HabitReminder.refresh(habit: habit) }
            }
        }
        withAnimation(.snappy) { refreshToken = UUID() }
    }

    private func clearSchedule(target: ScheduleTarget) {
        switch target.kind {
        case .task:
            DailyPlannerEngine.unscheduleTask(target.entityID)
            TaskReminderService.cancel(for: target.entityID)
        case .habit:
            if let habit = habits.first(where: { $0.id == target.entityID }) {
                habit.reminderMinutes = nil
                try? context.save()
                Task { await HabitReminder.refresh(habit: habit) }
            }
        }
        withAnimation(.snappy) { refreshToken = UUID() }
    }

    private func commitPlannerRecommendation(_ rec: UnifiedRecommendation) {
        let outcome = RecommendationActionService.execute(
            rec,
            tasks: tasks,
            habits: habits,
            goals: goals,
            context: context
        )
        if case .executed = outcome {
            withAnimation(.snappy) {
                recommendationVersion += 1
                presentationStore.invalidateAll()
                refreshToken = UUID()
            }
        }
    }
}

// MARK: - Helper Types

private struct PlannerRecommendationConfirmation: Identifiable {
    var id: String { recommendation.id }
    let recommendation: UnifiedRecommendation
    let descriptor: RecommendationActionDescriptor
}

private struct PlannerSelection: Equatable {
    let entityID: UUID
    let kind: PlannerBlockKind
}

private struct PendingDropConfirmation: Identifiable {
    var id: String { "\(payload.entityID.uuidString)-\(evaluation.targetStartMinute)" }
    let payload: PlannerDragPayload
    let evaluation: PlannerDropEvaluation
}

// MARK: - Slot Picker Sheet

private struct ScheduleTarget: Identifiable {
    var id: String { "\(kind.rawValue)-\(entityID.uuidString)" }
    let entityID: UUID
    let kind: PlannerBlockKind
    let title: String
    let startMinute: Int
    let durationMinutes: Int
    let isAlreadyScheduled: Bool
}

private struct PlannerSlotPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let target: ScheduleTarget
    let onSave: (Int, Int) -> Void
    let onUnschedule: () -> Void

    @State private var selectedDate: Date
    @State private var durationMinutes: Int

    private let durationChoices = [15, 30, 45, 60, 90, 120]
    private let quickPresets: [(title: String, minutes: Int)] = [
        ("صباحاً 8:00", 8 * 60),
        ("ظهراً 12:00", 12 * 60),
        ("عصراً 16:00", 16 * 60),
        ("مساءً 20:00", 20 * 60)
    ]

    init(
        target: ScheduleTarget,
        onSave: @escaping (Int, Int) -> Void,
        onUnschedule: @escaping () -> Void
    ) {
        self.target = target
        self.onSave = onSave
        self.onUnschedule = onUnschedule
        _selectedDate = State(initialValue: HabitReminder.date(fromMinutes: target.startMinute))
        _durationMinutes = State(initialValue: target.durationMinutes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("العنصر") {
                    Text(target.title)
                        .font(.headline)
                }

                Section("أوقات سريعة") {
                    HStack(spacing: 8) {
                        ForEach(quickPresets, id: \.minutes) { preset in
                            Button(preset.title) {
                                selectedDate = HabitReminder.date(fromMinutes: preset.minutes)
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.bordered)
                        }
                    }
                }

                Section("الوقت والمدة") {
                    DatePicker("وقت البدء", selection: $selectedDate, displayedComponents: .hourAndMinute)

                    if target.kind == .task {
                        Picker("المدة التقديرية", selection: $durationMinutes) {
                            ForEach(durationChoices, id: \.self) { mins in
                                Text(DailyPlannerEngine.formattedDuration(mins)).tag(mins)
                            }
                        }
                    }
                }

                if target.isAlreadyScheduled {
                    Section {
                        Button("إزالة الوقت المحدد", role: .destructive) {
                            onUnschedule()
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("تحديد الوقت")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let mins = HabitReminder.minutes(from: selectedDate)
                        onSave(mins, durationMinutes)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}


// MARK: - Weekly Planning Draft Sheet (Phase 5C)

private struct WeeklyPlanDraftSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme

    let startDay: DayKey
    let tasks: [DailyTask]
    let habits: [Habit]
    let goals: [Goal]
    let goalLinks: [GoalTaskLink]
    let sleepLogs: [SleepLog]
    let onApplied: () -> Void

    @State private var draft: WeeklyPlanDraft? = nil

    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(isEnglish ? "Weekly Planning Draft" : "مسودة تخطيط الأسبوع")
                            .font(AppTypography.sectionTitle)
                        Text(isEnglish
                             ? "Review the full week, pin commitments, or exclude items before approving. Nothing is applied automatically."
                             : "راجع الأسبوع كاملاً وثبّت الالتزامات أو استبعد ما تشاء قبل الاعتماد الصريح. لا يتم تطبيق أي شيء تلقائياً.")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)

                        Button {
                            let generated = DailyPlannerEngine.generateWeeklyDraft(
                                startingFrom: startDay,
                                tasks: tasks,
                                habits: habits,
                                goals: goals,
                                links: goalLinks,
                                sleepLogs: sleepLogs,
                                existingDraft: draft
                            )
                            WeeklyPlanDraftStore.saveDraft(generated)
                            draft = generated
                        } label: {
                            Label(
                                draft == nil
                                    ? (isEnglish ? "Generate Realistic Weekly Draft" : "توليد مسودة أسبوع واقعية")
                                    : (isEnglish ? "Regenerate Draft" : "إعادة توليد المسودة"),
                                systemImage: "wand.and.stars"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                    .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)

                    if let draft {
                        HStack(spacing: AppSpacing.sm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isEnglish ? "Available Capacity" : "السعة المتاحة")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                Text(DailyPlannerEngine.formattedDuration(draft.availableMinutesTotal))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(AppColors.brightTeal)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .appCard(padding: 10, cornerRadius: 12)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(isEnglish ? "Known Planned" : "المخطط المعلوم")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                Text(DailyPlannerEngine.formattedDuration(draft.plannedMinutesTotal))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(AppColors.electricIndigo)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .appCard(padding: 10, cornerRadius: 12)
                        }

                        if draft.isApproved {
                            Label(isEnglish ? "Approved" : "تم اعتماد خطة الأسبوع", systemImage: "checkmark.seal.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppColors.emerald)
                        }

                        ForEach(draft.suggestions) { suggestion in
                            HStack(spacing: 8) {
                                Button {
                                    WeeklyPlanDraftStore.toggleExclude(suggestionID: suggestion.id, in: draft.weekKey)
                                    self.draft = WeeklyPlanDraftStore.draft(for: draft.weekKey)
                                } label: {
                                    Image(systemName: suggestion.isExcluded ? "circle" : "checkmark.circle.fill")
                                        .foregroundStyle(suggestion.isExcluded ? AppColors.secondaryText : theme.colorIdentity.accent)
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(suggestion.title)
                                        .font(.caption.weight(.semibold))
                                        .strikethrough(suggestion.isExcluded)
                                    HStack(spacing: 6) {
                                        Text(suggestion.suggestedDayKey)
                                        if let start = suggestion.suggestedStartMinute {
                                            Text("· \(DailyPlannerEngine.formattedTime(start))")
                                        }
                                        if let dur = suggestion.estimatedDurationMinutes {
                                            Text("· \(DailyPlannerEngine.formattedDuration(dur))")
                                        }
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                }

                                Spacer(minLength: 4)

                                Button {
                                    WeeklyPlanDraftStore.togglePin(suggestionID: suggestion.id, in: draft.weekKey)
                                    self.draft = WeeklyPlanDraftStore.draft(for: draft.weekKey)
                                } label: {
                                    Image(systemName: suggestion.isPinnedCommitment ? "pin.fill" : "pin")
                                        .font(.caption)
                                        .foregroundStyle(suggestion.isPinnedCommitment ? AppColors.luminousAmber : AppColors.secondaryText)
                                }
                                .buttonStyle(.plain)
                            }
                            .appCard(padding: 10, cornerRadius: 12)
                        }

                        Button {
                            if let approved = WeeklyPlanDraftStore.approveDraft(weekKey: draft.weekKey) {
                                DailyPlannerEngine.applyApprovedWeeklyDraft(approved, tasks: tasks, habits: habits)
                                self.draft = approved
                                onApplied()
                                dismiss()
                            }
                        } label: {
                            Label(
                                isEnglish ? "Approve & Apply Weekly Plan" : "اعتماد وتطبيق خطة الأسبوع",
                                systemImage: "checkmark.seal.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .appScreenContent(maxWidth: 700)
            }
            .appScreenBackground()
            .navigationTitle(isEnglish ? "Weekly Planning" : "تخطيط الأسبوع")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Close" : "إغلاق") { dismiss() }
                }
            }
            .onAppear {
                let cal = Calendar.gregorian()
                let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: startDay.date(in: cal.timeZone))
                let wkKey = String(format: "%04d-W%02d", comps.yearForWeekOfYear ?? 2026, comps.weekOfYear ?? 1)
                draft = WeeklyPlanDraftStore.draft(for: wkKey)
            }
        }
    }
}
