import Foundation

/// نطاقات التحليل الموحد (يوم / أسبوع / شهر / سنة / مخصص).
nonisolated enum AnalyticsPeriod: Equatable, Hashable, Sendable {
    case day
    case week
    case month
    case year
    case custom(start: DayKey, end: DayKey)

    var title: String {
        switch self {
        case .day: "اليوم"
        case .week: "الأسبوع"
        case .month: "الشهر"
        case .year: "السنة"
        case .custom: "مخصص"
        }
    }

    func resolvedRange(asOf today: DayKey = DayKey.today(calendar: .gregorian())) -> (start: DayKey, end: DayKey) {
        switch self {
        case .day:
            return (today, today)
        case .week:
            return (today.adding(days: -6), today)
        case .month:
            return (today.adding(days: -29), today)
        case .year:
            return (today.adding(days: -364), today)
        case .custom(let start, let end):
            return start <= end ? (start, end) : (end, start)
        }
    }
}

/// اقتراح مراجعة غير تلقائي (يُعرض للمستخدم ليقرر تطبيقه أو تجاهله).
nonisolated struct ReviewSuggestion: Identifiable, Equatable, Sendable {
    let id: String
    let domain: String
    let title: String
    let detail: String
    let systemImage: String
}

/// لقطة التحليلات الموحدة عبر جميع مجالات الحياة.
nonisolated struct UnifiedAnalyticsSnapshot: Equatable, Sendable {
    let startDay: DayKey
    let endDay: DayKey
    let dayCount: Int

    // العادات
    let activeHabitsCount: Int
    let habitExpectedOpportunities: Int
    let habitCompletedLogs: Int
    let habitCompletionRate: Double

    // المهام
    let tasksTotal: Int
    let tasksDone: Int
    let overdueTasksCount: Int
    let taskCompletionRate: Double

    // الأهداف
    let activeGoalsCount: Int
    let completedGoalsCount: Int
    let averageGoalProgress: Double

    // النوم
    let sleepLogsCount: Int
    let averageSleepMinutes: Int?
    let sleepTargetMetCount: Int

    // المالية
    let confirmedIncome: Double
    let totalExpenses: Double
    let netCashFlow: Double

    // القراءة والتعلّم
    let readingPages: Int
    let readingMinutes: Int
    let completedCourseLessons: Int
    let knowledgeEntriesCount: Int

    let suggestions: [ReviewSuggestion]
}

/// سجل المراجعة الأسبوعية أو الشهرية المحفوظ.
nonisolated struct WeeklyReviewEntry: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var periodKey: String
    var periodTitle: String
    var energyRating: Int = 3
    var wins: String = ""
    var challenges: String = ""
    var nextFocus: String = ""
    var savedAt: Date = .now
}

