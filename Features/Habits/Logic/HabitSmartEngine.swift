import Foundation

/// محرك ذكاء محلي حتمي (بدون نماذج خارجية) لتحليل أنماط العادات، كشف التعارضات،
/// واقتراح الخطوة الأهم الآن بناءً على البيانات الفعلية فقط.
///
/// - المرجعية المفاهيمية وحدود التفسير:
///   - يميز المحرك بين:
///     1. **الحقائق المرصودة**: معدلات الإنجاز، الأيام المجدولة، أيام التوقف، وأوقات التسجيل الفعلية.
///     2. **نماذج سلوكية عملية**: قاعدة الدقيقتين والنسخة المصغرة (Atomic Habits / Tiny Habits)،
///        الربط بالمحفز والسياق (Cue-Routine-Reward / Implementation Intentions).
///     3. **تقديرات تصميمية خاصة بالتطبيق**: `momentumScore` و`strength` و`HabitMaturityStage`
///        هي مؤشرات تقديرية لمتابعة التطور دون الاعتماد على Streak وحده، ولا تُعد قياساً علمياً
///        مباشراً لرسوخ العادة النفسي أو الآلي.
enum HabitSmartEngine {

    // MARK: - النماذج الموجودة (متوافقة رجعياً)

    struct HabitRiskItem: Identifiable, Equatable {
        let id: UUID
        let name: String
        let icon: String
        let colorName: String
        let currentStreak: Int
        let rate7Days: Double
        let reason: String
    }

    struct ReminderConflict: Identifiable, Equatable {
        var id: String { "\(firstHabitID.uuidString)-\(secondHabitID.uuidString)" }
        let firstHabitID: UUID
        let firstHabitName: String
        let secondHabitID: UUID
        let secondHabitName: String
        let gapMinutes: Int
    }

    struct NextBestAction: Equatable {
        enum Kind: Equatable {
            case atRiskHabit(UUID)
            case overdueTasks(Int)
            case activeRoutine(UUID)
            case allDone
            case pendingToday(Int)
        }

        let kind: Kind
        let title: String
        let subtitle: String
        let systemImage: String
        let tintName: String
    }

    // MARK: - المرحلة 1C-A: نماذج تحليل ذكاء العادة

    enum ScheduleKind: Equatable, Sendable {
        case daily
        case scheduledWeekdays([Int])
        case flexibleWeekly(targetCount: Int)

        var title: String {
            switch self {
            case .daily:
                return "يومي (كل أيام الأسبوع)"
            case .scheduledWeekdays(let days):
                return "أيام محددة (\(days.count) أيام/أسبوع)"
            case .flexibleWeekly(let target):
                return "مرن (\(target) مرات أسبوعياً)"
            }
        }
    }

    enum ConsistencyTrend: String, Equatable, Sendable {
        case improving
        case stable
        case declining
        case insufficientData

        var title: String {
            switch self {
            case .improving:        return "متصاعد"
            case .stable:           return "مستقر"
            case .declining:        return "متراجع"
            case .insufficientData: return "بيانات غير كافية"
            }
        }
    }

    /// مراحل تطور تقديرية خاصة بالتطبيق (Heuristic) — ليست مقياساً نفسياً سريرياً.
    enum HabitMaturityStage: String, Equatable, Sendable {
        case insufficientData
        case starting
        case building
        case stabilizing
        case established

        var title: String {
            switch self {
            case .insufficientData: return "بانتظار بيانات كافية"
            case .starting:         return "مرحلة التأسيس"
            case .building:         return "بناء الإيقاع"
            case .stabilizing:      return "ترسيخ الانتظام"
            case .established:      return "إيقاع مستقر"
            }
        }
    }

    struct ScheduleProfile: Equatable, Sendable {
        let kind: ScheduleKind
        let scheduledDaysPerWeek: Int
        let isTodayScheduledOrEligible: Bool
        let isPausedToday: Bool
        let weeklyDoneCount: Int
        let weeklyTargetCount: Int
        let weeklyTargetMet: Bool
    }

