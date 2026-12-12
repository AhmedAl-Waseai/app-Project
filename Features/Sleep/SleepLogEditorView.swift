import SwiftUI
import SwiftData

/// ورقة تسجيل أو تعديل سجل نوم بسرعة وسهولة مع التحقق من المنطقية ومنع التداخل.
struct SleepLogEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query private var schedules: [SleepSchedule]

    let editingLog: SleepLog?

    @State private var bedtime: Date
    @State private var wakeTime: Date
    @State private var qualityRating: Int?
    @State private var notes: String
    @State private var interruptions: [SleepInterruption]
    @State private var errorMessage: String?
    @State private var isSaving = false

    @State private var showsAddInterruption = false
    @State private var newInterruptionStart: Date = .now
    @State private var newInterruptionEnd: Date = .now

    private var isEnglish: Bool { AppLanguage.current() == .english }

    init(editingLog: SleepLog? = nil) {
        self.editingLog = editingLog
        if let log = editingLog {
            _bedtime = State(initialValue: log.bedtime)
            _wakeTime = State(initialValue: log.wakeTime)
            _qualityRating = State(initialValue: log.qualityRating)
            _notes = State(initialValue: log.notes)
            _interruptions = State(initialValue: log.interruptions)
        } else {
            let cal = Calendar.gregorian()
            let now = Date.now
            let today = DayKey(date: now, timeZone: cal.timeZone)
            let yesterday = today.adding(days: -1)
            let defaultBed = SleepCalculationService.wallClockDate(on: yesterday, minutes: 23 * 60, calendar: cal)
            let defaultWake = SleepCalculationService.wallClockDate(on: today, minutes: 7 * 60, calendar: cal)
            _bedtime = State(initialValue: defaultBed)
            _wakeTime = State(initialValue: min(defaultWake, now))
            _qualityRating = State(initialValue: nil)
            _notes = State(initialValue: "")
            _interruptions = State(initialValue: [])
        }
    }

    private var previewDurationMinutes: Int? {
        try? SleepCalculationService.validateAndComputeDuration(
            bedtime: bedtime,
            wakeTime: wakeTime,
            interruptions: interruptions,
            existingLogs: [],
            editingLogID: editingLog?.id
        )
    }

    private var targetDurationMinutes: Int {
        let wakeDay = SleepCalculationService.logicalWakeDayKey(wakeTime: wakeTime)
        return SleepCalculationService.effectiveSchedule(
            forWeekday: wakeDay.weekday,
            from: schedules.map(\.snapshot)
        ).targetDurationMinutes
    }

    var body: some View {
        NavigationStack {
            Form {
                durationPreviewSection
                if editingLog == nil {
                    sleepQuickPresetsSection
                }
                timeWindowSection
                qualitySection
                interruptionsSection
                notesSection

                if let log = editingLog {
                    sourceSection(log)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .tint(theme.colorIdentity.accent)
            .keyboardSaveBar(
                title: isEnglish ? "Save" : "حفظ",
                tint: AppColors.sleepIndigo,
                canSave: wakeTime > bedtime,
                isSaving: isSaving,
                action: save
            )
            .appIslandSheetHeader(
                editingLog == nil
                    ? (isEnglish ? "Log Sleep" : "تسجيل النوم")
                    : (isEnglish ? "Edit Sleep" : "تعديل سجل النوم"),
                canSave: wakeTime > bedtime,
                onCancel: { dismiss() },
                onSave: save
            )
            .toolbar {
                #if os(macOS)
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Cancel" : "إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Save" : "حفظ", action: save)
                        .disabled(wakeTime <= bedtime || isSaving)
                }
                #endif
            }
            .alert(
                isEnglish ? "Cannot Save Sleep Log" : "تعذّر حفظ سجل النوم",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button(isEnglish ? "OK" : "حسناً", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .sheet(isPresented: $showsAddInterruption) {
                interruptionSheet
                    .appSheetPresentation()
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 540)
        #endif
    }

    private var totalInBedMinutes: Int {
        max(0, Int(wakeTime.timeIntervalSince(bedtime) / 60))
    }

    private var totalAwakeMinutes: Int {
        interruptions.reduce(0) { $0 + $1.durationMinutes }
    }

    private var durationPreviewSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isEnglish ? "Net Sleep Duration" : "صافي مدة النوم")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)

                        if let mins = previewDurationMinutes {
                            Text(SleepCalculationService.formattedDuration(mins, isEnglish: isEnglish))
                                .font(.system(.title, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(theme.colorIdentity.accent)
                        } else {
                            Text(isEnglish ? "Invalid range" : "نطاق غير صالح")
                                .font(.headline)
                                .foregroundStyle(AppColors.crimson)
                        }
                    }

                    Spacer()

                    if let mins = previewDurationMinutes {
                        let delta = mins - targetDurationMinutes
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(isEnglish ? "vs Target" : "مقارنة بالهدف")
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                            Text(SleepCalculationService.formattedDelta(delta, isEnglish: isEnglish))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(delta >= 0 ? AppColors.emerald : AppColors.luminousAmber)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background((delta >= 0 ? AppColors.emerald : AppColors.luminousAmber).opacity(0.14), in: Capsule())
                        }
                    }
                }

                if !interruptions.isEmpty, let net = previewDurationMinutes {
                    Divider().opacity(0.4)
                    HStack(spacing: 8) {
                        Label(
                            isEnglish ? "In bed: \(SleepCalculationService.formattedDuration(totalInBedMinutes, isEnglish: true))" : "في السرير: \(SleepCalculationService.formattedDuration(totalInBedMinutes, isEnglish: false))",
                            systemImage: "bed.double.fill"
                        )
                        .foregroundStyle(AppColors.secondaryText)

                        Text("·").foregroundStyle(AppColors.secondaryText)

                        Label(
                            isEnglish ? "Awake: -\(SleepCalculationService.formattedDuration(totalAwakeMinutes, isEnglish: true))" : "استيقاظ: -\(SleepCalculationService.formattedDuration(totalAwakeMinutes, isEnglish: false))",
                            systemImage: "eye.fill"
                        )
                        .foregroundStyle(AppColors.luminousAmber)

                        Spacer()

                        Text(SleepCalculationService.formattedDuration(net, isEnglish: isEnglish))
                            .fontWeight(.bold)
                            .foregroundStyle(AppColors.emerald)
                    }
                    .font(.caption2.monospacedDigit())
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var sleepQuickPresetsSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        applyUsualSchedule()
                    } label: {
                        Label(isEnglish ? "Slept as usual" : "نمت كالمعتاد", systemImage: "moon.stars.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppColors.sleepLavender)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(AppColors.sleepIndigo.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    ForEach([6, 7, 8], id: \.self) { hrs in
                        Button {
                            withAnimation(.snappy) {
                                wakeTime = .now
                                bedtime = Calendar.gregorian().date(byAdding: .hour, value: -hrs, to: wakeTime) ?? wakeTime
                            }
                        } label: {
                            Text(isEnglish ? "\(hrs)h until now" : "\(hrs) ساعات حتى الآن")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func applyUsualSchedule() {
        let cal = Calendar.gregorian()
        let today = DayKey.today(calendar: cal)
        let yesterday = today.adding(days: -1)
        let target = SleepCalculationService.effectiveSchedule(
            forWeekday: today.weekday,
            from: schedules.map(\.snapshot)
        )
        withAnimation(.snappy) {
            bedtime = SleepCalculationService.wallClockDate(on: yesterday, minutes: target.targetBedtimeMinutes, calendar: cal)
            wakeTime = SleepCalculationService.wallClockDate(on: today, minutes: target.targetWakeTimeMinutes, calendar: cal)
        }
    }

    private var timeWindowSection: some View {
        Section {
            DatePicker(
                isEnglish ? "Bedtime" : "وقت النوم",
                selection: $bedtime,
                displayedComponents: [.date, .hourAndMinute]
            )
            DatePicker(
                isEnglish ? "Wake-up Time" : "وقت الاستيقاظ",
                selection: $wakeTime,
                displayedComponents: [.date, .hourAndMinute]
            )
        } header: {
            Text(isEnglish ? "Sleep Window" : "فترة النوم")
        } footer: {
            Text(isEnglish
                ? "Crossing midnight and daylight saving changes are handled automatically."
                : "تُحسب المدة بدقة عند تجاوز منتصف الليل أو تغيّر التوقيت الصيفي تلقائياً.")
        }
    }

    private var qualitySection: some View {
        Section {
            HStack(spacing: 10) {
                ForEach(1...5, id: \.self) { star in
                    let active = (qualityRating ?? 0) >= star
                    Button {
                        withAnimation(.snappy) {
                            qualityRating = (qualityRating == star) ? nil : star
                        }
                    } label: {
                        Image(systemName: active ? "star.fill" : "star")
                            .font(.title3)
                            .foregroundStyle(active ? AppColors.sleepIndigo : AppColors.secondaryText.opacity(0.45))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(star)")
                }
            }
        } header: {
            Text(isEnglish ? "Sleep Quality (Optional)" : "جودة النوم (اختياري)")
        }
    }

    private var interruptionsSection: some View {
        Section {
            if interruptions.isEmpty {
                Text(isEnglish ? "No awakenings recorded" : "لا توجد فترات استيقاظ ليلي")
                    .font(.subheadline)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(interruptions) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(item.startTime.formatted(.dateTime.hour().minute())) – \(item.endTime.formatted(.dateTime.hour().minute()))")
                                .font(.subheadline.monospacedDigit())
                            if !item.note.isEmpty {
                                Text(item.note)
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                        Spacer()
                        Text(SleepCalculationService.formattedDuration(item.durationMinutes, isEnglish: isEnglish))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                        Button(role: .destructive) {
                            interruptions.removeAll { $0.id == item.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            Button {
                let midpoint = bedtime.addingTimeInterval(max(600, wakeTime.timeIntervalSince(bedtime) / 2))
                newInterruptionStart = midpoint
                newInterruptionEnd = min(wakeTime, midpoint.addingTimeInterval(15 * 60))
                showsAddInterruption = true
            } label: {
                Label(
                    isEnglish ? "Add Night Awakening" : "إضافة استيقاظ أثناء الليل",
                    systemImage: "plus.circle"
                )
            }
            .disabled(wakeTime <= bedtime)
        } header: {
            Text(isEnglish ? "Night Awakenings (Optional)" : "الاستيقاظ أثناء الليل (اختياري)")
        }
    }

    private var notesSection: some View {
        Section {
            TextField(
                isEnglish ? "Notes (optional)…" : "ملاحظات (اختياري)…",
                text: $notes,
                axis: .vertical
            )
            .lineLimit(2...5)
        } header: {
            Text(isEnglish ? "Notes" : "ملاحظات")
        }
    }

    private func sourceSection(_ log: SleepLog) -> some View {
        Section {
            LabeledContent(isEnglish ? "Source" : "المصدر", value: log.source.title)
            if !log.externalSourceName.isEmpty {
                LabeledContent(isEnglish ? "Device / App" : "الجهاز / التطبيق", value: log.externalSourceName)
            }
        }
    }

    private var interruptionSheet: some View {
        NavigationStack {
            Form {
                DatePicker(
                    isEnglish ? "Awake From" : "بداية الاستيقاظ",
                    selection: $newInterruptionStart,
                    in: bedtime...wakeTime,
                    displayedComponents: [.date, .hourAndMinute]
                )
                DatePicker(
                    isEnglish ? "Back to Sleep" : "العودة للنوم",
                    selection: $newInterruptionEnd,
                    in: bedtime...wakeTime,
                    displayedComponents: [.date, .hourAndMinute]
                )
            }
            .formStyle(.grouped)
            .navigationTitle(isEnglish ? "Night Awakening" : "استيقاظ ليلي")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Cancel" : "إلغاء") { showsAddInterruption = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEnglish ? "Add" : "إضافة") {
                        if newInterruptionEnd > newInterruptionStart {
                            interruptions.append(
                                SleepInterruption(startTime: newInterruptionStart, endTime: newInterruptionEnd)
                            )
                        }
                        showsAddInterruption = false
                    }
                    .disabled(newInterruptionEnd <= newInterruptionStart)
                }
            }
        }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        do {
            if let log = editingLog {
                _ = try ActivityProgressEngine.updateSleepLog(
                    log,
                    bedtime: bedtime,
                    wakeTime: wakeTime,
                    qualityRating: qualityRating,
                    notes: notes,
                    interruptions: interruptions,
                    in: context
                )
            } else {
                _ = try ActivityProgressEngine.recordSleepLog(
                    bedtime: bedtime,
                    wakeTime: wakeTime,
                    qualityRating: qualityRating,
                    notes: notes,
                    source: .manual,
                    interruptions: interruptions,
                    in: context
                )
            }
            dismiss()
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }
}
