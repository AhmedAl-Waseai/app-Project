import Foundation

/// حالة العادة الموحدة بين `HabitSmartEngine` و`HabitRecoveryEngine` (Phase 3C).
nonisolated enum HabitGuidanceState: String, Codable, Equatable, Sendable {
    case onTrack
    case atRisk
    case missed
    case recoverySuggested
    case recovering
    case recovered
    case insufficientData
    case paused
    case restDay

    var title: String {
        switch self {
        case .onTrack:           return "على المسار"
        case .atRisk:            return "تراجع مبكر"
        case .missed:            return "فات موعد متوقع"
        case .recoverySuggested: return "تستحق خطة عودة"
        case .recovering:        return "في مرحلة العودة"
        case .recovered:         return "استعادت انتظامها"
        case .insufficientData:  return "بيانات غير كافية"
        case .paused:            return "متوقفة مؤقتاً"
        case .restDay:           return "يوم راحة"
        }
    }
}

/// لقطة موحدة تجمع مخرجات ذكاء العادة وذكاء التعافي في تمريرة واحدة دون تكرار حساب.
struct HabitGuidanceSnapshot: Equatable, Sendable {
    let habitID: UUID
    let habitName: String
    let asOfDay: DayKey
    let state: HabitGuidanceState
    let smartReport: HabitSmartEngine.HabitIntelligenceReport
    let recoveryReport: HabitRecoveryEngine.HabitRecoveryReport
    let isRestOrPausedToday: Bool
    let isFlexibleWeekly: Bool
    let minimumVersionText: String?
    let recommendations: [UnifiedRecommendation]
}

/// منسّق العادات والتعافي (Phase 3C):
/// يضمن تشغيل `HabitSmartEngine.analyze` مرة واحدة ثم تمرير نتيجته إلى `HabitRecoveryEngine.analyze`،
/// ويكبت التوصيات والاقتراحات المزعجة في أيام الراحة والتوقف المؤقت.
enum HabitRecoveryCoordinator {

