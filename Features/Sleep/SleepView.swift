import SwiftUI
import SwiftData
#if os(iOS)
import AudioToolbox
import UIKit
#endif

/// الشاشة الرئيسية لوحدة تتبع النوم والتعافي في Personal OS.
///
/// تجمع بين:
/// - لوحة الليلة الماضية والمؤشرات الأساسية (المدة، وقت النوم، الاستيقاظ، الهدف، الانتظام، المتوسط).
/// - التسجيل السريع والتعديل والمقارنة بالجدول المستهدف.
/// - الرسوم البيانية والتقويم والاتجاهات الوصفية.
/// - التكامل الاختياري مع Apple Health ومع العادات المرتبطة بالنوم.
private enum SleepChallengeDifficulty: String, CaseIterable, Identifiable {
    case easy = "سهل"
    case medium = "متوسط"
    case hard = "تحدٍ"
    var id: String { rawValue }
}

struct SleepView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppTheme.self) private var theme
    @Environment(AppShell.self) private var shell
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var logs: [SleepLog]
    @Query private var schedules: [SleepSchedule]
    @Query private var habitLinks: [SleepHabitLink]
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    @AppStorage("sleep.challengeAlarmEnabled") private var challengeAlarmEnabled = false
    @AppStorage("sleep.challengeDifficulty") private var challengeDifficultyRaw = SleepChallengeDifficulty.medium.rawValue
    @AppStorage("sleep.challengeWakeMinutes") private var challengeWakeMinutes = 6 * 60 + 30

    @State private var showsLogEditor = false
    @State private var editingLog: SleepLog?
    @State private var showsScheduleEditor = false
    @State private var showsHabitLinkSheet = false
    @State private var showsSleepReport = false
    @State private var showsChallengeAlarm = false
    @State private var alarmStatusMessage: String?
    @State private var chartRangeDays = 7
    @State private var healthSyncStatus: String?
    @State private var isSyncingHealth = false

    private var challengeDifficulty: SleepChallengeDifficulty {
        SleepChallengeDifficulty(rawValue: challengeDifficultyRaw) ?? .medium
    }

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
                    challengeAlarmCard
                    SleepChartsView(
                        logs: logSnapshots,
                        schedules: scheduleSnapshots,
                        rangeDays: $chartRangeDays
                    )
                    insightsSection
                    linkedHabitsSection
                    healthKitSection
                    if !logs.isEmpty {
                        historySection
                    }
                }
                .appScreenContent(maxWidth: 720)
            }
            .contentMargins(.top, 52, for: .scrollContent)
            #endif
        }
        .appScreenBackground()
        .appNativeNavigation(AppSection.sleep.title, displayMode: .large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 8) {
                    Button {
                        showsSleepReport = true
                    } label: {
                        Label(isEnglish ? "Sleep Report" : "تقرير النوم", systemImage: "chart.bar.doc.horizontal")
                    }
                    .help(isEnglish ? "Open Sleep Report" : "فتح تقرير النوم")

                    Button {
                        showsScheduleEditor = true
                    } label: {
                        Label(isEnglish ? "Schedule" : "الجدول", systemImage: "slider.horizontal.3")
                    }
                    .help(isEnglish ? "Edit Sleep Schedule" : "تعديل جدول النوم")

                    Button {
                        editingLog = nil
                        showsLogEditor = true
                    } label: {
                        Label(isEnglish ? "Log Sleep" : "تسجيل النوم", systemImage: "plus")
                    }
                    .help(isEnglish ? "Log Sleep" : "تسجيل النوم")
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.sleepIndigo)
                }
            }
        }
        .onAppear {
            _ = SleepStoreService.ensureDefaultSchedule(in: context)
            if shell.pendingSleepChallengeAlarm {
                shell.pendingSleepChallengeAlarm = false
                showsChallengeAlarm = true
            }
        }
        .onChange(of: shell.pendingSleepChallengeAlarm) { _, pending in
            guard pending else { return }
            shell.pendingSleepChallengeAlarm = false
            showsChallengeAlarm = true
        }
        .onChange(of: challengeAlarmEnabled) { _, _ in
            syncChallengeAlarmSchedule()
        }
        .onChange(of: challengeWakeMinutes) { _, _ in
            if challengeAlarmEnabled { syncChallengeAlarmSchedule() }
        }
        .onChange(of: challengeDifficultyRaw) { _, _ in
            if challengeAlarmEnabled { syncChallengeAlarmSchedule() }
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
        .sheet(isPresented: $showsSleepReport) {
            SleepReportQuickSheet(logs: logSnapshots, schedules: scheduleSnapshots, summary: summary, insights: insights)
                .appSheetPresentation()
        }
        .sheet(isPresented: $showsChallengeAlarm) {
            SmartChallengeAlarmSheet(
                difficulty: challengeDifficulty,
                targetBedtimeMinutes: summary.targetForLastNight.targetBedtimeMinutes,
                linkedHabits: linkedHabitsWithRoles.map(\.0),
                onLogWakeSleep: { bed, wake in
                    _ = try? ActivityProgressEngine.recordSleepLog(
                        bedtime: bed,
                        wakeTime: wake,
                        qualityRating: nil,
                        notes: "سُجّل تلقائياً بعد تجاوز منبه التحدي",
                        source: .manual,
                        interruptions: [],
                        in: context
                    )
                }
            )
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
                .foregroundStyle(AppColors.softMintText)
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .appCard(padding: 0, cornerRadius: 20, glowTint: AppColors.sleepIndigo)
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
                    challengeAlarmCard
                    insightsSection
                    linkedHabitsSection
                    healthKitSection
                    if !logs.isEmpty {
                        historySection
                    }
                }
                .frame(width: 370, alignment: .topLeading)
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
                    challengeAlarmCard
                    insightsSection
                    linkedHabitsSection
                    if !logs.isEmpty {
                        historySection
                    }
                }
                .frame(width: 330, alignment: .topLeading)
            }
        case .compact:
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                lastNightHeroCard
                metricsGrid
                challengeAlarmCard
                SleepChartsView(
                    logs: logSnapshots,
                    schedules: scheduleSnapshots,
                    rangeDays: $chartRangeDays
                )
                insightsSection
                linkedHabitsSection
                healthKitSection
                if !logs.isEmpty {
                    historySection
                }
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
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: "moon.zzz.fill")
                            .font(.title2)
                            .foregroundStyle(AppColors.sleepIndigo)
                            .frame(width: 44, height: 44)
                            .background(AppColors.sleepIndigo.opacity(0.16), in: Circle())
                            .shadow(color: AppColors.sleepIndigo.opacity(0.35), radius: 6)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(isEnglish ? "No sleep logged yet" : "لا توجد سجلات نوم بعد")
                                .font(.subheadline.weight(.bold))
                            Text(isEnglish
                                ? "Log last night's sleep in seconds or sync with Apple Health."
                                : "سجّل نوم الليلة الماضية خلال ثوانٍ أو اضبط جدولك المستهدف.")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        }

                        Spacer()
                    }

                    HStack(spacing: 8) {
                        Button {
                            editingLog = nil
                            showsLogEditor = true
                        } label: {
                            Label(isEnglish ? "Log Sleep" : "تسجيل النوم", systemImage: "plus")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(AppColors.sleepIndigo, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            showsScheduleEditor = true
                        } label: {
                            Label(isEnglish ? "Set Schedule" : "ضبط الجدول", systemImage: "slider.horizontal.3")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColors.sleepLavender)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(AppColors.sleepLavender.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.05) : AppColors.cardBackground)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                AppColors.sleepIndigo.opacity(colorScheme == .dark ? 0.22 : 0.12),
                                AppColors.sleepLavender.opacity(colorScheme == .dark ? 0.08 : 0.04),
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
                .strokeBorder(
                    LinearGradient(
                        colors: [AppColors.sleepIndigo.opacity(0.60), AppColors.cardStroke, AppColors.sleepLavender.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
        .shadow(color: AppColors.sleepIndigo.opacity(colorScheme == .dark ? 0.18 : 0.07), radius: 12, y: 4)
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

    // MARK: - Smart Challenge Alarm Card

    private var challengeAlarmCard: some View {
        let wakeBinding = Binding<Date>(
            get: {
                Calendar.current.date(bySettingHour: challengeWakeMinutes / 60, minute: challengeWakeMinutes % 60, second: 0, of: .now) ?? .now
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                challengeWakeMinutes = (comps.hour ?? 6) * 60 + (comps.minute ?? 30)
            }
        )

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Challenge Alarm" : "منبه التحدي / اللغز",
                    systemImage: "alarm.waves.left.and.right.fill",
                    tint: AppColors.luminousAmber
                )
                Spacer()
                Toggle("", isOn: $challengeAlarmEnabled.animation(.snappy))
                    .labelsHidden()
                    .tint(theme.colorIdentity.accent)
            }

            Text(isEnglish
                ? "Requires solving a quick puzzle to dismiss, then logs wake time and surfaces morning habits."
                : "لا يُغلق بضغطة عابرة — يتطلب حل لغز ذكي حسب الصعوبة، ثم يربط استيقاظك بسجل النوم وعادات الصباح.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)

            HStack(spacing: 10) {
                DatePicker(isEnglish ? "Wake" : "وقت المنبه", selection: wakeBinding, displayedComponents: .hourAndMinute)
                    .font(.subheadline)

                Spacer()

                HStack(spacing: 4) {
                    ForEach(SleepChallengeDifficulty.allCases) { level in
                        let isSel = challengeDifficulty == level
                        Button {
                            withAnimation(.snappy) { challengeDifficultyRaw = level.rawValue }
                        } label: {
                            Text(level.rawValue)
                                .font(.caption2.weight(isSel ? .bold : .medium))
                                .foregroundStyle(isSel ? Color.white : AppColors.secondaryText)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                #if os(iOS)
                                .frame(minHeight: DesignTokens.HitTarget.minimum)
                                #else
                                .frame(minHeight: 34)
                                #endif
                                .background(isSel ? AppColors.luminousAmber : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("صعوبة التحدي: \(level.rawValue)")
                        .accessibilityAddTraits(isSel ? .isSelected : [])
                    }
                }
            }

            if let alarmStatusMessage {
                Text(alarmStatusMessage)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.luminousAmber)
            } else if challengeAlarmEnabled {
                Text(isEnglish
                    ? "Alarm is scheduled daily via AlarmKit (breaks through Silent & Focus)."
                    : "المنبه مجدول يومياً عبر النظام وسيعمل حتى في وضع الصامت.")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.emerald)
            }

            Button {
                showsChallengeAlarm = true
            } label: {
                Label(isEnglish ? "Launch Wake Challenge" : "تشغيل تحدي الاستيقاظ الآن", systemImage: "play.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        LinearGradient(colors: [AppColors.sleepIndigo, theme.colorIdentity.accent], startPoint: .leading, endPoint: .trailing),
                        in: Capsule()
                    )
                    .shadow(color: AppColors.sleepIndigo.opacity(0.35), radius: 6)
            }
            .buttonStyle(.plain)
        }
        .appCard(padding: 14, cornerRadius: 22, glowTint: AppColors.luminousAmber)
    }

    private func syncChallengeAlarmSchedule() {
        Task {
            let message = await SleepReminderService.syncChallengeAlarm(
                enabled: challengeAlarmEnabled,
                wakeMinutes: challengeWakeMinutes,
                difficultyTitle: challengeDifficulty.rawValue
            )
            alarmStatusMessage = message
        }
    }

    // MARK: - Descriptive Insights

    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack {
                SectionHeader(
                    title: isEnglish ? "Sleep Insights" : "تحليلات النوم الوصفية",
                    systemImage: "sparkles",
                    tint: AppColors.sleepIndigo
                )
                Spacer()
                if logs.count < 3 {
                    Text("\(logs.count)/3 ليالٍ")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(AppColors.sleepLavender)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppColors.sleepLavender.opacity(0.14), in: Capsule())
                }
            }

            if logs.count < 3 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("سجّل \(3 - logs.count) ليالٍ إضافية لتفعيل التحليل العميق لاتجاهات نومك.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    ProgressBar(fraction: Double(logs.count) / 3.0, tint: AppColors.sleepIndigo, height: 5)
                }
                .appCard(padding: 12)
            }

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

            Text(isEnglish
                ? "Descriptive wellness and recovery metrics only — not medical advice or diagnosis."
                : "هذه القراءات وصفية لمتابعة الراحة والعافية وليست تشخيصاً طبياً.")
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
                .padding(.top, 2)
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
                try? ActivityProgressEngine.deleteSleepLog(log, in: context)
            }
        }
    }
}

