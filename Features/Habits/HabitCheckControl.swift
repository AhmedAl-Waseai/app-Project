import SwiftUI
import SwiftData

/// زر إنجاز اليوم: دائرة تحقق للعادة العادية، أو حلقة عدّ للعادة بعدد.
///
/// العادة بعدد: كل ضغطة تزيد واحداً، وعند بلوغ الهدف تُسجَّل منجزة، والضغط بعد
/// ذلك يصفّر. الضغط المطوّل يعرض «ناقص واحد» و«تصفير».
struct HabitCheckControl: View {
    let habit: Habit
    let done: Bool
    let day: DayKey

    @Environment(\.modelContext) private var context
    @Query private var configs: [HabitConfig]
    @Query private var dayEntries: [HabitProgressEntry]

    init(habit: Habit, done: Bool, day: DayKey = DayKey.today(calendar: .gregorian())) {
        self.habit = habit
        self.done = done
        self.day = day
        let id = habit.id
        let key = day.rawValue
        _configs = Query(filter: #Predicate<HabitConfig> { $0.habitID == id })
        _dayEntries = Query(filter: #Predicate<HabitProgressEntry> { $0.habitID == id && $0.dayKey == key })
    }

    private var countedConfig: HabitConfig? {
        configs.first { $0.isCounted }
    }

    var body: some View {
        if let config = countedConfig {
            let target = max(config.targetCount, 1)
            let count = dayEntries.first?.count ?? 0

            CountRingButton(count: count, target: target, tint: habit.color) {
                tapCounted(count: count, target: target)
            }
            .contextMenu {
                Button("ناقص واحد", systemImage: "minus.circle") { change(by: -1) }
                    .disabled(count == 0)
                Button("تصفير اليوم", systemImage: "arrow.counterclockwise") { reset() }
                    .disabled(count == 0)
            }
            .accessibilityLabel("\(habit.name): \(count) من \(target)")
            .accessibilityHint("اضغط لزيادة واحد")
        } else {
            CompletionButton(isDone: done, tint: habit.color) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                    habit.toggle(on: day, in: context)
                }
                finish()
            }
        }
    }

    private func tapCounted(count: Int, target: Int) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
            if count >= target {
                HabitProgressService.setCount(0, for: habit, on: day, in: context)
            } else {
                HabitProgressService.increment(for: habit, on: day, in: context)
            }
        }
        finish()
    }

    private func change(by delta: Int) {
        HabitProgressService.increment(by: delta, for: habit, on: day, in: context)
        finish()
    }

    private func reset() {
        HabitProgressService.setCount(0, for: habit, on: day, in: context)
        finish()
    }

    private func finish() {
        try? context.save()
        Task { await HabitReminder.refresh(habit: habit) }
    }
}

/// سطر «3 من 8 كوب» تحت اسم العادة بعدد.
struct HabitCountCaption: View {
    let habit: Habit
    let day: DayKey

    @Query private var configs: [HabitConfig]
    @Query private var dayEntries: [HabitProgressEntry]

    init(habit: Habit, day: DayKey = DayKey.today(calendar: .gregorian())) {
        self.habit = habit
        self.day = day
        let id = habit.id
        let key = day.rawValue
        _configs = Query(filter: #Predicate<HabitConfig> { $0.habitID == id })
        _dayEntries = Query(filter: #Predicate<HabitProgressEntry> { $0.habitID == id && $0.dayKey == key })
    }

    var body: some View {
        if let config = configs.first(where: { $0.isCounted }) {
            let count = dayEntries.first?.count ?? 0
            let unit = config.unit.isEmpty ? "" : " \(config.unit)"
            Text("\(count) من \(max(config.targetCount, 1))\(unit)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(count >= config.targetCount ? AppColors.emerald : habit.color)
                .lineLimit(1)
        }
    }
}

private struct CountRingButton: View {
    let count: Int
    let target: Int
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(tint.opacity(0.18), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: min(Double(count) / Double(max(target, 1)), 1))
                    .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                if count >= target {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                } else {
                    Text("\(count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.primary)
                }
            }
            .frame(width: 30, height: 30)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// حقل ملاحظة ليوم واحد في سجل العادة.
struct HabitDayNoteField: View {
    let habitID: UUID
    let day: DayKey

    @Environment(\.modelContext) private var context
    @State private var text = ""
    @State private var loaded = false
    @State private var lastSavedText = ""
    @State private var autosaveTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        TextField("ملاحظة اليوم (اختيارية)", text: $text, axis: .vertical)
            .font(.caption)
            .lineLimit(1...3)
            .focused($focused)
            .onAppear {
                guard !loaded else { return }
                let initial = HabitProgressService.note(for: habitID, on: day, in: context)
                text = initial
                lastSavedText = initial.trimmingCharacters(in: .whitespacesAndNewlines)
                loaded = true
            }
            .onChange(of: text) { _, newValue in
                guard loaded else { return }
                autosaveTask?.cancel()
                autosaveTask = Task {
                    do {
                        try await Task.sleep(for: .milliseconds(600))
                    } catch {
                        return
                    }
                    guard !Task.isCancelled else { return }
                    commit()
                }
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused {
                    autosaveTask?.cancel()
                    commit()
                }
            }
            .onSubmit {
                autosaveTask?.cancel()
                commit()
            }
            .onDisappear {
                autosaveTask?.cancel()
                commit()
            }
    }

    private func commit() {
        guard loaded else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != lastSavedText else { return }
        lastSavedText = trimmed
        HabitProgressService.setNote(trimmed, for: habitID, on: day, in: context)
        try? context.save()
    }
}
