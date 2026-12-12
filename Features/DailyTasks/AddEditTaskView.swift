import SwiftUI
import SwiftData


struct AddEditTaskView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query(sort: \DailyTask.createdAt) private var allTasks: [DailyTask]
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
    @State private var iconSymbol: String?
    @State private var hasTime = false
    @State private var taskTime: Date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now
    @State private var estimatedMinutes: Int? = nil
    @State private var smartTaskDetection: SmartTaskDetection? = nil
    @State private var subtasks: [TaskSubtask] = []
    @State private var newSubtaskTitle: String = ""
    @State private var recurrenceFrequency: TaskRecurrenceFrequency = .none
    @State private var blockedByTaskIDs: [UUID] = []
    @FocusState private var titleFocused: Bool
    @AppStorage(DailyPriorityStore.storageKey) private var priorityData: Data = Data()
    @AppStorage(TaskIconStore.storageKey) private var iconData: Data = Data()
    private let titleIsPrefilled: Bool

    private let durationPresets = [15, 30, 45, 60]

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
        #if os(macOS)
        macOSBentoSheet
            .appScreenBackground()
            .tint(theme.colorIdentity.accent)
            .onAppear(perform: loadGoalIfNeeded)
            .sheet(isPresented: $showsGoalPicker) {
                GoalPickerView(
                    assignment: $goalAssignment,
                    taskTitle: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? (task?.title ?? "المهمة")
                        : title
                )
            }
            .frame(minWidth: 680, idealWidth: 720, minHeight: 510)
        #else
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
                        SmartCaptureField(
                            placeholder: "مثال: اتصل بالمورد بكرة العصر مهم 30 دقيقة",
                            text: $title,
                            focus: $titleFocused,
                            systemImage: "checklist",
                            onSubmit: { if canSave { save() } },
                            onAnalyze: applySmartTaskAnalysis
                        )
                        UnderstandingChips(chips: taskUnderstandingChips)
                    }
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            iconChoice(nil)

                            ForEach(TaskIconLibrary.options) { option in
                                iconChoice(option)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                } header: {
                    HStack {
                        Text("الأيقونة")
                        Spacer()
                        if iconSymbol != nil {
                            Button("إعادة إلى تلقائي") {
                                withAnimation(.snappy) { iconSymbol = nil }
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(theme.colorIdentity.softTintText)
                        }
                    }
                } footer: {
                    Text("اختر أيقونة تعبّر عن المهمة، أو اتركها تلقائية بحسب الاسم.")
                }

                Section("الموعد والوقت") {
                    DatePicker("اليوم", selection: $day, displayedComponents: .date)
                    HStack(spacing: AppSpacing.sm) {
                        quickDateButton("اليوم", date: .now)
                        quickDateButton("غداً", date: tomorrow)
                        quickDateButton("بعد غد", date: dayAfterTomorrow)
                    }
                    .padding(.vertical, AppSpacing.xs)

                    Toggle(isOn: $hasTime.animation(.snappy)) {
                        Label("وقت محدد (اختياري)", systemImage: "clock.fill")
                            .font(.subheadline)
                    }
                    .tint(theme.colorIdentity.accent)

                    if hasTime {
                        DatePicker("الساعة", selection: $taskTime, displayedComponents: .hourAndMinute)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("المدة التقديرية (اختياري)")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        HStack(spacing: 6) {
                            ForEach(durationPresets, id: \.self) { mins in
                                let isSel = estimatedMinutes == mins
                                Button {
                                    withAnimation(.snappy) {
                                        estimatedMinutes = isSel ? nil : mins
                                    }
                                } label: {
                                    Text("\(mins) د")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(isSel ? Color.white : AppColors.secondaryText)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            isSel ? theme.colorIdentity.accent : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                                            in: Capsule()
                                        )
                                        .shadow(color: isSel ? theme.colorIdentity.accent.opacity(0.4) : .clear, radius: 5)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    Toggle(isOn: $isPriorityToday) {
                        HStack(spacing: AppSpacing.sm) {
                            Image(systemName: "flag.fill")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(AppColors.electricIndigo, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .shadow(color: isPriorityToday ? AppColors.electricIndigo.opacity(0.55) : .clear, radius: 6)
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
                    HStack(spacing: 6) {
                        ForEach(TaskPriority.allCases) { level in
                            let isSel = priority == level
                            let tint: Color = switch level {
                            case .none: AppColors.secondaryText
                            case .low: AppColors.brightTeal
                            case .medium: AppColors.luminousAmber
                            case .high: AppColors.crimson
                            }
                            Button {
                                withAnimation(.snappy) { priority = level }
                            } label: {
                                Text(level.title)
                                    .font(.caption.weight(isSel ? .bold : .medium))
                                    .foregroundStyle(isSel ? Color.white : AppColors.secondaryText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        isSel ? tint : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                                        in: Capsule()
                                    )
                                    .shadow(color: isSel ? tint.opacity(0.45) : .clear, radius: 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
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
                                    tint: goalAssignment.selectedGoalID == nil ? AppColors.secondaryText : theme.colorIdentity.accent,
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

                        if let goal = selectedGoal {
                            let prog = goal.progress(tasks: allTasks, links: goalLinks)
                            let isAlreadyLinked = task != nil && GoalLinkService.goalID(for: task!, in: goalLinks) == goal.id
                            let projectedTotal = isAlreadyLinked ? prog.total : prog.total + 1
                            let projectedFraction = projectedTotal > 0 ? Double(prog.done) / Double(projectedTotal) : 0

                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("أثر الربط على تقدّم الهدف")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(theme.colorIdentity.softTintText)
                                    Spacer()
                                    Text("\(prog.done)/\(projectedTotal) مهام (\(Int((projectedFraction * 100).rounded()))٪)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(theme.colorIdentity.accent)
                                }
                                ProgressBar(fraction: projectedFraction, tint: theme.colorIdentity.accent, height: 5)
                            }
                            .padding(.vertical, 4)
                        }
                    } footer: {
                        Text("ربط المهمة بهدف اختياري، ويُحتسب تقدّم الهدف من مهامه المنجزة.")
                    }
                }

                Section("المهام الفرعية") {
                    HStack(spacing: 8) {
                        TextField("أضف خطوة فرعية…", text: $newSubtaskTitle)
                            .textFieldStyle(.plain)
                            .onSubmit(addDraftSubtask)
                        if !newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("إضافة", action: addDraftSubtask)
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.borderedProminent)
                                .controlSize(.mini)
                        }
                    }
                    ForEach($subtasks) { $sub in
                        HStack(spacing: 8) {
                            Button {
                                sub.isDone.toggle()
                            } label: {
                                Image(systemName: sub.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(sub.isDone ? AppColors.emerald : AppColors.secondaryText)
                            }
                            .buttonStyle(.plain)
                            Text(sub.title)
                                .font(.subheadline)
                                .strikethrough(sub.isDone, color: AppColors.secondaryText)
                                .foregroundStyle(sub.isDone ? AppColors.secondaryText : .primary)
                            Spacer()
                            Button {
                                subtasks.removeAll { $0.id == sub.id }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section("التكرار والاعتماديات") {
                    Picker("التكرار", selection: $recurrenceFrequency) {
                        ForEach(TaskRecurrenceFrequency.allCases) { freq in
                            Label(freq.title, systemImage: freq.systemImage).tag(freq)
                        }
                    }

                    if !availableDependencyTasks.isEmpty {
                        Menu {
                            ForEach(availableDependencyTasks) { candidate in
                                let isSelected = blockedByTaskIDs.contains(candidate.id)
                                Button {
                                    toggleDependency(candidate.id)
                                } label: {
                                    Label(candidate.title, systemImage: isSelected ? "checkmark.circle.fill" : "circle")
                                }
                            }
                        } label: {
                            HStack {
                                Label("تعتمد على مهام أخرى", systemImage: "lock.fill")
                                Spacer()
                                Text(blockedByTaskIDs.isEmpty ? "لا يوجد" : "\(blockedByTaskIDs.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .tint(theme.colorIdentity.accent)
            .keyboardSaveBar(
                title: task == nil ? "حفظ المهمة" : "تحديث",
                tint: theme.colorIdentity.accent,
                canSave: canSave,
                isSaving: isSaving,
                action: save
            )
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
        }
        #endif
    }

    #if os(macOS)
    private var macOSBentoSheet: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                        Text("إلغاء")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(AppColors.secondaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(AppColors.secondarySurface, in: Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: iconSymbol ?? autoIconSymbol)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(autoIconTint)
                    Text(task == nil ? "مهمة جديدة" : "تعديل المهمة")
                        .font(.headline.weight(.bold))
                }

                Spacer()

                Button(action: save) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                        Text(task == nil ? "حفظ المهمة" : "تحديث")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        canSave ? theme.colorIdentity.accent : Color.secondary.opacity(0.35),
                        in: Capsule()
                    )
                    .shadow(color: canSave ? theme.colorIdentity.accent.opacity(0.40) : .clear, radius: 8, y: 2)
                }
                .buttonStyle(.plain)
                .disabled(!canSave || isSaving)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider().opacity(0.5)

            ScrollView {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("عنوان المهمة")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppColors.softMintText)

                            TextField("ماذا تريد أن تنجز؟", text: $title, axis: .vertical)
                                .textFieldStyle(.plain)
                                .font(.title3.weight(.semibold))
                                .lineLimit(1...4)
                                .focused($titleFocused)
                                .padding(12)
                                .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .appCard(padding: 14, cornerRadius: 18, glowTint: theme.colorIdentity.accent)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("الأيقونة الذكية")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppColors.softMintText)
                                Spacer()
                                if iconSymbol != nil {
                                    Button("إعادة إلى تلقائي") {
                                        withAnimation(.snappy) { iconSymbol = nil }
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(theme.colorIdentity.accent)
                                    .buttonStyle(.plain)
                                }
                            }

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    iconChoice(nil)
                                    ForEach(TaskIconLibrary.options) { option in
                                        iconChoice(option)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .appCard(padding: 14, cornerRadius: 18)

                        VStack(alignment: .leading, spacing: 12) {
                            Toggle(isOn: $isPriorityToday) {
                                HStack(spacing: 10) {
                                    Image(systemName: "flag.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 28, height: 28)
                                        .background(AppColors.electricIndigo, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("من أولويات اليوم")
                                            .font(.subheadline.weight(.semibold))
                                        Text("تظهر في بطاقة الأولويات أعلى اللوحة")
                                            .font(.caption2)
                                            .foregroundStyle(AppColors.secondaryText)
                                    }
                                }
                            }
                            .tint(AppColors.electricIndigo)

                            Divider().opacity(0.45)

                            Text("الأهمية")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColors.secondaryText)

                            HStack(spacing: 6) {
                                ForEach(TaskPriority.allCases) { level in
                                    let isSel = priority == level
                                    let tint: Color = switch level {
                                    case .none: AppColors.secondaryText
                                    case .low: AppColors.brightTeal
                                    case .medium: AppColors.luminousAmber
                                    case .high: AppColors.crimson
                                    }
                                    Button {
                                        withAnimation(.snappy) { priority = level }
                                    } label: {
                                        Text(level.title)
                                            .font(.caption.weight(isSel ? .bold : .medium))
                                            .foregroundStyle(isSel ? Color.white : AppColors.secondaryText)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 7)
                                            .background(isSel ? tint : AppColors.secondarySurface, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .appCard(padding: 14, cornerRadius: 18, glowTint: AppColors.electricIndigo)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("الموعد والوقت")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppColors.softMintText)

                            DatePicker("التاريخ", selection: $day, displayedComponents: .date)

                            HStack(spacing: 6) {
                                quickDateButton("اليوم", date: .now)
                                quickDateButton("غداً", date: tomorrow)
                                quickDateButton("بعد غد", date: dayAfterTomorrow)
                            }

                            Divider().opacity(0.45)

                            Toggle(isOn: $hasTime.animation(.snappy)) {
                                Label("وقت محدد (اختياري)", systemImage: "clock.fill")
                                    .font(.subheadline)
                            }
                            .tint(theme.colorIdentity.accent)

                            if hasTime {
                                DatePicker("الساعة", selection: $taskTime, displayedComponents: .hourAndMinute)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("المدة التقديرية")
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                HStack(spacing: 6) {
                                    ForEach(durationPresets, id: \.self) { mins in
                                        let isSel = estimatedMinutes == mins
                                        Button {
                                            withAnimation(.snappy) { estimatedMinutes = isSel ? nil : mins }
                                        } label: {
                                            Text("\(mins) د")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(isSel ? Color.white : AppColors.secondaryText)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(isSel ? theme.colorIdentity.accent : AppColors.secondarySurface, in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .appCard(padding: 14, cornerRadius: 18)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("التنظيم والربط")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppColors.softMintText)

                            GroupPicker(selection: $groupID)

                            if !goals.isEmpty {
                                Divider().opacity(0.45)

                                Button {
                                    showsGoalPicker = true
                                } label: {
                                    HStack(spacing: 10) {
                                        IconTile(
                                            systemImage: goalAssignment.selectedGoalID == nil ? "tray" : "target",
                                            tint: goalAssignment.selectedGoalID == nil ? AppColors.secondaryText : theme.colorIdentity.accent,
                                            size: 30
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("الهدف المرتبط")
                                                .font(.caption2)
                                                .foregroundStyle(AppColors.secondaryText)
                                            Text(selectedGoal?.title ?? "بدون هدف")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.forward")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .buttonStyle(.plain)

                                if let goal = selectedGoal {
                                    let prog = goal.progress(tasks: allTasks, links: goalLinks)
                                    let isAlreadyLinked = task != nil && GoalLinkService.goalID(for: task!, in: goalLinks) == goal.id
                                    let projectedTotal = isAlreadyLinked ? prog.total : prog.total + 1
                                    let projectedFraction = projectedTotal > 0 ? Double(prog.done) / Double(projectedTotal) : 0

                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Text("أثر الربط على الهدف")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(AppColors.softMintText)
                                            Spacer()
                                            Text("\(prog.done)/\(projectedTotal) (\(Int((projectedFraction * 100).rounded()))٪)")
                                                .font(.caption2.weight(.bold).monospacedDigit())
                                                .foregroundStyle(theme.colorIdentity.accent)
                                        }
                                        ProgressBar(fraction: projectedFraction, tint: theme.colorIdentity.accent, height: 5)
                                    }
                                }
                            }
                        }
                        .appCard(padding: 14, cornerRadius: 18)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("المهام الفرعية والتكرار والاعتماديات")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppColors.softMintText)

                            HStack(spacing: 8) {
                                TextField("أضف مهمة فرعية…", text: $newSubtaskTitle)
                                    .textFieldStyle(.plain)
                                    .font(.subheadline)
                                    .onSubmit(addDraftSubtask)
                                if !newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Button("إضافة", action: addDraftSubtask)
                                        .font(.caption.weight(.semibold))
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.mini)
                                }
                            }
                            .padding(8)
                            .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                            ForEach($subtasks) { $sub in
                                HStack(spacing: 8) {
                                    Button { sub.isDone.toggle() } label: {
                                        Image(systemName: sub.isDone ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(sub.isDone ? AppColors.emerald : AppColors.secondaryText)
                                    }
                                    .buttonStyle(.plain)
                                    Text(sub.title)
                                        .font(.caption)
                                        .strikethrough(sub.isDone, color: AppColors.secondaryText)
                                    Spacer()
                                    Button { subtasks.removeAll { $0.id == sub.id } } label: {
                                        Image(systemName: "xmark")
                                            .font(.caption2)
                                            .foregroundStyle(AppColors.secondaryText)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            Divider().opacity(0.45)

                            Picker("التكرار", selection: $recurrenceFrequency) {
                                ForEach(TaskRecurrenceFrequency.allCases) { freq in
                                    Text(freq.title).tag(freq)
                                }
                            }

                            if !availableDependencyTasks.isEmpty {
                                Menu {
                                    ForEach(availableDependencyTasks) { candidate in
                                        let isSelected = blockedByTaskIDs.contains(candidate.id)
                                        Button {
                                            toggleDependency(candidate.id)
                                        } label: {
                                            Label(candidate.title, systemImage: isSelected ? "checkmark.circle.fill" : "circle")
                                        }
                                    }
                                } label: {
                                    HStack {
                                        Label("تعتمد على مهام أخرى", systemImage: "lock.fill")
                                            .font(.subheadline)
                                        Spacer()
                                        Text(blockedByTaskIDs.isEmpty ? "لا يوجد" : "\(blockedByTaskIDs.count) مهام")
                                            .font(.caption)
                                            .foregroundStyle(AppColors.secondaryText)
                                    }
                                }
                            }
                        }
                        .appCard(padding: 14, cornerRadius: 18)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .padding(20)
            }
        }
    }
    #endif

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
                tint: theme.colorIdentity.accent,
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

    private var autoIconSymbol: String {
        TaskIconLibrary.suggestion(for: title)?.symbol ?? "checklist"
    }

    private var autoIconTint: Color {
        TaskIconLibrary.suggestion(for: title)?.tint ?? theme.colorIdentity.accent
    }

    private func iconChoice(_ option: TaskIconLibrary.Option?) -> some View {
        let symbol = option?.symbol
        let tint = option?.tint ?? autoIconTint
        let selected = iconSymbol == symbol || (iconSymbol == nil && option == nil)
        let shownSymbol = option?.symbol ?? autoIconSymbol
        let label = option?.title ?? "تلقائي"

        return Button {
            withAnimation(.snappy) { iconSymbol = symbol }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: shownSymbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(selected ? .white : tint)
                    .frame(width: 36, height: 36)
                    .background(
                        selected ? tint : tint.opacity(0.14),
                        in: Circle()
                    )
                    .overlay {
                        Circle()
                            .strokeBorder(tint.opacity(selected ? 0.9 : 0.30), lineWidth: selected ? 1.5 : 1)
                    }
                    .shadow(color: selected ? tint.opacity(0.5) : .clear, radius: 6)

                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(selected ? tint : AppColors.secondaryText)
                    .lineLimit(1)
            }
            .frame(width: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("أيقونة \(label)")
    }

    private var taskUnderstandingChips: [UnderstandingChip] {
        var chips: [UnderstandingChip] = []
        chips.append(UnderstandingChip(
            id: "task-day",
            title: day.formatted(.relative(presentation: .named)),
            systemImage: "calendar",
            tint: theme.colorIdentity.accent,
            action: { withAnimation(.snappy) { day = Calendar.current.isDateInToday(day) ? tomorrow : .now } }
        ))
        if hasTime {
            chips.append(UnderstandingChip(
                id: "task-time",
                title: taskTime.formatted(.dateTime.hour().minute().locale(AppLocale.arabic)),
                systemImage: "clock.fill",
                tint: AppColors.electricIndigo,
                action: { withAnimation(.snappy) { hasTime = false } }
            ))
        }
        if priority != .none {
            chips.append(UnderstandingChip(
                id: "task-priority",
                title: priority.title,
                systemImage: "flag.fill",
                tint: priority.color,
                action: { withAnimation(.snappy) { priority = .none } }
            ))
        }
        if let mins = estimatedMinutes {
            chips.append(UnderstandingChip(
                id: "task-duration",
                title: "\(mins) د",
                systemImage: "timer",
                tint: AppColors.brightTeal,
                action: { withAnimation(.snappy) { estimatedMinutes = nil } }
            ))
        }
        return chips
    }

    private func applySmartTaskAnalysis(_ raw: String) {
        guard task == nil else { return }
        guard let detection = SmartTaskParser.parse(raw) else {
            smartTaskDetection = nil
            return
        }
        smartTaskDetection = detection
        withAnimation(.snappy) {
            if let resolved = SmartDateResolver.date(dayOffset: detection.dayOffset, weekday: detection.weekday, now: .now) {
                day = resolved
            }
            if let mins = detection.timeMinutes {
                hasTime = true
                taskTime = Calendar.current.date(bySettingHour: mins / 60, minute: mins % 60, second: 0, of: .now) ?? .now
            }
            if let pRaw = detection.priorityRaw, let p = TaskPriority(rawValue: pRaw) {
                priority = p
            }
            if let est = detection.estimatedMinutes {
                estimatedMinutes = est
            }
        }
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
        updateIcon(for: savedTask.id)

        let comps = Calendar.current.dateComponents([.hour, .minute], from: taskTime)
        let mins = hasTime ? ((comps.hour ?? 9) * 60 + (comps.minute ?? 0)) : nil
        TaskPlanMetaStore.save(
            TaskPlanMetaStore.Meta(reminderMinutes: mins, estimatedMinutes: estimatedMinutes),
            for: savedTask.id
        )

        var intelMeta = TaskIntelligencePersistence.load(for: savedTask.id)
        intelMeta.subtasks = subtasks
        intelMeta.recurrence = TaskRecurrenceRule(frequency: recurrenceFrequency)
        intelMeta.blockedByTaskIDs = blockedByTaskIDs
        TaskIntelligencePersistence.save(intelMeta, for: savedTask.id)

        try? context.save()
        dismiss()
    }

    private func updateIcon(for taskID: UUID) {
        var data = iconData
        TaskIconStore.setIcon(iconSymbol, for: taskID, in: &data)
        if data != iconData {
            iconData = data
        }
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
            iconSymbol = TaskIconStore.icon(for: task.id, in: iconData)
            let meta = TaskPlanMetaStore.load(for: task.id)
            if let mins = meta.reminderMinutes {
                hasTime = true
                taskTime = Calendar.current.date(bySettingHour: mins / 60, minute: mins % 60, second: 0, of: .now) ?? .now
            }
            estimatedMinutes = meta.estimatedMinutes
            let intel = TaskIntelligencePersistence.load(for: task.id)
            subtasks = intel.subtasks
            recurrenceFrequency = intel.recurrence.frequency
            blockedByTaskIDs = intel.blockedByTaskIDs
        }

        let originalGoalID = task.flatMap {
            GoalLinkService.goalID(for: $0, in: goalLinks)
        }
        goalAssignment = TaskGoalAssignment(originalGoalID: originalGoalID)
    }

    private var availableDependencyTasks: [DailyTask] {
        let currentID = task?.id
        return allTasks.filter { candidate in
            guard !candidate.isDone else { return false }
            guard let currentID else { return true }
            return candidate.id != currentID && !TaskIntelligenceEngine.wouldCreateCycle(taskID: currentID, addingDependency: candidate.id)
        }
    }

    private func addDraftSubtask() {
        let clean = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        newSubtaskTitle = ""
        subtasks.append(TaskSubtask(title: clean))
    }

    private func toggleDependency(_ dependencyID: UUID) {
        if blockedByTaskIDs.contains(dependencyID) {
            blockedByTaskIDs.removeAll { $0 == dependencyID }
        } else {
            blockedByTaskIDs.append(dependencyID)
        }
    }
}
