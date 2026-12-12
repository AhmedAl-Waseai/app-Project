import Foundation

/// محرك المراجعة الأسبوعية الذكية (Phase 1C-D).
///
/// محرك حتمي للقراءة فقط يعيد استخدام:
/// - `ActivityProgressEngine` (`ActivityLedgerPersistence` و`ActivityHistoryAggregator`)
/// - `HabitSmartEngine`
/// - `HabitRecoveryEngine`
/// - `GoalIntelligenceEngine`
/// - `SleepAnalyticsService` و`SleepCalculationService`
/// - `WellbeingIntelligenceEngine` و`LibraryPersistence` و`AdhkarHistoryStore` و`GoalRoutinePersistence`
///
/// لا ينشئ مخازن موازية، ولا يغيّر Schema، ولا يلمس XP أو Streak، ولا يطبّق التوصيات تلقائياً.
@MainActor
enum WeeklyReviewEngine {

    // MARK: - أنواع التقرير (Sections A–F + Comparison + Recommendations)

    struct WeekOverview: Equatable, Sendable {
        let weekStart: DayKey
        let weekEnd: DayKey
        let effectiveEndDay: DayKey
        let isPartialWeek: Bool
        let elapsedDays: Int
        let activeDaysCount: Int
        let totalUniqueEvents: Int
        let habitCompletions: Int
        let completedTasks: Int
        let completedGoals: Int
        let totalFocusMinutes: Int?
        let readingPages: Int
        let adhkarSessions: Int
        let sleepNights: Int
        let achievementSummary: String
        let hasSufficientData: Bool
    }

    struct WeekOverWeekComparison: Equatable, Sendable {
        let previousWeekStart: DayKey
        let previousWeekEnd: DayKey
        let isComparable: Bool
        let incomparabilityReason: String?
        let comparedDaysCount: Int
        let habitCompletionsDelta: Int?
        let completedTasksDelta: Int?
        let focusMinutesDelta: Int?
        let activeDaysDelta: Int?
        let summaryText: String
    }

    struct HabitWeeklyItem: Identifiable, Equatable, Sendable {
        let id: UUID
        let name: String
        let expectedOpportunities: Int
        let completedCount: Int
        let adherenceRate: Double
        let recoveryState: HabitRecoveryEngine.RecoveryState
        let isFlexibleWeekly: Bool
    }

    struct HabitReviewSection: Equatable, Sendable {
        let consistentHabits: [HabitWeeklyItem]
        let decliningHabits: [HabitWeeklyItem]
        let recoveredHabits: [HabitWeeklyItem]
        let totalExpectedOpportunities: Int
        let totalCompletedOpportunities: Int
        let overallAdherenceRate: Double?
        let hasSufficientData: Bool
    }

    struct GoalWeeklyItem: Identifiable, Equatable, Sendable {
        let id: UUID
        let title: String
        let state: GoalIntelligenceEngine.GoalHealthState
        let actualProgress: Double?
        let expectedProgress: Double?
        let nextMilestoneTitle: String?
        let overdueTasksCount: Int
    }

    struct GoalReviewSection: Equatable, Sendable {
        let progressingGoals: [GoalWeeklyItem]
        let atRiskGoals: [GoalWeeklyItem]
        let stalledOrOverdueGoals: [GoalWeeklyItem]
        let upcomingMilestones: [String]
        let hasSufficientData: Bool
    }

    struct DailyActivityCount: Identifiable, Equatable, Sendable {
        var id: String { day.rawValue }
        let day: DayKey
        let eventCount: Int
        let focusMinutes: Int
        let completedTasks: Int
        let habitCompletions: Int
    }

    struct RepeatedActivityItem: Equatable, Sendable {
        let title: String
        let domain: ActivityDomain
        let count: Int
    }

    struct ProductivityReviewSection: Equatable, Sendable {
        let focusSessionsCount: Int
        let totalFocusMinutes: Int
        let dailyDistribution: [DailyActivityCount]
        let topRepeatedActivities: [RepeatedActivityItem]
        let completedTasksCount: Int
        let overdueTasksCount: Int
    }

    struct RecoveryAndBalanceSection: Equatable, Sendable {
        let lapseEpisodesCount: Int
        let returnEpisodesCount: Int
        let sleepNightsLogged: Int
        let averageSleepMinutes: Int?
        let sleepRegularityPercent: Int?
        let overloadIndicators: [String]
        let hasSufficientData: Bool
    }

    struct WeeklyInsightsSection: Equatable, Sendable {
        let bestProgress: String?
        let biggestVisibleBlocker: String?
        let recurringPattern: String?
        let improvementOpportunity: String?
        let topPriorityRecommendationTitle: String?
        let hasSufficientData: Bool
    }

    struct WeeklyRecommendation: Identifiable, Equatable, Sendable {
        enum Priority: String, Equatable, Sendable {
            case primary
            case secondary
        }

        enum Confidence: String, Equatable, Sendable {
            case high
            case medium
            case low
        }

        enum EvidenceBasis: String, Equatable, Sendable {
            case observedFact
            case heuristicEstimate
        }

        let id: String
        let title: String
        let reason: String
        let evidence: String
        let priority: Priority
        let suggestedAction: String
        let confidence: Confidence
        let basis: EvidenceBasis
        let isOptionalRecommendation: Bool
    }

    struct WeeklyReviewReport: Equatable, Sendable {
        let overview: WeekOverview
        let comparison: WeekOverWeekComparison?
        let habits: HabitReviewSection?
        let goals: GoalReviewSection?
        let productivity: ProductivityReviewSection?
        let recoveryAndBalance: RecoveryAndBalanceSection?
        let insights: WeeklyInsightsSection
        let recommendations: [WeeklyRecommendation]
        let hasSufficientData: Bool
        let isHeuristicEstimate: Bool
    }

    // MARK: - حساب حدود الأسبوع وفق التقويم

    /// يحسب بداية ونهاية الأسبوع الذي يحتوي على `day` مع احترام `calendar.firstWeekday`.
    static func weekRange(
        containing day: DayKey,
        calendar: Calendar = .gregorian()
    ) -> (start: DayKey, end: DayKey) {
        let offset = (day.weekday - calendar.firstWeekday + 7) % 7
        let start = day.adding(days: -offset)
        let end = start.adding(days: 6)
        return (start, end)
    }

