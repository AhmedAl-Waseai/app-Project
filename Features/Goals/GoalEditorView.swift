import SwiftUI
import SwiftData

struct GoalEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Habit.createdAt) private var habits: [Habit]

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
    @State private var linkedHabitIDs: Set<UUID>
    @State private var editsTitle = false
    @State private var isSaving = false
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
        _linkedHabitIDs = State(initialValue: Set(extended.linkedHabitIDs))
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
                        TextField("مثال: إتقان أساسيات التصميم", text: $title)
                            .focused($titleFocused)
                            .submitLabel(.done)
                    }

                    TextField("تفاصيل الهدف (اختياري)", text: $details, axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("الهدف")
                } footer: {
                    Text("اكتب هدفاً واضحاً وقابلاً للقياس، ثم اربط به المهام أو العادات التي تقرّبك منه.")
                }

                Section {
                    Toggle("هدف رقمي قابل للقياس", isOn: $hasMeasurableTarget)

                    if hasMeasurableTarget {
                        Stepper(value: $targetValue, in: 1...10000, step: 1) {
                            HStack {
                                Text("الهدف المطلوب")
                                Spacer()
                                Text("\(Int(targetValue))")
                                    .monospacedDigit()
                                    .foregroundStyle(AppColors.secondaryText)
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

                        TextField("الوحدة (كتاب، كم، ساعة…)", text: $unit)
                    }
                } header: {
                    Text("القياس")
                }

                Section {
                    Toggle("موعد مستهدف", isOn: $hasTargetDate)

                    if hasTargetDate {
                        DatePicker("التاريخ", selection: $targetDate, displayedComponents: .date)
                    }
                } footer: {
                    Text("الموعد اختياري، ويظهر كتنبيه إذا فات دون إكمال الهدف.")
                }

                if !habits.isEmpty {
                    Section {
                        ForEach(habits) { habit in
                            let isLinked = linkedHabitIDs.contains(habit.id)
                            Button {
                                if isLinked {
                                    linkedHabitIDs.remove(habit.id)
                                } else {
                                    linkedHabitIDs.insert(habit.id)
                                }
                            } label: {
                                HStack(spacing: AppSpacing.sm) {
                                    Image(systemName: habit.icon)
                                        .foregroundStyle(habit.color)
                                        .frame(width: 24)
                                    Text(habit.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: isLinked ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isLinked ? AppColors.accent : AppColors.secondaryText)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("ربط العادات بالهدف")
                    } footer: {
                        Text("يمكن ربط عدة عادات بهدف واحد لمتابعة أثرها المباشر.")
                    }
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
                        .tint(AppColors.accent)
                        .disabled(!canSave || isSaving)
                }
            }
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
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

            let statusChanged = goal.status != status
            if statusChanged {
                goal.completedAt = status == .completed ? .now : nil
            }
            goal.status = status
            targetGoal = goal

            GoalRoutinePersistence.updateExtendedData(for: goal.id) { ext in
                ext.target = measurable
                ext.linkedHabitIDs = Array(linkedHabitIDs)
                if statusChanged {
                    ext.history.insert(GoalHistoryEvent(title: "تغيير الحالة إلى «\(status.title)»"), at: 0)
                }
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
                ext.linkedHabitIDs = Array(linkedHabitIDs)
                ext.history.insert(GoalHistoryEvent(title: "إنشاء الهدف"), at: 0)
            }
        }

        _ = targetGoal
        try? context.save()
        dismiss()
    }
}

#Preview {
    GoalEditorView()
        .modelContainer(AppModelContainer.make(inMemory: true))
}
