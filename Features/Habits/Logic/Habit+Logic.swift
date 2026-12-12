import Foundation
import SwiftData

extension Habit {

    // MARK: - اليوم المنطقي

    /// يوم إنشاء العادة. يُقرأ من الحقل المخزّن، مع رجوع احتياطي للسجلات القديمة.
    var createdDay: DayKey {
        if let key = DayKey(rawValue: createdDayKey) {
            return key
        }
        return DayKey(date: createdAt)
    }

    /// هل كانت العادة موجودة في ذلك اليوم؟ (لا نحسب أياماً قبل إنشائها)
    func existed(on day: DayKey) -> Bool {
        createdDay <= day
    }

    func existed(on date: Date = .now, calendar: Calendar = .gregorian()) -> Bool {
        existed(on: DayKey(date: date, calendar: calendar))
    }

    // MARK: - الجدول التاريخي

    /// أيام التكرار الفعّالة في يوم معيّن، محسوبة من فترات الجدول.
    /// الفترات الأحدث التي تبدأ في ذلك اليوم أو قبله هي التي تسري.
    func scheduleWeekdays(on day: DayKey) -> [Int] {
        let applicable = schedulePeriods
            .compactMap { period -> (DayKey, [Int])? in
                guard let start = period.startDay, start <= day else { return nil }
                return (start, period.weekdays)
            }
            .max { $0.0 < $1.0 }

        return applicable?.1 ?? targetWeekdays
    }

    func isScheduled(on day: DayKey) -> Bool {
        let weekdays = scheduleWeekdays(on: day)
        guard !weekdays.isEmpty else { return true }
        return weekdays.contains(day.weekday)
    }

    func isScheduled(on date: Date = .now, calendar: Calendar = .gregorian()) -> Bool {
        isScheduled(on: DayKey(date: date, calendar: calendar))
    }

    /// ينشئ فترة الجدول الأولى لعادة جديدة. لا يفعل شيئاً إن كانت لها فترات.
    func seedInitialSchedulePeriod(in context: ModelContext) {
        guard schedulePeriods.isEmpty else { return }
        let period = HabitSchedulePeriod(startDayKey: createdDay, weekdays: targetWeekdays)
        context.insert(period)
        period.habit = self
    }

    /// يسجّل جدولاً جديداً ابتداءً من يوم محدد دون المساس بالماضي.
    /// إذا تغيّر الجدول في اليوم نفسه مرتين، تُحدَّث فترة اليوم بدلاً من تكرارها.
    func updateSchedule(to weekdays: [Int], on day: DayKey, in context: ModelContext) {
        if schedulePeriods.isEmpty {
            seedInitialSchedulePeriod(in: context)
        }

        let previous = scheduleWeekdays(on: day)
        targetWeekdays = weekdays
        guard previous != weekdays else { return }

        if let sameDay = schedulePeriods.first(where: { $0.startDay == day }) {
            sameDay.weekdays = weekdays
            return
        }

        let period = HabitSchedulePeriod(startDayKey: day, weekdays: weekdays)
        context.insert(period)
        period.habit = self
    }

    // MARK: - الإنجاز

    func isCompleted(on day: DayKey) -> Bool {
        HabitLogService.isCompleted(self, on: day)
    }

    func isCompleted(on date: Date = .now, calendar: Calendar = .gregorian()) -> Bool {
        isCompleted(on: DayKey(date: date, calendar: calendar))
    }

    func toggle(on day: DayKey, in context: ModelContext) {
        HabitLogService.toggle(self, on: day, in: context)
    }

    func toggle(on date: Date = .now, in context: ModelContext, calendar: Calendar = .gregorian()) {
        toggle(on: DayKey(date: date, calendar: calendar), in: context)
    }

    // MARK: - التقدّم والسلاسل

    /// نسبة الإنجاز في آخر N يوماً (الأيام المجدولة فقط)
    func completion(lastDays: Int = 7, endingOn day: DayKey) -> DailyProgress {
        var done = 0
        var total = 0

        for offset in 0..<lastDays {
            let cursor = day.adding(days: -offset)
            guard existed(on: cursor), isScheduled(on: cursor) else { continue }
            total += 1
            if isCompleted(on: cursor) { done += 1 }
        }

        return DailyProgress(done: done, total: total)
    }

