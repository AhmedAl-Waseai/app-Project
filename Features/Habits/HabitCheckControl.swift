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
    var onStartTimer: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Query private var configs: [HabitConfig]
    @Query private var dayEntries: [HabitProgressEntry]
    @State private var showsAdhkarSheet = false

    init(habit: Habit, done: Bool, day: DayKey = DayKey.today(calendar: .gregorian()), onStartTimer: (() -> Void)? = nil) {
        self.habit = habit
        self.done = done
        self.day = day
        self.onStartTimer = onStartTimer
        let id = habit.id
        let key = day.rawValue
        _configs = Query(filter: #Predicate<HabitConfig> { $0.habitID == id })
        _dayEntries = Query(filter: #Predicate<HabitProgressEntry> { $0.habitID == id && $0.dayKey == key })
    }

    private var activeConfig: HabitConfig? {
        configs.first
    }

    private var countedConfig: HabitConfig? {
        configs.first { $0.isCounted }
    }

    private var isAdhkarHabit: Bool {
        HabitSmartPersistence.profile(for: habit.id).executionMode == .adhkar
            || AdhkarPeriod.isAdhkarHabit(name: habit.name)
    }

    var body: some View {
        Group {
            if isAdhkarHabit && !done {
                CompletionButton(isDone: done, tint: habit.color) {
                    showsAdhkarSheet = true
                }
            } else if let config = countedConfig {
                let target = max(config.targetCount, 1)
                let count = dayEntries.first?.count ?? 0
                let smartProfile = HabitSmartPersistence.profile(for: habit.id)

                HStack(spacing: 6) {
                    if smartProfile.useOptionalFocusTimer, count < target, let onStartTimer {
                        Button(action: onStartTimer) {
                            Image(systemName: "timer")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(habit.color)
                                .frame(width: 30, height: 30)
                                .appControlSurface(shape: Circle(), tint: habit.color, interactive: true, preferSystemGlass: false)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("بدء مؤقت التركيز")
                    }

                    if count < target {
                        Button {
                            tapCounted(count: count, target: target)
                        } label: {
                            Text("+1")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(habit.color)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .appControlSurface(shape: Capsule(), tint: habit.color, interactive: true, preferSystemGlass: false)
                        }
                        .buttonStyle(.plain)
                    }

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
                }
            } else if activeConfig?.kind == .duration, !done, let onStartTimer {
                HStack(spacing: 6) {
                    Button(action: onStartTimer) {
                        Image(systemName: "timer")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(habit.color)
                            .frame(width: 30, height: 30)
                            .appControlSurface(shape: Circle(), tint: habit.color, interactive: true, preferSystemGlass: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("بدء مؤقت التركيز")

                    CompletionButton(isDone: done, tint: habit.color) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                            _ = ActivityProgressEngine.toggleHabit(habit, on: day, source: "checkControl", in: context)
                        }
                        finish()
                    }
                }
            } else {
                CompletionButton(isDone: done, tint: habit.color) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
                        _ = ActivityProgressEngine.toggleHabit(habit, on: day, source: "checkControl", in: context)
                    }
                    finish()
                }
            }
        }
        .sheet(isPresented: $showsAdhkarSheet) {
            let configured = HabitSmartPersistence.profile(for: habit.id).adhkarPeriod
            AdhkarView(
                initialPeriod: configured ?? AdhkarPeriod.matchingHabitName(habit.name),
                linkedHabit: habit,
                linkedDay: day
            )
            .appSheetPresentation()
        }
    }

    private func tapCounted(count: Int, target: Int) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.75)) {
            if count >= target {
                _ = ActivityProgressEngine.setCountedHabitProgress(0, for: habit, on: day, source: "checkControlReset", in: context)
            } else {
                _ = ActivityProgressEngine.incrementCountedHabit(by: 1, for: habit, on: day, source: "checkControlTap", in: context)
            }
        }
        finish()
    }

    private func change(by delta: Int) {
        _ = ActivityProgressEngine.incrementCountedHabit(by: delta, for: habit, on: day, source: "checkControlDelta", in: context)
        finish()
    }

    private func reset() {
        _ = ActivityProgressEngine.setCountedHabitProgress(0, for: habit, on: day, source: "checkControlReset", in: context)
        finish()
    }

    private func finish() {
        try? context.save()
        WidgetSync.refresh(in: context)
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
        } else if let config = configs.first(where: { $0.kind == .duration }) {
            Text("المدة المستهدفة: \(max(config.targetCount, 1)) دقيقة")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(habit.color)
                .lineLimit(1)
        }
    }
}

private struct CountRingButton: View {
    let count: Int
    let target: Int
    let tint: Color
    let action: () -> Void

    @Environment(AppTheme.self) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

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
    @Environment(AppTheme.self) private var theme
    @State private var text = ""
    @State private var loaded = false
    @State private var lastSavedText = ""
    @State private var autosaveTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        TextField("ملاحظة اليوم (اختيارية)", text: $text, axis: .vertical)
            .font(.caption)
            .lineLimit(1...3)
            .padding(.horizontal, theme.visualTheme == .classic ? 0 : 12)
            .padding(.vertical, theme.visualTheme == .classic ? 0 : 8)
            .modifier(OptionalFieldSurface(active: theme.visualTheme != .classic))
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

private struct OptionalFieldSurface: ViewModifier {
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content.appFieldSurface()
        } else {
            content
        }
    }
}