    static func evaluate(
        habit: Habit,
        allHabits: [Habit] = [],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> HabitGuidanceSnapshot {
        let smart = HabitSmartEngine.analyze(
            habit: habit,
            allHabits: allHabits,
            today: today,
            calendar: calendar,
            defaults: defaults
        )
        let recovery = HabitRecoveryEngine.analyze(
            habit: habit,
            smartReport: smart,
            today: today,
            calendar: calendar,
            defaults: defaults
        )

        let isFlexible: Bool = {
            if case .flexibleWeekly = smart.schedule.kind { return true }
            return false
        }()

        let isPausedToday = habit.isPaused(on: today)
        let isRestDayToday: Bool = {
            guard !isPausedToday else { return false }
            switch smart.schedule.kind {
            case .daily, .flexibleWeekly:
                return false
            case .scheduledWeekdays:
                return !habit.isScheduled(on: today)
            }
        }()

        let state: HabitGuidanceState = {
            if isPausedToday { return .paused }
            if isRestDayToday && recovery.state != .recovering && recovery.state != .recovered {
                return .restDay
            }
            switch recovery.state {
            case .insufficientData:  return .insufficientData
            case .paused:            return .paused
            case .onTrack:           return .onTrack
            case .atRisk:            return .atRisk
            case .missed:            return .missed
            case .recoverySuggested: return .recoverySuggested
            case .recovering:        return .recovering
            case .recovered:         return .recovered
            }
        }()

        let isRestOrPaused = isPausedToday || isRestDayToday
        let minText = smart.minimumAcceptable.hasExplicitMinimumVersion
            ? smart.minimumAcceptable.minimumText
            : nil

        let recommendations: [UnifiedRecommendation]
        if isRestOrPaused {
            // لا نقترح تغييرات أو تحذيرات انقطاع في يوم راحة أو إجازة
            recommendations = []
        } else {
            recommendations = buildUnifiedRecommendations(
                habit: habit,
                smart: smart,
                recovery: recovery,
                state: state,
                observedAt: now,
                calendar: calendar
            )
        }

        return HabitGuidanceSnapshot(
            habitID: habit.id,
            habitName: habit.name,
            asOfDay: today,
            state: state,
            smartReport: smart,
            recoveryReport: recovery,
            isRestOrPausedToday: isRestOrPaused,
            isFlexibleWeekly: isFlexible,
            minimumVersionText: minText,
            recommendations: recommendations
        )
    }

    static func evaluateAll(
        habits: [Habit],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> [UUID: HabitGuidanceSnapshot] {
        let active = habits.filter { !HabitManagementPersistence.isArchived($0.id, defaults: defaults) }
        var map: [UUID: HabitGuidanceSnapshot] = [:]
        map.reserveCapacity(active.count)
        for habit in active {
            map[habit.id] = evaluate(
                habit: habit,
                allHabits: active,
                today: today,
                calendar: calendar,
                defaults: defaults,
                now: now
            )
        }
        return map
    }

    private static func buildUnifiedRecommendations(
        habit: Habit,
        smart: HabitSmartEngine.HabitIntelligenceReport,
        recovery: HabitRecoveryEngine.HabitRecoveryReport,
        state: HabitGuidanceState,
        observedAt: Date,
        calendar: Calendar
    ) -> [UnifiedRecommendation] {
        var candidates: [UnifiedRecommendation] = []
        let endOfDay = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: observedAt)

        if let plan = recovery.plan,
           state == .recoverySuggested || state == .missed || state == .atRisk || state == .recovering {
            let priority: RecommendationPriority = (state == .recoverySuggested || state == .missed) ? .primary : .secondary
            candidates.append(
                UnifiedRecommendation(
                    id: "habit-recovery-\(habit.id.uuidString)",
                    dedupKey: "habit:\(habit.id.uuidString):recovery",
                    sourceEngine: .habitRecovery,
                    category: .recovery,
                    title: "خطة عودة لعادة «\(habit.name)»",
                    explanation: recovery.summaryText,
                    evidence: plan.completionCriteria,
                    priority: priority,
                    confidence: recovery.metrics.hasSufficientData ? .high : .medium,
                    dataSufficiency: recovery.metrics.hasSufficientData ? .sufficient : .limited,
                    basis: .heuristicEstimate,
                    suggestedAction: plan.firstActionStep,
                    targetEntityID: habit.id,
                    observedContext: .habitDetail,
                    observedAt: observedAt,
                    validUntil: endOfDay,
                    timeWindowLabel: "آخر 30 يوماً",
                    priorityReason: priority == .primary ? "تحتاج خطة عودة متدرجة قبل استمرار الانقطاع" : "تراجع مبكر يمكن احتواؤه بالنسخة المصغرة",
                    invalidationCondition: "تتحدث عند تسجيل إنجاز جديد للعادة أو انتهاء اليوم"
                )
            )
        }

        for suggestion in smart.suggestions {
            let dedupSuffix: String = {
                switch suggestion.kind {
                case .addMinimumVersion: return "recovery" // منع تكرار اقتراح النسخة المصغرة مع خطة التعافي
                case .softenScheduleToFlexible: return "schedule"
                case .adjustReminderToObservedWindow: return "reminder"
                case .resolveReminderConflict: return "conflict"
                case .addCue: return "cue"
                case .keepLoggingForInsights: return "insufficient"
                }
            }()

            let sufficiency: RecommendationDataSufficiency = suggestion.kind == .keepLoggingForInsights ? .insufficient : .sufficient
            let conflictGroup: String? = suggestion.kind == .softenScheduleToFlexible ? "habit:\(habit.id.uuidString):schedule" : nil
            let conflictPolarity: String? = suggestion.kind == .softenScheduleToFlexible ? "soften" : nil
            candidates.append(
                UnifiedRecommendation(
                    id: suggestion.id,
                    dedupKey: "habit:\(habit.id.uuidString):\(dedupSuffix)",
                    sourceEngine: .habitSmart,
                    category: .habit,
                    title: suggestion.title,
                    explanation: suggestion.detail,
                    evidence: "التزام 14 يوماً: \(Int((smart.consistency.rate14Days * 100).rounded()))٪",
                    priority: suggestion.kind == .keepLoggingForInsights ? .low : .secondary,
                    confidence: suggestion.basis == .observedUserHistory ? .high : .medium,
                    dataSufficiency: sufficiency,
                    basis: suggestion.basis == .observedUserHistory ? .observedFact : .heuristicEstimate,
                    suggestedAction: suggestion.title,
                    targetEntityID: habit.id,
                    observedContext: .habitDetail,
                    observedAt: observedAt,
                    validUntil: endOfDay,
                    conflictGroup: conflictGroup,
                    conflictPolarity: conflictPolarity,
                    timeWindowLabel: "آخر 14 يوماً",
                    priorityReason: sufficiency == .insufficient ? "البيانات المتاحة غير كافية لتقديم توصية أقوى" : "مبنية على نمط الالتزام المسجل",
                    invalidationCondition: "تتحدث عند تغير سجل الإنجاز أو إعدادات العادة"
                )
            )
        }

        return RecommendationAggregator.aggregate(candidates, for: .habitDetail, asOf: observedAt, maxCount: 3)
    }
}
