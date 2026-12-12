import SwiftUI
import SwiftData

struct GoalEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \DailyTask.createdAt, order: .reverse) private var allTasks: [DailyTask]
    @Query private var existingLinks: [GoalTaskLink]

    private let goal: Goal?

    @State private var title: String
    @State private var details: String
    @State private var hasTargetDate: Bool
    @State private var targetDate: Date
    @State private var status: GoalStatus
    @State private var hasMeasurableTarget: Bool
    @State private var targetValue: Double
    @State private var currentValue: Double
    @State private var unit: String
    @State private var selectedTaskIDs: Set<UUID>
    @State private var pendingNewTaskTitles: [String] = []
    @State private var newTaskTitle = ""
    @State private var didLoadTasks = false
    @State private var editsTitle = false
    @State private var isSaving = false
    @State private var smartGoalDetection: SmartGoalDetection? = nil
    @FocusState private var titleFocused: Bool
    private let titleIsPrefilled: Bool

    init(goal: Goal? = nil, initialTitle: String = "") {
        self.goal = goal
        self.titleIsPrefilled = goal == nil
            && !initialTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let extended = goal.map { GoalRoutinePersistence.extendedData(for: $0.id) } ?? GoalExtendedData()
        _title = State(initialValue: goal?.title ?? initialTitle)
        _details = State(initialValue: goal?.details ?? "")
        _hasTargetDate = State(initialValue: goal?.targetDate != nil)
        _targetDate = State(
            initialValue: goal?.targetDate
                ?? Calendar.current.date(byAdding: .month, value: 1, to: .now)
                ?? .now
        )
        _status = State(initialValue: goal?.status ?? .active)
        _hasMeasurableTarget = State(initialValue: extended.target != nil)
        _targetValue = State(initialValue: extended.target?.targetValue ?? 10)
        _currentValue = State(initialValue: extended.target?.currentValue ?? 0)
        _unit = State(initialValue: extended.target?.unit ?? "")
        _selectedTaskIDs = State(initialValue: [])
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var liveTaskProgress: (done: Int, total: Int, fraction: Double) {
        let selected = allTasks.filter { selectedTaskIDs.contains($0.id) }
        let doneCount = selected.filter(\.isDone).count
        let totalCount = selected.count + pendingNewTaskTitles.count
        let fraction = totalCount > 0 ? Double(doneCount) / Double(totalCount) : 0
        return (doneCount, totalCount, fraction)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if titleIsPrefilled && !editsTitle {
                        Button {
                            editsTitle = true
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(120))
                                titleFocused = true
                            }
                        } label: {
                            HStack(spacing: AppSpacing.sm) {
                                Text(title)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: "pencil")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("تعديل الاسم")
                    } else {
                        SmartCaptureField(
                            placeholder: "مثال: إتقان التصميم خلال 3 أشهر",
                            text: $title,
                            focus: $titleFocused,
                            systemImage: "target",
                            onSubmit: { if canSave { save() } },
                            onAnalyze: applySmartGoalAnalysis
                        )
                        UnderstandingChips(chips: goalUnderstandingChips)
                    }

                    TextField("تفاصيل الهدف (اختياري)", text: $details, axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("الهدف")
                } footer: {
                    Text("اكتب هدفاً واضحاً وقابلاً للقياس، ثم اربط به المهام التي تقرّبك منه.")
                }

                Section {
                    Toggle("هدف رقمي قابل للقياس", isOn: $hasMeasurableTarget.animation(.snappy))
                        .tint(theme.colorIdentity.accent)

                    if hasMeasurableTarget {
                        Stepper(value: $targetValue, in: 1...10000, step: 1) {
                            HStack {
                                Text("الهدف المطلوب")
                                Spacer()
                                Text("\(Int(targetValue))")
                                    .monospacedDigit()
                                    .foregroundStyle(theme.colorIdentity.softTintText)
                            }
                        }

                        Stepper(value: $currentValue, in: 0...targetValue, step: 1) {
                            HStack {
                                Text("التقدم الحالي")
                                Spacer()
                                Text("\(Int(currentValue))")
                                    .monospacedDigit()
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }

                        TextField("الوحدة (فيديو، درس، كتاب، ساعة…)", text: $unit)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(["فيديو", "درس", "ساعة", "صفحة", "كتاب"], id: \.self) { preset in
                                    let selected = unit == preset
                                    Button {
                                        withAnimation(.snappy) { unit = preset }
                                    } label: {
                                        Text(preset)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(selected ? .white : theme.colorIdentity.accent)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(selected ? theme.colorIdentity.accent : theme.colorIdentity.accent.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("القياس والمتابعة (مثل الكورسات والكتب)")
                }

                Section {
                    Toggle("موعد مستهدف", isOn: $hasTargetDate.animation(.snappy))
                        .tint(theme.colorIdentity.accent)

                    if hasTargetDate {
                        DatePicker("التاريخ", selection: $targetDate, displayedComponents: .date)
                    }
                } footer: {
                    Text("الموعد اختياري، ويظهر كتنبيه إذا فات دون إكمال الهدف.")
                }

                Section {
                    let prog = liveTaskProgress
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("التقدّم المحسوب من المهام")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(theme.colorIdentity.softTintText)
                            Spacer()
                            Text(prog.total == 0 ? "0%" : "\(prog.done)/\(prog.total) (\(Int((prog.fraction * 100).rounded()))٪)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(theme.colorIdentity.accent)
                        }
                        ProgressBar(fraction: prog.fraction, tint: theme.colorIdentity.accent, height: 6)
                    }
                    .padding(.vertical, 2)

                    HStack(spacing: 8) {
                        TextField("أضف مهمة مرتبطة جديدة...", text: $newTaskTitle)
                            .submitLabel(.done)
                            .onSubmit(addPendingTask)
                        Button {
                            addPendingTask()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(theme.colorIdentity.accent)
                        }
                        .buttonStyle(.plain)
                        .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ForEach(Array(pendingNewTaskTitles.enumerated()), id: \.offset) { idx, newTitle in
                        HStack(spacing: AppSpacing.sm) {
                            Image(systemName: "sparkles")
                                .font(.caption)
                                .foregroundStyle(AppColors.emerald)
                            Text(newTitle)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Spacer()
                            Button {
                                pendingNewTaskTitles.remove(at: idx)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    let visibleTasks = allTasks.filter { !$0.isDone || selectedTaskIDs.contains($0.id) }
                    if !visibleTasks.isEmpty {
                        ForEach(visibleTasks) { task in
                            let isLinked = selectedTaskIDs.contains(task.id)
                            Button {
                                withAnimation(.snappy) {
                                    if isLinked {
                                        selectedTaskIDs.remove(task.id)
                                    } else {
                                        selectedTaskIDs.insert(task.id)
                                    }
                                }
                            } label: {
                                HStack(spacing: AppSpacing.sm) {
                                    Image(systemName: task.isDone ? "checkmark.seal.fill" : "checklist")
                                        .foregroundStyle(task.isDone ? AppColors.emerald : theme.colorIdentity.softTintText)
                                        .frame(width: 24)
                                    Text(task.title)
                                        .foregroundStyle(task.isDone ? AppColors.secondaryText : .primary)
                                        .strikethrough(task.isDone)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: isLinked ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isLinked ? theme.colorIdentity.accent : AppColors.secondaryText)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("ربط المهام بالهدف")
                } footer: {
                    Text("يُحتسب تقدّم الهدف تلقائياً من المهام المرتبطة المنجزة.")
                }

                if goal != nil {
                    Section("الحالة") {
                        Picker("الحالة", selection: $status) {
                            ForEach(GoalStatus.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .tint(theme.colorIdentity.accent)
            .keyboardSaveBar(
                title: goal == nil ? "حفظ الهدف" : "تحديث",
                tint: theme.colorIdentity.accent,
                canSave: canSave,
                isSaving: isSaving,
                action: save
            )
            .appIslandSheetHeader(goal == nil ? "هدف جديد" : "تعديل الهدف", canSave: canSave, onCancel: { dismiss() }, onSave: save)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء", systemImage: "xmark", role: .cancel) { dismiss() }
                        .labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", systemImage: "checkmark", action: save)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderedProminent)
                        .tint(theme.colorIdentity.accent)
                        .disabled(!canSave || isSaving)
                }
            }
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
            .onAppear(perform: loadLinkedTasksIfNeeded)
            .task {
                guard goal == nil, !titleIsPrefilled else { return }
                try? await Task.sleep(for: .milliseconds(300))
                titleFocused = true
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 540)
        #endif
    }

    private var goalUnderstandingChips: [UnderstandingChip] {
        var chips: [UnderstandingChip] = []
        if hasTargetDate {
            chips.append(UnderstandingChip(
                id: "goal-deadline",
                title: "الموعد: \(targetDate.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.arabic)))",
                systemImage: "calendar",
                tint: theme.colorIdentity.accent,
                action: { withAnimation(.snappy) { hasTargetDate.toggle() } }
            ))
        }
        return chips
    }

    private func applySmartGoalAnalysis(_ raw: String) {
        guard goal == nil else { return }
        guard let detection = SmartGoalParser.parse(raw) else {
            smartGoalDetection = nil
            return
        }
        smartGoalDetection = detection
        if let kind = detection.deadlineKindRaw, let date = SmartGoalParser.targetDate(forKind: kind) {
            withAnimation(.snappy) {
                hasTargetDate = true
                targetDate = date
            }
        }
    }

    private func addPendingTask() {
        let clean = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        withAnimation(.snappy) {
            pendingNewTaskTitles.append(clean)
            newTaskTitle = ""
        }
    }

    private func loadLinkedTasksIfNeeded() {
        guard !didLoadTasks else { return }
        didLoadTasks = true
        guard let goal else { return }
        let linked = existingLinks.filter { $0.goalID == goal.id }.map(\.taskID)
        selectedTaskIDs = Set(linked)
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDetails = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = hasTargetDate ? Calendar.current.startOfDay(for: targetDate) : nil
        let measurable: GoalMeasurableTarget? = hasMeasurableTarget
            ? GoalMeasurableTarget(
                targetValue: max(targetValue, 1),
                currentValue: min(max(currentValue, 0), max(targetValue, 1)),
                unit: unit.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            : nil

        let targetGoal: Goal
        if let goal {
            goal.title = trimmedTitle
            goal.details = trimmedDetails
            goal.targetDate = target
            targetGoal = goal

            // تعديل بيانات الهدف لا يمسّ روابط العادات (Many-to-Many) ولا يمنح XP.
            GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
                ext.target = measurable
            }

            // تغيير الحالة يمرّ عبر المسار الموحد حتى يُسجَّل/يُتراجع حدث الهدف ومكافأته.
            if goal.status != status {
                _ = ActivityProgressEngine.setGoalStatus(goal, to: status, in: context, now: .now)
            }
        } else {
            let created = Goal(
                title: trimmedTitle,
                details: trimmedDetails,
                targetDate: target
            )
            context.insert(created)
            targetGoal = created

            GoalRoutinePersistence.updateExtendedData(for: created.id) { ext in
                ext.target = measurable
                ext.linkedHabitIDs = []
                ext.history.insert(GoalHistoryEvent(title: "إنشاء الهدف"), at: 0)
            }

            // إنشاء الهدف تعديل بيانات، فلا يمنح XP ولا يسجّل حدث إنجاز حتى لو اختيرت حالة غير نشطة.
            if status != .active {
                created.status = status
                created.completedAt = status == .completed ? .now : nil
                GoalRoutinePersistence.updateExtendedData(for: created.id) { ext in
                    ext.history.insert(GoalHistoryEvent(title: "تغيير الحالة إلى «\(status.title)»"), at: 0)
                }
            }
        }

        // Sync existing task links
        for link in existingLinks where link.goalID == targetGoal.id && !selectedTaskIDs.contains(link.taskID) {
            context.delete(link)
        }
        let currentlyLinked = Set(existingLinks.filter { $0.goalID == targetGoal.id }.map(\.taskID))
        for taskID in selectedTaskIDs where !currentlyLinked.contains(taskID) {
            for oldLink in existingLinks where oldLink.taskID == taskID {
                context.delete(oldLink)
            }
            context.insert(GoalTaskLink(goalID: targetGoal.id, taskID: taskID))
        }

        // Create and link any new inline tasks
        for newTitle in pendingNewTaskTitles {
            let newTask = DailyTask(title: newTitle, day: Calendar.current.startOfDay(for: .now))
            context.insert(newTask)
            context.insert(GoalTaskLink(goalID: targetGoal.id, taskID: newTask.id))
        }

        try? context.save()
        dismiss()
    }
}

#Preview {
    GoalEditorView()
        .modelContainer(AppModelContainer.make(inMemory: true))
}
