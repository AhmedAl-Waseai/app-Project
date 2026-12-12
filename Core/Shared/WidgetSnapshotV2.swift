import Foundation

/// مفتاح اللقطة الموسّعة v2 في App Group المشترك.
nonisolated enum SharedConfigV2 {
    static let snapshotKey = "widgetSnapshot.v2"
}

// MARK: - Today Section

nonisolated struct WidgetTodaySection: Codable, Equatable, Sendable {
    var habitsDone: Int
    var habitsTotal: Int
    var tasksDone: Int
    var tasksTotal: Int
    var habits: [WidgetHabitItem]

    var done: Int { habitsDone + tasksDone }
    var total: Int { habitsTotal + tasksTotal }
    var fraction: Double { total <= 0 ? 0 : min(max(Double(done) / Double(total), 0), 1) }

    static let empty = WidgetTodaySection(
        habitsDone: 0,
        habitsTotal: 0,
        tasksDone: 0,
        tasksTotal: 0,
        habits: []
    )
}

// MARK: - Tasks Section

nonisolated struct WidgetTaskItem: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var timeMinutes: Int?
    var isDone: Bool
}

nonisolated struct WidgetTasksSection: Codable, Equatable, Sendable {
    var topTasks: [WidgetTaskItem]
    var overdueCount: Int
    var pendingTodayCount: Int
    var doneTodayCount: Int

    var totalTodayCount: Int { pendingTodayCount + doneTodayCount }
    var fraction: Double {
        totalTodayCount <= 0 ? 0 : min(max(Double(doneTodayCount) / Double(totalTodayCount), 0), 1)
    }

    static let empty = WidgetTasksSection(
        topTasks: [],
        overdueCount: 0,
        pendingTodayCount: 0,
        doneTodayCount: 0
    )
}

// MARK: - Goals Section

nonisolated struct WidgetGoalSummary: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    /// محسوبة بنفس دالة التقدم المعتمدة في التطبيق (`GoalSmartEngine.combinedFraction`).
    var fraction: Double
    var daysRemaining: Int?
}

nonisolated struct WidgetGoalsSection: Codable, Equatable, Sendable {
    var nearestGoal: WidgetGoalSummary?
    var activeCount: Int

    static let empty = WidgetGoalsSection(nearestGoal: nil, activeCount: 0)
}

// MARK: - Adhkar Section

nonisolated enum WidgetAdhkarStatus: String, Codable, Equatable, Sendable {
    case notStarted = "not_started"
    case inProgress = "in_progress"
    case completed = "completed"
}

nonisolated struct WidgetAdhkarPeriodSummary: Codable, Equatable, Sendable {
    var status: WidgetAdhkarStatus
    var doneItems: Int
    var totalItems: Int
    var reminderMinutes: Int?
    var reminderEnabled: Bool

    var fraction: Double {
        totalItems <= 0 ? 0 : min(max(Double(doneItems) / Double(totalItems), 0), 1)
    }

    static let empty = WidgetAdhkarPeriodSummary(
        status: .notStarted,
        doneItems: 0,
        totalItems: 0,
        reminderMinutes: nil,
        reminderEnabled: false
    )
}

nonisolated struct WidgetAdhkarSection: Codable, Equatable, Sendable {
    var morning: WidgetAdhkarPeriodSummary
    var evening: WidgetAdhkarPeriodSummary

    static let empty = WidgetAdhkarSection(morning: .empty, evening: .empty)
}

// MARK: - Reading Section

nonisolated struct WidgetReadingBookSummary: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var currentPage: Int
    var totalPages: Int?
    var dailyPageGoal: Int?
    var pagesToday: Int

    var bookFraction: Double {
        guard let totalPages, totalPages > 0 else { return 0 }
        return min(max(Double(currentPage) / Double(totalPages), 0), 1)
    }

    var dailyFraction: Double {
        guard let dailyPageGoal, dailyPageGoal > 0 else { return 0 }
        return min(max(Double(pagesToday) / Double(dailyPageGoal), 0), 1)
    }
}