    /// يحسب نطاق الأسبوع السابق مباشرة قبل `weekStart`.
    static func previousWeekRange(before weekStart: DayKey) -> (start: DayKey, end: DayKey) {
        let prevEnd = weekStart.adding(days: -1)
        let prevStart = weekStart.adding(days: -7)
        return (prevStart, prevEnd)
    }

    // MARK: - واجهات التحليل

    /// يحلل الأسبوع الذي يحتوي على `date` ويقارنه بالأسبوع السابق عند توافر شروط التكافؤ.
    static func analyze(
        weekContaining date: Date = .now,
        habits: [Habit] = [],
        tasks: [DailyTask] = [],
        goals: [Goal] = [],
        links: [GoalTaskLink] = [],
        sleepLogs: [SleepLog] = [],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard,
        includePreviousWeekComparison: Bool = true
    ) -> WeeklyReviewReport {
        let targetDay = DayKey(date: date, calendar: calendar)
        let range = weekRange(containing: targetDay, calendar: calendar)
        return analyze(
            startDay: range.start,
            endDay: range.end,
            habits: habits,
            tasks: tasks,
            goals: goals,
            links: links,
            sleepLogs: sleepLogs,
            now: now,
            calendar: calendar,
            defaults: defaults,
            includePreviousWeekComparison: includePreviousWeekComparison
        )
    }

    /// يحلل أسبوعاً محدداً (`startDay...endDay`) بشكل حتمي للقراءة فقط.
    static func analyze(
        startDay: DayKey,
        endDay: DayKey,
        habits: [Habit] = [],
        tasks: [DailyTask] = [],
        goals: [Goal] = [],
        links: [GoalTaskLink] = [],
        sleepLogs: [SleepLog] = [],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard,
        includePreviousWeekComparison: Bool = true
    ) -> WeeklyReviewReport {
        let orderedStart = min(startDay, endDay)
        let orderedEnd = max(startDay, endDay)
        let todayKey = DayKey(date: now, calendar: calendar)

        let isPartialWeek = orderedStart <= todayKey && todayKey < orderedEnd
        let effectiveEnd = isPartialWeek ? todayKey : orderedEnd
        let elapsedDays = max(1, orderedStart.distance(to: effectiveEnd) + 1)

        // 1. تجميع الأحداث الفريدة (مع منع تكرار نفس eventKey)
        let uniqueWeekEvents = deduplicatedEvents(from: orderedStart, to: effectiveEnd, defaults: defaults)
        let historical = ActivityHistoryAggregator.summarize(
            from: orderedStart,
            to: effectiveEnd,
            habits: habits,
            tasks: tasks,
            goals: goals,
            sleepLogs: sleepLogs,
            defaults: defaults
        )

        let focusSessionsAll = WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
        let validKeys = Set(DayKey.sequence(from: orderedStart, to: effectiveEnd).map(\.rawValue))
        let weekFocusSessions = focusSessionsAll.filter { validKeys.contains($0.dayKey) }
        let weekFocusMinutes = weekFocusSessions.reduce(0) { $0 + $1.durationMinutes }

        // 2. حساب الأيام النشطة الفعلية عبر جميع المصادر (SSOT + السجل الفريد)
        let activeDaysCount = computeActiveDaysCount(
            from: orderedStart,
            to: effectiveEnd,
            uniqueEvents: uniqueWeekEvents,
            habits: habits,
            tasks: tasks,
            focusSessions: weekFocusSessions,
            sleepLogs: sleepLogs,
            calendar: calendar,
            defaults: defaults
        )

        let hasAnyOverviewData = activeDaysCount > 0
            || historical.habitCompletions > 0
            || historical.completedTasks > 0
            || historical.completedGoals > 0
            || historical.readingPages > 0
            || historical.focusMinutes > 0
            || historical.sleepNights > 0

        let achievementSummary: String = {
            guard hasAnyOverviewData else {
                return "لا توجد أنشطة مسجلة في هذا الأسبوع حتى الآن."
            }
            var parts: [String] = []
            if historical.habitCompletions > 0 { parts.append("\(historical.habitCompletions) إنجاز عادة") }
            if historical.completedTasks > 0 { parts.append("\(historical.completedTasks) مهمة مكتملة") }
            if historical.completedGoals > 0 { parts.append("\(historical.completedGoals) هدف مكتمل") }
            if weekFocusMinutes > 0 { parts.append("\(weekFocusMinutes) دقيقة تركيز") }
            if historical.readingPages > 0 { parts.append("\(historical.readingPages) صفحة قراءة") }
            if parts.isEmpty {
                return "تم تسجيل نشاط في \(activeDaysCount) أيام خلال هذا الأسبوع."
            }
            return parts.joined(separator: " · ")
        }()

        let overview = WeekOverview(
            weekStart: orderedStart,
            weekEnd: orderedEnd,
            effectiveEndDay: effectiveEnd,
            isPartialWeek: isPartialWeek,
            elapsedDays: elapsedDays,
            activeDaysCount: activeDaysCount,
            totalUniqueEvents: uniqueWeekEvents.count,
            habitCompletions: historical.habitCompletions,
            completedTasks: historical.completedTasks,
            completedGoals: historical.completedGoals,
            totalFocusMinutes: weekFocusSessions.isEmpty ? nil : weekFocusMinutes,
            readingPages: historical.readingPages,
            adhkarSessions: historical.adhkarSessions,
            sleepNights: historical.sleepNights,
            achievementSummary: achievementSummary,
            hasSufficientData: hasAnyOverviewData
        )

        // 3. تقييم العادات والتعافي في تمريرة واحدة عبر HabitRecoveryCoordinator (Phase 3C/3E)
        let habitSnapshots = HabitRecoveryCoordinator.evaluateAll(
            habits: habits,
            today: effectiveEnd,
            calendar: calendar,
            defaults: defaults,
            now: now
        )

        // 4. مراجعة العادات (القسم B)
        let habitSection = buildHabitSection(
            habits: habits,
            habitSnapshots: habitSnapshots,
            weekStart: orderedStart,
            effectiveEnd: effectiveEnd,
            calendar: calendar,
            defaults: defaults
        )

        // 5. مراجعة الأهداف (القسم C)
        let effectiveNow: Date = {
            if isPartialWeek { return now }
            return calendar.date(bySettingHour: 23, minute: 59, second: 0, of: effectiveEnd.date()) ?? effectiveEnd.date()
        }()
        let goalSection = buildGoalSection(
            goals: goals,
            tasks: tasks,
            links: links,
            habits: habits,
            habitSnapshots: habitSnapshots,
            now: effectiveNow,
            calendar: calendar,
            defaults: defaults
        )

        // 6. مراجعة الإنتاجية والتركيز (القسم D)
        let productivitySection = buildProductivitySection(
            startDay: orderedStart,
            effectiveEnd: effectiveEnd,
            uniqueEvents: uniqueWeekEvents,
            habits: habits,
            tasks: tasks,
            focusSessions: weekFocusSessions,
            now: effectiveNow,
            calendar: calendar
        )

        // 7. التعافي والتوازن (القسم E)
        let recoverySection = buildRecoveryAndBalanceSection(
            habits: habits,
            habitSnapshots: habitSnapshots,
            habitSection: habitSection,
            goalSection: goalSection,
            productivitySection: productivitySection,
            sleepLogs: sleepLogs,
            validDayKeys: validKeys,
            effectiveEnd: effectiveEnd,
            calendar: calendar,
            defaults: defaults
        )

        // 7. مقارنة أسبوع بأسبوع (عند الطلب وتوافر التكافؤ)
        let comparison: WeekOverWeekComparison? = includePreviousWeekComparison
            ? compare(
                currentStart: orderedStart,
                currentEnd: orderedEnd,
                effectiveCurrentEnd: effectiveEnd,
                isPartialCurrentWeek: isPartialWeek,
                habits: habits,
                tasks: tasks,
                goals: goals,
                sleepLogs: sleepLogs,
                calendar: calendar,
                defaults: defaults
            )
            : nil

        // 8. التوصيات الذكية (بحد أقصى 3، واحدة منها primary فقط)
        let recommendations = buildRecommendations(
            overview: overview,
            habitSection: habitSection,
            goalSection: goalSection,
            productivitySection: productivitySection,
            recoverySection: recoverySection
        )

        // 9. الاستنتاجات الأسبوعية (القسم F)
        let insights = buildInsightsSection(
            overview: overview,
            habitSection: habitSection,
            goalSection: goalSection,
            productivitySection: productivitySection,
            recoverySection: recoverySection,
            recommendations: recommendations
        )

        let hasSufficientData = overview.hasSufficientData
            || (habitSection?.hasSufficientData == true)
            || (goalSection?.hasSufficientData == true)

        return WeeklyReviewReport(
            overview: overview,
            comparison: comparison,
            habits: habitSection,
            goals: goalSection,
            productivity: productivitySection,
            recoveryAndBalance: recoverySection,
            insights: insights,
            recommendations: recommendations,
            hasSufficientData: hasSufficientData,
            isHeuristicEstimate: true
        )
    }

