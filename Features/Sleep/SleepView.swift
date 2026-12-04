import SwiftUI
import SwiftData

/// الشاشة الرئيسية لوحدة تتبع النوم والتعافي في Personal OS.
///
/// تجمع بين:
/// - لوحة الليلة الماضية والمؤشرات الأساسية (المدة، وقت النوم، الاستيقاظ، الهدف، الانتظام، المتوسط).
/// - التسجيل السريع والتعديل والمقارنة بالجدول المستهدف.
/// - الرسوم البيانية والتقويم والاتجاهات الوصفية.
/// - التكامل الاختياري مع Apple Health ومع العادات المرتبطة بالنوم.
struct SleepView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var logs: [SleepLog]
    @Query private var schedules: [SleepSchedule]
    @Query private var habitLinks: [SleepHabitLink]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    @State private var showsLogEditor = false
    @State private var editingLog: SleepLog?
    @State private var showsScheduleEditor = false
    @State private var showsHabitLinkSheet = false
    @State private var chartRangeDays = 7
    @State private var healthSyncStatus: String?
    @State private var isSyncingHealth = false

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var logSnapshots: [SleepLogSnapshot] {
        logs.map(\.snapshot)
    }

    private var scheduleSnapshots: [SleepScheduleSnapshot] {
        schedules.map(\.snapshot)
    }

    private var summary: SleepAnalyticsSummary {
        SleepAnalyticsService.summarize(logs: logSnapshots, schedules: scheduleSnapshots)
    }

    private var insights: [SleepInsight] {
        SleepInsightsEngine.generate(logs: logSnapshots, schedules: scheduleSnapshots)
    }

    private var linkedHabitsWithRoles: [(Habit, SleepHabitRole)] {
        habitLinks.compactMap { link in
            guard let habit = habits.first(where: { $0.id == link.habitID }),
                  !HabitManagementPersistence.isArchived(habit.id) else { return nil }
            return (habit, link.role)
        }
    }

    var body: some View {
        Group {
            #if os(macOS)
            GeometryReader { geo in
                let sizeClass = MacWorkspaceSizeClass(width: geo.size.width)
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        macOSHeaderStrip
                        macOSContent(sizeClass: sizeClass)
                    }
                    .appScreenContent(maxWidth: .infinity)
                }
            }
            #else
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    lastNightHeroCard
                    metricsGrid
                    SleepChartsView(
                        logs: logSnapshots,
                        schedules: scheduleSnapshots,
                        rangeDays: $chartRangeDays
                    )
                    insightsSection
                    linkedHabitsSection
                    healthKitSection
                    historySection
                }
                .appScreenContent(maxWidth: 720)
            }
            #endif
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.sleep.title, displayMode: .large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 8) {
                    Button {
                        showsScheduleEditor = true
                    } label: {
                        Label(isEnglish ? "Schedule" : "الجدول", systemImage: "slider.horizontal.3")
                    }

                    Button {
                        editingLog = nil
                        showsLogEditor = true
                    } label: {
                        Label(isEnglish ? "Log Sleep" : "تسجيل النوم", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.sleepIndigo)
                }
            }
        }
        .onAppear {
            _ = SleepStoreService.ensureDefaultSchedule(in: context)
        }
        .sheet(isPresented: $showsLogEditor) {
            SleepLogEditorView(editingLog: nil)
                .appSheetPresentation()
        }
        .sheet(item: $editingLog) { log in
            SleepLogEditorView(editingLog: log)
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsScheduleEditor) {
            SleepScheduleEditorView()
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsHabitLinkSheet) {
            SleepHabitLinkSheet()
                .appSheetPresentation()
        }
    }

    // MARK: - macOS Layout

    #if os(macOS)
    private var macOSHeaderStrip: some View {
        HStack(spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(isEnglish ? "Sleep & Recovery" : "النوم والتعافي")
                    .font(.title2.weight(.bold))
                Text(isEnglish
                    ? "Target tonight: \(SleepCalculationService.formattedClock(minutes: summary.targetForTonight.targetBedtimeMinutes)) → \(SleepCalculationService.formattedClock(minutes: summary.targetForTonight.targetWakeTimeMinutes))"
                    : "الهدف الليلة: \(SleepCalculationService.formattedClock(minutes: summary.targetForTonight.targetBedtimeMinutes)) → \(SleepCalculationService.formattedClock(minutes: summary.targetForTonight.targetWakeTimeMinutes))")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
            }

            Spacer()

            Button {
                showsScheduleEditor = true
            } label: {
                Label(isEnglish ? "Sleep Schedule" : "جدول النوم", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(SecondaryButtonStyle())

            Button {
                editingLog = nil
                showsLogEditor = true
            } label: {
                Label(isEnglish ? "Log Sleep" : "تسجيل النوم", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .tint(AppColors.sleepIndigo)
        }
    }

    @ViewBuilder
    private func macOSContent(sizeClass: MacWorkspaceSizeClass) -> some View {
        switch sizeClass {
        case .expanded:
            HStack(alignment: .top, spacing: AppSpacing.lg) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    lastNightHeroCard
                    metricsGrid
                    SleepChartsView(
                        logs: logSnapshots,
                        schedules: scheduleSnapshots,
                        rangeDays: $chartRangeDays
                    )
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    insightsSection
                    linkedHabitsSection
                    healthKitSection
                    historySection
                }
                .frame(width: 360, alignment: .topLeading)
            }
        case .medium:
            HStack(alignment: .top, spacing: AppSpacing.lg) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    lastNightHeroCard
                    metricsGrid
                    SleepChartsView(
                        logs: logSnapshots,
                        schedules: scheduleSnapshots,
                        rangeDays: $chartRangeDays
                    )
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    insightsSection
                    linkedHabitsSection
                    historySection
                }
                .frame(width: 320, alignment: .topLeading)
            }
        case .compact:
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                lastNightHeroCard
                metricsGrid
                SleepChartsView(
                    logs: logSnapshots,
                    schedules: scheduleSnapshots,
                    rangeDays: $chartRangeDays
                )
                insightsSection
                linkedHabitsSection
                healthKitSection
                historySection
            }
        }
    }
    #endif

    // MARK: - Last Night's Sleep Hero Card

    private var lastNightHeroCard: some View {
        let last = summary.lastNight
        let target = summary.targetForLastNight
        let progressFraction: Double = {
            guard let last, target.targetDurationMinutes > 0 else { return 0 }
            return min(1.0, Double(last.durationMinutes) / Double(target.targetDurationMinutes))
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Label(
                    isEnglish ? "Last Night's Sleep" : "نوم الليلة الماضية",
                    systemImage: "moon.stars.fill"
                )
                .font(.subheadline.weight(.bold))
                .foregroundStyle(AppColors.sleepIndigo)

                Spacer()

                if let last {
                    Label(last.source.title, systemImage: last.source.systemImage)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.sleepIndigo)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppColors.sleepIndigo.opacity(0.12), in: Capsule())
                }
            }

            if let last {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(SleepCalculationService.formattedDuration(last.durationMinutes, isEnglish: isEnglish))
                            .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.primary)

                        HStack(spacing: 12) {
                            Label(
                                last.bedtime.formatted(.dateTime.hour().minute().locale(AppLocale.current)),
                                systemImage: "bed.double.fill"
                            )
                            Label(
                                last.wakeTime.formatted(.dateTime.hour().minute().locale(AppLocale.current)),
                                systemImage: "sunrise.fill"
                            )
                        }
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)

                        HStack(spacing: 8) {
                            if let dDelta = summary.durationDeltaMinutes {
                                deltaPill(
                                    label: isEnglish ? "Goal" : "الهدف",
                                    delta: dDelta
                                )
                            }
                            if let bDelta = summary.bedtimeDeltaMinutes {
                                deltaPill(
                                    label: isEnglish ? "Bed" : "النوم",
                                    delta: bDelta
                                )
                            }
                            if let quality = last.qualityRating {
                                Label("\(quality)/5", systemImage: "star.fill")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppColors.luminousAmber)
                            }
                        }
                    }

                    Spacer(minLength: 0)

                    CountdownRing(
                        progress: progressFraction,
                        tint: progressFraction >= 1.0 ? AppColors.emerald : AppColors.sleepIndigo,
                        lineWidth: 8,
                        centerValue: "\(Int((progressFraction * 100).rounded()))٪",
                        centerSubtitle: SleepCalculationService.formattedDuration(target.targetDurationMinutes, isEnglish: isEnglish)
                    )
                    .frame(width: 78, height: 78)
                }

                if let stages = last.stagesSummary, !stages.isEmpty {
                    Divider().opacity(0.5)
                    HStack(spacing: 10) {
                        ForEach(stages) { stage in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stage.stage.title)
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                                Text(SleepCalculationService.formattedDuration(stage.minutes, isEnglish: isEnglish))
                                    .font(.caption.weight(.semibold).monospacedDigit())
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.title2)
                        .foregroundStyle(AppColors.sleepIndigo)
                        .frame(width: 44, height: 44)
                        .background(AppColors.sleepIndigo.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(isEnglish ? "No sleep logged yet" : "لا توجد سجلات نوم بعد")
                            .font(.subheadline.weight(.semibold))
                        Text(isEnglish
                            ? "Log last night's sleep in seconds or sync with Apple Health on iPhone."
                            : "سجّل نوم الليلة الماضية خلال ثوانٍ أو استورد من Apple Health على iPhone.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    }

                    Spacer()

                    Button(isEnglish ? "Log" : "تسجيل") {
                        editingLog = nil
                        showsLogEditor = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.sleepIndigo)
                }
            }
        }
        .padding(16)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(AppColors.cardBackground)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AppColors.sleepIndigo.opacity(colorScheme == .dark ? 0.18 : 0.10),
                                AppColors.sleepLavender.opacity(colorScheme == .dark ? 0.06 : 0.03),
                                Color.clear
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
            }
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(AppColors.sleepIndigo.opacity(0.22), lineWidth: 1)
        }
    }

    private func deltaPill(label: String, delta: Int) -> some View {
        let formatted = SleepCalculationService.formattedDelta(delta, isEnglish: isEnglish)
        let color: Color = abs(delta) <= 15 ? AppColors.emerald : AppColors.sleepLavender
        return Text("\(label): \(formatted)")
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }

    // MARK: - Key Metrics Grid

    private var metricsGrid: some View {
        let cols = [GridItem(.adaptive(minimum: 145), spacing: AppSpacing.sm)]
        return LazyVGrid(columns: cols, spacing: AppSpacing.sm) {
            metricTile(
                title: isEnglish ? "Weekly Average" : "المتوسط الأسبوعي",
                value: summary.weeklyAverageMinutes.map { SleepCalculationService.formattedDuration($0, isEnglish: isEnglish) } ?? "—",
                icon: "clock.fill",
                tint: AppColors.sleepIndigo
            )

            metricTile(
                title: isEnglish ? "Sleep Goal" : "هدف النوم",
                value: SleepCalculationService.formattedDuration(summary.targetForTonight.targetDurationMinutes, isEnglish: isEnglish),
                icon: "target",
                tint: AppColors.sleepLavender
            )

            metricTile(
                title: isEnglish ? "Consistency" : "انتظام النوم",
                value: summary.overallConsistencyPercent.map { "\($0)٪" } ?? "—",
                icon: "metronome.fill",
                tint: AppColors.brightTeal
            )

            if let avgQuality = summary.averageQuality {
                metricTile(
                    title: isEnglish ? "Avg Quality" : "متوسط الجودة",
                    value: String(format: "%.1f/5", avgQuality),
                    icon: "star.fill",
                    tint: AppColors.luminousAmber
                )
            } else {
                metricTile(
                    title: isEnglish ? "Goal Met (30d)" : "تحقيق الهدف",
                    value: summary.goalAchievementPercent.map { "\($0)٪" } ?? "—",
                    icon: "checkmark.seal.fill",
                    tint: AppColors.emerald
                )
            }
        }
    }

    private func metricTile(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                Spacer()
            }
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(1)
        }
        .appCard(padding: 12)
    }

    // MARK: - Descriptive Insights

    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            SectionHeader(
                title: isEnglish ? "Sleep Insights" : "تحليلات النوم الوصفية",
                systemImage: "sparkles",
                tint: AppColors.sleepIndigo
            )

            VStack(spacing: 0) {
                ForEach(Array(insights.enumerated()), id: \.element.id) { idx, insight in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: insight.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(insightColor(insight.tone))
                            .frame(width: 28, height: 28)
                            .background(insightColor(insight.tone).opacity(0.12), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text(insight.title)
                                .font(.subheadline.weight(.semibold))
                            Text(insight.detail)
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(AppSpacing.md)

                    if idx < insights.count - 1 {
                        Divider().padding(.leading, 52)
                    }
                }
            }
            .appGroupedContainer()
        }
    }

    private func insightColor(_ tone: SleepInsightTone) -> Color {
        switch tone {
        case .positive:  return AppColors.emerald
        case .neutral:   return AppColors.sleepIndigo
        case .attention: return AppColors.luminousAmber
        }
    }

    // MARK: - Sleep & Habits Integration

    private var linkedHabitsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Sleep Habits" : "عادات مرتبطة بالنوم",
                    systemImage: "link",
                    tint: AppColors.brightTeal
                )
                Spacer()
                Button(isEnglish ? "Manage" : "ربط") {
                    showsHabitLinkSheet = true
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
            }

            if linkedHabitsWithRoles.isEmpty {
                HStack {
                    Text(isEnglish
                        ? "Optionally link wind-down or morning habits to your sleep schedule."
                        : "يمكنك ربط روتين ما قبل النوم أو العادات الصباحية بجدول نومك اختيارياً.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    Spacer()
                }
                .padding(AppSpacing.md)
                .appGroupedContainer()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(linkedHabitsWithRoles.enumerated()), id: \.element.0.id) { idx, pair in
                        let habit = pair.0
                        let role = pair.1
                        let done = habit.isCompleted()
                        HStack(spacing: AppSpacing.sm) {
                            HabitCheckControl(habit: habit, done: done)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(habit.name)
                                    .font(.subheadline.weight(.medium))
                                    .strikethrough(done)
                                Label(role.title, systemImage: role.systemImage)
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.sleepIndigo)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, AppSpacing.sm)
                        .padding(.vertical, 6)

                        if idx < linkedHabitsWithRoles.count - 1 {
                            Divider().padding(.leading, 48)
                        }
                    }
                }
                .appGroupedContainer()
            }
        }
    }

    // MARK: - Apple Health Integration

    private var healthKitSection: some View {
        let availability = SleepHealthKitService.availability()

        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            SectionHeader(
                title: "Apple Health",
                systemImage: "heart.fill",
                tint: AppColors.emberCoral
            )

            VStack(alignment: .leading, spacing: 10) {
                switch availability {
                case .available:
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isEnglish ? "Import Sleep from Apple Health" : "استيراد النوم من Apple Health")
                                .font(.subheadline.weight(.semibold))
                            Text(isEnglish
                                ? "Reads available sleep sessions without duplicating or overwriting manual logs."
                                : "يقرأ سجلات النوم المتاحة دون تكرار أو استبدال للسجلات اليدوية.")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        }
                        Spacer()
                        Button {
                            syncHealthKit()
                        } label: {
                            if isSyncingHealth {
                                ProgressView()
                            } else {
                                Text(isEnglish ? "Sync" : "مزامنة")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppColors.sleepIndigo)
                        .disabled(isSyncingHealth)
                    }
                case .unavailableDevice(let reason), .missingConfiguration(let reason):
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }

                if let healthSyncStatus {
                    Text(healthSyncStatus)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppColors.sleepIndigo)
                }
            }
            .appCard(padding: 12)
        }
    }

    private func syncHealthKit() {
        isSyncingHealth = true
        healthSyncStatus = nil
        Task {
            defer { isSyncingHealth = false }
            do {
                let authorized = try await SleepHealthKitService.requestReadAuthorization()
                guard authorized else {
                    healthSyncStatus = isEnglish
                        ? "Apple Health access was not granted."
                        : "لم تُمنح صلاحية الوصول إلى Apple Health."
                    return
                }
                let sessions = try await SleepHealthKitService.fetchSleepSessions(days: 30)
                let result = try SleepStoreService.mergeHealthKitSessions(sessions, in: context)
                healthSyncStatus = isEnglish
                    ? "Imported \(result.added) new, updated \(result.updated)."
                    : "تم استيراد \(result.added) سجل جديد وتحديث \(result.updated)."
            } catch {
                healthSyncStatus = error.localizedDescription
            }
        }
    }

    // MARK: - Sleep History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            SectionHeader(
                title: isEnglish ? "Sleep History" : "سجل النوم",
                systemImage: "list.bullet",
                tint: AppColors.sleepIndigo,
                count: logs.isEmpty ? nil : logs.count
            )

            if logs.isEmpty {
                EmptyStateView(
                    title: isEnglish ? "No Sleep History" : "لا يوجد سجل نوم بعد",
                    systemImage: "moon.stars",
                    description: isEnglish
                        ? "Tap + to record your bedtime and wake-up time."
                        : "اضغط + لتسجيل وقت النوم والاستيقاظ."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(logs.prefix(20).enumerated()), id: \.element.id) { idx, log in
                        sleepHistoryRow(log)
                        if idx < min(logs.count, 20) - 1 {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .appGroupedContainer()
            }
        }
    }

    private func sleepHistoryRow(_ log: SleepLog) -> some View {
        HStack(spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(log.wakeTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLocale.current)))
                        .font(.subheadline.weight(.semibold))

                    Label(log.source.title, systemImage: log.source.systemImage)
                        .font(.caption2)
                        .foregroundStyle(AppColors.sleepIndigo)
                }

                Text("\(log.bedtime.formatted(.dateTime.hour().minute().locale(AppLocale.current))) → \(log.wakeTime.formatted(.dateTime.hour().minute().locale(AppLocale.current)))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppColors.secondaryText)

                if !log.notes.isEmpty {
                    Text(log.notes)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text(SleepCalculationService.formattedDuration(log.durationMinutes, isEnglish: isEnglish))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(AppColors.sleepIndigo)

                if let q = log.qualityRating {
                    Label("\(q)/5", systemImage: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(AppColors.luminousAmber)
                }
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture {
            editingLog = log
        }
        .contextMenu {
            Button(isEnglish ? "Edit" : "تعديل", systemImage: "pencil") {
                editingLog = log
            }
            Button(isEnglish ? "Delete" : "حذف", systemImage: "trash", role: .destructive) {
                try? SleepStoreService.deleteLog(log, in: context)
            }
        }
    }
}