// MARK: - Sleep Report Sheet

private struct SleepReportQuickSheet: View {
    @Environment(\.dismiss) private var dismiss
    let logs: [SleepLogSnapshot]
    let schedules: [SleepScheduleSnapshot]
    let summary: SleepAnalyticsSummary
    let insights: [SleepInsight]
    @State private var rangeDays = 30

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    AtmosphericGlowCard(glowColor: AppColors.sleepIndigo, glowAlignment: .topLeading) {
                        HStack(spacing: 16) {
                            CountdownRing(
                                progress: Double(summary.overallConsistencyPercent ?? 0) / 100.0,
                                tint: AppColors.sleepIndigo,
                                lineWidth: 9,
                                centerValue: summary.overallConsistencyPercent.map { "\($0)٪" } ?? "—",
                                centerSubtitle: "انتظام"
                            )
                            .frame(width: 82, height: 82)

                            VStack(alignment: .leading, spacing: 5) {
                                Text("تقرير النوم والتعافي")
                                    .font(AppTypography.sectionTitle)
                                Text("المتوسط الأسبوعي: \(summary.weeklyAverageMinutes.map { SleepCalculationService.formattedDuration($0, isEnglish: false) } ?? "—")")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppColors.sleepIndigo)
                                Text("تحقيق الهدف: \(summary.goalAchievementPercent.map { "\($0)٪" } ?? "—")")
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                    }

                    SleepChartsView(logs: logs, schedules: schedules, rangeDays: $rangeDays)

                    if !insights.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "ملخص التحليلات", systemImage: "sparkles", tint: AppColors.sleepIndigo)
                            ForEach(insights) { item in
                                Text("• \(item.title): \(item.detail)")
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            Text("ملاحظة: هذه المؤشرات وصفية لمتابعة الراحة والتعافي وليست تشخيصاً طبياً.")
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                                .padding(.top, 4)
                        }
                        .appCard()
                    }
                }
                .appScreenContent(maxWidth: 720)
            }
            .appScreenBackground()
            .navigationTitle("تقرير النوم")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Smart Challenge Alarm Sheet