    /// يقارن بين فترتين أسبوعيتين مع منع مقارنة فترات غير متكافئة أو تفتقر إلى البيانات.
    static func compare(
        currentStart: DayKey,
        currentEnd: DayKey,
        previousStart: DayKey? = nil,
        previousEnd: DayKey? = nil,
        effectiveCurrentEnd: DayKey? = nil,
        isPartialCurrentWeek: Bool = false,
        habits: [Habit] = [],
        tasks: [DailyTask] = [],
        goals: [Goal] = [],
        sleepLogs: [SleepLog] = [],
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> WeekOverWeekComparison {
        let prevRange: (start: DayKey, end: DayKey)
        if let pStart = previousStart, let pEnd = previousEnd {
            prevRange = (min(pStart, pEnd), max(pStart, pEnd))
        } else {
            prevRange = previousWeekRange(before: currentStart)
        }

        let resolvedCurrentEnd = effectiveCurrentEnd ?? currentEnd
        let currentSpan = max(1, currentStart.distance(to: resolvedCurrentEnd) + 1)
        let previousSpan = max(1, prevRange.start.distance(to: prevRange.end) + 1)

        // إذا كانت الفترة الحالية جزئية (< 3 أيام) أو هناك عدم تكافؤ صريح في طول الفترتين الممررتين
        if isPartialCurrentWeek && currentSpan < 3 {
            return WeekOverWeekComparison(
                previousWeekStart: prevRange.start,
                previousWeekEnd: prevRange.end,
                isComparable: false,
                incomparabilityReason: "الأسبوع الحالي لا يزال في بدايته (\(currentSpan) أيام فقط) ولا تكفي بياناته لمقارنة عادلة مع الأسبوع السابق.",
                comparedDaysCount: currentSpan,
                habitCompletionsDelta: nil,
                completedTasksDelta: nil,
                focusMinutesDelta: nil,
                activeDaysDelta: nil,
                summaryText: "المقارنة مؤجلة حتى يكتمل 3 أيام على الأقل من الأسبوع الحالي."
            )
        }

        if previousStart != nil && previousEnd != nil && currentSpan != previousSpan {
            return WeekOverWeekComparison(
                previousWeekStart: prevRange.start,
                previousWeekEnd: prevRange.end,
                isComparable: false,
                incomparabilityReason: "لا يمكن مقارنة فترتين مختلفتين في المدة (\(currentSpan) أيام مقابل \(previousSpan) أيام) لتفادي أرقام مضللة.",
                comparedDaysCount: min(currentSpan, previousSpan),
                habitCompletionsDelta: nil,
                completedTasksDelta: nil,
                focusMinutesDelta: nil,
                activeDaysDelta: nil,
                summaryText: "تعذّرت المقارنة لاختلاف عدد أيام الفترتين."
            )
        }

        // عند مقارنة أسبوع جزئي (>= 3 أيام) بالأسبوع السابق، نقارن نفس عدد الأيام المنقضية من بداية الأسبوع
        let alignedPrevEnd = isPartialCurrentWeek
            ? prevRange.start.adding(days: currentSpan - 1)
            : prevRange.end

        let curSummary = ActivityHistoryAggregator.summarize(
            from: currentStart,
            to: resolvedCurrentEnd,
            habits: habits,
            tasks: tasks,
            goals: goals,
            sleepLogs: sleepLogs,
            defaults: defaults
        )
        let prevSummary = ActivityHistoryAggregator.summarize(
            from: prevRange.start,
            to: alignedPrevEnd,
            habits: habits,
            tasks: tasks,
            goals: goals,
            sleepLogs: sleepLogs,
            defaults: defaults
        )

        let focusAll = WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
        let curEvents = deduplicatedEvents(from: currentStart, to: resolvedCurrentEnd, defaults: defaults)
        let prevEvents = deduplicatedEvents(from: prevRange.start, to: alignedPrevEnd, defaults: defaults)

        let curActive = computeActiveDaysCount(
            from: currentStart,
            to: resolvedCurrentEnd,
            uniqueEvents: curEvents,
            habits: habits,
            tasks: tasks,
            focusSessions: focusAll,
            sleepLogs: sleepLogs,
            calendar: calendar,
            defaults: defaults
        )
        let prevActive = computeActiveDaysCount(
            from: prevRange.start,
            to: alignedPrevEnd,
            uniqueEvents: prevEvents,
            habits: habits,
            tasks: tasks,
            focusSessions: focusAll,
            sleepLogs: sleepLogs,
            calendar: calendar,
            defaults: defaults
        )

        let prevHasAnyData = prevActive > 0
            || prevSummary.habitCompletions > 0
            || prevSummary.completedTasks > 0
            || prevSummary.focusMinutes > 0

        guard prevHasAnyData else {
            return WeekOverWeekComparison(
                previousWeekStart: prevRange.start,
                previousWeekEnd: alignedPrevEnd,
                isComparable: false,
                incomparabilityReason: "لا توجد بيانات كافية في الأسبوع السابق للمقارنة.",
                comparedDaysCount: currentSpan,
                habitCompletionsDelta: nil,
                completedTasksDelta: nil,
                focusMinutesDelta: nil,
                activeDaysDelta: nil,
                summaryText: "لا تتوفر بيانات في الأسبوع السابق لعقد مقارنة."
            )
        }

        let habitDelta = curSummary.habitCompletions - prevSummary.habitCompletions
        let taskDelta = curSummary.completedTasks - prevSummary.completedTasks
        let focusDelta = curSummary.focusMinutes - prevSummary.focusMinutes
        let activeDelta = curActive - prevActive

        let label = isPartialCurrentWeek ? "مقارنة أول \(currentSpan) أيام بالأسبوع الماضي" : "مقارنة بالأسبوع الماضي"
        let summaryText = "\(label): العادات (\(signed(habitDelta)))، المهام (\(signed(taskDelta)))، التركيز (\(signed(focusDelta)) د)."

        return WeekOverWeekComparison(
            previousWeekStart: prevRange.start,
            previousWeekEnd: alignedPrevEnd,
            isComparable: true,
            incomparabilityReason: nil,
            comparedDaysCount: currentSpan,
            habitCompletionsDelta: habitDelta,
            completedTasksDelta: taskDelta,
            focusMinutesDelta: focusDelta,
            activeDaysDelta: activeDelta,
            summaryText: summaryText
        )
    }

    // MARK: - بناء الأقسام الداخلية

    private static func buildHabitSection(
        habits: [Habit],
        habitSnapshots: [UUID: HabitGuidanceSnapshot],
        weekStart: DayKey,
        effectiveEnd: DayKey,
        calendar: Calendar,
        defaults: UserDefaults
    ) -> HabitReviewSection? {
        let activeHabits = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        guard !activeHabits.isEmpty else { return nil }

        var consistent: [HabitWeeklyItem] = []
        var declining: [HabitWeeklyItem] = []
        var recovered: [HabitWeeklyItem] = []
        var totalExpected = 0
        var totalDone = 0

        for habit in activeHabits {
            let snap = habitSnapshots[habit.id] ?? HabitRecoveryCoordinator.evaluate(
                habit: habit,
                allHabits: activeHabits,
                today: effectiveEnd,
                calendar: calendar,
                defaults: defaults
            )
            let smart = snap.smartReport
            let recovery = snap.recoveryReport

            var doneInWeek = 0
            var expectedInWeek = 0
            let isFlex: Bool

            if case .flexibleWeekly(let weeklyTarget) = smart.schedule.kind {
                isFlex = true
                var activeDays = 0
                var cursor = weekStart
                while cursor <= effectiveEnd {
                    if habit.existed(on: cursor) && !habit.isPaused(on: cursor) {
                        activeDays += 1
                        if habit.isCompleted(on: cursor) {
                            doneInWeek += 1
                        }
                    }
                    cursor = cursor.adding(days: 1)
                }
                if activeDays > 0 {
                    let elapsedRatio = Double(activeDays) / 7.0
                    expectedInWeek = max(1, min(weeklyTarget, Int((Double(weeklyTarget) * elapsedRatio).rounded())))
                }
            } else {
                isFlex = false
                var cursor = weekStart
                while cursor <= effectiveEnd {
                    if habit.existed(on: cursor) && !habit.isPaused(on: cursor) && habit.isScheduled(on: cursor) {
                        expectedInWeek += 1
                        if habit.isCompleted(on: cursor) {
                            doneInWeek += 1
                        }
                    }
                    cursor = cursor.adding(days: 1)
                }
            }

            guard expectedInWeek > 0 || doneInWeek > 0 else { continue }
            totalExpected += expectedInWeek
            totalDone += doneInWeek

            let rate = expectedInWeek > 0
                ? min(Double(doneInWeek) / Double(expectedInWeek), 1.0)
                : (doneInWeek > 0 ? 1.0 : 0.0)

            let item = HabitWeeklyItem(
                id: habit.id,
                name: habit.name,
                expectedOpportunities: expectedInWeek,
                completedCount: doneInWeek,
                adherenceRate: rate,
                recoveryState: recovery.state,
                isFlexibleWeekly: isFlex
            )

            if recovery.state == .recovered || recovery.state == .recovering {
                recovered.append(item)
            }
            if rate >= 0.75 {
                consistent.append(item)
            } else if rate < 0.50 || recovery.state == .missed || recovery.state == .recoverySuggested || smart.consistency.trend == .declining {
                declining.append(item)
            }
        }

        let overallRate: Double? = totalExpected > 0
            ? min(Double(totalDone) / Double(totalExpected), 1.0)
            : nil

        return HabitReviewSection(
            consistentHabits: consistent.sorted { $0.adherenceRate > $1.adherenceRate },
            decliningHabits: declining.sorted { $0.adherenceRate < $1.adherenceRate },
            recoveredHabits: recovered,
            totalExpectedOpportunities: totalExpected,
            totalCompletedOpportunities: totalDone,
            overallAdherenceRate: overallRate,
            hasSufficientData: totalExpected > 0
        )
    }

    private static func buildGoalSection(
        goals: [Goal],
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        habitSnapshots: [UUID: HabitGuidanceSnapshot],
        now: Date,
        calendar: Calendar,
        defaults: UserDefaults
    ) -> GoalReviewSection? {
        let activeOrCompleted = goals.filter { !$0.isArchived && !$0.isPaused }
        guard !activeOrCompleted.isEmpty else { return nil }

        var progressing: [GoalWeeklyItem] = []
        var atRisk: [GoalWeeklyItem] = []
        var stalledOrOverdue: [GoalWeeklyItem] = []
        var milestones: [String] = []

        for goal in activeOrCompleted {
            let report = GoalIntelligenceEngine.analyze(
                goal: goal,
                allGoals: goals,
                tasks: tasks,
                links: links,
                habits: habits,
                habitSnapshots: habitSnapshots,
                now: now,
                calendar: calendar,
                defaults: defaults
            )

            let item = GoalWeeklyItem(
                id: goal.id,
                title: goal.title,
                state: report.state,
                actualProgress: report.actualProgress,
                expectedProgress: report.expectedProgress,
                nextMilestoneTitle: report.nextMilestone?.title,
                overdueTasksCount: report.overdueTasks.count
            )

            if let msTitle = report.nextMilestone?.title {
                milestones.append("\(goal.title): \(msTitle)")
            }

            switch report.state {
            case .completed, .onTrack:
                progressing.append(item)
            case .atRisk, .behindSchedule:
                atRisk.append(item)
            case .stalled, .overdue:
                stalledOrOverdue.append(item)
            case .insufficientData, .notStarted, .paused:
                break
            }
        }

        let hasData = !progressing.isEmpty || !atRisk.isEmpty || !stalledOrOverdue.isEmpty || !milestones.isEmpty
        return GoalReviewSection(
            progressingGoals: progressing,
            atRiskGoals: atRisk,
            stalledOrOverdueGoals: stalledOrOverdue,
            upcomingMilestones: milestones,
            hasSufficientData: hasData
        )
    }

    private static func buildProductivitySection(
        startDay: DayKey,
        effectiveEnd: DayKey,
        uniqueEvents: [ActivityEvent],
        habits: [Habit],
        tasks: [DailyTask],
        focusSessions: [FocusSessionRecord],
        now: Date,
        calendar: Calendar
    ) -> ProductivityReviewSection? {
        let weekDays = DayKey.sequence(from: startDay, to: effectiveEnd)
        let focusByDay = Dictionary(grouping: focusSessions, by: \.dayKey)
        let eventsByDay = Dictionary(grouping: uniqueEvents, by: \.dayKey)

        var dailyDist: [DailyActivityCount] = []
        for day in weekDays {
            let dayEvents = eventsByDay[day.rawValue] ?? []
            let dayFocusMins = (focusByDay[day.rawValue] ?? []).reduce(0) { $0 + $1.durationMinutes }
            let dayHabits = habits.reduce(0) { acc, h in acc + (h.isCompleted(on: day) ? 1 : 0) }
            let dayTasks = tasks.filter { task in
                guard task.isDone else { return false }
                let dk = DayKey(date: task.completedAt ?? task.day, calendar: calendar)
                return dk == day
            }.count

            let count = max(dayEvents.count, dayHabits + dayTasks + (focusByDay[day.rawValue]?.count ?? 0))
            dailyDist.append(DailyActivityCount(
                day: day,
                eventCount: count,
                focusMinutes: dayFocusMins,
                completedTasks: dayTasks,
                habitCompletions: dayHabits
            ))
        }

        // الأنشطة الأكثر تكراراً بناءً على الأحداث الفريدة
        var groupedCounts: [String: (title: String, domain: ActivityDomain, count: Int)] = [:]
        for event in uniqueEvents where !event.isPrivate {
            let key = "\(event.domain.rawValue)|\(event.title)"
            var entry = groupedCounts[key] ?? (event.title, event.domain, 0)
            entry.count += 1
            groupedCounts[key] = entry
        }
        let topRepeated = groupedCounts.values
            .filter { $0.count >= 2 }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.title < rhs.title
            }
            .prefix(5)
            .map { RepeatedActivityItem(title: $0.title, domain: $0.domain, count: $0.count) }

        let completedTasksCount = dailyDist.reduce(0) { $0 + $1.completedTasks }
        let overdueTasksCount = tasks.filter { $0.isOverdue(asOf: now, calendar: calendar) }.count
        let totalFocusMinutes = focusSessions.reduce(0) { $0 + $1.durationMinutes }

        let hasAny = !uniqueEvents.isEmpty || !focusSessions.isEmpty || completedTasksCount > 0 || overdueTasksCount > 0
        guard hasAny else { return nil }

        return ProductivityReviewSection(
            focusSessionsCount: focusSessions.count,
            totalFocusMinutes: totalFocusMinutes,
            dailyDistribution: dailyDist,
            topRepeatedActivities: topRepeated,
            completedTasksCount: completedTasksCount,
            overdueTasksCount: overdueTasksCount
        )
    }

