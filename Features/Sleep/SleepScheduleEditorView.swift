import SwiftUI
import SwiftData

/// محرر جدول النوم المستهدف مع دعم الجداول المختلفة لأيام الأسبوع وتذكيرات ما قبل النوم.
struct SleepScheduleEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query private var schedules: [SleepSchedule]

    @State private var selectedWeekday: Int? = nil // nil = الافتراضي، 1...7 = يوم محدد
    @State private var bedtimeDate: Date = .now
    @State private var wakeTimeDate: Date = .now
    @State private var reminderEnabled = true
    @State private var reminderLeadMinutes = 30
    @State private var isCustomDayEnabled = true

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var computedDurationMinutes: Int {
        let bed = SleepCalculationService.minutesFromMidnight(bedtimeDate)
        let wake = SleepCalculationService.minutesFromMidnight(wakeTimeDate)
        return SleepSchedule.durationBetween(bedtimeMinutes: bed, wakeMinutes: wake)
    }

    var body: some View {
        NavigationStack {
            Form {
                dayScopeSection
                timesSection
                reminderSection
                weeklyOverviewSection
            }
            .formStyle(.grouped)
            .appIslandSheetHeader(
                isEnglish ? "Sleep Schedule" : "جدول النوم المستهدف",
                canSave: true,
                onCancel: { dismiss() },
                onSave: saveCurrentScope
            )
            .toolbar {
                #if os(macOS)
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Close" : "إغلاق") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Save" : "حفظ", action: saveCurrentScope)
                }
                #endif
            }
            .onAppear {
                _ = SleepStoreService.ensureDefaultSchedule(in: context)
                loadScope(selectedWeekday)
            }
            .onChange(of: selectedWeekday) { _, newValue in
                loadScope(newValue)
            }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 560)
        #endif
    }

    private var dayScopeSection: some View {
        Section {
            Picker(isEnglish ? "Schedule Scope" : "نطاق الجدول", selection: $selectedWeekday) {
                Text(isEnglish ? "Default (All Days)" : "الافتراضي (كل الأيام)")
                    .tag(Int?.none)
                ForEach(Weekday.ordered(), id: \.self) { day in
                    Text(Weekday.fullName(day))
                        .tag(Optional(day))
                }
            }

            if selectedWeekday != nil {
                Toggle(
                    isEnglish ? "Use custom schedule for this day" : "تخصيص جدول مستقل لهذا اليوم",
                    isOn: $isCustomDayEnabled
                )
            }
        } header: {
            Text(isEnglish ? "Day Selection" : "اختيار اليوم")
        } footer: {
            Text(isEnglish
                ? "Customizing specific days lets you set different sleep targets for weekends or busy days."
                : "يمكنك تحديد مواعيد نوم مختلفة لأيام نهاية الأسبوع أو أيام معينة.")
        }
    }

    private var timesSection: some View {
        Section {
            DatePicker(
                isEnglish ? "Target Bedtime" : "وقت النوم المستهدف",
                selection: $bedtimeDate,
                displayedComponents: .hourAndMinute
            )
            DatePicker(
                isEnglish ? "Target Wake-up" : "وقت الاستيقاظ المستهدف",
                selection: $wakeTimeDate,
                displayedComponents: .hourAndMinute
            )
            LabeledContent(
                isEnglish ? "Target Duration" : "المدة المستهدفة",
                value: SleepCalculationService.formattedDuration(computedDurationMinutes, isEnglish: isEnglish)
            )
        } header: {
            Text(isEnglish ? "Targets" : "المواعيد المستهدفة")
        }
        .disabled(selectedWeekday != nil && !isCustomDayEnabled)
    }

    private var reminderSection: some View {
        Section {
            Toggle(
                isEnglish ? "Bedtime Reminder" : "تذكير وقت النوم",
                isOn: $reminderEnabled
            )
            if reminderEnabled {
                Picker(
                    isEnglish ? "Remind me before bedtime" : "التنبيه قبل موعد النوم",
                    selection: $reminderLeadMinutes
                ) {
                    Text(isEnglish ? "15 minutes" : "15 دقيقة").tag(15)
                    Text(isEnglish ? "30 minutes" : "30 دقيقة").tag(30)
                    Text(isEnglish ? "45 minutes" : "45 دقيقة").tag(45)
                    Text(isEnglish ? "60 minutes" : "60 دقيقة").tag(60)
                }
            }
        } header: {
            Text(isEnglish ? "Reminders" : "التذكيرات")
        }
        .disabled(selectedWeekday != nil && !isCustomDayEnabled)
    }

    private var weeklyOverviewSection: some View {
        Section {
            let snapshots = schedules.map(\.snapshot)
            ForEach(Weekday.ordered(), id: \.self) { day in
                let effective = SleepCalculationService.effectiveSchedule(forWeekday: day, from: snapshots)
                let isCustom = schedules.contains { $0.weekday == day && $0.isEnabled }
                HStack {
                    Text(Weekday.fullName(day))
                        .font(.subheadline)
                    if isCustom {
                        Text(isEnglish ? "Custom" : "مخصص")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.sleepIndigo)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppColors.sleepIndigo.opacity(0.12), in: Capsule())
                    }
                    Spacer()
                    Text("\(SleepCalculationService.formattedClock(minutes: effective.targetBedtimeMinutes)) → \(SleepCalculationService.formattedClock(minutes: effective.targetWakeTimeMinutes))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
        } header: {
            Text(isEnglish ? "Weekly Sleep Schedule" : "الجدول الأسبوعي")
        }
    }

    private func loadScope(_ weekday: Int?) {
        let snapshots = schedules.map(\.snapshot)
        if let weekday {
            if let custom = schedules.first(where: { $0.weekday == weekday }) {
                isCustomDayEnabled = custom.isEnabled
                bedtimeDate = HabitReminder.date(fromMinutes: custom.targetBedtimeMinutes)
                wakeTimeDate = HabitReminder.date(fromMinutes: custom.targetWakeTimeMinutes)
                reminderEnabled = custom.bedtimeReminderEnabled
                reminderLeadMinutes = custom.bedtimeReminderLeadMinutes
            } else {
                let fallback = SleepCalculationService.effectiveSchedule(forWeekday: weekday, from: snapshots)
                isCustomDayEnabled = false
                bedtimeDate = HabitReminder.date(fromMinutes: fallback.targetBedtimeMinutes)
                wakeTimeDate = HabitReminder.date(fromMinutes: fallback.targetWakeTimeMinutes)
                reminderEnabled = fallback.bedtimeReminderEnabled
                reminderLeadMinutes = fallback.bedtimeReminderLeadMinutes
            }
        } else {
            let def = schedules.first(where: { $0.weekday == nil })?.snapshot ?? .defaultTarget
            isCustomDayEnabled = true
            bedtimeDate = HabitReminder.date(fromMinutes: def.targetBedtimeMinutes)
            wakeTimeDate = HabitReminder.date(fromMinutes: def.targetWakeTimeMinutes)
            reminderEnabled = def.bedtimeReminderEnabled
            reminderLeadMinutes = def.bedtimeReminderLeadMinutes
        }
    }

    private func saveCurrentScope() {
        let bed = SleepCalculationService.minutesFromMidnight(bedtimeDate)
        let wake = SleepCalculationService.minutesFromMidnight(wakeTimeDate)
        _ = try? SleepStoreService.upsertSchedule(
            weekday: selectedWeekday,
            bedtimeMinutes: bed,
            wakeTimeMinutes: wake,
            reminderEnabled: reminderEnabled,
            reminderLeadMinutes: reminderLeadMinutes,
            isEnabled: selectedWeekday == nil ? true : isCustomDayEnabled,
            in: context
        )
        let snapshots = ((try? context.fetch(FetchDescriptor<SleepSchedule>())) ?? []).map(\.snapshot)
        Task {
            await SleepReminderService.refresh(schedules: snapshots)
        }
        dismiss()
    }
}