    func completion(
        lastDays: Int = 7,
        endingOn date: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> DailyProgress {
        completion(lastDays: lastDays, endingOn: DayKey(date: date, calendar: calendar))
    }

    /// ملخص الإنجاز داخل نافذة أيام منتهية بيوم محدد.
    ///
    /// يفرّق بين الأيام الفائتة واليوم الحالي غير المنجز، حتى لا يظهر اليوم
    /// الحالي كأنه «فائت» في السجل.
    func completionSummary(lastDays: Int, endingOn day: DayKey) -> HabitCompletionSummary {
        guard lastDays > 0 else {
            return HabitCompletionSummary(done: 0, total: 0, missed: 0, isTodayPending: false)
        }

        var done = 0
        var total = 0
        var missed = 0

        for offset in 0..<lastDays {
            let cursor = day.adding(days: -offset)
            guard existed(on: cursor), isScheduled(on: cursor) else { continue }

            total += 1
            if isCompleted(on: cursor) {
                done += 1
            } else if cursor < day {
                missed += 1
            }
        }

        let isTodayPending = total > 0
            && existed(on: day)
            && isScheduled(on: day)
            && !isCompleted(on: day)

        return HabitCompletionSummary(
            done: done,
            total: total,
            missed: missed,
            isTodayPending: isTodayPending
        )
    }

    func completionSummary(
        lastDays: Int,
        endingOn date: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> HabitCompletionSummary {
        completionSummary(lastDays: lastDays, endingOn: DayKey(date: date, calendar: calendar))
    }

    func currentStreak(today: DayKey) -> Int {
        let completed = Set(logs.compactMap(\.day))

        var earliest = createdDay
        if let first = completed.min(), first < earliest {
            earliest = first
        }

        var cursor = today
        if isScheduled(on: cursor), !completed.contains(cursor) {
            cursor = cursor.adding(days: -1)
        }

        var streak = 0
        while cursor >= earliest {
            if completed.contains(cursor) {
                streak += 1
            } else if isScheduled(on: cursor) {
                break
            }
            cursor = cursor.adding(days: -1)
        }
        return streak
    }

    func currentStreak(today: Date = .now, calendar: Calendar = .gregorian()) -> Int {
        currentStreak(today: DayKey(date: today, calendar: calendar))
    }

    /// أطول سلسلة إنجاز في تاريخ العادة (الأيام غير المجدولة لا تكسر السلسلة).
    func bestStreak(today: DayKey) -> Int {
        let completed = Set(logs.compactMap(\.day))
        guard let firstLog = completed.min() else { return 0 }

        var cursor = min(createdDay, firstLog)
        let end = today

        var best = 0
        var run = 0
        while cursor <= end {
            if completed.contains(cursor) {
                run += 1
                best = max(best, run)
            } else if cursor < end, isScheduled(on: cursor) {
                run = 0
            }
            cursor = cursor.adding(days: 1)
        }
        return best
    }

    func bestStreak(today: Date = .now, calendar: Calendar = .gregorian()) -> Int {
        bestStreak(today: DayKey(date: today, calendar: calendar))
    }

    /// آخر يوم مجدول قبل اليوم لم يُنجز، خلال أسبوع. يُستخدم للتعويض السريع
    /// من قائمة العادات بدل فتح السجل.
    func lastMissedScheduledDay(today: DayKey) -> DayKey? {
        for offset in 1...7 {
            let day = today.adding(days: -offset)
            guard existed(on: day) else { return nil }
            if isScheduled(on: day) {
                return isCompleted(on: day) ? nil : day
            }
        }
        return nil
    }

    func lastMissedScheduledDay(today: Date = .now, calendar: Calendar = .gregorian()) -> DayKey? {
        lastMissedScheduledDay(today: DayKey(date: today, calendar: calendar))
    }

    /// قاعدة «لا تفوّتها مرتين»: آخر يوم مجدول فاتك، واليوم لم تنجزها بعد.
    func isAtRisk(today: DayKey) -> Bool {
        guard existed(on: today),
              isScheduled(on: today),
              !isCompleted(on: today) else { return false }

        return lastMissedScheduledDay(today: today) != nil
    }

    func isAtRisk(today: Date = .now, calendar: Calendar = .gregorian()) -> Bool {
        isAtRisk(today: DayKey(date: today, calendar: calendar))
    }

    // MARK: - النصوص

    /// النص الذي يظهر عند الإنجاز في الأيام المزدحمة.
    var minimumText: String {
        let trimmed = minimumVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? name : trimmed
    }

    var scheduleDescription: String {
        if targetWeekdays.isEmpty || targetWeekdays.count >= 7 { return "كل يوم" }
        return Weekday.ordered()
            .filter { targetWeekdays.contains($0) }
            .map { Weekday.shortName($0) }
            .joined(separator: "، ")
    }
}

extension Sequence where Element == Habit {
    /// أقرب يوم بعد `day` توجد فيه عادة مجدولة، خلال نافذة محددة.
    /// يُستخدم لتوضيح متى تعود العادات عندما لا شيء مجدول اليوم.
    func nextScheduledDay(after day: DayKey, within days: Int = 7) -> DayKey? {
        guard days > 0 else { return nil }

        for offset in 1...days {
            let candidate = day.adding(days: offset)
            if contains(where: { $0.existed(on: candidate) && $0.isScheduled(on: candidate) }) {
                return candidate
            }
        }
        return nil
    }
}

// MARK: - Phase 08: Gamification & Rewards Engine (Consistency-First, Guilt-Free)

struct RewardLevel: Equatable {
    let level: Int
    let title: String
    let currentXP: Int
    let levelStartXP: Int
    let nextLevelXP: Int

    var progressFraction: Double {
        let span = max(nextLevelXP - levelStartXP, 1)
        return min(max(Double(currentXP - levelStartXP) / Double(span), 0), 1)
    }

    var xpToNextLevel: Int {
        max(nextLevelXP - currentXP, 0)
    }

    static func xpRequired(forLevel level: Int) -> Int {
        guard level > 1 else { return 0 }
        return 100 * (level - 1) * level / 2
    }

    static func from(xp: Int) -> RewardLevel {
        let safeXP = max(xp, 0)
        var lvl = 1
        while xpRequired(forLevel: lvl + 1) <= safeXP && lvl < 99 {
            lvl += 1
        }
        let start = xpRequired(forLevel: lvl)
        let next = xpRequired(forLevel: lvl + 1)
        return RewardLevel(
            level: lvl,
            title: title(for: lvl),
            currentXP: safeXP,
            levelStartXP: start,
            nextLevelXP: next
        )
    }

    static func title(for level: Int) -> String {
        switch level {
        case 1: return "بداية هادئة"
        case 2: return "خطوة ثابتة"
        case 3: return "بناء الزخم"
        case 4: return "إيقاع يومي"
        case 5: return "انضباط مرن"
        case 6: return "استمرارية راسخة"
        case 7: return "قدوة يومية"
        default: return "سيد العادات"
        }
    }
}

struct AchievementBadge: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let colorName: String
    let isUnlocked: Bool
    let progress: Double
    let unlockedAt: Date?
    let xpReward: Int
}

struct DailyMilestone: Identifiable, Equatable {
    let id: String
    let title: String
    let xpReward: Int
    let isAchieved: Bool
    let systemImage: String
}

struct ChallengeProgress: Identifiable, Equatable {
    enum Period: String {
        case weekly = "أسبوعي"
        case monthly = "شهري"
    }