    private static func buildRecoveryAndBalanceSection(
        habits: [Habit],
        habitSnapshots: [UUID: HabitGuidanceSnapshot],
        habitSection: HabitReviewSection?,
        goalSection: GoalReviewSection?,
        productivitySection: ProductivityReviewSection?,
        sleepLogs: [SleepLog],
        validDayKeys: Set<String>,
        effectiveEnd: DayKey,
        calendar: Calendar,
        defaults: UserDefaults
    ) -> RecoveryAndBalanceSection? {
        let activeHabits = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }

        var lapseCount = 0
        var returnCount = 0
        for habit in activeHabits {
            let state = habitSnapshots[habit.id]?.recoveryReport.state
                ?? HabitRecoveryEngine.analyze(habit: habit, allHabits: activeHabits, today: effectiveEnd, calendar: calendar, defaults: defaults).state
            switch state {
            case .missed, .recoverySuggested:
                lapseCount += 1
            case .recovering, .recovered:
                returnCount += 1
            default:
                break
            }
        }

        let weekSleep = sleepLogs.filter { validDayKeys.contains($0.dayKey) }
        let sleepAvg: Int? = weekSleep.isEmpty
            ? nil
            : Int((Double(weekSleep.reduce(0) { $0 + $1.durationMinutes }) / Double(weekSleep.count)).rounded())

