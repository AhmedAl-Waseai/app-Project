import SwiftUI
import SwiftData

struct AddEditTaskView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var goalLinks: [GoalTaskLink]

    private let task: DailyTask?

    @State private var title: String
    @State private var day: Date
    @State private var groupID: UUID?
    @State private var goalAssignment = TaskGoalAssignment(originalGoalID: nil)
    @State private var showsGoalPicker = false
    @State private var didLoadGoal = false
    @State private var priority: TaskPriority = .none
    @State private var isPriorityToday: Bool
    @State private var editsTitle = false
    @State private var isSaving = false
    @FocusState private var titleFocused: Bool
    @AppStorage(DailyPriorityStore.storageKey) private var priorityData: Data = Data()
    private let titleIsPrefilled: Bool

    init(task: DailyTask? = nil, initialTitle: String = "", defaultsToPriority: Bool = false) {
        self.task = task
        self.titleIsPrefilled = task == nil
            && !initialTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        _title = State(initialValue: task?.title ?? initialTitle)
        _day = State(initialValue: task?.day ?? .now)
        _groupID = State(initialValue: task?.groupID)
        _isPriorityToday = State(initialValue: defaultsToPriority)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("العنوان") {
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
                        TextField("ماذا تريد أن تنجز؟", text: $title, axis: .vertical)
                            .lineLimit(1...4)
                            .focused($titleFocused)
                            .submitLabel(.done)
                    }
                }

                Section("الموعد") {
                    DatePicker("اليوم", selection: $day, displayedComponents: .date)

                    HStack(spacing: AppSpacing.sm) {
                        quickDateButton("اليوم", date: .now)
                        quickDateButton("غداً", date: tomorrow)
                        quickDateButton("بعد غد", date: dayAfterTomorrow)
                    }
                    .padding(.vertical, AppSpacing.xs)
                }

                Section {
                    Toggle(isOn: $isPriorityToday) {
                        HStack(spacing: AppSpacing.sm) {
                            Image(systemName: "flag.fill")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(AppColors.electricIndigo, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("من أولويات اليوم")
                                    .font(AppTypography.rowTitle)
                                    .foregroundStyle(.primary)
                                Text(isPriorityToday ? "ستظهر في أعلى لوحة اليوم" : "اجعلها أول ما تراه اليوم")
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }
                    .tint(AppColors.electricIndigo)
                    .accessibilityHint("تظهر المهمة في بطاقة أولويات اليوم أعلى لوحة التحكم")
                } footer: {
                    Text("أولويات اليوم بطاقة مستقلة تجمع أهم المهام والعادات، وتظهر قبل كل شيء.")
                }

                Section {
                    Picker("الأولوية", selection: $priority) {
                        ForEach(TaskPriority.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("الأهمية")
                } footer: {
                    Text("ترتيب إضافي داخل القوائم وفي بطاقة أولويات اليوم.")
                }

                Section {
                    GroupPicker(selection: $groupID)
                } footer: {
                    Text("اختر مجموعة لتنظيم المهمة مع مهام مشابهة.")
                }

                if !goals.isEmpty {
                    Section {
                        Button {
                            showsGoalPicker = true
                        } label: {
                            HStack(spacing: AppSpacing.sm) {
                                IconTile(
                                    systemImage: goalAssignment.selectedGoalID == nil ? "tray" : "target",
                                    tint: goalAssignment.selectedGoalID == nil ? AppColors.secondaryText : AppColors.accent,
                                    size: 32
                                )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("الهدف")
                                        .font(.caption)
                                        .foregroundStyle(AppColors.secondaryText)

                                    Text(selectedGoal?.title ?? "بدون هدف")
                                        .font(AppTypography.rowTitle)
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                }

                                Spacer(minLength: 0)

                                if goalAssignment.hasChanges {
                                    Image(systemName: "arrow.left.arrow.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppColors.warning)
                                }

                                Image(systemName: "chevron.forward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } footer: {
                        Text("ربط المهمة بهدف اختياري، ويُحتسب تقدّم الهدف من مهامه المنجزة.")
                    }
                }
            }
            .formStyle(.grouped)
            .appIslandSheetHeader(task == nil ? "مهمة جديدة" : "تعديل المهمة", canSave: canSave, onCancel: { dismiss() }, onSave: save)
            .onAppear(perform: loadGoalIfNeeded)
            .sheet(isPresented: $showsGoalPicker) {
                GoalPickerView(
                    assignment: $goalAssignment,
                    taskTitle: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? (task?.title ?? "المهمة")
                        : title
                )
            }
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء", systemImage: "xmark", role: .cancel) { dismiss() }
                        .labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", systemImage: "checkmark", action: save)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderedProminent)
                        .tint(AppColors.accent)
                        .disabled(!canSave || isSaving)
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }

    private var tomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    }

    private var dayAfterTomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 2, to: .now) ?? .now
    }

    private func quickDateButton(_ label: String, date: Date) -> some View {
        let selected = Calendar.current.isDate(day, inSameDayAs: date)
        return Button {
            withAnimation(.snappy) { day = date }
        } label: {
            Chip(
                title: label,
                isSelected: selected,
                tint: AppColors.accent,
                font: .subheadline,
                horizontalPadding: 12,
                verticalPadding: 6
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var selectedGoal: Goal? {
        goals.first { $0.id == goalAssignment.selectedGoalID }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let startOfDay = Calendar.current.startOfDay(for: day)

        let savedTask: DailyTask
        guard !isSaving else { return }
        isSaving = true
        if let task {
            task.title = trimmed
            task.day = startOfDay
            task.groupID = groupID
            savedTask = task
        } else {
            let created = DailyTask(title: trimmed, day: startOfDay, groupID: groupID)
            context.insert(created)
            savedTask = created
        }

        // لا نلمس الروابط إن لم يتغيّر الاختيار؛ وعند التغيير لا يصل النقل
        // إلى المخزن إلا بعد تأكيد المستخدم في المنتقي ثم حفظ المهمة.
        if goalAssignment.hasChanges {
            GoalLinkService.setGoal(
                goalAssignment.selectedGoalID,
                for: savedTask,
                in: context,
                links: goalLinks
            )
        }
        TaskPriorityService.set(priority, for: savedTask.id, in: context)
        updatePriorityPin(for: savedTask.id)
        try? context.save()
        dismiss()
    }

    private func updatePriorityPin(for taskID: UUID) {
        var data = priorityData
        DailyPriorityStore.setTask(taskID, pinned: isPriorityToday, in: &data)
        if data != priorityData {
            priorityData = data
        }
    }

    private func loadGoalIfNeeded() {
        guard !didLoadGoal else { return }
        didLoadGoal = true

        if let task {
            priority = TaskPriorityService.priority(for: task.id, in: context)
            isPriorityToday = DailyPriorityStore.isPinned(taskID: task.id, in: priorityData)
        }

        let originalGoalID = task.flatMap {
            GoalLinkService.goalID(for: $0, in: goalLinks)
        }
        goalAssignment = TaskGoalAssignment(originalGoalID: originalGoalID)
    }
}