private struct SmartChallengeAlarmSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme

    let difficulty: SleepChallengeDifficulty
    let targetBedtimeMinutes: Int
    let linkedHabits: [Habit]
    let onLogWakeSleep: (Date, Date) -> Void

    @State private var answerText = ""
    @State private var isSolved = false
    @State private var showFallback = false
    @State private var fallbackText = ""
    @State private var errorHint: String?
    @State private var loggedWakeSleep = false
    @State private var challenge = ChallengePuzzle.generate(for: .medium)

    private struct ChallengePuzzle {
        let prompt: String
        let expectedAnswer: String

        static func generate(for difficulty: SleepChallengeDifficulty) -> ChallengePuzzle {
            switch difficulty {
            case .easy:
                let a = Int.random(in: 11...25)
                let b = Int.random(in: 4...15)
                return ChallengePuzzle(prompt: "\(a) + \(b) = ؟", expectedAnswer: "\(a + b)")
            case .medium:
                let a = Int.random(in: 4...9)
                let b = Int.random(in: 3...8)
                let c = Int.random(in: 5...12)
                return ChallengePuzzle(prompt: "(\(a) × \(b)) + \(c) = ؟", expectedAnswer: "\(a * b + c)")
            case .hard:
                let a = Int.random(in: 7...14)
                let b = Int.random(in: 4...9)
                let c = Int.random(in: 6...18)
                return ChallengePuzzle(prompt: "(\(a) × \(b)) − \(c) = ؟", expectedAnswer: "\(a * b - c)")
            }
        }
    }

    private var morningRoutines: [Routine] {
        GoalRoutinePersistence.load().routines.filter { !$0.isTemplate && $0.kind == .morning }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppSpacing.lg) {
                    if !isSolved {
                        VStack(spacing: 12) {
                            Image(systemName: "alarm.waves.left.and.right.fill")
                                .font(.system(size: 44))
                                .foregroundStyle(AppColors.luminousAmber)
                                .shadow(color: AppColors.luminousAmber.opacity(0.5), radius: 10)

                            Text("منبه التحدي · \(difficulty.rawValue)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppColors.luminousAmber)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                                .background(AppColors.luminousAmber.opacity(0.15), in: Capsule())

                            Text(challenge.prompt)
                                .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.primary)
                                .padding(.vertical, 8)

                            TextField("أدخل الإجابة…", text: $answerText)
                                .font(.title2.weight(.bold).monospacedDigit())
                                .multilineTextAlignment(.center)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .padding(14)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                            if let errorHint {
                                Text(errorHint)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppColors.luminousAmber)
                            }

                            Button {
                                verifyChallenge()
                            } label: {
                                Text("تحقق وإيقاف المنبه")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(Color.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(theme.colorIdentity.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                withAnimation(.snappy) { showFallback.toggle() }
                            } label: {
                                Text("خيار آمن للطوارئ")
                                    .font(.caption)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)

                            if showFallback {
                                VStack(spacing: 8) {
                                    Text("اكتب «أنا مستيقظ» لإيقاف المنبه بأمان:")
                                        .font(.caption)
                                        .foregroundStyle(AppColors.secondaryText)
                                    TextField("أنا مستيقظ", text: $fallbackText)
                                        .textFieldStyle(.roundedBorder)
                                        .multilineTextAlignment(.center)
                                    Button("تأكيد الاستيقاظ") {
                                        if fallbackText.trimmingCharacters(in: .whitespacesAndNewlines) == "أنا مستيقظ" {
                                            withAnimation(.spring) { isSolved = true }
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(AppColors.emerald)
                                }
                                .appCard(padding: 12)
                            }
                        }
                        .appCard(padding: 20, cornerRadius: 24, glowTint: AppColors.luminousAmber)
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 10) {
                                Image(systemName: "sunrise.fill")
                                    .font(.title)
                                    .foregroundStyle(AppColors.emerald)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("صباح الخير! تم إيقاف المنبه")
                                        .font(.headline.weight(.bold))
                                    Text("وقت الاستيقاظ: \(Date.now.formatted(.dateTime.hour().minute().locale(AppLocale.arabic)))")
                                        .font(.caption)
                                        .foregroundStyle(AppColors.secondaryText)
                                }
                            }

                            if !loggedWakeSleep {
                                Button {
                                    let cal = Calendar.gregorian()
                                    let today = DayKey.today(calendar: cal)
                                    let yesterday = today.adding(days: -1)
                                    let bed = SleepCalculationService.wallClockDate(on: yesterday, minutes: targetBedtimeMinutes, calendar: cal)
                                    onLogWakeSleep(bed, .now)
                                    loggedWakeSleep = true
                                } label: {
                                    Label("تسجيل نوم الليلة تلقائياً حتى الآن", systemImage: "moon.stars.fill")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Color.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(AppColors.sleepIndigo, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            } else {
                                Label("تم تسجيل نوم الليلة في سجلك ✓", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppColors.emerald)
                            }

                            if !linkedHabits.isEmpty {
                                SectionHeader(title: "عادات الصباح المرتبطة", systemImage: "repeat", tint: theme.colorIdentity.accent)
                                ForEach(linkedHabits) { habit in
                                    HStack {
                                        HabitCheckControl(habit: habit, done: habit.isCompleted())
                                        Text(habit.name)
                                            .font(.subheadline.weight(.medium))
                                        Spacer()
                                    }
                                }
                            }

                            if !morningRoutines.isEmpty {
                                SectionHeader(title: "روتين الصباح", systemImage: "sunrise.fill", tint: AppColors.luminousAmber)
                                ForEach(morningRoutines) { routine in
                                    Label("\(routine.title) (\(routine.steps.count) خطوات)", systemImage: routine.kind.systemImage)
                                        .font(.subheadline)
                                        .foregroundStyle(Color.primary)
                                }
                            }

                            Button("تم") { dismiss() }
                                .font(.headline.weight(.bold))
                                .foregroundStyle(Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(AppColors.emerald, in: Capsule())
                                .buttonStyle(.plain)
                        }
                        .appCard(padding: 18, cornerRadius: 24, glowTint: AppColors.emerald)
                    }
                }
                .appScreenContent(maxWidth: 560)
            }
            .appScreenBackground()
            .interactiveDismissDisabled(!isSolved)
            .onAppear { challenge = ChallengePuzzle.generate(for: difficulty) }
            .task(id: isSolved) {
                #if os(iOS)
                guard !isSolved else { return }
                while !Task.isCancelled && !isSolved {
                    AudioServicesPlaySystemSound(1005)
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    try? await Task.sleep(for: .seconds(2.5))
                }
                #endif
            }
        }
    }

    private func verifyChallenge() {
        let normalized = FinanceQuickEntryParser.convertArabicIndicDigits(answerText).trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized == challenge.expectedAnswer {
            errorHint = nil
            withAnimation(.spring) { isSolved = true }
        } else {
            errorHint = "إجابة غير صحيحة — حاول مرة أخرى"
            answerText = ""
        }
    }
}