    let id: String
    let title: String
    let subtitle: String
    let period: Period
    let current: Int
    let target: Int
    let xpReward: Int

    var fraction: Double {
        guard target > 0 else { return 0 }
        return min(max(Double(current) / Double(target), 0), 1)
    }

    var isCompleted: Bool { current >= target }
}

struct PersonalRecords: Codable, Equatable {
    var bestStreak: Int = 0
    var bestDayCompletions: Int = 0
    var totalActiveDays: Int = 0
    var bestWeekCompletions: Int = 0
}

struct RewardHistoryEntry: Identifiable, Codable, Equatable {
    let id: String
    let badgeID: String
    let title: String
    let xpAwarded: Int
    let unlockedAt: Date
}

enum GardenStage: Int, CaseIterable, Equatable {
    case seed = 0
    case sprout = 1
    case sapling = 2
    case bloomingTree = 3
    case tranquilOasis = 4

    var title: String {
        switch self {
        case .seed: "بذرة هادئة"
        case .sprout: "برعم أخضر"
        case .sapling: "شتلة نامية"
        case .bloomingTree: "شجرة مزهرة"
        case .tranquilOasis: "واحة متكاملة"
        }
    }

    var subtitle: String {
        switch self {
        case .seed: "كل خطوة صغيرة تروي حديقتك — بلا ضغط."
        case .sprout: "نبتت البذرة من استمراريتك اللطيفة."
        case .sapling: "جذورك تترسخ يوماً بعد يوم."
        case .bloomingTree: "ثمار الالتزام المرن بدأت تزهر."
        case .tranquilOasis: "حديقة مزدهرة من إيقاعك الهادئ."
        }
    }

