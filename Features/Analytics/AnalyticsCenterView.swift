import SwiftUI
import SwiftData

/// مركز التحليلات الموحد والمراجعة الأسبوعية/الشهرية (المرحلة 7).
struct AnalyticsCenterView: View {
    var showsCloseButton: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme

    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \DailyTask.createdAt) private var tasks: [DailyTask]
    @Query(sort: \Goal.createdAt) private var goals: [Goal]
    @Query private var goalLinks: [GoalTaskLink]
    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var sleepLogs: [SleepLog]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]

    @State private var selectedPeriodIndex = 1 // الأسبوع افتراضياً
    @State private var customStart = Calendar.gregorian().date(byAdding: .day, value: -13, to: .now) ?? .now
    @State private var customEnd = Date.now
    @State private var showsReviewSheet = false
    @State private var savedReviews: [WeeklyReviewEntry] = AnalyticsCenterEngine.loadReviews()
    @State private var reviewCompletions: [String: Date] = AnalyticsCenterEngine.loadReviewCompletions()
    @State private var weeklyReviewCompletedAt: Date?
    @State private var presentationStore = IntelligencePresentationStore()
    @State private var recommendationVersion = 0
    @AppStorage(AppSettingsKeys.weeklyReviewDismissedWeek) private var weeklyReviewDismissedWeek: String = ""

    private var activePeriod: AnalyticsPeriod {
        switch selectedPeriodIndex {
        case 0: return .day
        case 1: return .week
        case 2: return .month
        case 3: return .year
        default:
            let s = DayKey(date: customStart, calendar: .gregorian())
            let e = DayKey(date: customEnd, calendar: .gregorian())
            return .custom(start: s, end: e)
        }
    }

    private var weeklyReviewPresentation: WeeklyReviewPresentation {
        presentationStore.weeklyReviewPresentation(
            weekContaining: activePeriod == .week ? Date.now : customEnd,
            habits: habits,
            tasks: tasks,
            goals: goals,
            links: goalLinks,
            sleepLogs: sleepLogs
        )
    }

    private var snapshot: UnifiedAnalyticsSnapshot {
        AnalyticsCenterEngine.buildSnapshot(
            period: activePeriod,
            habits: habits,
            tasks: tasks,
            goals: goals,
            goalLinks: goalLinks,
            sleepLogs: sleepLogs,
            financeTransactions: transactions
        )
    }

    var body: some View {
        if showsCloseButton {
            NavigationStack {
                mainContent
            }
        } else {
            mainContent
        }
    }

    private var mainContent: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    periodSelectorCard
                    if selectedPeriodIndex == 1 {
                        weeklyReviewCard
                    }
                    domainsGrid
                    reflectionObstaclesCard
                    suggestionsCard
                    reviewsHistoryCard
                }
                .appScreenContent(maxWidth: 820)
            }
            .appScreenBackground()
            .appNativeNavigation("مركز التحليلات والمراجعة", displayMode: .inline)
            .onAppear(perform: refreshWeeklyReviewState)
            .onChange(of: selectedPeriodIndex) { _, _ in refreshWeeklyReviewState() }
            .toolbar {
                if showsCloseButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("إغلاق") { dismiss() }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showsReviewSheet = true
                    } label: {
                        Label("مراجعة الفترة", systemImage: "square.and.pencil")
                    }
                }
            }
            .sheet(isPresented: $showsReviewSheet, onDismiss: {
                savedReviews = AnalyticsCenterEngine.loadReviews()
            }) {
                WeeklyReviewEditorSheet(
                    periodTitle: activePeriod.title,
                    periodKey: "\(snapshot.startDay.rawValue)_\(snapshot.endDay.rawValue)"
                ) {
                    savedReviews = AnalyticsCenterEngine.loadReviews()
                }
                .appSheetPresentation()
            }
    }

    private var periodSelectorCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Picker("النطاق الزمني", selection: $selectedPeriodIndex) {
                Text("اليوم").tag(0)
                Text("الأسبوع").tag(1)
                Text("الشهر").tag(2)
                Text("السنة").tag(3)
                Text("مخصص").tag(4)
            }
            .pickerStyle(.segmented)

            if selectedPeriodIndex == 4 {
                HStack(spacing: AppSpacing.sm) {
                    DatePicker("من", selection: $customStart, displayedComponents: .date)
                        .labelsHidden()
                    Text("إلى")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                    DatePicker("إلى", selection: $customEnd, displayedComponents: .date)
                        .labelsHidden()
                }
            }

            HStack {
                Text("النطاق: \(snapshot.startDay.rawValue) ← \(snapshot.endDay.rawValue)")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                Spacer()
                Text("\(snapshot.dayCount) يوم")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.colorIdentity.accent)
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }

    // MARK: - المراجعة الأسبوعية

    private var weeklyReviewCard: some View {
        let presentation = weeklyReviewPresentation
        let report = presentation.report
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            weeklyReviewHeader(report.overview)
            weeklyReviewSummary(report)
            weeklyReviewComparison(report)
            weeklyReviewImproved(report)
            weeklyReviewStumbled(report)
            weeklyReviewWhy(report)
            weeklyReviewRecommendations(presentation.recommendations)
            weeklyReviewCompletionAction(report.overview)
        }
        .appCard(padding: 16, cornerRadius: 20)
    }

    private func weeklyReviewHeader(_ overview: WeeklyReviewEngine.WeekOverview) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.clock")
                    .foregroundStyle(theme.colorIdentity.accent)
                Text("المراجعة الأسبوعية")
                    .font(.headline)
                Spacer()
                if weeklyReviewCompletedAt != nil {
                    Label("تمت", systemImage: "checkmark.seal.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.emerald)
                } else if !overview.hasSufficientData {
                    Text("بيانات غير كافية")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
            Text("\(overview.weekStart.rawValue) ← \(overview.weekEnd.rawValue)")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
            if overview.isPartialWeek {
                Text("أسبوع جزئي — حتى \(overview.effectiveEndDay.rawValue)")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
    }

    private func weeklyReviewSummary(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> some View {
        let overview = report.overview
        return VStack(alignment: .leading, spacing: 8) {
            weekSectionTitle("ملخص الأسبوع", icon: "chart.bar.doc.horizontal")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                weekStat("الأيام النشطة", "\(overview.activeDaysCount)/\(overview.elapsedDays)", icon: "calendar")
                weekStat("الأحداث", "\(overview.totalUniqueEvents)", icon: "bolt.fill")
                weekStat("العادات", "\(overview.habitCompletions)", icon: "checkmark.circle.fill")
                weekStat("المهام", "\(overview.completedTasks)", icon: "checklist")
                weekStat("الأهداف", "\(overview.completedGoals)", icon: "target")
                weekStat("التركيز", overview.totalFocusMinutes.map { "\($0) د" } ?? "—", icon: "timer")
                weekStat("القراءة", "\(overview.readingPages) ص", icon: "books.vertical.fill")
                weekStat("النوم", "\(overview.sleepNights) ليلة", icon: "moon.stars.fill")
            }
            if overview.hasSufficientData {
                Text(overview.achievementSummary)
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                Text("لا توجد بيانات كافية لهذا الأسبوع بعد؛ ستُبنى المراجعة على ما يتم تسجيله.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            if let productivity = report.productivity {
                Text("الإنتاجية: \(productivity.focusSessionsCount) جلسة تركيز · \(productivity.totalFocusMinutes) دقيقة · متأخرة \(productivity.overdueTasksCount)")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            if let balance = report.recoveryAndBalance, balance.hasSufficientData {
                let sleepText = balance.averageSleepMinutes.map { "\($0 / 60)س \($0 % 60)د" } ?? "غير كافٍ"
                Text("التوازن: \(balance.lapseEpisodesCount) انقطاع · \(balance.returnEpisodesCount) عودة · نوم \(sleepText)")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
    }

    @ViewBuilder
    private func weeklyReviewComparison(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            weekSectionTitle("ما تغيّر عن الأسبوع السابق", icon: "arrow.left.arrow.right")
            if let comparison = report.comparison {
                if comparison.isComparable {
                    Text(comparison.summaryText)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    let rawDeltas: [(String, Int?)] = [
                        ("العادات", comparison.habitCompletionsDelta),
                        ("المهام", comparison.completedTasksDelta),
                        ("التركيز", comparison.focusMinutesDelta),
                        ("الأيام النشطة", comparison.activeDaysDelta)
                    ]
                    let deltas: [(String, Int)] = rawDeltas.compactMap { item in
                        item.1.map { (item.0, $0) }
                    }
                    if !deltas.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(deltas, id: \.0) { item in
                                weekDeltaChip(item.0, item.1)
                            }
                        }
                    }
                } else {
                    Text("المقارنة غير متاحة: \(comparison.incomparabilityReason ?? "بيانات الأسبوع السابق غير كافية")")
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                }
            } else {
                Text("لا توجد بيانات كافية لمقارنة موثوقة مع الأسبوع السابق.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
    }

    @ViewBuilder
    private func weeklyReviewImproved(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> some View {
        let items = Array(weeklyImprovementItems(report).prefix(5))
        VStack(alignment: .leading, spacing: 6) {
            weekSectionTitle("ما تحسّن", icon: "arrow.up.right.circle.fill")
            if items.isEmpty {
                Text(report.hasSufficientData
                     ? "لا تغيّرات إيجابية موثوقة مقارنة بالأسبوع السابق."
                     : "بيانات غير كافية لتحديد التحسّن بعد.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(Array(items.enumerated()), id: \.offset) { entry in
                    weekBullet(entry.element, icon: "checkmark.circle.fill", tint: AppColors.emerald)
                }
            }
        }
    }

    @ViewBuilder
    private func weeklyReviewStumbled(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> some View {
        let items = Array(weeklyStumbleItems(report).prefix(5))
        VStack(alignment: .leading, spacing: 6) {
            weekSectionTitle("ما تعثّر", icon: "exclamationmark.triangle.fill")
            if items.isEmpty {
                Text(report.hasSufficientData
                     ? "لم تُرصد تراجعات واضحة في هذا الأسبوع."
                     : "بيانات غير كافية لرصد التعثّر بعد.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(Array(items.enumerated()), id: \.offset) { entry in
                    weekBullet(entry.element, icon: "exclamationmark.circle.fill", tint: AppColors.luminousAmber)
                }
            }
        }
    }

    @ViewBuilder
    private func weeklyReviewWhy(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> some View {
        let lines = weeklyReviewReasonLines(report)
        VStack(alignment: .leading, spacing: 6) {
            weekSectionTitle("لماذا؟", icon: "questionmark.circle")
            if lines.isEmpty {
                Text("البيانات غير كافية لاستنتاج أسباب موثوقة. سجّل أياماً أكثر قبل استخلاص نمط.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(lines) { line in
                    HStack(alignment: .top, spacing: 6) {
                        Text(line.kind.rawValue)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(line.kind.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(line.kind.color.opacity(0.12), in: Capsule())
                        Text(line.text)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func weeklyReviewRecommendations(_ recommendations: [UnifiedRecommendation]) -> some View {
        let _ = recommendationVersion
        let validIDs = Set(habits.map(\.id) + tasks.map(\.id) + goals.map(\.id))
        let visible = RecommendationStateStore.filterVisible(recommendations, validEntityIDs: validIDs)
        let capped = Array(visible.prefix(3))

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                weekSectionTitle("توصيات الأسبوع القادم", icon: "sparkles")
                Spacer()
                Text("حتى 3")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            if capped.isEmpty {
                Text("لا توجد توصيات واضحة حالياً؛ حافظ على أولويتك الحالية.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(capped) { rec in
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

    @ViewBuilder
    private func weeklyReviewCompletionAction(_ overview: WeeklyReviewEngine.WeekOverview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            if let completedAt = weeklyReviewCompletedAt {
                HStack(spacing: 6) {
                    Label(
                        "تمت المراجعة في \(completedAt.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(AppLocale.arabic)))",
                        systemImage: "checkmark.seal.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.emerald)
                    Spacer()
                    Button("إلغاء الإتمام") { unmarkReviewed(overview) }
                        .font(.caption2)
                }
            } else {
                Button {
                    markReviewed(overview)
                } label: {
                    Label("تمت المراجعة", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.colorIdentity.accent)
                Text("يحفظ إتمام مراجعة هذا الأسبوع ويخفيه من لوحة اليوم.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
    }

    private func weekSectionTitle(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.bold))
    }

    private func weekStat(_ title: String, _ value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(theme.colorIdentity.accent)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(AppColors.cardBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func weekDeltaChip(_ label: String, _ value: Int) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
            Text(value > 0 ? "+\(value)" : "\(value)")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(value >= 0 ? AppColors.emerald : AppColors.crimson)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(AppColors.cardBackground, in: Capsule())
    }

    private func weekBullet(_ text: String, icon: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(tint)
                .frame(width: 14)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func weeklyImprovementItems(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> [String] {
        var items: [String] = []
        if let comparison = report.comparison, comparison.isComparable {
            if let delta = comparison.habitCompletionsDelta, delta > 0 {
                items.append("العادات: +\(delta) إنجاز مقارنة بالأسبوع السابق")
            }
            if let delta = comparison.completedTasksDelta, delta > 0 {
                items.append("المهام: +\(delta) مهمة مكتملة")
            }
            if let delta = comparison.focusMinutesDelta, delta > 0 {
                items.append("التركيز: +\(delta) دقيقة")
            }
            if let delta = comparison.activeDaysDelta, delta > 0 {
                items.append("أيام نشطة أكثر بـ \(delta)")
            }
        }
        if let habits = report.habits {
            for habit in habits.recoveredHabits.prefix(2) {
                items.append("تعافت عادة «\(habit.name)» بعد انقطاع")
            }
        }
        if let goals = report.goals {
            for goal in goals.progressingGoals.prefix(2) {
                items.append("هدف «\(goal.title)» يتقدم بوتيرة جيدة")
            }
        }
        if let best = report.insights.bestProgress, !best.isEmpty {
            items.append(best)
        }
        return items
    }

    private func weeklyStumbleItems(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> [String] {
        var items: [String] = []
        if let comparison = report.comparison, comparison.isComparable {
            if let delta = comparison.habitCompletionsDelta, delta < 0 {
                items.append("العادات: \(delta) إنجاز مقارنة بالأسبوع السابق")
            }
            if let delta = comparison.completedTasksDelta, delta < 0 {
                items.append("المهام: \(delta) مهمة مكتملة")
            }
            if let delta = comparison.focusMinutesDelta, delta < 0 {
                items.append("التركيز: \(delta) دقيقة")
            }
            if let delta = comparison.activeDaysDelta, delta < 0 {
                items.append("أيام نشطة أقل بـ \(abs(delta))")
            }
        }
        if let habits = report.habits {
            for habit in habits.decliningHabits.prefix(2) {
                items.append("تراجعت عادة «\(habit.name)»")
            }
        }
        if let goals = report.goals {
            for goal in goals.atRiskGoals.prefix(2) {
                items.append("هدف «\(goal.title)» معرّض للتأخر")
            }
            for goal in goals.stalledOrOverdueGoals.prefix(2) {
                items.append("هدف «\(goal.title)» متوقف أو متأخر")
            }
        }
        if let productivity = report.productivity, productivity.overdueTasksCount > 0 {
            items.append("مهام متأخرة: \(productivity.overdueTasksCount)")
        }
        if let balance = report.recoveryAndBalance {
            if balance.lapseEpisodesCount > 0 {
                items.append("انقطاعات مسجلة: \(balance.lapseEpisodesCount)")
            }
            for indicator in balance.overloadIndicators.prefix(2) {
                items.append(indicator)
            }
        }
        if let blocker = report.insights.biggestVisibleBlocker, !blocker.isEmpty {
            items.append(blocker)
        }
        return items
    }

    private func weeklyReviewReasonLines(_ report: WeeklyReviewEngine.WeeklyReviewReport) -> [WeeklyReviewReasonLine] {
        guard report.hasSufficientData else { return [] }
        let overview = report.overview
        var lines: [WeeklyReviewReasonLine] = [
            WeeklyReviewReasonLine(
                id: "fact-overview",
                kind: .fact,
                text: "\(overview.activeDaysCount) يوم نشط من \(overview.elapsedDays)، مع \(overview.habitCompletions) إنجاز عادة و\(overview.completedTasks) مهمة مكتملة."
            )
        ]
        if let comparison = report.comparison, comparison.isComparable {
            lines.append(WeeklyReviewReasonLine(id: "fact-comparison", kind: .fact, text: comparison.summaryText))
        }
        if let habits = report.habits, let rate = habits.overallAdherenceRate {
            lines.append(WeeklyReviewReasonLine(
                id: "fact-habits",
                kind: .fact,
                text: "الالتزام بالعادات \(Int((rate * 100).rounded()))٪ عبر \(habits.totalExpectedOpportunities) فرصة مجدولة."
            ))
        }
        if let blocker = report.insights.biggestVisibleBlocker, !blocker.isEmpty {
            lines.append(WeeklyReviewReasonLine(id: "inference-blocker", kind: .inference, text: blocker))
        }
        if let pattern = report.insights.recurringPattern, !pattern.isEmpty {
            lines.append(WeeklyReviewReasonLine(id: "inference-pattern", kind: .inference, text: pattern))
        }
        if let balance = report.recoveryAndBalance, !balance.overloadIndicators.isEmpty {
            lines.append(WeeklyReviewReasonLine(
                id: "possibility-overload",
                kind: .possibility,
                text: balance.overloadIndicators.prefix(2).joined(separator: " · ")
            ))
        }
        if let opportunity = report.insights.improvementOpportunity, !opportunity.isEmpty {
            lines.append(WeeklyReviewReasonLine(id: "possibility-opportunity", kind: .possibility, text: opportunity))
        }
        return lines
    }

    private func refreshWeeklyReviewState() {
        let weekStart = weeklyReviewPresentation.report.overview.weekStart
        weeklyReviewCompletedAt = AnalyticsCenterEngine.reviewCompletionDate(forWeekStarting: weekStart)
        reviewCompletions = AnalyticsCenterEngine.loadReviewCompletions()
        savedReviews = AnalyticsCenterEngine.loadReviews()
    }

    private func markReviewed(_ overview: WeeklyReviewEngine.WeekOverview) {
        let now = Date.now
        AnalyticsCenterEngine.markWeekReviewed(overview.weekStart, at: now)
        weeklyReviewCompletedAt = now
        reviewCompletions = AnalyticsCenterEngine.loadReviewCompletions()
        weeklyReviewDismissedWeek = AnalyticsCenterEngine.weekKey(for: now)
        presentationStore.invalidateAll()
    }

    private func unmarkReviewed(_ overview: WeeklyReviewEngine.WeekOverview) {
        AnalyticsCenterEngine.unmarkWeekReviewed(overview.weekStart)
        weeklyReviewCompletedAt = nil
        reviewCompletions = AnalyticsCenterEngine.loadReviewCompletions()
        if weeklyReviewDismissedWeek == AnalyticsCenterEngine.weekKey(for: .now) {
            weeklyReviewDismissedWeek = ""
        }
        presentationStore.invalidateAll()
    }

    private var domainsGrid: some View {
        let snap = snapshot
        let hasGoals = snap.activeGoalsCount + snap.completedGoalsCount > 0
        return VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack {
                Label("مؤشرات المجالات", systemImage: "square.grid.2x2.fill")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("حقيقة مسجلة")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.emerald)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppColors.emerald.opacity(0.12), in: Capsule())
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
            metricCard(
                title: "العادات",
                value: snap.habitExpectedOpportunities > 0 ? "\(Int((snap.habitCompletionRate * 100).rounded()))٪" : "—",
                subtitle: snap.habitExpectedOpportunities > 0 ? "\(snap.habitCompletedLogs) من \(snap.habitExpectedOpportunities) مجدولة" : "بيانات غير كافية في النطاق",
                icon: "checkmark.circle.fill",
                tint: AppColors.emerald
            )
            metricCard(
                title: "المهام",
                value: snap.tasksTotal > 0 ? "\(snap.tasksDone)/\(snap.tasksTotal)" : "—",
                subtitle: snap.tasksTotal == 0 ? "لا مهام في النطاق" : (snap.overdueTasksCount > 0 ? "متأخرة: \(snap.overdueTasksCount)" : "لا مهام متأخرة"),
                icon: "checklist",
                tint: theme.colorIdentity.accent
            )
            metricCard(
                title: "الأهداف",
                value: hasGoals ? "\(Int((snap.averageGoalProgress * 100).rounded()))٪" : "—",
                subtitle: hasGoals ? "\(snap.activeGoalsCount) نشطة · \(snap.completedGoalsCount) مكتملة" : "لا أهداف مسجلة",
                icon: "target",
                tint: AppColors.electricIndigo
            )
            metricCard(
                title: "النوم",
                value: snap.averageSleepMinutes.map { "\($0 / 60)س \($0 % 60)د" } ?? "—",
                subtitle: "\(snap.sleepLogsCount) ليالٍ · \(snap.sleepTargetMetCount) حققت الهدف",
                icon: "moon.stars.fill",
                tint: AppColors.brightTeal
            )
            metricCard(
                title: "المالية",
                value: FinanceAnalyticsEngine.formattedAmount(snap.netCashFlow),
                subtitle: "دخل \(FinanceAnalyticsEngine.formattedAmount(snap.confirmedIncome))",
                icon: "banknote.fill",
                tint: snap.netCashFlow >= 0 ? AppColors.emerald : AppColors.crimson
            )
            metricCard(
                title: "المعرفة والقراءة",
                value: "\(snap.readingPages) ص",
                subtitle: "\(snap.completedCourseLessons) درس · \(snap.knowledgeEntriesCount) بطاقة",
                icon: "books.vertical.fill",
                tint: AppColors.luminousAmber
            )
            }
        }
    }

    private func metricCard(title: String, value: String, subtitle: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
            }
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 12, cornerRadius: 16)
    }

    private var reflectionObstaclesCard: some View {
        let days = max(1, snapshot.dayCount)
        let topReasons = ExecutionReflectionStore.reasonFrequency(withinDays: days, asOf: snapshot.endDay)
        let recentNotes = ExecutionReflectionStore.loadAll()
            .filter { $0.dayKey >= snapshot.startDay.rawValue && $0.dayKey <= snapshot.endDay.rawValue }
            .prefix(4)

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label("أسباب التعثر والملاحظات", systemImage: "text.bubble")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("حقيقة مسجلة")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.emerald)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppColors.emerald.opacity(0.12), in: Capsule())
            }

            if topReasons.isEmpty && recentNotes.isEmpty {
                Text("لا توجد أسباب تعثر أو تأجيل مسجلة في هذا النطاق. يمكنك تسجيلها من المهام أو العادات أو الأهداف عند الحاجة.")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                if !topReasons.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(topReasons.prefix(5), id: \.reason) { item in
                                HStack(spacing: 4) {
                                    Text(item.reason.title())
                                        .font(.caption2.weight(.semibold))
                                    Text("\(item.count)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(theme.colorIdentity.accent)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(AppColors.cardBackground, in: Capsule())
                                .overlay {
                                    Capsule().strokeBorder(AppColors.cardStroke, lineWidth: 0.8)
                                }
                            }
                        }
                    }
                }

                ForEach(Array(recentNotes)) { entry in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: entry.state.systemImage)
                            .font(.caption)
                            .foregroundStyle(AppColors.luminousAmber)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("\(entry.domain.title()) · \(entry.state.title())")
                                    .font(.caption.weight(.semibold))
                                Text(entry.dayKey)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            if !entry.presetReasons.isEmpty {
                                Text(entry.presetReasons.map { $0.title() }.joined(separator: " · "))
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                            if !entry.note.isEmpty {
                                Text(entry.note)
                                    .font(.caption2)
                                    .foregroundStyle(Color.primary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }

    private var suggestionsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label("اقتراحات المراجعة (غير تلقائية)", systemImage: "lightbulb.max.fill")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("تقدير تحليلي · اختيارية")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppColors.luminousAmber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppColors.luminousAmber.opacity(0.12), in: Capsule())
            }

            ForEach(snapshot.suggestions) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.systemImage)
                        .font(.subheadline)
                        .foregroundStyle(theme.colorIdentity.accent)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(item.domain) · \(item.title)")
                            .font(.caption.weight(.bold))
                        Text(item.detail)
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }

    private var reviewsHistoryCard: some View {
        let recentCompletions = Array(
            reviewCompletions.sorted { $0.value > $1.value }.prefix(3)
        )
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label("سجل المراجعات المحفوظة", systemImage: "doc.text.magnifyingglass")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button("إضافة مراجعة") { showsReviewSheet = true }
                    .font(.caption.weight(.semibold))
            }

            if savedReviews.isEmpty && recentCompletions.isEmpty {
                Text("لم تحفظ أي مراجعة بعد. اضغط «مراجعة الفترة» لتدوين إنجازاتك وأولوياتك.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
            } else if !savedReviews.isEmpty {
                ForEach(Array(savedReviews.prefix(5)), id: \WeeklyReviewEntry.id) { review in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(review.periodTitle)
                                .font(.caption.weight(.bold))
                            Spacer()
                            Text("الطاقة \(review.energyRating)/5")
                                .font(.caption2)
                                .foregroundStyle(theme.colorIdentity.accent)
                        }
                        if !review.wins.isEmpty {
                            Text("إنجازات: \(review.wins)")
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        if !review.nextFocus.isEmpty {
                            Text("التركيز القادم: \(review.nextFocus)")
                                .font(.caption2)
                                .foregroundStyle(Color.primary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            if !recentCompletions.isEmpty {
                if !savedReviews.isEmpty {
                    Divider()
                }
                Text("إتمام المراجعة الأسبوعية")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.secondaryText)
                ForEach(recentCompletions, id: \.key) { item in
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption2)
                            .foregroundStyle(AppColors.emerald)
                        Text("أسبوع \(item.key)")
                            .font(.caption2)
                        Spacer()
                        Text(item.value.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.arabic)))
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }
        }
        .appCard(padding: 14, cornerRadius: 18)
    }
}

private enum WeeklyReviewReasonKind: String {
    case fact = "حقيقة"
    case inference = "استنتاج"
    case possibility = "احتمال"

    var color: Color {
        switch self {
        case .fact:        return AppColors.emerald
        case .inference:   return AppColors.luminousAmber
        case .possibility: return AppColors.secondaryText
        }
    }
}

private struct WeeklyReviewReasonLine: Identifiable {
    let id: String
    let kind: WeeklyReviewReasonKind
    let text: String
}

private struct WeeklyReviewEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let periodTitle: String
    let periodKey: String
    let onSave: () -> Void

    @State private var energyRating = 4
    @State private var wins = ""
    @State private var challenges = ""
    @State private var nextFocus = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("تقييم الفترة (\(periodTitle))") {
                    Stepper("مستوى الطاقة: \(energyRating) من 5", value: $energyRating, in: 1...5)
                }
                Section("التأمل الأسبوعي / الشهري") {
                    TextField("أبرز ما نجح في هذه الفترة", text: $wins, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("تحديات أو عقبات واجهتها", text: $challenges, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("الأولوية الأهم للفترة القادمة", text: $nextFocus, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("مراجعة الفترة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let entry = WeeklyReviewEntry(
                            periodKey: periodKey,
                            periodTitle: periodTitle,
                            energyRating: energyRating,
                            wins: wins.trimmingCharacters(in: .whitespacesAndNewlines),
                            challenges: challenges.trimmingCharacters(in: .whitespacesAndNewlines),
                            nextFocus: nextFocus.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        AnalyticsCenterEngine.saveReview(entry)
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}
