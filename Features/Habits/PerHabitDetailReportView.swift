import SwiftUI
import SwiftData
import Charts

/// تقرير تفصيلي مخصص لعادة واحدة: الوقت المنقضي يومياً، الصفحات/التكرار/الفيديوهات، وتوقع إنهاء الكتاب.
struct PerHabitDetailReportView: View {
    let habit: Habit

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var presentationStore = IntelligencePresentationStore()
    @State private var recommendationVersion = 0
    @State private var showsReflectionSheet = false

    private var habitPresentation: HabitPresentation? {
        presentationStore.habitPresentations(habits: [habit])[habit.id]
    }

    private var visibleHabitRecommendations: [UnifiedRecommendation] {
        _ = recommendationVersion
        let recs = habitPresentation?.recommendations ?? []
        return Array(
            RecommendationStateStore.filterVisible(
                recs,
                validEntityIDs: [habit.id]
            ).prefix(2)
        )
    }

    private var profile: SmartHabitProfile {
        HabitSmartPersistence.profile(for: habit.id)
    }

    private var sessions: [DailyHabitSessionLog] {
        HabitSmartPersistence.sessions(for: habit.id)
    }

    private var last14DaysSessions: [DailyHabitSessionLog] {
        let today = DayKey.today(calendar: .gregorian())
        let byKey = Dictionary(uniqueKeysWithValues: sessions.map { ($0.dayKey, $0) })
        return (0..<14).reversed().map { offset in
            let d = today.adding(days: -offset)
            return byKey[d.rawValue] ?? DailyHabitSessionLog(dayKey: d.rawValue)
        }
    }

    private var totalMinutesSpent: Int {
        sessions.reduce(0) { $0 + $1.durationSeconds } / 60
    }

    private var totalPagesRead: Int {
        sessions.reduce(0) { $0 + $1.pagesRead }
    }

    private var totalMediaCompleted: Int {
        sessions.reduce(0) { $0 + $1.mediaCount }
    }