    var systemImage: String {
        switch self {
        case .seed: "leaf.fill"
        case .sprout: "camera.macro"
        case .sapling: "tree"
        case .bloomingTree: "tree.fill"
        case .tranquilOasis: "sparkles"
        }
    }

    static func stage(forActiveDays days: Int) -> GardenStage {
        switch days {
        case 0..<3: return .seed
        case 3..<10: return .sprout
        case 10..<25: return .sapling
        case 25..<60: return .bloomingTree
        default: return .tranquilOasis
        }
    }
}

struct RewardSummary {
    let totalXP: Int
    let level: RewardLevel
    let badges: [AchievementBadge]
    let dailyMilestones: [DailyMilestone]
    let weeklyChallenges: [ChallengeProgress]
    let monthlyChallenges: [ChallengeProgress]
    let records: PersonalRecords
    let history: [RewardHistoryEntry]
    let gardenStage: GardenStage
    let activeDaysCount: Int
    let newlyUnlockedBadges: [AchievementBadge]
}

struct RewardStoreState: Codable, Equatable {
    var unlockedDates: [String: Date] = [:]
    var history: [RewardHistoryEntry] = []
    var records: PersonalRecords = PersonalRecords()
    var peakXP: Int = 0
}

enum RewardPersistence {
    private static let storageKey = "personalos.rewards.state.v1"

    static func load(defaults: UserDefaults = .standard) -> RewardStoreState {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(RewardStoreState.self, from: data) else {
            return RewardStoreState()
        }
        return decoded
    }

    static func save(_ state: RewardStoreState, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}

enum RewardEngine {
    static let xpPerHabitLog = 15
    static let xpPerTask = 10
    static let xpPerGoal = 50
    static let xpHalfDayBonus = 20
    static let xpFullDayBonus = 15