        let bedRegularity = SleepAnalyticsService.consistencyScore(
            minutes: weekSleep.map { SleepCalculationService.minutesFromMidnight($0.bedtime, calendar: calendar) }
        )

        var indicators: [String] = []
        if let overdue = productivitySection?.overdueTasksCount, overdue >= 4 {
            indicators.append("تراكم \(overdue) مهام متأخرة قد يشير إلى ضغط التزامات.")
        }
        if let stalled = goalSection?.stalledOrOverdueGoals.count, stalled >= 2 {
            indicators.append("\(stalled) أهداف متوقفة أو متجاوزة للموعد تحتاج مراجعة.")
        }
        if let declining = habitSection?.decliningHabits.count, declining >= 3 {
            indicators.append("تراجع الالتزام في \(declining) عادات هذا الأسبوع.")
        }
        if let sleepAvg, sleepAvg < 360 {
            indicators.append("متوسط النوم المسجل (\(sleepAvg / 60)س \(sleepAvg % 60)د) أقل من 6 ساعات.")
        }

        let hasData = lapseCount > 0 || returnCount > 0 || !weekSleep.isEmpty || !indicators.isEmpty
        guard hasData else { return nil }

        return RecoveryAndBalanceSection(
            lapseEpisodesCount: lapseCount,
            returnEpisodesCount: returnCount,
            sleepNightsLogged: weekSleep.count,
            averageSleepMinutes: sleepAvg,
            sleepRegularityPercent: bedRegularity,
            overloadIndicators: indicators,
            hasSufficientData: hasData
        )
    }

    private static func buildRecommendations(
        overview: WeekOverview,
        habitSection: HabitReviewSection?,
        goalSection: GoalReviewSection?,
        productivitySection: ProductivityReviewSection?,
        recoverySection: RecoveryAndBalanceSection?
    ) -> [WeeklyRecommendation] {
        guard overview.hasSufficientData else {
            return [
                WeeklyRecommendation(
                    id: "weekly-rec-start-logging",
                    title: "سجّل أنشطتك لعدة أيام قادمة",
                    reason: "لا توجد بيانات كافية في هذا الأسبوع لبناء توصيات دقيقة.",
                    evidence: "الأيام النشطة المسجلة: \(overview.activeDaysCount)",
                    priority: .primary,
                    suggestedAction: "ابدأ بتسجيل عادة واحدة أو مهمة يومية لبناء صورة أسبوعية واضحة.",
                    confidence: .high,
                    basis: .observedFact,
                    isOptionalRecommendation: true
                )
            ]
        }

        var candidates: [WeeklyRecommendation] = []

        // 1. الأهداف المتوقفة أو المتجاوزة للموعد
        if let stalledGoal = goalSection?.stalledOrOverdueGoals.first {
            candidates.append(WeeklyRecommendation(
                id: "weekly-rec-goal-\(stalledGoal.id.uuidString)",
                title: "أعد تنشيط هدف «\(stalledGoal.title)»",
                reason: "الهدف في حالة \(stalledGoal.state.title) ويحتاج خطوة واضحة أو تعديل الموعد.",
                evidence: "الحالة: \(stalledGoal.state.title)\(stalledGoal.overdueTasksCount > 0 ? " · \(stalledGoal.overdueTasksCount) مهام متأخرة" : "")",
                priority: .secondary,
                suggestedAction: stalledGoal.nextMilestoneTitle.map { "ابدأ بمهمة قصيرة للمرحلة «\($0)»." } ?? "راجع نطاق الهدف وحدد خطوة عملية واحدة للأسبوع القادم.",
                confidence: .high,
                basis: .observedFact,
                isOptionalRecommendation: true
            ))
        }

        // 2. العادات المنقطعة أو المتراجعة
        if let decliningHabit = habitSection?.decliningHabits.first {
            let pct = Int((decliningHabit.adherenceRate * 100).rounded())
            candidates.append(WeeklyRecommendation(
                id: "weekly-rec-habit-\(decliningHabit.id.uuidString)",
                title: "بسّط عادة «\(decliningHabit.name)» بالنسخة المصغرة",
                reason: "انخفض الالتزام بهذه العادة خلال هذا الأسبوع.",
                evidence: "تم إنجاز \(decliningHabit.completedCount) من \(decliningHabit.expectedOpportunities) (\(pct)٪).",
                priority: .secondary,
                suggestedAction: "اعتمد النسخة المصغرة أو جدولة مرنة مؤقتاً لاستعادة الإيقاع دون ضغط.",
                confidence: .high,
                basis: .observedFact,
                isOptionalRecommendation: true
            ))
        }

        // 3. المهام المتأخرة
        if let prod = productivitySection, prod.overdueTasksCount >= 2 {
            candidates.append(WeeklyRecommendation(
                id: "weekly-rec-overdue-tasks",
                title: "صفِّ المهام المتأخرة (\(prod.overdueTasksCount))",
                reason: "تراكم المهام غير المنجزة يرفع العبء الذهني في بداية الأسبوع القادم.",
                evidence: "المهام المتأخرة حالياً: \(prod.overdueTasksCount) مقابل \(prod.completedTasksCount) مكتملة.",
                priority: .secondary,
                suggestedAction: "أعد جدولة المهمتين الأهم ليوم غد وأرشف ما لم يعد أولوية.",
                confidence: .high,
                basis: .observedFact,
                isOptionalRecommendation: true
            ))
        }

        // 4. الأهداف المعرّضة للتأخر
        if let riskGoal = goalSection?.atRiskGoals.first {
            candidates.append(WeeklyRecommendation(
                id: "weekly-rec-risk-goal-\(riskGoal.id.uuidString)",
                title: "ادعم هدف «\(riskGoal.title)» بخطوة أسبوعية",
                reason: "وتيرة الهدف أبطأ قليلاً من الخطة الزمنية.",
                evidence: "الحالة: \(riskGoal.state.title).",
                priority: .secondary,
                suggestedAction: "خصّص جلسة تركيز واحدة هذا الأسبوع للمرحلة التالية من الهدف.",
                confidence: .medium,
                basis: .heuristicEstimate,
                isOptionalRecommendation: true
            ))
        }

        // 5. انتظام النوم إذا كان مسجلاً ومنخفضاً
        if let rec = recoverySection, let reg = rec.sleepRegularityPercent, reg < 65, rec.sleepNightsLogged >= 3 {
            candidates.append(WeeklyRecommendation(
                id: "weekly-rec-sleep-regularity",
                title: "ثبّت وقت النوم والاستيقاظ",
                reason: "تذبذب وقت النوم خلال هذا الأسبوع قد يقلل انتظام الطاقة الصباحية.",
                evidence: "انتظام النوم المسجل: \(reg)٪ عبر \(rec.sleepNightsLogged) ليالٍ.",
                priority: .secondary,
                suggestedAction: "ثبّت نافذة نوم ضمن ±30 دقيقة للأيام الخمسة القادمة.",
                confidence: .medium,
                basis: .observedFact,
                isOptionalRecommendation: true
            ))
        }

        // 6. توصية تعزيزية إذا سار الأسبوع بصورة جيدة دون عوائق كبيرة
        if candidates.isEmpty {
            candidates.append(WeeklyRecommendation(
                id: "weekly-rec-keep-momentum",
                title: "حافظ على نفس الإيقاع في الأسبوع القادم",
                reason: "لم تظهر عوائق حادة في عاداتك أو مهامك المسجلة هذا الأسبوع.",
                evidence: "\(overview.activeDaysCount) أيام نشطة · \(overview.achievementSummary)",
                priority: .primary,
                suggestedAction: "أبقِ التزاماتك الحالية دون زيادة مفاجئة في الحمل.",
                confidence: .medium,
                basis: .observedFact,
                isOptionalRecommendation: true
            ))
        }

        // سقف صارم: 3 توصيات كحد أقصى، وتعيين الأولى فقط كـ primary
        let capped = Array(candidates.prefix(3))
        return capped.enumerated().map { idx, rec in
            WeeklyRecommendation(
                id: rec.id,
                title: rec.title,
                reason: rec.reason,
                evidence: rec.evidence,
                priority: idx == 0 ? .primary : .secondary,
                suggestedAction: rec.suggestedAction,
                confidence: rec.confidence,
                basis: rec.basis,
                isOptionalRecommendation: true
            )
        }
    }

    private static func buildInsightsSection(
        overview: WeekOverview,
        habitSection: HabitReviewSection?,
        goalSection: GoalReviewSection?,
        productivitySection: ProductivityReviewSection?,
        recoverySection: RecoveryAndBalanceSection?,
        recommendations: [WeeklyRecommendation]
    ) -> WeeklyInsightsSection {
        guard overview.hasSufficientData else {
            return WeeklyInsightsSection(
                bestProgress: nil,
                biggestVisibleBlocker: nil,
                recurringPattern: nil,
                improvementOpportunity: nil,
                topPriorityRecommendationTitle: recommendations.first?.title,
                hasSufficientData: false
            )
        }

        let bestProgress: String? = {
            if let topGoal = goalSection?.progressingGoals.first {
                return "هدف «\(topGoal.title)» يسير على المسار."
            }
            if let topHabit = habitSection?.consistentHabits.first {
                let pct = Int((topHabit.adherenceRate * 100).rounded())
                return "أعلى التزام في العادات: «\(topHabit.name)» بنسبة \(pct)٪."
            }
            if let focus = overview.totalFocusMinutes, focus > 0 {
                return "إجمالي تركيز عميق بلغ \(focus) دقيقة."
            }
            return overview.completedTasks > 0 ? "إنجاز \(overview.completedTasks) مهام خلال الأسبوع." : nil
        }()

        let biggestBlocker: String? = {
            if let stalled = goalSection?.stalledOrOverdueGoals.first {
                return "هدف «\(stalled.title)» في حالة \(stalled.state.title)."
            }
            if let prod = productivitySection, prod.overdueTasksCount > 0 {
                return "تراكم \(prod.overdueTasksCount) مهام متأخرة."
            }
            if let declining = habitSection?.decliningHabits.first {
                return "تراجع عادة «\(declining.name)» (\(declining.completedCount)/\(declining.expectedOpportunities))."
            }
            return nil
        }()

        let recurringPattern: String? = {
            if let top = productivitySection?.topRepeatedActivities.first {
                return "أكثر نشاط متكرر: «\(top.title)» (\(top.count) مرات)."
            }
            if let rec = recoverySection, rec.returnEpisodesCount > 0 {
                return "رُصدت \(rec.returnEpisodesCount) حالة عودة ناجحة بعد انقطاع."
            }
            return nil
        }()

        return WeeklyInsightsSection(
            bestProgress: bestProgress,
            biggestVisibleBlocker: biggestBlocker,
            recurringPattern: recurringPattern,
            improvementOpportunity: recommendations.first?.suggestedAction,
            topPriorityRecommendationTitle: recommendations.first?.title,
            hasSufficientData: true
        )
    }

    // MARK: - أدوات مساعدة

    private static func deduplicatedEvents(
        from startDay: DayKey,
        to endDay: DayKey,
        defaults: UserDefaults
    ) -> [ActivityEvent] {
        let validKeys = Set(DayKey.sequence(from: startDay, to: endDay).map(\.rawValue))
        var seenKeys: Set<String> = []
        var result: [ActivityEvent] = []
        for event in ActivityLedgerPersistence.loadEvents(defaults: defaults) {
            guard validKeys.contains(event.dayKey) else { continue }
            if seenKeys.insert(event.eventKey).inserted {
                result.append(event)
            }
        }
        return result
    }

    private static func computeActiveDaysCount(
        from startDay: DayKey,
        to endDay: DayKey,
        uniqueEvents: [ActivityEvent],
        habits: [Habit],
        tasks: [DailyTask],
        focusSessions: [FocusSessionRecord],
        sleepLogs: [SleepLog],
        calendar: Calendar,
        defaults: UserDefaults
    ) -> Int {
        let validKeys = Set(DayKey.sequence(from: startDay, to: endDay).map(\.rawValue))
        var activeKeys: Set<String> = []

        for event in uniqueEvents where !event.isPrivate {
            activeKeys.insert(event.dayKey)
        }
        for habit in habits {
            for log in habit.logs where validKeys.contains(log.dayKey) {
                activeKeys.insert(log.dayKey)
            }
        }
        for task in tasks where task.isDone {
            let dk = DayKey(date: task.completedAt ?? task.day, calendar: calendar)
            if validKeys.contains(dk.rawValue) {
                activeKeys.insert(dk.rawValue)
            }
        }
        for session in focusSessions where validKeys.contains(session.dayKey) {
            activeKeys.insert(session.dayKey)
        }
        for log in sleepLogs where validKeys.contains(log.dayKey) {
            activeKeys.insert(log.dayKey)
        }
        let existingBooks = Set(LibraryPersistence.loadBooks(defaults: defaults).map(\.id))
        for session in LibraryPersistence.loadSessions(defaults: defaults)
            where existingBooks.contains(session.bookID) && validKeys.contains(session.dayKey) {
            activeKeys.insert(session.dayKey)
        }
        for adhkar in AdhkarHistoryStore.loadAll(defaults: defaults)
            where adhkar.isCompleted && validKeys.contains(adhkar.dayKey) {
            activeKeys.insert(adhkar.dayKey)
        }

        return activeKeys.count
    }

    private static func signed(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }

    /// تحويل توصيات المراجعة الأسبوعية إلى النظام الموحد (Phase 3E / 3G) مع إزالة التكرار عبر المحركات.
    static func unifiedRecommendations(
        from report: WeeklyReviewReport,
        observedAt: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [UnifiedRecommendation] {
        let endOfWeek = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: report.overview.weekEnd.date())
        let candidates: [UnifiedRecommendation] = report.recommendations.map { rec in
            let dedupKey: String = {
                if rec.id.hasPrefix("weekly-rec-goal-") {
                    let uuidPart = rec.id.replacingOccurrences(of: "weekly-rec-goal-", with: "")
                    return "goal:\(uuidPart):resumeStalledGoal"
                }
                if rec.id.hasPrefix("weekly-rec-risk-goal-") {
                    let uuidPart = rec.id.replacingOccurrences(of: "weekly-rec-risk-goal-", with: "")
                    return "goal:\(uuidPart):reviewDeadline"
                }
                if rec.id.hasPrefix("weekly-rec-habit-") {
                    let uuidPart = rec.id.replacingOccurrences(of: "weekly-rec-habit-", with: "")
                    return "habit:\(uuidPart):recovery"
                }
                return rec.id
            }()
            let category: RecommendationCategory = {
                if rec.id.contains("goal") { return .goal }
                if rec.id.contains("habit") { return .habit }
                if rec.id.contains("sleep") { return .sleep }
                return .review
            }()
            let targetEntityID: UUID? = {
                if rec.id.hasPrefix("weekly-rec-goal-") {
                    return UUID(uuidString: rec.id.replacingOccurrences(of: "weekly-rec-goal-", with: ""))
                }
                if rec.id.hasPrefix("weekly-rec-risk-goal-") {
                    return UUID(uuidString: rec.id.replacingOccurrences(of: "weekly-rec-risk-goal-", with: ""))
                }
                if rec.id.hasPrefix("weekly-rec-habit-") {
                    return UUID(uuidString: rec.id.replacingOccurrences(of: "weekly-rec-habit-", with: ""))
                }
                return nil
            }()
            let priority: RecommendationPriority = !report.hasSufficientData
                ? .low
                : (rec.priority == .primary ? .primary : .secondary)
            let confidence: RecommendationConfidence = {
                switch rec.confidence {
                case .high:   return .high
                case .medium: return .medium
                case .low:    return .low
                }
            }()
            let basis: RecommendationBasis = rec.basis == .observedFact ? .observedFact : .heuristicEstimate
            return UnifiedRecommendation(
                id: rec.id,
                dedupKey: dedupKey,
                sourceEngine: .weeklyReview,
                category: category,
                title: rec.title,
                explanation: rec.reason,
                evidence: rec.evidence,
                priority: priority,
                confidence: confidence,
                dataSufficiency: report.hasSufficientData ? .sufficient : .insufficient,
                basis: basis,
                suggestedAction: rec.suggestedAction,
                targetEntityID: targetEntityID,
                observedContext: .weeklyReview,
                observedAt: observedAt,
                validUntil: endOfWeek,
                timeWindowLabel: "الأسبوع الحالي",
                priorityReason: report.hasSufficientData ? "الأبرز تأثيراً في ملخص الأسبوع" : "بيانات الأسبوع غير كافية بعد",
                invalidationCondition: "تتحدث بنهاية الأسبوع أو عند تسجيل أنشطة جديدة"
            )
        }
        return RecommendationAggregator.aggregate(candidates, for: .weeklyReview, asOf: observedAt, maxCount: 3)
    }
}
