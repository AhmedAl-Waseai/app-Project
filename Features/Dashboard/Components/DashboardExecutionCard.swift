import SwiftUI

/// بطاقة التنفيذ اليومي الكاملة (مهام اليوم + عادات اليوم) — تستعيد كافة تفاعلات التنفيذ
/// بما فيها الإضافة السريعة المضمنة، طي/توسيع المنجز، التثبيت في الأولويات،
/// تحكم `HabitCheckControl` (الأذكار، العدّاد، مؤقت التركيز)، وزر تعويض العادة المتأخرة «عوّض».
struct DashboardExecutionCard: View {
    let today: DayKey
    let focusTasks: [DailyTask]
    let scheduledHabits: [Habit]
    let taskPriorityByID: [UUID: TaskPriority]
    let linkedGoalByTaskID: [UUID: String]
    let priorityPins: DailyPriorityStore.Pins
    let isBusyDay: Bool
    let isCompact: Bool
    let selectedTaskID: UUID?
    let selectedHabitID: UUID?

    @Binding var showsQuickAdd: Bool
    @Binding var quickTaskTitle: String
    @Binding var expandsDoneTasks: Bool
    @Binding var expandsDoneHabits: Bool

    let onAddQuickTask: () -> Void
    let onToggleTask: (DailyTask) -> Void
    let onPinTask: (UUID, Bool) -> Void
    let onPinHabit: (UUID, Bool) -> Void
    let onMakeUpHabit: (Habit, DayKey) -> Void
    let onStartHabitTimer: (Habit) -> Void
    let onSelectTask: (DailyTask) -> Void
    let onSelectHabit: (Habit) -> Void
    let onOpenAllTasks: () -> Void
    let onOpenAllHabits: () -> Void
    let onOpenAddTaskSheet: () -> Void
    let onOpenAddHabitSheet: () -> Void
    let onToggleBusyDay: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var quickAddFocused: Bool

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var pendingTaskCount: Int { focusTasks.filter { !$0.isDone }.count }
    private var pendingHabitCount: Int { scheduledHabits.filter { !$0.isCompleted(on: today) }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            if isCompact {
                taskZone
                Divider().opacity(0.6)
                habitZone
            } else {
                HStack(alignment: .top, spacing: AppSpacing.md) {
                    taskZone
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    Divider().opacity(0.6)
                    habitZone
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }

    // MARK: - مهام اليوم

    @ViewBuilder
    private var taskZone: some View {
        let pending = focusTasks.filter { !$0.isDone }
        let allDone = !focusTasks.isEmpty && pending.isEmpty
        let source = expandsDoneTasks ? focusTasks : pending
        let limit = expandsDoneTasks ? source.count : (isCompact ? 4 : 7)
        let shown = Array(source.prefix(limit))

        VStack(alignment: .leading, spacing: 6) {
            zoneHeader(
                title: isEnglish ? "Today's Tasks" : "مهام اليوم",
                systemImage: "checklist",
                tint: DesignTokens.DomainColor.tasks.color,
                count: pendingTaskCount,
                showsBusyToggle: false,
                onShowAll: onOpenAllTasks,
                onAdd: {
                    withAnimation(.snappy) { showsQuickAdd.toggle() }
                    if showsQuickAdd { quickAddFocused = true }
                },
                onOpenFullAdd: onOpenAddTaskSheet
            )

            if showsQuickAdd {
                quickTaskRow
            }

            if focusTasks.isEmpty {
                emptyZoneRow(
                    text: isEnglish ? "No tasks scheduled for today." : "لا مهام متبقية لليوم.",
                    systemImage: "checkmark.seal.fill",
                    tint: AppColors.emerald
                )
            } else if allDone && !expandsDoneTasks {
                collapsedZoneRow(
                    text: isEnglish ? "All tasks done (\(focusTasks.count))" : "كل المهام مكتملة (\(focusTasks.count))",
                    tint: AppColors.emerald
                ) {
                    withAnimation(.snappy) { expandsDoneTasks = true }
                }
            } else {
                VStack(spacing: 4) {
                    ForEach(shown) { task in
                        taskRow(task)
                    }
                }

                if !expandsDoneTasks && pending.count > shown.count {
                    zoneFooter(
                        text: isEnglish ? "View all tasks (\(pending.count))" : "عرض كل المهام (\(pending.count))",
                        tint: DesignTokens.DomainColor.tasks.color,
                        action: onOpenAllTasks
                    )
                } else if expandsDoneTasks && !pending.isEmpty {
                    zoneFooter(
                        text: isEnglish ? "Hide completed" : "إخفاء المكتملة",
                        tint: AppColors.secondaryText
                    ) {
                        withAnimation(.snappy) { expandsDoneTasks = false }
                    }
                }
            }
        }
    }

    private var quickTaskRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.DomainColor.tasks.color)

            TextField(
                isEnglish ? "Add a quick task for today…" : "أضف مهمة سريعة لليوم…",
                text: $quickTaskTitle
            )
            .textFieldStyle(.plain)
            .font(.subheadline)
            .submitLabel(.done)
            .focused($quickAddFocused)
            .onSubmit {
                if quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    dismissQuickAdd()
                } else {
                    onAddQuickTask()
                }
            }
            .onAppear { quickAddFocused = true }

