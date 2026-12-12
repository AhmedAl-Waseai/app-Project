import SwiftUI
import SwiftData

/// شاشة الروتين الموحدة (تعمل من تبويب العادات أو أي مدخل مستقبلي دون تكرار).
struct RoutinesWorkspaceView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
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
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack {
                SectionHeader(
                    title: "روتينك اليومي",
                    systemImage: "sunrise.fill",
                    tint: theme.colorIdentity.accent,
                    count: activeRoutines.isEmpty ? nil : activeRoutines.count
                )
                Spacer()
                Button(action: onCreate) {
                    Label("روتين جديد", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.colorIdentity.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if activeRoutines.isEmpty {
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
                        .tint(theme.colorIdentity.accent)
                        .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .appCard(padding: 16, cornerRadius: 22)
            } else {
                ForEach(RoutineKind.allCases) { kind in
                    let bucket = activeRoutines.filter { $0.kind == kind }
                    if !bucket.isEmpty {
                        SectionHeader(
                            title: "روتين \(kind.title)",
                            systemImage: kind.systemImage,
                            tint: AppColors.brightTeal,
                            count: bucket.count
                        )
                        ForEach(bucket) { routine in
                            routineCard(routine)
                                .appCard(padding: 14, cornerRadius: 22, glowTint: theme.colorIdentity.accent)
                        }
                    }
                }
            }

            SectionHeader(title: "قوالب روتين جاهزة", systemImage: "wand.and.stars", tint: AppColors.electricIndigo)
            ForEach(RoutineEngine.builtInTemplates + userTemplates) { tpl in
                HStack(spacing: AppSpacing.sm) {
                    Image(systemName: tpl.kind.systemImage)
                        .foregroundStyle(theme.colorIdentity.softTintText)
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
                    .tint(theme.colorIdentity.accent)
                    .controlSize(.mini)
                }
                .appCard(padding: 12, cornerRadius: 18)
            }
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
                    .foregroundStyle(log.isComplete(for: routine) ? AppColors.emerald : theme.colorIdentity.softTintText)
            }

            ProgressBar(
                fraction: fraction,
                tint: log.isComplete(for: routine) ? AppColors.emerald : theme.colorIdentity.accent,
                height: 5
            )

            ForEach(routine.steps) { step in
                let isDone = log.completedStepIDs.contains(step.id)
                let isSkipped = log.skippedStepIDs.contains(step.id)

                HStack(spacing: AppSpacing.sm) {
                    Button {
                        _ = ActivityProgressEngine.toggleRoutineStep(
                            step.id,
                            in: routine,
                            habits: habits,
                            on: todayKey,
                            in: context
                        )
                        try? context.save()
                        WidgetSync.refresh(in: context)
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

/// محرر إنشاء وتعديل الروتين اليومي مع ربط الخطوات بالعادات (Habit Stacking).
struct RoutineEditorView: View {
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