    struct MinimumAcceptableProfile: Equatable, Sendable {
        let hasExplicitMinimumVersion: Bool
        let minimumText: String
        let fullTargetCount: Int?
        let unit: String
    }

    struct TriggerContextProfile: Equatable, Sendable {
        let hasCue: Bool
        let cueText: String
        let hasContextTag: Bool
        let contextTag: String
        let configuredReminderMinutes: Int?
        let preferredTimeWindow: HabitTimeWindow?
        let observedBestWindow: HabitTimeWindow?
        let observedWindowSampleCount: Int
        let reminderMatchesObservedWindow: Bool?
    }

    struct ConsistencyMetrics: Equatable, Sendable {
        let rate7Days: Double
        let rate14Days: Double
        let rate30Days: Double
        let rate90Days: Double
        let completed30Days: Int
        let expected30Days: Int
        let pausedDays30Days: Int
        let trend: ConsistencyTrend
    }

    struct HabitMaturityAssessment: Equatable, Sendable {
        let stage: HabitMaturityStage
        let strengthPercent: Int
        let momentumScore: Int
        let currentStreak: Int
        let bestStreak: Int
        let activeCompletedDays: Int
        let isHeuristicEstimate: Bool
    }

    struct HabitImprovementSuggestion: Identifiable, Equatable, Sendable {
        enum Kind: String, Equatable, Sendable {
            case addCue
            case addMinimumVersion
            case adjustReminderToObservedWindow
            case resolveReminderConflict
            case softenScheduleToFlexible
            case keepLoggingForInsights
        }

        enum EvidenceBasis: String, Equatable, Sendable {
            case observedUserHistory
            case behavioralModelHeuristic
        }

        let id: String
        let kind: Kind
        let title: String
        let detail: String
        let basis: EvidenceBasis
    }

    struct HabitIntelligenceReport: Equatable, Sendable {
        let habitID: UUID
        let habitName: String
        let asOfDay: DayKey
        let schedule: ScheduleProfile
        let minimumAcceptable: MinimumAcceptableProfile
        let triggerContext: TriggerContextProfile
        let consistency: ConsistencyMetrics
        let maturity: HabitMaturityAssessment
        let suggestions: [HabitImprovementSuggestion]
    }

    // MARK: - التحليل الشامل للعادة (Phase 1C-A)