            if !quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button(isEnglish ? "Add" : "إضافة", action: onAddQuickTask)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(DesignTokens.DomainColor.tasks.color, in: Capsule())
                    .buttonStyle(.plain)
            }

            Button(action: dismissQuickAdd) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isEnglish ? "Close quick add" : "إغلاق الإضافة السريعة")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            DesignTokens.DomainColor.tasks.color.opacity(0.08),
            in: RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
        )
        .id("dashboardQuickAdd")
    }

    private func dismissQuickAdd() {
        quickAddFocused = false
        withAnimation(.snappy) {
            quickTaskTitle = ""
            showsQuickAdd = false
        }
    }

    private func taskRow(_ task: DailyTask) -> some View {
        let overdue = task.isOverdue(asOf: today.date(in: Calendar.gregorian().timeZone))
        let tint: Color = overdue ? AppColors.crimson : DesignTokens.DomainColor.tasks.color
        let priority = taskPriorityByID[task.id] ?? .none
        let linkedGoalTitle = linkedGoalByTaskID[task.id]
        let isPinned = priorityPins.taskIDs.contains(task.id)
        let isSelected = selectedTaskID == task.id

        return HStack(spacing: 8) {
            CompletionButton(isDone: task.isDone, tint: tint, size: 22) {
                onToggleTask(task)
            }

            Button {
                onSelectTask(task)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.subheadline.weight(.medium))
                        .strikethrough(task.isDone, color: AppColors.secondaryText)
                        .foregroundStyle(task.isDone ? AppColors.secondaryText : .primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    if overdue || linkedGoalTitle != nil || priority != .none || task.isDone {
                        HStack(spacing: 6) {
                            if overdue {
                                DeadlinePill(
                                    text: isEnglish
                                        ? "Overdue"
                                        : "متأخرة · \(task.day.formatted(.relative(presentation: .named)))",
                                    systemImage: nil,
                                    tone: .overdue
                                )
                            }
                            if priority != .none {
                                Text(priority.title)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(priority.color)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(priority.color.opacity(0.12), in: Capsule())
                            }
                            if let linkedGoalTitle {
                                Label(linkedGoalTitle, systemImage: "target")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(DesignTokens.DomainColor.goals.color)
                                    .lineLimit(1)
                            }
                            if task.isDone, let completedAt = task.completedAt {
                                Text(completedAt.formatted(.dateTime.hour().minute().locale(AppLocale.current)))
                                    .font(.caption2.weight(.medium).monospacedDigit())
                                    .foregroundStyle(AppColors.emerald)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            isSelected
                ? tint.opacity(0.10)
                : Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.02),
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
        .contextMenu {
            Button(
                isPinned
                    ? (isEnglish ? "Remove from Priorities" : "إزالة من أولويات اليوم")
                    : (isEnglish ? "Pin to Priorities" : "إضافة إلى أولويات اليوم"),
                systemImage: isPinned ? "flag.slash" : "flag"
            ) {
                onPinTask(task.id, !isPinned)
            }
        }
    }

    // MARK: - عادات اليوم

    @ViewBuilder
    private var habitZone: some View {
        let pending = scheduledHabits.filter { !$0.isCompleted(on: today) }
        let allDone = !scheduledHabits.isEmpty && pending.isEmpty
        let limit = expandsDoneHabits ? scheduledHabits.count : (isCompact ? 4 : 7)
        let shown = Array(scheduledHabits.prefix(limit))

        VStack(alignment: .leading, spacing: 6) {
            zoneHeader(
                title: isEnglish ? "Today's Habits" : "عادات اليوم",
                systemImage: "repeat",
                tint: DesignTokens.DomainColor.habits.color,
                count: pendingHabitCount,
                showsBusyToggle: !scheduledHabits.isEmpty,
                onShowAll: onOpenAllHabits,
                onAdd: onOpenAddHabitSheet,
                onOpenFullAdd: nil
            )

            if shown.isEmpty {
                emptyZoneRow(
                    text: isEnglish ? "No habits scheduled for today." : "لا عادات مجدولة لليوم.",
                    systemImage: "moon.zzz.fill",
                    tint: AppColors.secondaryText
                )
            } else if allDone && !expandsDoneHabits {
                collapsedZoneRow(
                    text: isEnglish ? "All habits done (\(scheduledHabits.count))" : "كل العادات مكتملة (\(scheduledHabits.count))",
                    tint: DesignTokens.DomainColor.habits.color
                ) {
                    withAnimation(.snappy) { expandsDoneHabits = true }
                }
            } else {
                VStack(spacing: 4) {
                    ForEach(shown) { habit in
                        habitRow(habit)
                    }
                }

                if scheduledHabits.count > limit {
                    zoneFooter(
                        text: isEnglish ? "View all habits (\(scheduledHabits.count))" : "عرض كل العادات (\(scheduledHabits.count))",
                        tint: DesignTokens.DomainColor.habits.color,
                        action: onOpenAllHabits
                    )
                } else if allDone {
                    zoneFooter(
                        text: isEnglish ? "Hide completed" : "إخفاء المكتملة",
                        tint: AppColors.secondaryText
                    ) {
                        withAnimation(.snappy) { expandsDoneHabits = false }
                    }
                }
            }
        }
    }

    private func habitRow(_ habit: Habit) -> some View {
        let done = habit.isCompleted(on: today)
        let streak = habit.currentStreak(today: today)
        let atRisk = !done && habit.isAtRisk(today: today)
        let displayTitle = isBusyDay ? habit.minimumText : habit.name
        let cue = habit.cue.trimmingCharacters(in: .whitespacesAndNewlines)
        let identity = habit.identity.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeText = habit.reminderMinutes.map {
            HabitReminder.formatted(minutes: $0, locale: AppLocale.current)
        }
        let isPinned = priorityPins.habitIDs.contains(habit.id)
        let isSelected = selectedHabitID == habit.id

        return HStack(alignment: .top, spacing: 8) {
            HabitCheckControl(habit: habit, done: done, day: today) {
                onStartHabitTimer(habit)
            }

            Button {
                onSelectHabit(habit)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(displayTitle)
                            .font(.subheadline.weight(.medium))
                            .strikethrough(done, color: AppColors.secondaryText)
                            .foregroundStyle(done ? AppColors.secondaryText : .primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        if let timeText {
                            Label(timeText, systemImage: "clock")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(done ? AppColors.secondaryText : habit.color)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((done ? AppColors.secondaryText : habit.color).opacity(0.11), in: Capsule())
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }

                    HabitCountCaption(habit: habit, day: today)

                    if !cue.isEmpty {
                        Label(cue, systemImage: "link")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(done ? AppColors.secondaryText : habit.color)
                            .lineLimit(1)
                    }

                    if !identity.isEmpty || streak > 0 || done || atRisk || (isBusyDay && !habit.minimumVersion.isEmpty) {
                        HStack(spacing: 6) {
                            if !identity.isEmpty {
                                Label(identity, systemImage: "person.fill")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                    .lineLimit(1)
                            }
                            if isBusyDay && !habit.minimumVersion.isEmpty {
                                Label(isEnglish ? "Mini" : "مصغّرة", systemImage: "bolt.fill")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(AppColors.luminousAmber)
                            }
                            if streak > 0 {
                                Label("\(streak)", systemImage: "flame.fill")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.luminousAmber)
                            }
                            if done {
                                Text(isEnglish ? "Done" : "تم")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(AppColors.emerald)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if atRisk, let missed = habit.lastMissedScheduledDay(today: today) {
                Button {
                    onMakeUpHabit(habit, missed)
                } label: {
                    Label(isEnglish ? "Recover" : "عوّض", systemImage: "arrow.uturn.backward")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.luminousAmber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(AppColors.luminousAmber.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Make up missed day for \(habit.name)" : "تعويض \(habit.name)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            isSelected
                ? habit.color.opacity(0.10)
                : Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.02),
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
        .contextMenu {
            Button(
                isPinned
                    ? (isEnglish ? "Remove from Priorities" : "إزالة من أولويات اليوم")
                    : (isEnglish ? "Pin to Priorities" : "إضافة إلى أولويات اليوم"),
                systemImage: isPinned ? "flag.slash" : "flag"
            ) {
                onPinHabit(habit.id, !isPinned)
            }
        }
    }

    // MARK: - Helpers

    private func zoneHeader(
        title: String,
        systemImage: String,
        tint: Color,
        count: Int,
        showsBusyToggle: Bool,
        onShowAll: @escaping () -> Void,
        onAdd: @escaping () -> Void,
        onOpenFullAdd: (() -> Void)?
    ) -> some View {
        HStack(spacing: 6) {
            Button(action: onShowAll) {
                HStack(spacing: 6) {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if count > 0 {
                        Text("\(count)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(tint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(tint.opacity(0.12), in: Capsule())
                    }

                    Image(systemName: "chevron.forward")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(AppColors.secondaryText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            if showsBusyToggle {
                Button(action: onToggleBusyDay) {
                    HStack(spacing: 3) {
                        Image(systemName: isBusyDay ? "bolt.fill" : "bolt")
                        if !dynamicTypeSize.isAccessibilitySize {
                            Text(isEnglish ? "Busy" : "مزدحم")
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isBusyDay ? AppColors.luminousAmber : AppColors.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        isBusyDay ? AppColors.luminousAmber.opacity(0.14) : AppColors.secondarySurface,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }

            if let onOpenFullAdd {
                Menu {
                    Button(isEnglish ? "Quick Add Inline" : "إضافة سريعة هنا", systemImage: "text.badge.plus", action: onAdd)
                    Button(isEnglish ? "Full Task Form" : "نموذج مهمة كامل", systemImage: "square.and.pencil", action: onOpenFullAdd)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 28)
                        .background(tint.opacity(0.12), in: Circle())
                }
                .accessibilityLabel(isEnglish ? "Add task" : "إضافة مهمة")
            } else {
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 28)
                        .background(tint.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Add habit" : "إضافة عادة")
            }
        }
    }

    private func emptyZoneRow(text: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }

    private func collapsedZoneRow(text: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(text)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppColors.secondaryText)
                Spacer()
                Text(isEnglish ? "Show" : "عرض")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func zoneFooter(text: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, minHeight: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
