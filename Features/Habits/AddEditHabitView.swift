import SwiftUI
import SwiftData

struct AddEditHabitView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private let habit: Habit?

    @State private var name: String
    @State private var groupID: UUID?
    @State private var identity: String
    @State private var cue: String
    @State private var minimumVersion: String
    @State private var icon: String
    @State private var colorName: String
    @State private var weekdays: Set<Int>
    @State private var reminderEnabled: Bool
    @State private var reminderTime: Date
    @State private var extraReminders: [Int] = []
    @State private var newExtraReminderTime: Date = HabitReminder.date(fromMinutes: 18 * 60)
    @State private var showsNotificationAlert = false
    @State private var iconManuallyChosen: Bool
    @State private var colorManuallyChosen: Bool
    @State private var showsAllIcons = false
    @State private var habitKind: HabitKind = .done
    @State private var targetCount = 8
    @State private var unit = ""
    @State private var flexibleWeeklyEnabled = false
    @State private var weeklyTarget = 3
    @State private var isArchived = false
    @State private var isPriorityToday: Bool
    @State private var didLoadConfig = false
    @State private var editsTitle = false
    @State private var isSaving = false
    @State private var suggestedIcons: [HabitIconOption]
    @State private var iconSuggestionTask: Task<Void, Never>?
    @FocusState private var nameFocused: Bool
    @AppStorage(DailyPriorityStore.storageKey) private var priorityData: Data = Data()
    private let titleIsPrefilled: Bool

    init(habit: Habit? = nil, initialTitle: String = "", defaultsToPriority: Bool = false) {
        self.habit = habit
        _isPriorityToday = State(initialValue: defaultsToPriority)
        let suggested = habit == nil ? HabitIcons.bestMatch(for: initialTitle) : nil
        self.titleIsPrefilled = habit == nil
            && !initialTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        _name = State(initialValue: habit?.name ?? initialTitle)
        _groupID = State(initialValue: habit?.groupID)
        _identity = State(initialValue: habit?.identity ?? "")
        _cue = State(initialValue: habit?.cue ?? "")
        _minimumVersion = State(initialValue: habit?.minimumVersion ?? "")
        _icon = State(initialValue: habit?.icon ?? suggested?.symbol ?? HabitIcons.all[0])
        _colorName = State(initialValue: habit?.colorName ?? suggested?.colorName ?? HabitColor.blue.rawValue)
        _weekdays = State(initialValue: Set(habit?.targetWeekdays ?? Array(1...7)))
        _reminderEnabled = State(initialValue: habit?.reminderMinutes != nil)
        _reminderTime = State(
            initialValue: HabitReminder.date(fromMinutes: habit?.reminderMinutes ?? 8 * 60)
        )
        _iconManuallyChosen = State(initialValue: habit != nil)
        _colorManuallyChosen = State(initialValue: habit != nil)
        _suggestedIcons = State(initialValue: HabitIcons.suggestions(for: habit?.name ?? initialTitle, limit: 6))
    }

    private var selectedColor: Color {
        HabitColor(rawValue: colorName)?.color ?? AppColors.accent
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !weekdays.isEmpty
    }

    private var previewName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "عادة جديدة" : trimmed
    }

    private var scheduleSummary: String {
        if weekdays.isEmpty { return "اختر يوماً واحداً على الأقل" }
        if weekdays.count >= 7 { return "كل يوم" }
        return Weekday.ordered()
            .filter { weekdays.contains($0) }
            .map { Weekday.shortName($0) }
            .joined(separator: "، ")
    }

    var body: some View {
        NavigationStack {
            Form {
                if habit == nil {
                    templatesSection
                }

                previewSection

                Section {
                    if titleIsPrefilled && !editsTitle {
                        Button {
                            editsTitle = true
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(120))
                                nameFocused = true
                            }
                        } label: {
                            HStack(spacing: AppSpacing.sm) {
                                Text(name)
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
                        TextField("مثال: قراءة 20 دقيقة", text: $name)
                            .focused($nameFocused)
                            .submitLabel(.done)
                    }
                } header: {
                    Text("الاسم")
                } footer: {
                    Text("اكتب الاسم وسنقترح الأيقونة واللون المناسبين تلقائياً.")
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
                    .accessibilityHint("تظهر العادة في بطاقة أولويات اليوم أعلى لوحة التحكم")
                } footer: {
                    Text("أولويات اليوم بطاقة مستقلة تجمع أهم المهام والعادات، وتظهر قبل كل شيء.")
                }

                Section {
                    GroupPicker(selection: $groupID)
                } footer: {
                    Text("المجموعة تساعدك على ترتيب عاداتك في القوائم والتقارير.")
                }

                kindSection
                atomicSection
                iconSection
                colorSection
                scheduleSection
                reminderSection
            }
            .formStyle(.grouped)
            .appIslandSheetHeader(habit == nil ? "عادة جديدة" : "تعديل العادة", canSave: canSave, onCancel: { dismiss() }, onSave: save)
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
            .onChange(of: name) { _, newValue in
                iconSuggestionTask?.cancel()
                iconSuggestionTask = Task {
                    do {
                        try await Task.sleep(for: .milliseconds(160))
                    } catch {
                        return
                    }
                    guard !Task.isCancelled, name == newValue else { return }
                    suggestedIcons = HabitIcons.suggestions(for: newValue, limit: 6)
                    guard !iconManuallyChosen else { return }
                    guard let match = HabitIcons.bestMatch(for: newValue) else { return }
                    if icon != match.symbol {
                        icon = match.symbol
                    }
                    if !colorManuallyChosen && colorName != match.colorName {
                        colorName = match.colorName
                    }
                }
            }
            .onDisappear {
                iconSuggestionTask?.cancel()
            }
            .onAppear(perform: loadConfigIfNeeded)
        }
        .alert("التنبيهات غير مفعّلة", isPresented: $showsNotificationAlert) {
            Button("حسناً", role: .cancel) {}
        } message: {
            Text("اسمح بالإشعارات من إعدادات النظام لتصلك تذكيرات العادات.")
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 680)
        #endif
    }

    // MARK: - Preview

    private var previewSection: some View {
        Section {
            HStack(spacing: AppSpacing.md) {
                ZStack {
                    Circle()
                        .fill(selectedColor.opacity(0.14))
                    Circle()
                        .strokeBorder(selectedColor.opacity(0.22), lineWidth: 1)
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(selectedColor)
                }
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 3) {
                    Text(previewName)
                        .font(AppTypography.rowTitle)
                        .lineLimit(1)
                    Text(HabitIcons.title(for: icon))
                        .font(.caption)
                        .foregroundStyle(selectedColor)
                    Text(scheduleSummary)
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)
            }
            .padding(.vertical, AppSpacing.xs)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Kind

    private var kindSection: some View {
        Section {
            Picker("النوع", selection: $habitKind) {
                ForEach(HabitKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: habitKind) { _, newKind in
                if newKind == .duration {
                    if targetCount < 5 || targetCount == 8 { targetCount = 20 }
                    if unit.trimmingCharacters(in: .whitespaces).isEmpty { unit = "دقيقة" }
                } else if newKind == .counted && unit == "دقيقة" {
                    unit = ""
                }
            }

            if habitKind == .counted || habitKind == .duration {
                Stepper(value: $targetCount, in: 1...1000, step: habitKind == .duration ? 5 : 1) {
                    HStack {
                        Text(habitKind == .duration ? "المدة اليومية (دقائق)" : "الهدف اليومي")
                        Spacer()
                        Text("\(targetCount)")
                            .monospacedDigit()
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }

                TextField(
                    habitKind == .duration ? "الوحدة (دقيقة)" : "الوحدة (كوب، صفحة، مرة…)",
                    text: $unit
                )
            }
        } header: {
            Text("نوع العادة")
        } footer: {
            switch habitKind {
            case .done:
                Text("عادة بسيطة: تسجّلها منجزة أو لا.")
            case .counted:
                Text("تُحسب العادة منجزة عندما يبلغ العدد هدفك اليومي. اضغط على الحلقة لزيادة واحد.")
            case .duration:
                Text("تتبع بالمدة الزمنية (بالدقائق). يمكن إكمالها عبر مؤقت التركيز أو التسجيل المباشر.")
            case .negative:
                Text("عادة سلبية للتجنب (مثل ترك السكر أو التدخين): سجّل إنجاز اليوم عندما تمرّ بيوم نظيف.")
            }
        }
    }

    private func loadConfigIfNeeded() {
        guard !didLoadConfig else { return }
        didLoadConfig = true

        if let habit {
            isPriorityToday = DailyPriorityStore.isPinned(habitID: habit.id, in: priorityData)
        }

        guard let habit else { return }

        if let config = HabitProgressService.config(for: habit.id, in: context) {
            habitKind = config.kind
            targetCount = max(config.targetCount, 1)
            unit = config.unit
        }
        if let weekly = HabitManagementPersistence.weeklyTarget(for: habit.id) {
            flexibleWeeklyEnabled = true
            weeklyTarget = weekly
        }
        isArchived = HabitManagementPersistence.isArchived(habit.id)
        extraReminders = HabitReminderPersistence.extraReminders(for: habit.id)
    }

    // MARK: - Atomic habits

    private var atomicSection: some View {
        Section {
            TextField("أنا شخص... (مثال: أنا شخص يقرأ كل يوم)", text: $identity)
            TextField("بعد ما... (مثال: بعد صلاة الفجر)", text: $cue)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(HabitTemplateData.prayerCues, id: \.title) { item in
                        let selected = cue == item.title
                        Button {
                            withAnimation(.snappy) {
                                cue = item.title
                                if let minutes = item.suggestedMinutes {
                                    reminderTime = HabitReminder.date(fromMinutes: minutes)
                                }
                            }
                        } label: {
                            Label(item.title, systemImage: item.icon)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(selected ? .white : AppColors.accent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(selected ? AppColors.accent : AppColors.accent.opacity(0.11), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }

            TextField("النسخة الصغيرة (مثال: اقرأ صفحة واحدة)", text: $minimumVersion)
        } header: {
            Text("العادة الذرية وربط الأوقات")
        } footer: {
            Text("الهوية: مين تبغى تصير. الإشارة: اربطها بصلاة أو روتين يومي. النسخة الصغيرة: أقل شيء تسويه في الأيام المزدحمة.")
        }
    }

    // MARK: - Icons

    private var iconSection: some View {
        Section {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.xs) {
                    Label("اقتراحات حسب الاسم", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))

                    Spacer(minLength: 0)

                    if !iconManuallyChosen && !name.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("تلقائي")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(selectedColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(selectedColor.opacity(0.12), in: Capsule())
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppSpacing.sm) {
                        ForEach(suggestedIcons) { option in
                            suggestionChip(option)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(.vertical, AppSpacing.xs)

            DisclosureGroup(isExpanded: $showsAllIcons) {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 64), spacing: AppSpacing.sm)],
                    spacing: AppSpacing.sm
                ) {
                    ForEach(HabitIcons.catalog) { option in
                        iconButton(option)
                    }
                }
                .padding(.vertical, AppSpacing.sm)
            } label: {
                HStack {
                    Label("كل الأيقونات", systemImage: "square.grid.2x2")
                    Spacer()
                    Text("\(HabitIcons.catalog.count)")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
        } header: {
            Text("الأيقونة")
        } footer: {
            Text("اختر من الاقتراحات أو افتح كل الأيقونات. تغيير الأيقونة يدوياً يوقف الاقتراح التلقائي.")
        }
    }

    private func suggestionChip(_ option: HabitIconOption) -> some View {
        let selected = icon == option.symbol

        return Button {
            choose(option, updateColor: true)
        } label: {
            Chip(
                title: option.title,
                systemImage: option.symbol,
                isSelected: selected,
                tint: selectedColor,
                font: .caption.weight(.semibold),
                horizontalPadding: 10,
                verticalPadding: 7,
                neutralOpacity: 0.1
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("أيقونة \(option.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func iconButton(_ option: HabitIconOption) -> some View {
        let selected = icon == option.symbol

        return Button {
            choose(option)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: option.symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(selected ? option.color : Color.primary)

                Text(option.title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(selected ? option.color : AppColors.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(
                selected ? option.color.opacity(0.14) : Color.secondary.opacity(0.07),
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(option.color.opacity(0.5), lineWidth: 1.5)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("أيقونة \(option.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choose(_ option: HabitIconOption, updateColor: Bool = false) {
        withAnimation(.snappy) {
            icon = option.symbol
            iconManuallyChosen = true

            if updateColor && !colorManuallyChosen {
                colorName = option.colorName
            }
        }
    }

    // MARK: - Colors

    private var colorSection: some View {
        Section("اللون") {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 44), spacing: AppSpacing.sm)],
                spacing: AppSpacing.sm
            ) {
                ForEach(HabitColor.allCases) { item in
                    colorButton(item)
                }
            }
            .padding(.vertical, AppSpacing.xs)
        }
    }

    private func colorButton(_ item: HabitColor) -> some View {
        let selected = colorName == item.rawValue

        return Button {
            colorManuallyChosen = true
            colorName = item.rawValue
        } label: {
            Circle()
                .fill(item.color)
                .frame(width: 32, height: 32)
                .overlay {
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Schedule

    private var scheduleSection: some View {
        Section {
            HStack(spacing: AppSpacing.sm) {
                presetButton("كل يوم", days: Set(1...7))
                presetButton("أيام العمل", days: Weekday.workdays)
                presetButton("عطلة", days: Weekday.weekend)
            }
            .padding(.vertical, AppSpacing.xs)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 68), spacing: AppSpacing.sm)],
                spacing: AppSpacing.sm
            ) {
                ForEach(Weekday.ordered(), id: \.self) { day in
                    dayButton(day)
                }
            }
            .padding(.vertical, AppSpacing.xs)

            Toggle("هدف أسبوعي مرن", isOn: $flexibleWeeklyEnabled)
            if flexibleWeeklyEnabled {
                Stepper(value: $weeklyTarget, in: 1...7) {
                    HStack {
                        Text("عدد المرات في الأسبوع")
                        Spacer()
                        Text("\(weeklyTarget) مرات")
                            .monospacedDigit()
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }

            if habit != nil {
                Toggle(isOn: $isArchived) {
                    Label("أرشفة العادة", systemImage: "archivebox")
                }
            }
        } header: {
            Text("أيام التكرار")
        } footer: {
            if weekdays.isEmpty {
                Text("اختر يوماً واحداً على الأقل.")
                    .foregroundStyle(AppColors.danger)
            } else if flexibleWeeklyEnabled {
                Text("الهدف المرن يتابع إنجازك الأسبوعي (\(weeklyTarget) مرات في الأسبوع) بغض النظر عن الأيام المحددة.")
            } else {
                Text("ستظهر العادة في هذه الأيام فقط، ولن تُحسب الأيام غير المجدولة في تقاريرك.")
            }
        }
    }

    // MARK: - Reminder

    private var reminderSection: some View {
        Section {
            Toggle(isOn: $reminderEnabled) {
                Label("تذكير يومي", systemImage: "bell.badge")
            }
            .onChange(of: reminderEnabled) { _, enabled in
                guard enabled else { return }
                Task {
                    let granted = await HabitReminder.requestAuthorization()
                    if !granted {
                        reminderEnabled = false
                        showsNotificationAlert = true
                    }
                }
            }

            if reminderEnabled {
                DatePicker(
                    "وقت التذكير الأساسي",
                    selection: $reminderTime,
                    displayedComponents: .hourAndMinute
                )

                ForEach(extraReminders, id: \.self) { minutes in
                    HStack {
                        Label(HabitReminder.formatted(minutes: minutes), systemImage: "bell")
                            .font(.subheadline)
                        Spacer()
                        Button(role: .destructive) {
                            extraReminders.removeAll { $0 == minutes }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(AppColors.danger)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    DatePicker(
                        "تذكير إضافي",
                        selection: $newExtraReminderTime,
                        displayedComponents: .hourAndMinute
                    )
                    Button("إضافة") {
                        let mins = HabitReminder.minutes(from: newExtraReminderTime)
                        let primary = HabitReminder.minutes(from: reminderTime)
                        if mins != primary && !extraReminders.contains(mins) {
                            extraReminders.append(mins)
                            extraReminders.sort()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        } header: {
            Text("التذكير")
        } footer: {
            Text("يمكنك إضافة أكثر من تذكير للعادة الواحدة. يصلك التذكير في أيام التكرار فقط مع احترام ساعات الهدوء.")
        }
    }

    private func presetButton(_ title: String, days: Set<Int>) -> some View {
        let selected = weekdays == days

        return Button {
            weekdays = days
        } label: {
            Chip(
                title: title,
                isSelected: selected,
                tint: selectedColor,
                font: .subheadline,
                horizontalPadding: 12,
                verticalPadding: 6
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func dayButton(_ day: Int) -> some View {
        let selected = weekdays.contains(day)

        return Button {
            if selected { weekdays.remove(day) } else { weekdays.insert(day) }
        } label: {
            Text(Weekday.shortName(day))
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .padding(.vertical, AppSpacing.sm)
                .frame(maxWidth: .infinity)
                .background(selected ? selectedColor : Color.secondary.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Save

    private func save() {
        guard !isSaving else { return }
        iconSuggestionTask?.cancel()
        isSaving = true
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let days = weekdays.sorted()
        let reminder = reminderEnabled ? HabitReminder.minutes(from: reminderTime) : nil

        let saved: Habit

        if let habit {
            habit.name = trimmed
            habit.icon = icon
            habit.colorName = colorName
            habit.updateSchedule(to: days, on: DayKey.today(calendar: .gregorian()), in: context)
            habit.groupID = groupID
            habit.reminderMinutes = reminder
            habit.identity = identity.trimmingCharacters(in: .whitespacesAndNewlines)
            habit.cue = cue.trimmingCharacters(in: .whitespacesAndNewlines)
            habit.minimumVersion = minimumVersion.trimmingCharacters(in: .whitespacesAndNewlines)
            saved = habit
        } else {
            let habit = Habit(
                name: trimmed,
                icon: icon,
                colorName: colorName,
                targetWeekdays: days,
                groupID: groupID,
                reminderMinutes: reminder,
                identity: identity.trimmingCharacters(in: .whitespacesAndNewlines),
                cue: cue.trimmingCharacters(in: .whitespacesAndNewlines),
                minimumVersion: minimumVersion.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            context.insert(habit)
            habit.seedInitialSchedulePeriod(in: context)
            saved = habit
        }

        HabitProgressService.setConfig(
            kind: habitKind,
            target: targetCount,
            unit: unit,
            for: saved,
            in: context
        )
        HabitManagementPersistence.setWeeklyTarget(
            flexibleWeeklyEnabled ? weeklyTarget : nil,
            for: saved.id
        )
        if habit != nil {
            HabitManagementPersistence.setArchived(isArchived, for: saved.id)
        }
        HabitReminderPersistence.setExtraReminders(reminderEnabled ? extraReminders : [], for: saved.id)

        var data = priorityData
        DailyPriorityStore.setHabit(saved.id, pinned: isPriorityToday, in: &data)
        if data != priorityData {
            priorityData = data
        }

        try? context.save()
        Task { await HabitReminder.refresh(habit: saved) }
        dismiss()
    }

    // MARK: - Quick Templates

    private var templatesSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.sm) {
                    ForEach(HabitTemplateData.templates) { tpl in
                        Button {
                            applyTemplate(tpl)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: tpl.icon)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(tpl.color)
                                Text(tpl.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(tpl.color.opacity(0.11), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Label("قوالب جاهزة", systemImage: "wand.and.stars")
        }
    }

    private func applyTemplate(_ tpl: HabitTemplateData) {
        withAnimation(.snappy) {
            name = tpl.name
            icon = tpl.icon
            colorName = tpl.colorName
            identity = tpl.identity
            cue = tpl.cue
            minimumVersion = tpl.minimumVersion
            iconManuallyChosen = true
            colorManuallyChosen = true
            if let target = tpl.targetCount {
                habitKind = .counted
                targetCount = target
                unit = tpl.unit
            } else {
                habitKind = .done
            }
            if let minutes = tpl.suggestedMinutes {
                reminderTime = HabitReminder.date(fromMinutes: minutes)
            }
        }
    }
}

private struct HabitTemplateData: Identifiable {
    let id = UUID()
    let name: String
    let icon: String
    let colorName: String
    let identity: String
    let cue: String
    let minimumVersion: String
    let targetCount: Int?
    let unit: String
    let suggestedMinutes: Int?

    var color: Color {
        HabitColor(rawValue: colorName)?.color ?? AppColors.accent
    }

    struct CueOption {
        let title: String
        let icon: String
        let suggestedMinutes: Int?
    }

    static let prayerCues: [CueOption] = [
        CueOption(title: "بعد صلاة الفجر", icon: "sunrise.fill", suggestedMinutes: 5 * 60 + 30),
        CueOption(title: "بعد صلاة الظهر", icon: "sun.max.fill", suggestedMinutes: 12 * 60 + 30),
        CueOption(title: "بعد صلاة العصر", icon: "sun.haze.fill", suggestedMinutes: 15 * 60 + 45),
        CueOption(title: "بعد صلاة المغرب", icon: "sunset.fill", suggestedMinutes: 18 * 60),
        CueOption(title: "بعد صلاة العشاء", icon: "moon.stars.fill", suggestedMinutes: 19 * 60 + 45),
        CueOption(title: "عند الاستيقاظ", icon: "alarm.fill", suggestedMinutes: 6 * 60 + 30),
        CueOption(title: "قبل النوم", icon: "bed.double.fill", suggestedMinutes: 22 * 60)
    ]

    static let templates: [HabitTemplateData] = [
        HabitTemplateData(
            name: "صلاة الفجر في وقتها",
            icon: "moon.stars.fill",
            colorName: HabitColor.indigo.rawValue,
            identity: "أنا شخص محافظ على صلاته",
            cue: "عند أذان الفجر",
            minimumVersion: "الاستيقاظ والوضوء فوراً",
            targetCount: nil,
            unit: "",
            suggestedMinutes: 5 * 60
        ),
        HabitTemplateData(
            name: "شرب 8 أكواب ماء",
            icon: "drop.fill",
            colorName: HabitColor.teal.rawValue,
            identity: "أنا شخص يهتم بصحته",
            cue: "مع كل صلاة أو وجبة",
            minimumVersion: "كوب ماء واحد فور الاستيقاظ",
            targetCount: 8,
            unit: "كوب",
            suggestedMinutes: 9 * 60
        ),
        HabitTemplateData(
            name: "قراءة 20 دقيقة",
            icon: "book.fill",
            colorName: HabitColor.orange.rawValue,
            identity: "أنا شخص قارئ ومثقف",
            cue: "بعد صلاة العشاء",
            minimumVersion: "قراءة صفحتين فقط",
            targetCount: nil,
            unit: "",
            suggestedMinutes: 20 * 60
        ),
        HabitTemplateData(
            name: "رياضة ومشي 30 دقيقة",
            icon: "figure.run",
            colorName: HabitColor.green.rawValue,
            identity: "أنا شخص رياضي ونشيط",
            cue: "بعد صلاة العصر",
            minimumVersion: "مشي 10 دقائق أو تمدد",
            targetCount: nil,
            unit: "",
            suggestedMinutes: 16 * 60 + 30
        ),
        HabitTemplateData(
            name: "أذكار الصباح",
            icon: "sparkles",
            colorName: HabitColor.purple.rawValue,
            identity: "أنا شخص مطمئن وذاكر لله",
            cue: "بعد صلاة الفجر",
            minimumVersion: "قراءة المعوذات وآية الكرسي",
            targetCount: nil,
            unit: "",
            suggestedMinutes: 5 * 60 + 30
        ),
        HabitTemplateData(
            name: "نوم مبكر قبل 11 م",
            icon: "bed.double.fill",
            colorName: HabitColor.blue.rawValue,
            identity: "أنا شخص يحترم وقت راحته",
            cue: "عند الساعة 10:30 مساءً",
            minimumVersion: "وضع الهاتف بعيداً عن السرير",
            targetCount: nil,
            unit: "",
            suggestedMinutes: 22 * 60 + 30
        )
    ]
}

#Preview {
    AddEditHabitView()
        .environment(AppRouter())
        .modelContainer(AppModelContainer.make(inMemory: true))
}