    private var totalRepetitions: Int {
        sessions.reduce(0) { $0 + $1.repetitionCount }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    headerCard
                    kpiGrid

                    if !visibleHabitRecommendations.isEmpty {
                        habitRecommendationsSection
                    }

                    if profile.executionMode == .bookPages {
                        bookProgressCard
                    }

                    if profile.executionMode == .recovery || HabitProgressService.kind(for: habit.id, in: context) == .negative {
                        recoverySummaryCard
                    }

                    dailyQuantityChart
                    dailyTimeChart
                    recentSessionsList
                }
                .appScreenContent(maxWidth: 740)
            }
            .appScreenBackground()
            .appIslandInformationalHeader("تقرير العادة", onClose: { dismiss() })
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
            #endif
        }
        .sheet(isPresented: $showsReflectionSheet) {
            ExecutionReflectionSheet(
                entityID: habit.id,
                entityTitle: habit.name,
                domain: .habit,
                dayKey: DayKey.today(calendar: .gregorian()).rawValue,
                initialState: .skipped
            )
            .appSheetPresentation()
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 680)
        #endif
    }

    private var headerCard: some View {
        AtmosphericGlowCard(glowColor: habit.color, glowAlignment: .topLeading) {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: habit.icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(habit.color)
                    .frame(width: 50, height: 50)
                    .background(habit.color.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(habit.name)
                        .font(AppTypography.sectionTitle)
                    Label(profile.executionMode.title, systemImage: profile.executionMode.systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(habit.color)
                }
                Spacer()
                Button {
                    showsReflectionSheet = true
                } label: {
                    Label("سبب التخطي", systemImage: "text.bubble")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(habit.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(habit.color.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var kpiGrid: some View {
        let consistency30 = habit.completion(lastDays: 30)
        let consistencyPct = Int((consistency30.fraction * 100).rounded())
        let strengthScore = HabitSmartEngine.analyze(habit: habit).maturity.strengthPercent

        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AppSpacing.sm) {
            kpiTile(title: "الالتزام (30 يوماً)", value: "\(consistencyPct)٪", icon: "checkmark.seal.fill", tint: AppColors.emerald)
            kpiTile(title: "قوة العادة (تقدير Heuristic)", value: "\(strengthScore)٪", icon: "bolt.heart.fill", tint: habit.color)
            kpiTile(title: "إجمالي الوقت", value: "\(totalMinutesSpent) دقيقة", icon: "clock.fill", tint: AppColors.electricIndigo)
            kpiTile(title: "السلسلة الحالية", value: ArabicCount.streakDays(habit.currentStreak()), icon: "flame.fill", tint: AppColors.luminousAmber)

            if totalPagesRead > 0 || profile.executionMode == .bookPages {
                kpiTile(title: "الصفحات المقروءة", value: "\(totalPagesRead) صفحة", icon: "book.pages.fill", tint: AppColors.brightTeal)
            }
            if totalMediaCompleted > 0 || profile.executionMode == .media {
                kpiTile(title: "المواد المنجزة", value: "\(totalMediaCompleted) \(profile.mediaConfig.unitLabel)", icon: "play.rectangle.fill", tint: AppColors.goalPlum)
            }
            if totalRepetitions > 0 || profile.executionMode == .repetition {
                kpiTile(title: "إجمالي التكرارات", value: "\(totalRepetitions) مرة", icon: "repeat", tint: AppColors.emerald)
            }
        }
    }

    private func kpiTile(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }

    private var bookProgressCard: some View {
        let book = profile.bookConfig
        let fraction = book.completionFraction ?? 0
        let avgPagesPerActiveDay: Double = {
            let active = sessions.filter { $0.pagesRead > 0 }
            guard !active.isEmpty else { return 0 }
            return Double(totalPagesRead) / Double(active.count)
        }()

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("تفاصيل الكتاب", systemImage: "book.fill")
                .font(AppTypography.rowTitle)

            HStack {
                Text("الصفحة الحالية: \(book.currentPage)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let total = book.totalPages {
                    Text("من \(total) (\(Int((fraction * 100).rounded()))٪)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppColors.secondaryText)
                }
            }

            if book.totalPages != nil {
                ProgressBar(fraction: fraction, tint: habit.color, height: 7)
            }

            if let remaining = book.remainingPages, remaining > 0, avgPagesPerActiveDay > 0 {
                let estDays = Int(ceil(Double(remaining) / avgPagesPerActiveDay))
                Text("المتوسط: \(String(format: "%.1f", avgPagesPerActiveDay)) صفحة/يوم · الختم المتوقع خلال \(estDays) يوماً")
                    .font(.caption)
                    .foregroundStyle(AppColors.emerald)
            }
        }
        .appCard()
    }

    private var recoverySummaryCard: some View {
        let stats = BadHabitRecoveryPersistence.recoveryStats(for: habit)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("مؤشر التعافي والصمود", systemImage: "shield.lefthalf.filled")
                .font(AppTypography.rowTitle)
            Text("نسبة الصمود (30 يوماً): \(Int((stats.rate * 100).rounded()))٪ · رغبات قاومتها: \(stats.urgesResisted)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.emerald)
            if let top = stats.topTrigger {
                Text("أكثر محفّز شعوري مسجّل: \(top.title)")
                    .font(.caption)
                    .foregroundStyle(AppColors.luminousAmber)
            }
        }
        .appCard()
    }

    private var dailyQuantityChart: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("الإنجاز اليومي (آخر 14 يوماً)", systemImage: "chart.bar.fill")
                .font(AppTypography.rowTitle)

            Chart(last14DaysSessions) { item in
                let val: Int = {
                    switch profile.executionMode {
                    case .bookPages:  return item.pagesRead
                    case .media:      return item.mediaCount
                    case .repetition: return item.repetitionCount
                    default:          return item.durationMinutes
                    }
                }()
                BarMark(
                    x: .value("اليوم", String(item.dayKey.suffix(5))),
                    y: .value("الكمية", val)
                )
                .foregroundStyle(habit.color.gradient)
                .cornerRadius(4)
            }
            .frame(height: 150)
        }
        .appCard()
    }

    private var dailyTimeChart: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("الوقت المنقضي في العادة (بالدقائق)", systemImage: "timer")
                .font(AppTypography.rowTitle)

            Chart(last14DaysSessions) { item in
                LineMark(
                    x: .value("اليوم", String(item.dayKey.suffix(5))),
                    y: .value("الدقائق", item.durationMinutes)
                )
                .foregroundStyle(AppColors.electricIndigo)
                .symbol(Circle())
            }
            .frame(height: 130)
        }
        .appCard()
    }

    private var recentSessionsList: some View {
        let nonEmpty = sessions.filter { $0.durationSeconds > 0 || $0.pagesRead > 0 || $0.mediaCount > 0 || $0.repetitionCount > 0 }
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("سجل الأيام التفصيلي", systemImage: "list.bullet.rectangle")
                .font(AppTypography.rowTitle)

            if nonEmpty.isEmpty {
                Text("لا توجد جلسات مفصلة مسجلة بعد.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(nonEmpty.suffix(10).reversed()) { s in
                    HStack {
                        Text(s.dayKey)
                            .font(.caption.monospacedDigit().weight(.semibold))
                        Spacer()
                        if s.pagesRead > 0 {
                            Text("\(s.pagesRead) ص")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColors.brightTeal)
                        }
                        if s.mediaCount > 0 {
                            Text("\(s.mediaCount) \(profile.mediaConfig.unitLabel)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColors.goalPlum)
                        }
                        if s.durationMinutes > 0 {
                            Text("\(s.durationMinutes) د")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppColors.electricIndigo)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .appCard()
    }

    private var habitRecommendationsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: "توصيات العادة", systemImage: "sparkles", tint: habit.color)
            ForEach(visibleHabitRecommendations) { rec in
                UnifiedRecommendationCard(
                    recommendation: rec,
                    lifecycleState: RecommendationStateStore.lifecycleState(for: rec),
                    isCompact: true,
                    onAccept: {
                        withAnimation(.snappy) {
                            RecommendationStateStore.accept(rec)
                            recommendationVersion += 1
                        }
                    },
                    onSnooze: { option in
                        withAnimation(.snappy) {
                            RecommendationStateStore.snooze(rec, option: option)
                            recommendationVersion += 1
                        }
                    },
                    onDismiss: {
                        withAnimation(.snappy) {
                            RecommendationStateStore.dismiss(rec)
                            recommendationVersion += 1
                        }
                    }
                )
            }
        }
    }
}
