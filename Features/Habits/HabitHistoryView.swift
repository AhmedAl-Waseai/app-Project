import SwiftUI
import SwiftData

/// سجل العادة: يعرض حالة كل يوم بدقة (منجزة، متخطاة، راحة مخططة، فائتة) ويسمح بتصحيح السجلات السابقة.
struct HabitHistoryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let habit: Habit

    @State private var range = 30
    @State private var isArchived: Bool = false

    private var calendar: Calendar { .gregorian() }

    private var days: [DayKey] {
        let today = DayKey.today(calendar: calendar)
        return (0..<range).map { today.adding(days: -$0) }
    }

    private var habitKind: HabitKind {
        HabitProgressService.kind(for: habit.id, in: context)
    }

    private var countedConfig: HabitConfig? {
        let cfg = HabitProgressService.config(for: habit.id, in: context)
        return (cfg?.isCounted == true) ? cfg : nil
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: AppSpacing.md) {
                        ZStack {
                            Circle()
                                .fill(habit.color.opacity(0.15))
                            Image(systemName: habit.icon)
                                .font(.title3)
                                .foregroundStyle(habit.color)
                        }
                        .frame(width: 46, height: 46)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(habit.name)
                                    .font(AppTypography.rowTitle)
                                if habitKind != .done {
                                    Text(habitKind.title)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(habit.color)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(habit.color.opacity(0.12), in: Capsule())
                                }
                            }
                            Text(habit.scheduleDescription)
                                .font(.subheadline)
                                .foregroundStyle(AppColors.secondaryText)
                            if let weekly = HabitProgressService.weeklyProgress(for: habit, endingOn: todayKey) {
                                Text("الهدف الأسبوعي: \(weekly.done) من \(weekly.target)")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(weekly.done >= weekly.target ? AppColors.emerald : habit.color)
                            }
                        }

                        Spacer(minLength: 0)

                        if habit.currentStreak() > 0 {
                            Label(ArabicCount.streakDays(habit.currentStreak()), systemImage: "flame.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppPalette.orange.color)
                        }
                    }
                    .padding(.vertical, AppSpacing.xs)

                    Picker("المدة", selection: $range) {
                        Text("7 أيام").tag(7)
                        Text("30 يوماً").tag(30)
                        Text("90 يوماً").tag(90)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    summaryView
                        .padding(.vertical, AppSpacing.xs)
                } header: {
                    Text("ملخص المدة")
                        .textCase(nil)
                }

                Section {
                    ForEach(days, id: \.self) { day in
                        historyRow(day)
                    }
                } header: {
                    Text("الأيام السابقة")
                        .textCase(nil)
                } footer: {
                    Text("اضغط على الدائرة أو عدّل القيمة لتصحيح أي يوم سابق. يتم حفظ التاريخ وتمييز أيام الراحة والتخطي.")
                }
            }
            .navigationTitle("سجل العادة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        isArchived.toggle()
                        HabitManagementPersistence.setArchived(isArchived, for: habit.id)
                    } label: {
                        Label(isArchived ? "إلغاء الأرشفة" : "أرشفة", systemImage: isArchived ? "tray.and.arrow.up" : "archivebox")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
            .onAppear {
                isArchived = HabitManagementPersistence.isArchived(habit.id)
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 560)
        #endif
    }

    private var todayKey: DayKey {
        DayKey.today(calendar: calendar)
    }

    private var summary: HabitCompletionSummary {
        habit.completionSummary(lastDays: range, endingOn: todayKey)
    }

    private var rangeTitle: String {
        switch range {
        case 7: "آخر 7 أيام"
        case 30: "آخر 30 يوماً"
        default: "آخر 90 يوماً"
        }
    }

    @ViewBuilder
    private var summaryView: some View {
        let summary = self.summary

        if summary.total == 0 {
            Text("لا توجد أيام مجدولة في \(rangeTitle).")
                .font(.subheadline)
                .foregroundStyle(AppColors.secondaryText)
        } else {
            let percent = Int((summary.fraction * 100).rounded())

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack {
                    Text("نسبة الإنجاز في \(rangeTitle)")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)

                    Spacer(minLength: AppSpacing.sm)

                    Text("\(percent)٪")
                        .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                }

                ProgressBar(fraction: summary.fraction, tint: habit.color)

                HStack(spacing: AppSpacing.lg) {
                    summaryStat(title: "منجز", value: summary.done, tint: habit.color)
                    summaryStat(
                        title: "فائت",
                        value: summary.missed,
                        tint: summary.missed > 0 ? AppColors.warning : AppColors.secondaryText
                    )
                    summaryStat(title: "مجدول", value: summary.total, tint: AppColors.secondaryText)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(rangeTitle). نسبة الإنجاز \(percent) بالمئة. المجدول \(summary.total)، المنجز \(summary.done)، الفائت \(summary.missed)."
            )
        }
    }

    private func summaryStat(title: String, value: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("\(value)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func historyRow(_ day: DayKey) -> some View {
        let status = HabitProgressService.dayStatus(for: habit, on: day, today: todayKey)
        let scheduled = habit.isScheduled(on: day)
        let existed = habit.existed(on: day)
        let done = habit.isCompleted(on: day)
        let date = day.date(in: calendar.timeZone)
        let count = HabitProgressService.count(for: habit.id, on: day, in: context)

        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .font(.body)
                        statusPill(status)
                    }
                    Text(date, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }

                Spacer(minLength: 0)

                if scheduled && existed {
                    CompletionButton(isDone: done, tint: habit.color) {
                        withAnimation(.snappy) {
                            HabitProgressService.correctEntry(
                                for: habit,
                                on: day,
                                completed: !done,
                                in: context
                            )
                        }
                        try? context.save()
                        Task { await HabitReminder.refresh(habit: habit) }
                    }
                } else {
                    Text(status.title)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            if existed, let config = countedConfig, scheduled {
                let step = config.isDuration ? 5 : 1
                let unitText = config.unit.isEmpty ? "" : " \(config.unit)"
                HStack(spacing: AppSpacing.sm) {
                    Text("التصحيح: \(count) / \(config.targetCount)\(unitText)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                    Spacer()
                    Stepper("", value: Binding(
                        get: { HabitProgressService.count(for: habit.id, on: day, in: context) },
                        set: { newValue in
                            HabitProgressService.correctEntry(for: habit, on: day, count: newValue, in: context)
                            try? context.save()
                        }
                    ), in: 0...1000, step: step)
                    .labelsHidden()
                }
            }

            if existed {
                HabitDayNoteField(habitID: habit.id, day: day)
            }
        }
        .sensoryFeedback(.selection, trigger: done)
    }

    @ViewBuilder
    private func statusPill(_ status: HabitProgressService.DayStatus) -> some View {
        let tint: Color = switch status {
        case .completed: AppColors.emerald
        case .skipped: AppColors.luminousAmber
        case .plannedRest: AppColors.brightTeal
        case .missed: AppColors.danger
        case .archived, .notScheduled, .beforeCreation, .pending: AppColors.secondaryText
        }

        if status != .beforeCreation && status != .notScheduled {
            Text(status.title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(tint.opacity(0.12), in: Capsule())
        }
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    let habit = Habit(name: "قراءة", icon: "book.fill", colorName: "blue",
                      createdAt: Calendar.current.date(byAdding: .month, value: -2, to: .now) ?? .now)
    container.mainContext.insert(habit)
    return HabitHistoryView(habit: habit)
        .modelContainer(container)
}