nonisolated struct WidgetReadingSection: Codable, Equatable, Sendable {
    var currentBook: WidgetReadingBookSummary?

    static let empty = WidgetReadingSection(currentBook: nil)
}

// MARK: - Root Snapshot V2

/// لقطة البيانات الموسّعة لمجموعة الودجت (تُخزَّن في `widgetSnapshot.v2` دون المساس بـ `widgetSnapshot.v1`).
nonisolated struct WidgetSnapshotV2: Codable, Equatable, Sendable {
    var updatedAt: Date
    var dayKey: String
    var hideTitlesInWidget: Bool = false
    /// لغة التطبيق المخزّنة (`"ar"` أو `"en"`). اختياري للتوافق مع اللقطات المخزنة بدونه.
    var language: String? = nil

    var today: WidgetTodaySection
    var tasks: WidgetTasksSection
    var goals: WidgetGoalsSection
    var adhkar: WidgetAdhkarSection
    var reading: WidgetReadingSection

    var isEnglish: Bool {
        language?.lowercased() == "en"
    }

    func isFromSameDay(as date: Date, calendar: Calendar = .gregorian()) -> Bool {
        !dayKey.isEmpty && dayKey == DayKey.today(now: date, calendar: calendar).rawValue
    }

    var isFromToday: Bool {
        isFromSameDay(as: .now)
    }

    static let empty = WidgetSnapshotV2(
        updatedAt: .distantPast,
        dayKey: "",
        hideTitlesInWidget: false,
        language: nil,
        today: .empty,
        tasks: .empty,
        goals: .empty,
        adhkar: .empty,
        reading: .empty
    )

    static let sample = WidgetSnapshotV2(
        updatedAt: .now,
        dayKey: DayKey.today(calendar: .gregorian()).rawValue,
        hideTitlesInWidget: false,
        today: WidgetTodaySection(
            habitsDone: 2,
            habitsTotal: 4,
            tasksDone: 1,
            tasksTotal: 3,
            habits: WidgetSnapshot.sample.habits
        ),
        tasks: WidgetTasksSection(
            topTasks: [
                WidgetTaskItem(id: "t1", title: "مراجعة الخطة الأسبوعية", timeMinutes: 9 * 60, isDone: false),
                WidgetTaskItem(id: "t2", title: "إرسال التقرير", timeMinutes: 13 * 60 + 30, isDone: false),
                WidgetTaskItem(id: "t3", title: "شراء مستلزمات", timeMinutes: nil, isDone: true)
            ],
            overdueCount: 1,
            pendingTodayCount: 2,
            doneTodayCount: 1
        ),
        goals: WidgetGoalsSection(
            nearestGoal: WidgetGoalSummary(
                id: "g1",
                title: "إتمام مشروع التطبيق",
                fraction: 0.65,
                daysRemaining: 12
            ),
            activeCount: 2
        ),
        adhkar: WidgetAdhkarSection(
            morning: WidgetAdhkarPeriodSummary(
                status: .completed,
                doneItems: 11,
                totalItems: 11,
                reminderMinutes: 6 * 60,
                reminderEnabled: true
            ),
            evening: WidgetAdhkarPeriodSummary(
                status: .inProgress,
                doneItems: 4,
                totalItems: 12,
                reminderMinutes: 17 * 60 + 30,
                reminderEnabled: true
            )
        ),
        reading: WidgetReadingSection(
            currentBook: WidgetReadingBookSummary(
                id: "b1",
                title: "العادات الذرية",
                currentPage: 142,
                totalPages: 320,
                dailyPageGoal: 15,
                pagesToday: 10
            )
        )
    )

    static func load(defaults: UserDefaults? = UserDefaults(suiteName: SharedConfig.appGroupID)) -> WidgetSnapshotV2? {
        guard let defaults,
              let data = defaults.data(forKey: SharedConfigV2.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshotV2.self, from: data)
    }

    func save(defaults: UserDefaults? = UserDefaults(suiteName: SharedConfig.appGroupID)) {
        guard let defaults,
              let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: SharedConfigV2.snapshotKey)
    }
}