    /// يبني تقريراً تحليلياً كاملاً للعادة مبنياً على سجلها الفعلي دون تعديل أي مخازن.
    static func analyze(
        habit: Habit,
        allHabits: [Habit] = [],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> HabitIntelligenceReport {
        let profile = HabitSmartPersistence.profile(for: habit.id, defaults: defaults)
        let schedule = resolveScheduleProfile(for: habit, profile: profile, on: today, calendar: calendar)
        let minimum = resolveMinimumAcceptable(for: habit)
        let triggerContext = resolveTriggerContext(for: habit, profile: profile, calendar: calendar, defaults: defaults)
        let consistency = computeConsistency(for: habit, schedule: schedule, endingOn: today, calendar: calendar)
        let maturity = assessMaturity(for: habit, consistency: consistency, endingOn: today)
        let suggestions = generateSuggestions(
            for: habit,
            allHabits: allHabits,
            schedule: schedule,
            minimum: minimum,
            triggerContext: triggerContext,
            consistency: consistency,
            defaults: defaults
        )

        return HabitIntelligenceReport(
            habitID: habit.id,
            habitName: habit.name,
            asOfDay: today,
            schedule: schedule,
            minimumAcceptable: minimum,
            triggerContext: triggerContext,
            consistency: consistency,
            maturity: maturity,
            suggestions: suggestions
        )
    }

    /// يحدد نوع جدولة العادة (يومي، أيام محددة، أسبوعي مرن) وحالتها في الأسبوع الحالي.
    static func resolveScheduleProfile(
        for habit: Habit,
        profile: SmartHabitProfile? = nil,
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> ScheduleProfile {
        let resolvedProfile = profile ?? HabitSmartPersistence.profile(for: habit.id, defaults: defaults)
        let isPaused = habit.isPaused(on: day)
        let weekdays = habit.scheduleWeekdays(on: day)

        let kind: ScheduleKind
        let weeklyTarget: Int

        if resolvedProfile.scheduleCadence == .flexibleWeekly,
           let target = resolvedProfile.weeklyTargetCount, target > 0 {
            let clamped = min(max(target, 1), 7)
            kind = .flexibleWeekly(targetCount: clamped)
            weeklyTarget = clamped
        } else if let target = resolvedProfile.weeklyTargetCount, target > 0, target < 7,
                  resolvedProfile.scheduleCadence != .scheduledWeekdays {
            let clamped = min(max(target, 1), 7)
            kind = .flexibleWeekly(targetCount: clamped)
            weeklyTarget = clamped
        } else {
            let normalized = Array(Set(weekdays.filter { (1...7).contains($0) })).sorted()
            if normalized.isEmpty || normalized.count >= 7 {
                kind = .daily
                weeklyTarget = 7
            } else {
                kind = .scheduledWeekdays(normalized)
                weeklyTarget = normalized.count
            }
        }

        let weekStart = startOfWeek(containing: day, calendar: calendar)
        var weekDone = 0
        for offset in 0..<7 {
            let cursor = weekStart.adding(days: offset)
            guard cursor <= day, habit.existed(on: cursor) else { continue }
            if habit.isCompleted(on: cursor) {
                weekDone += 1
            }
        }

        let isEligibleToday: Bool
        if isPaused || !habit.existed(on: day) {
            isEligibleToday = false
        } else {
            switch kind {
            case .daily, .flexibleWeekly:
                isEligibleToday = true
            case .scheduledWeekdays:
                isEligibleToday = habit.isScheduled(on: day)
            }
        }

        return ScheduleProfile(
            kind: kind,
            scheduledDaysPerWeek: weeklyTarget,
            isTodayScheduledOrEligible: isEligibleToday,
            isPausedToday: isPaused,
            weeklyDoneCount: weekDone,
            weeklyTargetCount: weeklyTarget,
            weeklyTargetMet: weekDone >= weeklyTarget
        )
    }

    static func resolveMinimumAcceptable(for habit: Habit) -> MinimumAcceptableProfile {
        let explicit = habit.minimumVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        return MinimumAcceptableProfile(
            hasExplicitMinimumVersion: !explicit.isEmpty,
            minimumText: habit.minimumText,
            fullTargetCount: nil,
            unit: ""
        )
    }

    static func resolveTriggerContext(
        for habit: Habit,
        profile: SmartHabitProfile? = nil,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> TriggerContextProfile {
        let resolvedProfile = profile ?? HabitSmartPersistence.profile(for: habit.id, defaults: defaults)
        let cue = habit.cue.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextTag = (resolvedProfile.contextTag ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        // جمع الطوابع الزمنية الفعلية من سجل النشاط وجلسات العادة الفردية فقط.
        var windowCounts: [HabitTimeWindow: Int] = [:]
        var sampleCount = 0

        let ledgerTimestamps = ActivityLedgerPersistence.loadEvents(defaults: defaults)
            .filter { $0.domain == .habit && $0.entityID == habit.id }
            .map(\.timestamp)
        for ts in ledgerTimestamps {
            let hour = calendar.component(.hour, from: ts)
            let w = HabitTimeWindow.from(hour: hour)
            windowCounts[w, default: 0] += 1
            sampleCount += 1
        }

        let sessionTimestamps = HabitSmartPersistence.individualSessions(for: habit.id, defaults: defaults)
            .map(\.startedAt)
        for ts in sessionTimestamps where !ledgerTimestamps.contains(where: { abs($0.timeIntervalSince(ts)) < 60 }) {
            let hour = calendar.component(.hour, from: ts)
            let w = HabitTimeWindow.from(hour: hour)
            windowCounts[w, default: 0] += 1
            sampleCount += 1
        }

        let observedBest: HabitTimeWindow? = sampleCount >= 3
            ? windowCounts.max(by: { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return lhs.key.rawValue > rhs.key.rawValue
            })?.key
            : nil

        let matchesObserved: Bool?
        if let mins = habit.reminderMinutes, let best = observedBest {
            let reminderWindow = HabitTimeWindow.from(hour: (mins / 60) % 24)
            matchesObserved = (reminderWindow == best)
        } else {
            matchesObserved = nil
        }

        return TriggerContextProfile(
            hasCue: !cue.isEmpty,
            cueText: cue,
            hasContextTag: !contextTag.isEmpty,
            contextTag: contextTag,
            configuredReminderMinutes: habit.reminderMinutes,
            preferredTimeWindow: resolvedProfile.preferredTimeWindow,
            observedBestWindow: observedBest,
            observedWindowSampleCount: sampleCount,
            reminderMatchesObservedWindow: matchesObserved
        )
    }

    static func computeConsistency(
        for habit: Habit,
        schedule: ScheduleProfile? = nil,
        endingOn today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> ConsistencyMetrics {
        let resolvedSchedule = schedule ?? resolveScheduleProfile(for: habit, on: today, calendar: calendar, defaults: defaults)

        let m7 = windowAdherence(for: habit, schedule: resolvedSchedule, days: 7, endingOn: today, calendar: calendar)
        let m14 = windowAdherence(for: habit, schedule: resolvedSchedule, days: 14, endingOn: today, calendar: calendar)
        let m30 = windowAdherence(for: habit, schedule: resolvedSchedule, days: 30, endingOn: today, calendar: calendar)
        let m90 = windowAdherence(for: habit, schedule: resolvedSchedule, days: 90, endingOn: today, calendar: calendar)

        // مقارنة آخر 14 يوماً بالـ 14 يوماً السابقة لها لاكتشاف الاتجاه.
        let prevEnd = today.adding(days: -14)
        let prev14 = windowAdherence(for: habit, schedule: resolvedSchedule, days: 14, endingOn: prevEnd, calendar: calendar)
        let trend: ConsistencyTrend
        if m14.expected < 3 || prev14.expected < 3 {
            trend = .insufficientData
        } else {
            let delta = m14.rate - prev14.rate
            if delta >= 0.12 {
                trend = .improving
            } else if delta <= -0.12 {
                trend = .declining
            } else {
                trend = .stable
            }
        }

        return ConsistencyMetrics(
            rate7Days: m7.rate,
            rate14Days: m14.rate,
            rate30Days: m30.rate,
            rate90Days: m90.rate,
            completed30Days: m30.done,
            expected30Days: m30.expected,
            pausedDays30Days: m30.paused,
            trend: trend
        )
    }

    static func assessMaturity(
        for habit: Habit,
        consistency: ConsistencyMetrics,
        endingOn today: DayKey = DayKey.today(calendar: .gregorian())
    ) -> HabitMaturityAssessment {
        let activeDays = Set(habit.logs.compactMap(\.day)).count
        let strengthPct = habit.strengthPercent(today: today)
        let momentum = momentumScore(for: habit, endingOn: today)
        let current = habit.currentStreak(today: today)
        let best = habit.bestStreak(today: today)

        let stage: HabitMaturityStage
        if consistency.expected30Days < 5 && activeDays < 3 {
            stage = .insufficientData
        } else if activeDays < 7 || strengthPct < 30 {
            stage = .starting
        } else if strengthPct < 55 || consistency.rate30Days < 0.6 {
            stage = .building
        } else if strengthPct < 80 || activeDays < 25 {
            stage = .stabilizing
        } else {
            stage = .established
        }

        return HabitMaturityAssessment(
            stage: stage,
            strengthPercent: strengthPct,
            momentumScore: momentum,
            currentStreak: current,
            bestStreak: best,
            activeCompletedDays: activeDays,
            isHeuristicEstimate: true
        )
    }

    static func generateSuggestions(
        for habit: Habit,
        allHabits: [Habit],
        schedule: ScheduleProfile,
        minimum: MinimumAcceptableProfile,
        triggerContext: TriggerContextProfile,
        consistency: ConsistencyMetrics,
        defaults: UserDefaults = .standard
    ) -> [HabitImprovementSuggestion] {
        var suggestions: [HabitImprovementSuggestion] = []

        // التحقق من كفاية البيانات قبل تقديم استنتاجات سلوكية.
        if consistency.expected30Days < 5 && consistency.completed30Days < 3 {
            suggestions.append(HabitImprovementSuggestion(
                id: "keep-logging-\(habit.id.uuidString)",
                kind: .keepLoggingForInsights,
                title: "استمر في التسجيل لبناء صورة دقيقة",
                detail: "البيانات الحالية (\(consistency.completed30Days) إنجازات) غير كافية بعد لاقتراح تعديلات مبنية على النمط الفعلي.",
                basis: .observedUserHistory
            ))
            return suggestions
        }

        if !triggerContext.hasCue && consistency.rate14Days < 0.70 {
            let pct = Int((consistency.rate14Days * 100).rounded())
            suggestions.append(HabitImprovementSuggestion(
                id: "add-cue-\(habit.id.uuidString)",
                kind: .addCue,
                title: "اربط العادة بمحفز واضح",
                detail: "التزام آخر 14 يوماً هو \(pct)٪ ولا يوجد محفز محدد؛ ربط العادة بوقت أو عادة سابقة (Implementation Intention) يرفع فرص التذكر.",
                basis: .behavioralModelHeuristic
            ))
        }

        if !minimum.hasExplicitMinimumVersion && consistency.rate14Days < 0.60 {
            let pct = Int((consistency.rate14Days * 100).rounded())
            suggestions.append(HabitImprovementSuggestion(
                id: "add-minimum-\(habit.id.uuidString)",
                kind: .addMinimumVersion,
                title: "حدّد نسخة مصغرة لليوم المزدحم",
                detail: "مع نسبة التزام \(pct)٪ خلال أسبوعين، تحديد نسخة دقيقتين يمنع الانقطاع الكامل في الأيام الصعبة.",
                basis: .behavioralModelHeuristic
            ))
        }

        if triggerContext.reminderMatchesObservedWindow == false,
           let observed = triggerContext.observedBestWindow {
            suggestions.append(HabitImprovementSuggestion(
                id: "adjust-reminder-\(habit.id.uuidString)",
                kind: .adjustReminderToObservedWindow,
                title: "حرّك وقت التذكير إلى \(observed.title)",
                detail: "بناءً على \(triggerContext.observedWindowSampleCount) سجلات بوقت فعلي، تنجز هذه العادة غالباً في \(observed.title) خلاف وقت التذكير الحالي.",
                basis: .observedUserHistory
            ))
        }

        let conflicts = reminderConflicts(in: allHabits, thresholdMinutes: 15, defaults: defaults)
            .filter { $0.firstHabitID == habit.id || $0.secondHabitID == habit.id }
        if let conflict = conflicts.first {
            let otherName = conflict.firstHabitID == habit.id ? conflict.secondHabitName : conflict.firstHabitName
            suggestions.append(HabitImprovementSuggestion(
                id: "conflict-\(habit.id.uuidString)",
                kind: .resolveReminderConflict,
                title: "تعارض تذكير مع «\(otherName)»",
                detail: "الفارق بين التذكيرين \(conflict.gapMinutes) دقيقة فقط؛ المباعدة بأكثر من 15 دقيقة تقلل التشتت.",
                basis: .observedUserHistory
            ))
        }

        if case .daily = schedule.kind,
           consistency.expected30Days >= 14,
           consistency.rate30Days < 0.45 {
            let pct = Int((consistency.rate30Days * 100).rounded())
            let suggestedWeekly = max(2, min(5, Int((Double(consistency.completed30Days) / 4.0).rounded())))
            suggestions.append(HabitImprovementSuggestion(
                id: "soften-schedule-\(habit.id.uuidString)",
                kind: .softenScheduleToFlexible,
                title: "جرّب جدولاً أسبوعياً مرناً (\(suggestedWeekly) مرات/أسبوع)",
                detail: "الالتزام اليومي الحالي \(pct)٪؛ تقليل التكرار المستهدف مؤقتاً يخفف الضغط ويحافظ على الاستمرارية.",
                basis: .observedUserHistory
            ))
        }

        return suggestions
    }

    // MARK: - الدوال الحالية (مع مراعاة الجداول غير اليومية والمرنة)

    /// درجة الزخم (0–100): تجمع التزام آخر 7 أيام (60%) وآخر 30 يوماً (40%).
    static func momentumScore(
        for habit: Habit,
        endingOn day: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> Int {
        let schedule = resolveScheduleProfile(for: habit, on: day, calendar: calendar, defaults: defaults)
        if case .flexibleWeekly = schedule.kind {
            let c = computeConsistency(for: habit, schedule: schedule, endingOn: day, calendar: calendar, defaults: defaults)
            let weighted = (c.rate7Days * 0.6) + (c.rate30Days * 0.4)
            return min(max(Int((weighted * 100).rounded()), 0), 100)
        }
        let p7 = habit.completion(lastDays: 7, endingOn: day)
        let p30 = habit.completion(lastDays: 30, endingOn: day)
        let f7 = p7.total > 0 ? p7.fraction : 0
        let f30 = p30.total > 0 ? p30.fraction : f7
        let weighted = (f7 * 0.6) + (f30 * 0.4)
        return min(max(Int((weighted * 100).rounded()), 0), 100)
    }

    /// العادات المعرّضة للخطر اليوم (قاعدة لا تفوّتها مرتين أو تراجع الالتزام تحت 50%).
    static func habitsAtRisk(
        from habits: [Habit],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard
    ) -> [HabitRiskItem] {
        habits.compactMap { habit in
            guard !HabitManagementPersistence.isArchived(habit.id, defaults: defaults),
                  habit.existed(on: today),
                  !habit.isPaused(on: today),
                  !habit.isCompleted(on: today) else { return nil }

            let schedule = resolveScheduleProfile(for: habit, on: today, defaults: defaults)
            if case .flexibleWeekly = schedule.kind {
                // العادة الأسبوعية المرنة لا تُعد متعثرة إذا حققت هدف الأسبوع بالفعل.
                guard !schedule.weeklyTargetMet else { return nil }
                let consistency = computeConsistency(for: habit, schedule: schedule, endingOn: today, defaults: defaults)
                if consistency.rate14Days < 0.5 && consistency.expected30Days >= 4 {
                    return HabitRiskItem(
                        id: habit.id,
                        name: habit.name,
                        icon: habit.icon,
                        colorName: habit.colorName,
                        currentStreak: habit.currentStreak(today: today),
                        rate7Days: consistency.rate7Days,
                        reason: "متبقٍ \(max(schedule.weeklyTargetCount - schedule.weeklyDoneCount, 1)) إنجاز لهدف هذا الأسبوع"
                    )
                }
                return nil
            }

            guard habit.isScheduled(on: today) else { return nil }

            let streak = habit.currentStreak(today: today)
            let p7 = habit.completion(lastDays: 7, endingOn: today)

            if habit.isAtRisk(today: today) {
                return HabitRiskItem(
                    id: habit.id,
                    name: habit.name,
                    icon: habit.icon,
                    colorName: habit.colorName,
                    currentStreak: streak,
                    rate7Days: p7.fraction,
                    reason: "فاتت آخر مرة مجدولة — لا تفوّتها مرتين"
                )
            }

            if streak >= 3 {
                return HabitRiskItem(
                    id: habit.id,
                    name: habit.name,
                    icon: habit.icon,
                    colorName: habit.colorName,
                    currentStreak: streak,
                    rate7Days: p7.fraction,
                    reason: "سلسلة \(streak) أيام بانتظار الإنجاز اليوم"
                )
            }

            if p7.total >= 3 && p7.fraction < 0.5 {
                return HabitRiskItem(
                    id: habit.id,
                    name: habit.name,
                    icon: habit.icon,
                    colorName: habit.colorName,
                    currentStreak: streak,
                    rate7Days: p7.fraction,
                    reason: "التزام الأسبوع \(Int((p7.fraction * 100).rounded()))٪ — جرّب النسخة المصغّرة"
                )
            }

            return nil
        }
        .sorted { lhs, rhs in
            if lhs.currentStreak != rhs.currentStreak { return lhs.currentStreak > rhs.currentStreak }
            return lhs.rate7Days < rhs.rate7Days
        }
    }

    /// كشف تداخل أوقات التذكير (فارق 15 دقيقة أو أقل بين عادتين نشطتين).
    static func reminderConflicts(
        in habits: [Habit],
        thresholdMinutes: Int = 15,
        defaults: UserDefaults = .standard
    ) -> [ReminderConflict] {
        let activeWithReminders = habits.compactMap { habit -> (Habit, Int)? in
            guard !HabitManagementPersistence.isArchived(habit.id, defaults: defaults),
                  let mins = habit.reminderMinutes else { return nil }
            return (habit, mins)
        }
        .sorted { $0.1 < $1.1 }

        guard activeWithReminders.count >= 2 else { return [] }

        var conflicts: [ReminderConflict] = []
        for idx in 0..<(activeWithReminders.count - 1) {
            let first = activeWithReminders[idx]
            let second = activeWithReminders[idx + 1]
            let gap = abs(second.1 - first.1)
            if gap <= thresholdMinutes {
                conflicts.append(
                    ReminderConflict(
                        firstHabitID: first.0.id,
                        firstHabitName: first.0.name,
                        secondHabitID: second.0.id,
                        secondHabitName: second.0.name,
                        gapMinutes: gap
                    )
                )
            }
        }
        return conflicts
    }

    /// اقتراح الخطوة الأهم الآن في لوحة التحكم بناءً على الوقت الحالي والبيانات الفعلية.
    static func nextBestAction(
        habits: [Habit],
        tasks: [DailyTask],
        routines: [Routine] = GoalRoutinePersistence.load().routines,
        routineLogs: [String: RoutineDayLog] = GoalRoutinePersistence.load().routineLogs,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> NextBestAction {
        let today = DayKey(date: now, calendar: calendar)
        let hour = calendar.component(.hour, from: now)

        // 1. روتين الصباح (قبل 12 ظهراً) أو المساء (بعد 5 مساءً) إذا كان مجدولاً ولم يكتمل.
        let targetKind: RoutineKind? = hour < 12 ? .morning : (hour >= 17 ? .evening : nil)
        if let targetKind,
           let routine = routines.first(where: { !$0.isTemplate && $0.kind == targetKind && $0.isScheduled(on: today) }) {
            let logKey = GoalRoutinePersistence.logKey(routineID: routine.id, day: today)
            let log = routineLogs[logKey] ?? RoutineDayLog()
            if !log.isComplete(for: routine) {
                return NextBestAction(
                    kind: .activeRoutine(routine.id),
                    title: "وقت \(routine.title)",
                    subtitle: "\(routine.steps.count) خطوات · \(routine.totalDurationMinutes) دقيقة",
                    systemImage: routine.kind.systemImage,
                    tintName: "indigo"
                )
            }
        }

        // 2. عادة مهددة بكسر السلسلة أو قاعدة لا تفوتها مرتين.
        if let topRisk = habitsAtRisk(from: habits, today: today, defaults: defaults).first {
            return NextBestAction(
                kind: .atRiskHabit(topRisk.id),
                title: "ركّز على «\(topRisk.name)»",
                subtitle: topRisk.reason,
                systemImage: topRisk.icon,
                tintName: "orange"
            )
        }

        // 3. مهام متأخرة.
        let overdueCount = tasks.filter { $0.isOverdue(asOf: now, calendar: calendar) }.count
        if overdueCount > 0 {
            return NextBestAction(
                kind: .overdueTasks(overdueCount),
                title: "معالجة المهام المتأخرة (\(overdueCount))",
                subtitle: "ترحيلها لليوم أو إنجاز أهمها لتصفية ذهنك",
                systemImage: "exclamationmark.circle.fill",
                tintName: "red"
            )
        }

        // 4. المتبقي اليوم.
        let pendingHabits = habits.filter {
            !HabitManagementPersistence.isArchived($0.id, defaults: defaults)
                && $0.isScheduled(on: today)
                && !$0.isPaused(on: today)
                && !$0.isCompleted(on: today)
        }.count
        let pendingTasks = tasks.filter { !$0.isDone && $0.isDue(on: now, calendar: calendar) }.count
        let totalPending = pendingHabits + pendingTasks

        if totalPending > 0 {
            return NextBestAction(
                kind: .pendingToday(totalPending),
                title: "متبقٍ \(totalPending) عناصر ليومك",
                subtitle: "خطوة واحدة الآن تحافظ على إيقاعك اليومي",
                systemImage: "sparkles",
                tintName: "teal"
            )
        }

        return NextBestAction(
            kind: .allDone,
            title: "أنجزت كل التزامات اليوم!",
            subtitle: "يوم متوازن ومكتمل — استمتع بوقتك",
            systemImage: "checkmark.seal.fill",
            tintName: "green"
        )
    }

    // MARK: - أدوات مساعدة للحسابات الزمنية

    private static func startOfWeek(containing day: DayKey, calendar: Calendar) -> DayKey {
        let offsetFromSunday = (day.weekday - 1 + 7) % 7
        return day.adding(days: -offsetFromSunday)
    }

    private static func windowAdherence(
        for habit: Habit,
        schedule: ScheduleProfile,
        days: Int,
        endingOn endDay: DayKey,
        calendar: Calendar
    ) -> (done: Int, expected: Int, paused: Int, rate: Double) {
        guard days > 0 else { return (0, 0, 0, 0) }

        var pausedCount = 0
        if case .flexibleWeekly(let weeklyTarget) = schedule.kind {
            var totalDone = 0
            var totalExpected = 0
            var activeDaysInWindow = 0

            for offset in 0..<days {
                let cursor = endDay.adding(days: -offset)
                guard habit.existed(on: cursor) else { continue }
                if habit.isPaused(on: cursor) {
                    pausedCount += 1
                    continue
                }
                activeDaysInWindow += 1
                if habit.isCompleted(on: cursor) {
                    totalDone += 1
                }
            }

            guard activeDaysInWindow > 0 else { return (0, 0, pausedCount, 0) }
            let weeksFraction = Double(activeDaysInWindow) / 7.0
            totalExpected = max(1, Int((Double(weeklyTarget) * weeksFraction).rounded()))
            let rate = min(Double(totalDone) / Double(totalExpected), 1.0)
            return (totalDone, totalExpected, pausedCount, rate)
        }

        var done = 0
        var expected = 0
        for offset in 0..<days {
            let cursor = endDay.adding(days: -offset)
            guard habit.existed(on: cursor) else { continue }
            if habit.isPaused(on: cursor) {
                pausedCount += 1
                continue
            }
            guard habit.isScheduled(on: cursor) else { continue }
            expected += 1
            if habit.isCompleted(on: cursor) {
                done += 1
            }
        }
        let rate = expected > 0 ? Double(done) / Double(expected) : 0
        return (done, expected, pausedCount, rate)
    }
}