    /// يحسب الملخص الكامل للمكافآت ويحفظ السجلات التراكمية دون معاقبة أيام الراحة أو التوقف.
    static func evaluate(
        habits: [Habit],
        tasks: [DailyTask],
        goals: [Goal],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> RewardSummary {
        var state = RewardPersistence.load(defaults: defaults)
        let originalState = state

        let totalHabitLogs = habits.reduce(0) { $0 + $1.logs.count }
        let completedTasksCount = tasks.filter(\.isDone).count
        let completedGoalsCount = goals.filter(\.isCompleted).count

        // تجميع الأيام النشطة والإنجازات اليومية مع احترام أيام الراحة والتوقف المؤقت.
        var completionsByDay: [DayKey: Int] = [:]
        for habit in habits {
            for log in habit.logs {
                if let day = log.day {
                    completionsByDay[day, default: 0] += 1
                }
            }
        }

        let activeHabitDays = Set(completionsByDay.keys)
        var consistencyBonusXP = 0
        var consistent3DaysWindow = false
        var consecutiveConsistent = 0

        // فحص آخر 90 يوماً للاتساق بدون أي عقوبة على الأيام غير المجدولة أو المتوقفة.
        var activeDaysInLast10 = 0
        var activeDaysInLast7 = 0
        var completionsInLast7 = 0
        var activeDaysInLast30 = 0
        var completionsInLast30 = 0

        for offset in (0..<90).reversed() {
            let day = today.adding(days: -offset)
            let scheduledHabits = habits.filter {
                $0.existed(on: day) && $0.isScheduled(on: day) && !$0.isPaused(on: day)
            }
            let dayDone = scheduledHabits.filter { $0.isCompleted(on: day) }.count
            let anyDone = completionsByDay[day, default: 0] > 0

            if offset < 10 && anyDone { activeDaysInLast10 += 1 }
            if offset < 7 {
                if anyDone { activeDaysInLast7 += 1 }
                completionsInLast7 += completionsByDay[day, default: 0]
            }
            if offset < 30 {
                if anyDone { activeDaysInLast30 += 1 }
                completionsInLast30 += completionsByDay[day, default: 0]
            }

            guard !scheduledHabits.isEmpty else {
                // يوم راحة مخطط: لا يكسر التتابع الإيجابي!
                continue
            }

            let ratio = Double(dayDone) / Double(scheduledHabits.count)
            if ratio >= 0.5 {
                consistencyBonusXP += xpHalfDayBonus
                consecutiveConsistent += 1
                if consecutiveConsistent >= 3 { consistent3DaysWindow = true }
            } else {
                consecutiveConsistent = 0
            }

            if ratio >= 1.0 {
                consistencyBonusXP += xpFullDayBonus
            }
        }

        // نقاط الإنجازات الحالية + الحفاظ على أعلى رصيد مكتسب (لا يخسر المستخدم نقاطه).
        let rawXP = (totalHabitLogs * xpPerHabitLog)
            + (completedTasksCount * xpPerTask)
            + (completedGoalsCount * xpPerGoal)
            + consistencyBonusXP

        // حساب الأرقام القياسية الشخصية (تصاعدية فقط).
        let currentBestStreak = habits.map { $0.bestStreak(today: today) }.max() ?? 0
        let maxSingleDay = completionsByDay.values.max() ?? 0
        let totalActiveDays = activeHabitDays.count

        state.records.bestStreak = max(state.records.bestStreak, currentBestStreak)
        state.records.bestDayCompletions = max(state.records.bestDayCompletions, maxSingleDay)
        state.records.totalActiveDays = max(state.records.totalActiveDays, totalActiveDays)
        state.records.bestWeekCompletions = max(state.records.bestWeekCompletions, completionsInLast7)

        // التحقق من الشارات (بمجرد فتحها تبقى محفوظة للأبد).
        let busyDayUsed = !(defaults.string(forKey: AppSettingsKeys.busyDayKey) ?? "").isEmpty

        let badgeSpecs: [(id: String, title: String, subtitle: String, icon: String, color: String, progress: Double, condition: Bool, xp: Int)] = [
            ("first_step", "أول خطوة", "إنجاز أول عادة أو مهمة بنجاح", "figure.walk", "teal", min(Double(totalHabitLogs + completedTasksCount), 1), (totalHabitLogs + completedTasksCount) >= 1, 25),
            ("consistency_3", "إيقاع 3 أيام", "3 أيام مجدولة متتالية بنسبة 50٪ أو أكثر", "flame.fill", "orange", min(Double(consecutiveConsistent) / 3.0, 1), consistent3DaysWindow, 40),
            ("consistency_7", "أسبوع متوازن", "7 أيام نشطة خلال آخر 10 أيام (بمرونة)", "calendar.badge.checkmark", "indigo", min(Double(activeDaysInLast10) / 7.0, 1), activeDaysInLast10 >= 7, 60),
            ("habits_25", "25 إنجازاً", "تسجيل 25 إنجازاً للعادات", "star.fill", "blue", min(Double(totalHabitLogs) / 25.0, 1), totalHabitLogs >= 25, 75),
            ("habits_100", "نادي المئة", "تسجيل 100 إنجاز للعادات", "crown.fill", "purple", min(Double(totalHabitLogs) / 100.0, 1), totalHabitLogs >= 100, 150),
            ("tasks_20", "منجز المهام", "إتمام 20 مهمة يومية", "checklist", "green", min(Double(completedTasksCount) / 20.0, 1), completedTasksCount >= 20, 60),
            ("goal_getter", "محقق الأهداف", "إكمال أول هدف طويل المدى", "target", "pink", min(Double(completedGoalsCount), 1), completedGoalsCount >= 1, 100),
            ("busy_day_hero", "مرونة اليوم المزدحم", "الاستمرار بالنسخة المصغرة في يوم مزدحم", "bolt.fill", "orange", busyDayUsed ? 1.0 : 0.0, busyDayUsed, 30)
        ]

        var badges: [AchievementBadge] = []
        var newlyUnlocked: [AchievementBadge] = []

        for spec in badgeSpecs {
            let previouslyUnlockedAt = state.unlockedDates[spec.id]
            let isUnlocked = previouslyUnlockedAt != nil || spec.condition
            var unlockDate = previouslyUnlockedAt

            if previouslyUnlockedAt == nil && spec.condition {
                unlockDate = now
                state.unlockedDates[spec.id] = now
                state.history.insert(
                    RewardHistoryEntry(
                        id: "\(spec.id)-\(Int(now.timeIntervalSince1970))",
                        badgeID: spec.id,
                        title: spec.title,
                        xpAwarded: spec.xp,
                        unlockedAt: now
                    ),
                    at: 0
                )
            }

            let badge = AchievementBadge(
                id: spec.id,
                title: spec.title,
                subtitle: spec.subtitle,
                systemImage: spec.icon,
                colorName: spec.color,
                isUnlocked: isUnlocked,
                progress: isUnlocked ? 1.0 : spec.progress,
                unlockedAt: unlockDate,
                xpReward: spec.xp
            )
            badges.append(badge)
            if previouslyUnlockedAt == nil && isUnlocked {
                newlyUnlocked.append(badge)
            }
        }

        let badgeBonusXP = badges.filter(\.isUnlocked).reduce(0) { $0 + $1.xpReward }
        let ledgerExtraXP = ActivityLedgerPersistence.loadTransactions(defaults: defaults)
            .filter { $0.status == .awarded && $0.domain != .habit && $0.domain != .task && $0.domain != .goal }
            .reduce(0) { $0 + max($1.xpAmount, 0) }
        let totalXP = max(state.peakXP, rawXP + badgeBonusXP + ledgerExtraXP)
        state.peakXP = totalXP

        if state != originalState {
            RewardPersistence.save(state, defaults: defaults)
        }

        // معالم اليوم (Daily Milestones)
        let todayScheduled = habits.filter {
            $0.existed(on: today) && $0.isScheduled(on: today) && !$0.isPaused(on: today)
        }
        let todayDone = todayScheduled.filter { $0.isCompleted(on: today) }.count
        let todayRatio = todayScheduled.isEmpty ? 0 : Double(todayDone) / Double(todayScheduled.count)
        let todayTaskDone = tasks.contains { $0.isDone && DayKey(date: $0.completedAt ?? $0.day) == today }

        let dailyMilestones: [DailyMilestone] = [
            DailyMilestone(
                id: "half_day",
                title: "نصف عادات اليوم (50٪)",
                xpReward: xpHalfDayBonus,
                isAchieved: !todayScheduled.isEmpty && todayRatio >= 0.5,
                systemImage: "circle.lefthalf.filled"
            ),
            DailyMilestone(
                id: "full_day",
                title: "إكمال كل عادات اليوم",
                xpReward: xpFullDayBonus,
                isAchieved: !todayScheduled.isEmpty && todayRatio >= 1.0,
                systemImage: "checkmark.seal.fill"
            ),
            DailyMilestone(
                id: "task_today",
                title: "إنجاز مهمة اليوم",
                xpReward: xpPerTask,
                isAchieved: todayTaskDone,
                systemImage: "checklist"
            )
        ]

        // تحديات أسبوعية وشهرية مبنية على الاستمرارية المرنة
        let weeklyChallenges: [ChallengeProgress] = [
            ChallengeProgress(
                id: "week_5_days",
                title: "5 أيام نشطة هذا الأسبوع",
                subtitle: "تسمح بيومي راحة بدون أي عقوبة",
                period: .weekly,
                current: activeDaysInLast7,
                target: 5,
                xpReward: 50
            ),
            ChallengeProgress(
                id: "week_20_logs",
                title: "20 إنجازاً في 7 أيام",
                subtitle: "تراكم الإنجازات الأسبوعية",
                period: .weekly,
                current: completionsInLast7,
                target: 20,
                xpReward: 60
            )
        ]

        let monthlyChallenges: [ChallengeProgress] = [
            ChallengeProgress(
                id: "month_18_days",
                title: "18 يوماً نشطاً هذا الشهر",
                subtitle: "الاستمرارية أهم من الكمال",
                period: .monthly,
                current: activeDaysInLast30,
                target: 18,
                xpReward: 120
            ),
            ChallengeProgress(
                id: "month_60_logs",
                title: "60 إنجازاً خلال 30 يوماً",
                subtitle: "بناء إيقاع شهري مستقر",
                period: .monthly,
                current: completionsInLast30,
                target: 60,
                xpReward: 150
            )
        ]

        return RewardSummary(
            totalXP: totalXP,
            level: RewardLevel.from(xp: totalXP),
            badges: badges,
            dailyMilestones: dailyMilestones,
            weeklyChallenges: weeklyChallenges,
            monthlyChallenges: monthlyChallenges,
            records: state.records,
            history: state.history,
            gardenStage: GardenStage.stage(forActiveDays: state.records.totalActiveDays),
            activeDaysCount: state.records.totalActiveDays,
            newlyUnlockedBadges: newlyUnlocked
        )
    }
}