/// مخزن ومحرّك التحليلات الموحدة والمراجعة الأسبوعية.
nonisolated enum AnalyticsCenterEngine {
    static let reviewsStorageKey = "personalos.analytics.reviews.v1"
    /// حالة إتمام المراجعة الأسبوعية لكل أسبوع (مفتاح = بداية الأسبوع).
    static let reviewCompletionsStorageKey = "personalos.analytics.reviewCompletions.v1"

    static func loadReviews(defaults: UserDefaults = .standard) -> [WeeklyReviewEntry] {
        guard let data = defaults.data(forKey: reviewsStorageKey),
              let decoded = try? JSONDecoder().decode([WeeklyReviewEntry].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.savedAt > $1.savedAt }
    }

    static func saveReview(_ entry: WeeklyReviewEntry, defaults: UserDefaults = .standard) {
        var list = loadReviews(defaults: defaults)
        if let idx = list.firstIndex(where: { $0.periodKey == entry.periodKey }) {
            list[idx] = entry
        } else {
            list.insert(entry, at: 0)
        }
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: reviewsStorageKey)
        }
    }

    // MARK: - إتمام المراجعة الأسبوعية (خارج AppSchema)

    /// مفتاح أسبوع ISO مطابق للمفتاح المستخدم في حارس بانر لوحة اليوم.
    static func weekKey(for date: Date, calendar: Calendar = .gregorian()) -> String {
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04d-W%02d", comps.yearForWeekOfYear ?? 2026, comps.weekOfYear ?? 1)
    }

    static func loadReviewCompletions(defaults: UserDefaults = .standard) -> [String: Date] {
        guard let data = defaults.data(forKey: reviewCompletionsStorageKey),
              let decoded = try? JSONDecoder().decode([String: Date].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func reviewCompletionDate(
        forWeekStarting weekStart: DayKey,
        defaults: UserDefaults = .standard
    ) -> Date? {
        loadReviewCompletions(defaults: defaults)[weekStart.rawValue]
    }

    static func isWeekReviewed(
        _ weekStart: DayKey,
        defaults: UserDefaults = .standard
    ) -> Bool {
        reviewCompletionDate(forWeekStarting: weekStart, defaults: defaults) != nil
    }

    /// يسجّل إتمام مراجعة أسبوع محدد مع تاريخه، ويحفظ الحالة عبر إعادة تشغيل التطبيق.
    static func markWeekReviewed(
        _ weekStart: DayKey,
        at date: Date = .now,
        defaults: UserDefaults = .standard
    ) {
        var completions = loadReviewCompletions(defaults: defaults)
        completions[weekStart.rawValue] = date
        if let data = try? JSONEncoder().encode(completions) {
            defaults.set(data, forKey: reviewCompletionsStorageKey)
        }
    }

    static func unmarkWeekReviewed(
        _ weekStart: DayKey,
        defaults: UserDefaults = .standard
    ) {
        var completions = loadReviewCompletions(defaults: defaults)
        guard completions.removeValue(forKey: weekStart.rawValue) != nil else { return }
        if let data = try? JSONEncoder().encode(completions) {
            defaults.set(data, forKey: reviewCompletionsStorageKey)
        }
    }

    @MainActor
    static func buildSnapshot(
        period: AnalyticsPeriod,
        habits: [Habit],
        tasks: [DailyTask],
        goals: [Goal],
        goalLinks: [GoalTaskLink],
        sleepLogs: [SleepLog],
        financeTransactions: [FinanceTransaction],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> UnifiedAnalyticsSnapshot {
        let (start, end) = period.resolvedRange(asOf: today)
        let days = DayKey.sequence(from: start, to: end)
        let daySet = Set(days.map(\.rawValue))

        // 1. العادات: المنجز / الفرص المجدولة الفعلية ضمن النطاق
        let activeHabits = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        var expectedHabits = 0
        var doneHabits = 0
        for d in days {
            let scheduled = activeHabits.filter { $0.isScheduled(on: d) }
            expectedHabits += scheduled.count
            doneHabits += scheduled.filter { $0.isCompleted(on: d) }.count
        }
        let habitRate = expectedHabits > 0 ? Double(doneHabits) / Double(expectedHabits) : 0

        // 2. المهام: مهام النطاق + المتأخرة
        let scopedTasks = tasks.filter { task in
            let dk = DayKey(date: task.day, timeZone: calendar.timeZone)
            return daySet.contains(dk.rawValue)
        }
        let tasksDone = scopedTasks.filter(\.isDone).count
        let taskRate = !scopedTasks.isEmpty ? Double(tasksDone) / Double(scopedTasks.count) : 0
        let overdueCount = tasks.filter { task in
            guard !task.isDone else { return false }
            let dk = DayKey(date: task.day, timeZone: calendar.timeZone)
            return dk < today
        }.count

        // 3. الأهداف: متوسط التقدم الموزون
        let completedGoals = goals.filter(\.isCompleted).count
        let activeGoals = goals.filter { !$0.isCompleted }
        let avgGoalProgress: Double
        if activeGoals.isEmpty {
            avgGoalProgress = goals.isEmpty ? 0 : 1.0
        } else {
            let sum = activeGoals.reduce(0.0) { acc, goal in
                let ext = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
                return acc + GoalIntelligenceEngine.weightedFraction(
                    for: goal,
                    tasks: tasks,
                    links: goalLinks,
                    habits: habits,
                    extended: ext,
                    today: today,
                    defaults: defaults
                )
            }
            avgGoalProgress = sum / Double(activeGoals.count)
        }

        // 4. النوم
        let scopedSleep = sleepLogs.filter { daySet.contains($0.dayKey) }
        let avgSleep: Int? = scopedSleep.isEmpty
            ? nil
            : Int((Double(scopedSleep.reduce(0) { $0 + $1.durationMinutes }) / Double(scopedSleep.count)).rounded())
        let sleepTargetMet = scopedSleep.filter { $0.durationMinutes >= 420 }.count

        // 5. المالية
        let scopedFinance = financeTransactions.filter { tx in
            let dk = tx.dayKey.isEmpty ? DayKey(date: tx.date, timeZone: calendar.timeZone).rawValue : tx.dayKey
            return daySet.contains(dk)
        }
        let confirmedIncome = scopedFinance
            .filter { $0.type == .income && $0.status == .confirmed }
            .reduce(0.0) { $0 + $1.amount }
        let totalExpenses = scopedFinance
            .filter { $0.type == .expense && $0.status == .confirmed }
            .reduce(0.0) { $0 + $1.amount }

        // 6. القراءة والتعلّم والمعرفة
        let sessions = LibraryPersistence.loadSessions(defaults: defaults).filter { daySet.contains($0.dayKey) }
        let readingPages = sessions.reduce(0) { $0 + max(0, $1.pagesRead) }
        let readingMinutes = sessions.reduce(0) { $0 + max(0, $1.durationMinutes) }
        let courses = LearningKnowledgeStore.loadCourses(defaults: defaults)
        let completedLessons = courses.reduce(0) { $0 + $1.completedLessonsCount }
        let knowledgeCount = LearningKnowledgeStore.loadKnowledge(defaults: defaults).count

        // 7. اقتراحات المراجعة غير التلقائية
        var suggestions: [ReviewSuggestion] = []
        if expectedHabits >= 3 && habitRate < 0.5 {
            suggestions.append(ReviewSuggestion(
                id: "habits-load",
                domain: "العادات",
                title: "تقليص عبء العادات أو تثبيت أوقاتها",
                detail: "نسبة إنجاز العادات \(Int((habitRate * 100).rounded()))٪ خلال الفترة. فكّر في تجميد عادة غير أساسية مؤقتاً.",
                systemImage: "sparkles"
            ))
        }
        if overdueCount >= 3 {
            suggestions.append(ReviewSuggestion(
                id: "tasks-overdue",
                domain: "المهام",
                title: "ترحيل أو إعادة جدولة \(overdueCount) مهام متأخرة",
                detail: "وجود مهام متراكمة يرفع التشتت. راجعها في المخطط اليومي وحدد أولويات الأسبوع القادم.",
                systemImage: "calendar.badge.exclamationmark"
            ))
        }
        if let avgSleep, avgSleep < 390 {
            suggestions.append(ReviewSuggestion(
                id: "sleep-deficit",
                domain: "النوم",
                title: "تقديم موعد النوم 30 دقيقة",
                detail: "متوسط النوم المسجل \(avgSleep / 60) س و\(avgSleep % 60) د؛ تعزيز روتين ما قبل النوم قد يرفع تركيزك.",
                systemImage: "moon.zzz.fill"
            ))
        }
        if confirmedIncome > 0 && totalExpenses > confirmedIncome {
            suggestions.append(ReviewSuggestion(
                id: "finance-overspend",
                domain: "المالية",
                title: "مراجعة أعلى فئات الإنفاق",
                detail: "المصروفات المؤكدة تجاوزت الدخل المؤكد في هذه الفترة؛ راجع الفئات المتضخمة في التقرير الشهري.",
                systemImage: "chart.pie.fill"
            ))
        }
        if suggestions.isEmpty {
            suggestions.append(ReviewSuggestion(
                id: "steady-pace",
                domain: "التوازن العام",
                title: "وتيرة متوازنة — حافظ على البساطة",
                detail: "أداؤك مستقر عبر المجالات المسجلة. اختر أولوية واحدة واضحة للأسبوع القادم.",
                systemImage: "checkmark.seal.fill"
            ))
        }

        return UnifiedAnalyticsSnapshot(
            startDay: start,
            endDay: end,
            dayCount: days.count,
            activeHabitsCount: activeHabits.count,
            habitExpectedOpportunities: expectedHabits,
            habitCompletedLogs: doneHabits,
            habitCompletionRate: habitRate,
            tasksTotal: scopedTasks.count,
            tasksDone: tasksDone,
            overdueTasksCount: overdueCount,
            taskCompletionRate: taskRate,
            activeGoalsCount: activeGoals.count,
            completedGoalsCount: completedGoals,
            averageGoalProgress: avgGoalProgress,
            sleepLogsCount: scopedSleep.count,
            averageSleepMinutes: avgSleep,
            sleepTargetMetCount: sleepTargetMet,
            confirmedIncome: confirmedIncome,
            totalExpenses: totalExpenses,
            netCashFlow: confirmedIncome - totalExpenses,
            readingPages: readingPages,
            readingMinutes: readingMinutes,
            completedCourseLessons: completedLessons,
            knowledgeEntriesCount: knowledgeCount,
            suggestions: suggestions
        )
    }
}
