import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

/// شاشة الأذكار الشاملة (الصباح، المساء، النوم، الاستيقاظ، بعد الصلاة، والتسابيح)
/// مع عداد تسبيح، استجابة لمسية، وتكامل مباشر لإنجاز عادة الأذكار المرتبطة.
struct AdhkarView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    let linkedHabit: Habit?
    let linkedDay: DayKey

    @State private var period: AdhkarPeriod
    @State private var counts: [String: Int] = [:]
    @State private var showsSettings = false
    @State private var didAutoCompleteLinkedHabit = false
    @State private var showsAllCategories: Bool

    @AppStorage(AppSettingsKeys.adhkarMorningEnabled) private var morningEnabled = true
    @AppStorage(AppSettingsKeys.adhkarMorningMinutes) private var morningMinutes = 6 * 60
    @AppStorage(AppSettingsKeys.adhkarEveningEnabled) private var eveningEnabled = true
    @AppStorage(AppSettingsKeys.adhkarEveningMinutes) private var eveningMinutes = 17 * 60 + 30

    init(
        initialPeriod: AdhkarPeriod? = nil,
        linkedHabit: Habit? = nil,
        linkedDay: DayKey = DayKey.today(calendar: .gregorian())
    ) {
        self.linkedHabit = linkedHabit
        self.linkedDay = linkedDay
        let savedPeriod = linkedHabit.flatMap { HabitSmartPersistence.profile(for: $0.id).adhkarPeriod }
        let resolvedPeriod = initialPeriod
            ?? savedPeriod
            ?? (linkedHabit.flatMap { AdhkarPeriod.matchingHabitName($0.name) })
            ?? AdhkarPeriod.suggestedForCurrentTime()
        _period = State(initialValue: resolvedPeriod)
        _showsAllCategories = State(initialValue: linkedHabit == nil)
    }

    private var items: [AdhkarItem] {
        AdhkarCatalog.items(for: period)
    }

    private var completedCount: Int {
        items.filter { (counts[$0.id] ?? 0) >= $0.targetCount }.count
    }

    private var progressFraction: Double {
        guard !items.isEmpty else { return 0 }
        return Double(completedCount) / Double(items.count)
    }

    private var isPeriodComplete: Bool {
        !items.isEmpty && completedCount == items.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppSpacing.md) {
                    if showsAllCategories {
                        periodSwitcher
                    }
                    heroSummaryCard

                    ForEach(items) { item in
                        adhkarCard(item)
                    }
                }
                .appScreenContent(maxWidth: 740)
            }
            .appScreenBackground()
            .appIslandInformationalHeader(linkedHabit?.name ?? "الأذكار والأوراد", onClose: { dismiss() }) {
                adhkarMenuButton
            }
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    adhkarMenuButton
                }
            }
            #endif
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let linkedHabit {
                    linkedHabitBottomBar(for: linkedHabit)
                }
            }
            .onAppear {
                counts = AdhkarProgressStore.counts(for: period, on: linkedDay)
                didAutoCompleteLinkedHabit = linkedHabit?.isCompleted(on: linkedDay) ?? false
            }
            .onChange(of: period) { _, newPeriod in
                counts = AdhkarProgressStore.counts(for: newPeriod, on: linkedDay)
            }
            .sheet(isPresented: $showsSettings) {
                adhkarReminderSettingsSheet
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 660)
        #endif
    }

    private var adhkarMenuButton: some View {
        Menu {
            if linkedHabit != nil {
                Button(
                    showsAllCategories ? "إظهار ورد العادة فقط" : "عرض كل فئات الأذكار",
                    systemImage: "square.grid.2x2"
                ) {
                    withAnimation(.snappy) { showsAllCategories.toggle() }
                }
            }
            Button("أوقات التذكير", systemImage: "bell.badge") {
                showsSettings = true
            }
            Button("تصفير عداد \(period.title)", systemImage: "arrow.counterclockwise") {
                withAnimation(.snappy) {
                    counts = AdhkarProgressStore.reset(period: period, on: linkedDay)
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 44, height: 44)
                .modifier(AppGlassSurface(shape: Circle()))
        }
    }

    private var periodSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AdhkarPeriod.allCases) { item in
                    let isSelected = period == item
                    let summary = AdhkarProgressStore.completionSummary(for: item, on: linkedDay)
                    let allDone = summary.total > 0 && summary.done == summary.total
                    Button {
                        withAnimation(.snappy) { period = item }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: allDone ? "checkmark.circle.fill" : item.systemImage)
                                .font(.caption.weight(.bold))
                            Text(item.shortTitle)
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(isSelected ? .white : (allDone ? AppColors.emerald : Color.primary))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            isSelected
                                ? AnyShapeStyle(item.tintColor.gradient)
                                : AnyShapeStyle(AppColors.cardBackground),
                            in: Capsule()
                        )
                        .overlay {
                            if !isSelected {
                                Capsule()
                                    .strokeBorder(allDone ? AppColors.emerald.opacity(0.45) : AppColors.cardStroke, lineWidth: 1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var heroSummaryCard: some View {
        let tint = period.tintColor
        return AtmosphericGlowCard(glowColor: tint, glowAlignment: .topLeading) {
            HStack(spacing: AppSpacing.md) {
                CountdownRing(
                    progress: max(progressFraction, 0.04),
                    tint: isPeriodComplete ? AppColors.emerald : tint,
                    lineWidth: 9,
                    centerValue: "\(completedCount)/\(items.count)",
                    centerSubtitle: "مكتمل"
                )
                .frame(width: 84, height: 84)

                VStack(alignment: .leading, spacing: 6) {
                    Text(period.title)
                        .font(AppTypography.sectionTitle)

                    Text(isPeriodComplete
                         ? "أتممت ورد \(period.title) اليوم بحمد الله."
                         : "اضغط على زر العداد أسفل كل ذكر لحساب التكرار.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)

                    ProgressBar(
                        fraction: progressFraction,
                        tint: isPeriodComplete ? AppColors.emerald : tint,
                        height: 6
                    )
                }
            }
        }
    }

    private func adhkarCard(_ item: AdhkarItem) -> some View {
        let current = counts[item.id] ?? 0
        let remaining = max(item.targetCount - current, 0)
        let isDone = remaining == 0
        let tint = period.tintColor

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Text(item.title)
                    .font(AppTypography.rowTitle)
                    .foregroundStyle(isDone ? AppColors.emerald : Color.primary)

                Spacer()

                Text("\(current) / \(item.targetCount)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(isDone ? AppColors.emerald : tint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((isDone ? AppColors.emerald : tint).opacity(0.14), in: Capsule())
            }

            if !isDone {
                Text(item.text)
                    .font(.body)
                    .lineSpacing(6)
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(item.benefit)
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)

                Button {
                    tapCounter(for: item)
                } label: {
                    HStack {
                        Image(systemName: item.targetCount > 1 ? "hand.tap.fill" : "checkmark.circle.fill")
                        Text(item.targetCount > 1 ? "تسبيح / عدّ (متبقي \(remaining))" : "تمت القراءة")
                            .fontWeight(.bold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(.white)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Label("تم إتمام هذا الذكر", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.emerald)
            }
        }
        .appCard()
        .opacity(isDone ? 0.72 : 1.0)
    }

    @ViewBuilder
    private func linkedHabitBottomBar(for habit: Habit) -> some View {
        let alreadyDone = habit.isCompleted(on: linkedDay) || didAutoCompleteLinkedHabit
        HStack(spacing: AppSpacing.sm) {
            Button {
                completeLinkedHabit(habit)
                dismiss()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: alreadyDone || isPeriodComplete ? "checkmark.seal.fill" : "checkmark.circle.fill")
                    Text(
                        alreadyDone
                            ? "تم تسجيل «\(habit.name)» منجزة ✓"
                            : (isPeriodComplete
                                ? "إتمام وتسجيل «\(habit.name)» منجزة"
                                : "تسجيل «\(habit.name)» منجزة (\(completedCount)/\(items.count))")
                    )
                    .font(.subheadline.weight(.bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(.white)
                .background(
                    (alreadyDone || isPeriodComplete ? AppColors.emerald : period.tintColor).gradient,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .background(.ultraThinMaterial)
    }

    private func tapCounter(for item: AdhkarItem) {
        let updated = AdhkarProgressStore.increment(
            itemID: item.id,
            target: item.targetCount,
            period: period,
            on: linkedDay
        )
        let newCount = updated[item.id] ?? 0
        #if os(iOS)
        if newCount >= item.targetCount {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        #endif
        withAnimation(.snappy) {
            counts = updated
        }

        let completed = items.filter { (updated[$0.id] ?? 0) >= $0.targetCount }.count
        _ = ActivityProgressEngine.completeAdhkarSession(
            period: period,
            completedItems: completed,
            totalItems: items.count,
            linkedHabits: linkedHabit.map { [$0] } ?? [],
            on: linkedDay,
            in: context
        )

        let allDone = completed >= items.count && !items.isEmpty
        if allDone, let linkedHabit, !linkedHabit.isCompleted(on: linkedDay) {
            completeLinkedHabit(linkedHabit)
        }
    }

    private func completeLinkedHabit(_ habit: Habit) {
        let completed = items.filter { (counts[$0.id] ?? 0) >= $0.targetCount }.count
        _ = ActivityProgressEngine.completeAdhkarSession(
            period: period,
            completedItems: completed,
            totalItems: items.count,
            linkedHabits: [habit],
            on: linkedDay,
            in: context
        )
        if !habit.isCompleted(on: linkedDay) {
            withAnimation(.snappy) {
                _ = ActivityProgressEngine.markHabitCompleted(habit, on: linkedDay, source: "adhkar", in: context)
            }
            try? context.save()
            WidgetSync.refresh(in: context)
            Task { await HabitReminder.refresh(habit: habit) }
        }
        didAutoCompleteLinkedHabit = true
    }

    private var adhkarReminderSettingsSheet: some View {
        let morningBinding = Binding<Date>(
            get: { HabitReminder.date(fromMinutes: morningMinutes) },
            set: { morningMinutes = HabitReminder.minutes(from: $0) }
        )
        let eveningBinding = Binding<Date>(
            get: { HabitReminder.date(fromMinutes: eveningMinutes) },
            set: { eveningMinutes = HabitReminder.minutes(from: $0) }
        )

        return NavigationStack {
            Form {
                Section {
                    Toggle("إشعار أذكار الصباح", isOn: $morningEnabled)
                    if morningEnabled {
                        DatePicker("الوقت", selection: morningBinding, displayedComponents: .hourAndMinute)
                    }
                }

                Section {
                    Toggle("إشعار أذكار المساء", isOn: $eveningEnabled)
                    if eveningEnabled {
                        DatePicker("الوقت", selection: eveningBinding, displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    Text("عند الضغط على الإشعار ستُفتح قائمة الأذكار مباشرة. يمكنك تغيير نغمة الإشعار من الإعدادات ← أصوات الإشعارات.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("تذكيرات الأذكار")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        Task {
                            _ = await HabitReminder.requestAuthorization()
                            await AdhkarReminderService.syncFromDefaults()
                        }
                        showsSettings = false
                    }
                }
            }
        }
    }
}
