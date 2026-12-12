import Foundation
import SwiftUI

/// أوزان احتساب التقدم المركب للهدف (يتم تطبيعها تلقائياً على الإشارات المتوفرة).
nonisolated struct GoalSignalWeights: Codable, Equatable, Sendable {
    var targetWeight: Double = 0.35
    var milestonesWeight: Double = 0.25
    var tasksWeight: Double = 0.25
    var habitsWeight: Double = 0.15

    static let `default` = GoalSignalWeights()
    static let equal = GoalSignalWeights(targetWeight: 0.25, milestonesWeight: 0.25, tasksWeight: 0.25, habitsWeight: 0.25)
    static let executionFocused = GoalSignalWeights(targetWeight: 0.20, milestonesWeight: 0.20, tasksWeight: 0.45, habitsWeight: 0.15)
}

/// حالة وتيرة الإنجاز المتوقعة للهدف.
nonisolated enum GoalPaceStatus: String, Codable, Equatable, Sendable {
    case completed
    case onTrack
    case atRisk
    case behind
    case noTargetDate
    case insufficientData

    var title: String {
        switch self {
        case .completed: "مكتمل"
        case .onTrack: "على المسار"
        case .atRisk: "يحتاج تسريعاً"
        case .behind: "متأخر عن الخطة"
        case .noTargetDate: "مرن (بدون موعد)"
        case .insufficientData: "بانتظار بيانات كافية"
        }
    }

    var systemImage: String {
        switch self {
        case .completed: "checkmark.seal.fill"
        case .onTrack: "gauge.with.dots.needle.67percent"
        case .atRisk: "exclamationmark.triangle.fill"
        case .behind: "clock.badge.exclamationmark.fill"
        case .noTargetDate: "infinity"
        case .insufficientData: "sparkles"
        }
    }

    @MainActor
    var tint: Color {
        switch self {
        case .completed: AppColors.emerald
        case .onTrack: AppColors.brightTeal
        case .atRisk: AppColors.luminousAmber
        case .behind: AppColors.crimson
        case .noTargetDate: AppColors.electricIndigo
        case .insufficientData: AppColors.secondaryText
        }
    }
}

/// توقّع إنجاز الهدف المبني على السرعة الفعلية والأوزان المركبة.
nonisolated struct GoalCompletionForecast: Equatable, Sendable {
    let weightedFraction: Double
    let remainingFraction: Double
    let dailyVelocity: Double
    let estimatedCompletionDate: Date?
    let estimatedDaysRemaining: Int?
    let daysUntilTarget: Int?
    let paceStatus: GoalPaceStatus
    let summaryText: String
}

/// مخزن جانبي لأوزان الأهداف (دون تعديل مخطط SwiftData V7).
nonisolated enum GoalIntelligenceStore {
    static let storageKey = "personalos.goals.weights.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [String: GoalSignalWeights] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: GoalSignalWeights].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAll(_ map: [String: GoalSignalWeights], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func weights(for goalID: UUID, defaults: UserDefaults = .standard) -> GoalSignalWeights {
        loadAll(defaults: defaults)[goalID.uuidString] ?? .default
    }

    static func saveWeights(_ weights: GoalSignalWeights, for goalID: UUID, defaults: UserDefaults = .standard) {
        var map = loadAll(defaults: defaults)
        if weights == .default {
            map.removeValue(forKey: goalID.uuidString)
        } else {
            map[goalID.uuidString] = weights
        }
        saveAll(map, defaults: defaults)
    }

    static func removeWeights(for goalID: UUID, defaults: UserDefaults = .standard) {
        var map = loadAll(defaults: defaults)
        if map.removeValue(forKey: goalID.uuidString) != nil {
            saveAll(map, defaults: defaults)
        }
    }
}

/// محرك ذكاء الأهداف: التقدم الموزون وتوقّع تاريخ الإنجاز.
enum GoalIntelligenceEngine {

    /// يحسب نسبة التقدم الموزونة للهدف عبر تطبيع الأوزان على الإشارات النشطة فقط.
    @MainActor
    static func weightedFraction(
        for goal: Goal,
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        extended: GoalExtendedData,
        weights: GoalSignalWeights? = nil,
        today: DayKey = DayKey.today(calendar: .gregorian()),
        defaults: UserDefaults = .standard
    ) -> Double {
        if goal.isCompleted { return 1.0 }

        let resolvedWeights = weights ?? GoalIntelligenceStore.weights(for: goal.id, defaults: defaults)
        var weightedSum: Double = 0
        var totalActiveWeight: Double = 0

        if let target = extended.target, target.targetValue > 0 {
            let w = max(0, resolvedWeights.targetWeight)
            if w > 0 {
                weightedSum += target.fraction * w
                totalActiveWeight += w
            }
        }

        if !extended.milestones.isEmpty {
            let w = max(0, resolvedWeights.milestonesWeight)
            if w > 0 {
                let done = extended.milestones.filter(\.isCompleted).count
                let frac = Double(done) / Double(extended.milestones.count)
                weightedSum += frac * w
                totalActiveWeight += w
            }
        }

        let taskProg = goal.progress(tasks: tasks, links: links)
        if taskProg.total > 0 {
            let w = max(0, resolvedWeights.tasksWeight)
            if w > 0 {
                weightedSum += taskProg.fraction * w
                totalActiveWeight += w
            }
        }

        if !extended.linkedHabitIDs.isEmpty {
            let linked = habits.filter { extended.linkedHabitIDs.contains($0.id) }
            if !linked.isEmpty {
                let w = max(0, resolvedWeights.habitsWeight)
                if w > 0 {
                    let avg = linked.map { $0.completion(lastDays: 7, endingOn: today).fraction }.reduce(0, +) / Double(linked.count)
                    weightedSum += avg * w
                    totalActiveWeight += w
                }
            }
        }

        guard totalActiveWeight > 0 else {
            return GoalSmartEngine.combinedFraction(
                for: goal,
                tasks: tasks,
                links: links,
                habits: habits,
                extended: extended,
                today: today
            )
        }
        return min(max(weightedSum / totalActiveWeight, 0), 1)
    }

    /// يتوقع تاريخ إتمام الهدف ومؤشر الوتيرة استناداً إلى التقدم الحالي وعمر الهدف.
    @MainActor
    static func forecast(
        for goal: Goal,
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        extended: GoalExtendedData,
        weights: GoalSignalWeights? = nil,
        now: Date = .now,
        calendar: Calendar = .current,
        defaults: UserDefaults = .standard
    ) -> GoalCompletionForecast {
        let todayKey = DayKey(date: now, calendar: .gregorian())
        let fraction = weightedFraction(
            for: goal,
            tasks: tasks,
            links: links,
            habits: habits,
            extended: extended,
            weights: weights,
            today: todayKey,
            defaults: defaults
        )
        let daysUntilTarget = goal.daysUntilTarget(asOf: now, calendar: calendar)

        if goal.isCompleted || fraction >= 0.999 {
            return GoalCompletionForecast(
                weightedFraction: 1.0,
                remainingFraction: 0.0,
                dailyVelocity: 0.0,
                estimatedCompletionDate: goal.completedAt ?? now,
                estimatedDaysRemaining: 0,
                daysUntilTarget: daysUntilTarget,
                paceStatus: .completed,
                summaryText: "تم إنجاز الهدف بالكامل"
            )
        }

        let startDay = calendar.startOfDay(for: goal.createdAt)
        let todayStart = calendar.startOfDay(for: now)
        let elapsedDays = max(1, (calendar.dateComponents([.day], from: startDay, to: todayStart).day ?? 0) + 1)
        let remaining = max(0, 1.0 - fraction)

        guard fraction > 0.02 else {
            let status: GoalPaceStatus = (daysUntilTarget != nil && (daysUntilTarget ?? 0) < 0) ? .behind : .insufficientData
            let text = status == .behind
                ? "تجاوز الموعد المستهدف دون تقدم مسجل بعد"
                : "أنجز خطوة أو مهمة واحدة لحساب وتيرة الإنجاز المتوقعة"
            return GoalCompletionForecast(
                weightedFraction: fraction,
                remainingFraction: remaining,
                dailyVelocity: 0,
                estimatedCompletionDate: nil,
                estimatedDaysRemaining: nil,
                daysUntilTarget: daysUntilTarget,
                paceStatus: status,
                summaryText: text
            )
        }

        let velocity = fraction / Double(elapsedDays)
        let rawEstimatedDays = Int(ceil(remaining / max(velocity, 0.0001)))
        let estimatedDays = min(max(rawEstimatedDays, 1), 3650)
        let estimatedDate = calendar.date(byAdding: .day, value: estimatedDays, to: todayStart)

        let paceStatus: GoalPaceStatus
        let summaryText: String
        let dateFormatterText = estimatedDate.map {
            $0.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLocale.arabic))
        } ?? "—"

        if let targetDays = daysUntilTarget {
            if targetDays < 0 {
                paceStatus = .behind
                summaryText = "متأخر بـ \(abs(targetDays)) يوم · المتوقع بالوتيرة الحالية: \(dateFormatterText)"
            } else if estimatedDays <= targetDays {
                paceStatus = .onTrack
                summaryText = "على المسار الصحيح · الإنجاز المتوقع خلال \(estimatedDays) يوم (\(dateFormatterText))"
            } else if estimatedDays <= Int(Double(max(targetDays, 1)) * 1.25) {
                paceStatus = .atRisk
                summaryText = "أبطأ قليلاً من المطلوب · المتوقع \(estimatedDays) يوم مقابل \(targetDays) يوم متبقٍ"
            } else {
                paceStatus = .behind
                summaryText = "يحتاج تسريعاً · المتوقع \(dateFormatterText) بعد الموعد المحدد"
            }
        } else {
            paceStatus = .noTargetDate
            summaryText = "بالوتيرة الحالية: يُتوقع الإنجاز خلال \(estimatedDays) يوم (\(dateFormatterText))"
        }

        return GoalCompletionForecast(
            weightedFraction: fraction,
            remainingFraction: remaining,
            dailyVelocity: velocity,
            estimatedCompletionDate: estimatedDate,
            estimatedDaysRemaining: estimatedDays,
            daysUntilTarget: daysUntilTarget,
            paceStatus: paceStatus,
            summaryText: summaryText
        )
    }

    // MARK: - المرحلة 1C-C: محرك تحليل وذكاء الأهداف (Read-Only & Deterministic)

    enum GoalMeasurementKind: String, Equatable, Sendable {
        case numericTarget
        case milestoneBased
        case habitSupported
        case taskSupported
        case completionBased

        var title: String {
            switch self {
            case .numericTarget:   return "هدف رقمي قابل للقياس"
            case .milestoneBased:  return "هدف قائم على مراحل"
            case .habitSupported:  return "هدف مدعوم بعادات"
            case .taskSupported:   return "هدف مدعوم بمهام"
            case .completionBased: return "هدف قائم على الإكمال"
            }
        }
    }

    /// حالات الهدف غير المتداخلة، مرتبة حسب الأولوية:
    /// 1. `completed` -> 2. `paused` -> 3. `overdue` -> 4. `insufficientData`
    /// -> 5. `stalled` -> 6. `notStarted` -> 7. `behindSchedule` -> 8. `atRisk` -> 9. `onTrack`.
    enum GoalHealthState: String, Equatable, Sendable {
        case insufficientData
        case notStarted
        case onTrack
        case atRisk
        case behindSchedule
        case stalled
        case completed
        case overdue
        case paused

        var title: String {
            switch self {
            case .insufficientData: return "بيانات غير كافية"
            case .notStarted:       return "لم يبدأ بعد"
            case .onTrack:          return "على المسار"
            case .atRisk:           return "معرّض للتأخر"
            case .behindSchedule:   return "متأخر عن الخطة"
            case .stalled:          return "متوقف التقدم"
            case .completed:        return "مكتمل"
            case .overdue:          return "تجاوز الموعد"
            case .paused:           return "متوقف مؤقتاً"
            }
        }
    }

    enum DeadlineRisk: String, Equatable, Sendable {
        case none
        case low
        case moderate
        case high
        case overdue
        case unknown
    }

    enum GoalHealth: String, Equatable, Sendable {
        case healthy
        case needsAttention
        case critical
        case paused
        case completed
        case insufficientData
    }

    enum GoalMomentum: String, Equatable, Sendable {
        case strong
        case steady
        case slowing
        case stalled
        case insufficientData
    }

    enum ProgressConsistency: String, Equatable, Sendable {
        case consistent
        case intermittent
        case inactive
        case insufficientData
    }

    struct GoalVelocity: Equatable, Sendable {
        let dailyProgressRate: Double
        let numericRatePerDay: Double?
        let unit: String?
        let sampleWindowDays: Int
        let isHeuristicEstimate: Bool
    }

    struct NumericTargetSummary: Equatable, Sendable {
        let currentValue: Double
        let targetValue: Double
        let remainingValue: Double
        let unit: String
        let fraction: Double
    }

    struct MilestoneAnalysisSummary: Equatable, Sendable {
        let totalCount: Int
        let completedCount: Int
        let remainingCount: Int
        let weightedFraction: Double
        let usesCustomWeights: Bool
        let nextMilestone: GoalMilestone?
    }

    struct TaskSupportSummary: Equatable, Sendable {
        let totalCount: Int
        let completedCount: Int
        let openCount: Int
        let overdueCount: Int
        let withoutDueDateCount: Int
    }

    struct HabitSupportSummary: Equatable, Sendable {
        let linkedHabitCount: Int
        let averageConsistency14Days: Double?
        let habitsNeedingRecoveryCount: Int
        let expectedOpportunities14Days: Int
    }

    struct LinkedActivitySummary: Equatable, Sendable {
        let totalUniqueEvents: Int
        let eventsLast14Days: Int
        let lastActivityDate: Date?
        let domains: [ActivityDomain]
    }

    struct GoalActionRecommendation: Identifiable, Equatable, Sendable {
        enum Kind: String, Equatable, Sendable {
            case clarifyCompletionCriteria
            case updateCurrentProgress
            case breakDownNextMilestone
            case addressOverdueTasks
            case reviewSupportingHabits
            case reviewDeadline
            case resumeStalledGoal
            case reduceActiveGoalLoad
        }

        enum ConfidenceLevel: String, Equatable, Sendable {
            case high
            case medium
            case low
        }

        enum EvidenceBasis: String, Equatable, Sendable {
            case observedUserData
            case designHeuristic
        }

        let id: String
        let kind: Kind
        let title: String
        let reason: String
        let evidence: String
        let suggestedAction: String
        let confidence: ConfidenceLevel
        let basis: EvidenceBasis
        let isOptionalRecommendation: Bool
    }

    struct GoalIntelligenceReport: Equatable, Sendable {
        let goalID: UUID
        let goalTitle: String
        let measurementKind: GoalMeasurementKind
        let state: GoalHealthState
        /// التقدم الفعلي القابل للقياس (nil إذا لم يوجد معيار قياس مباشر غير مكتمل).
        let actualProgress: Double?
        /// التقدم الزمني المتوقع نحو الموعد النهائي (nil إذا لم يوجد موعد نهائي).
        let expectedProgress: Double?
        let remainingProgress: Double?
        let numericSummary: NumericTargetSummary?
        let milestoneSummary: MilestoneAnalysisSummary?
        let taskSummary: TaskSupportSummary
        let habitSummary: HabitSupportSummary
        let progressVelocity: GoalVelocity?
        let estimatedCompletionDate: Date?
        let deadlineRisk: DeadlineRisk
        let goalHealth: GoalHealth
        let goalMomentum: GoalMomentum
        let progressConsistency: ProgressConsistency
        let nextMilestone: GoalMilestone?
        let overdueTasks: [UUID]
        let linkedActivitySummary: LinkedActivitySummary
        let recommendations: [GoalActionRecommendation]
        let evidence: [String]
        let hasSufficientData: Bool
        let isHeuristicEstimate: Bool
    }

    /// تحليل شامل وحتمي للقراءة فقط لهدف واحد دون تعديل أي بيانات أو XP أو Streak.
    @MainActor
    static func analyze(
        goal: Goal,
        allGoals: [Goal] = [],
        tasks: [DailyTask] = [],
        links: [GoalTaskLink] = [],
        habits: [Habit] = [],
        habitSnapshots: [UUID: HabitGuidanceSnapshot]? = nil,
        extended: GoalExtendedData? = nil,
        milestoneWeights: [UUID: Double] = [:],
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> GoalIntelligenceReport {
        let resolvedExtended = extended ?? GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
        let todayKey = DayKey(date: now, calendar: calendar)
        let todayStart = calendar.startOfDay(for: now)
        let createdStart = calendar.startOfDay(for: goal.createdAt)
        let elapsedDays = max(1, (calendar.dateComponents([.day], from: createdStart, to: todayStart).day ?? 0) + 1)

        // 1. المهام المرتبطة بالهدف
        let linkedTasks = GoalLinkService.linkedTasks(for: goal, tasks: tasks, links: links)
        let completedTasksCount = linkedTasks.filter(\.isDone).count
        let openTasks = linkedTasks.filter { !$0.isDone }
        let overdueTaskIDs = openTasks.filter { $0.isOverdue(asOf: now, calendar: calendar) }.map(\.id)
        let taskSummary = TaskSupportSummary(
            totalCount: linkedTasks.count,
            completedCount: completedTasksCount,
            openCount: openTasks.count,
            overdueCount: overdueTaskIDs.count,
            withoutDueDateCount: 0 // DailyTask يملك day غير اختياري في المخطط الحالي
        )

        // 2. العادات المرتبطة عبر HabitRecoveryCoordinator (تمريرة موحدة)
        let linkedHabitIDs = Set(resolvedExtended.linkedHabitIDs)
        let linkedHabits = habits.filter { linkedHabitIDs.contains($0.id) }
        var habitRates14: [Double] = []
        var habitExpected14 = 0
        var habitsNeedingRecovery = 0
        for habit in linkedHabits {
            let snap = habitSnapshots?[habit.id] ?? HabitRecoveryCoordinator.evaluate(
                habit: habit,
                allHabits: habits,
                today: todayKey,
                calendar: calendar,
                defaults: defaults,
                now: now
            )
            let smart = snap.smartReport
            if smart.consistency.expected30Days > 0 {
                habitRates14.append(smart.consistency.rate14Days)
                habitExpected14 += smart.consistency.expected30Days
            }
            switch snap.state {
            case .atRisk, .missed, .recoverySuggested:
                habitsNeedingRecovery += 1
            default:
                break
            }
        }
        let habitSummary = HabitSupportSummary(
            linkedHabitCount: linkedHabits.count,
            averageConsistency14Days: habitRates14.isEmpty ? nil : (habitRates14.reduce(0, +) / Double(habitRates14.count)),
            habitsNeedingRecoveryCount: habitsNeedingRecovery,
            expectedOpportunities14Days: habitExpected14
        )

        // 3. المراحل (مع دعم الأوزان غير المتساوية)
        let milestoneSummary: MilestoneAnalysisSummary? = {
            guard !resolvedExtended.milestones.isEmpty else { return nil }
            let usesCustom = !milestoneWeights.isEmpty
            var totalWeight = 0.0
            var completedWeight = 0.0
            var completedCount = 0
            for m in resolvedExtended.milestones {
                let w = max(0.01, milestoneWeights[m.id] ?? 1.0)
                totalWeight += w
                if m.isCompleted {
                    completedWeight += w
                    completedCount += 1
                }
            }
            let weightedFrac = totalWeight > 0 ? min(max(completedWeight / totalWeight, 0), 1) : 0
            let next = resolvedExtended.milestones.first { !$0.isCompleted }
            return MilestoneAnalysisSummary(
                totalCount: resolvedExtended.milestones.count,
                completedCount: completedCount,
                remainingCount: resolvedExtended.milestones.count - completedCount,
                weightedFraction: weightedFrac,
                usesCustomWeights: usesCustom,
                nextMilestone: next
            )
        }()

        // 4. القياس الرقمي
        let numericSummary: NumericTargetSummary? = {
            guard let target = resolvedExtended.target, target.targetValue > 0 else { return nil }
            return NumericTargetSummary(
                currentValue: target.currentValue,
                targetValue: target.targetValue,
                remainingValue: max(0, target.targetValue - target.currentValue),
                unit: target.unit,
                fraction: target.fraction
            )
        }()

        // 5. تصنيف نوع الهدف
        let measurementKind: GoalMeasurementKind = {
            if numericSummary != nil { return .numericTarget }
            if milestoneSummary != nil { return .milestoneBased }
            if !linkedHabits.isEmpty { return .habitSupported }
            if !linkedTasks.isEmpty { return .taskSupported }
            return .completionBased
        }()

        // 6. سجل النشاط الموحد مع منع تكرار نفس eventKey
        let activitySummary = collectLinkedActivity(
            goal: goal,
            linkedTaskIDs: Set(linkedTasks.map(\.id)),
            linkedHabitIDs: linkedHabitIDs,
            now: now,
            calendar: calendar,
            defaults: defaults
        )

        // 7. التقدم الفعلي مقابل المتوقع (بدون خلط المهام أو العادات بالنتيجة المباشرة)
        let actualProgress: Double? = {
            if goal.isCompleted { return 1.0 }
            if let numericSummary { return numericSummary.fraction }
            if let milestoneSummary { return milestoneSummary.weightedFraction }
            return nil
        }()

        let expectedProgress: Double? = {
            guard let targetDate = goal.targetDate else { return nil }
            let targetStart = calendar.startOfDay(for: targetDate)
            let totalDays = calendar.dateComponents([.day], from: createdStart, to: targetStart).day ?? 0
            guard totalDays > 0 else { return targetStart <= todayStart ? 1.0 : 0.0 }
            let raw = Double(elapsedDays) / Double(totalDays)
            return min(max(raw, 0), 1)
        }()

        let remainingProgress = actualProgress.map { max(0, 1.0 - $0) }

        // 8. آخر تقدم/نشاط مسجل
        let progressDates: [Date] = (
            resolvedExtended.history.map(\.date)
            + resolvedExtended.milestones.compactMap(\.completedAt)
            + linkedTasks.compactMap(\.completedAt)
            + (activitySummary.lastActivityDate.map { [$0] } ?? [])
        )
        let lastProgressDate = progressDates.max()
        let daysSinceLastActivity: Int = {
            if let last = lastProgressDate {
                return max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: todayStart).day ?? 0)
            }
            return elapsedDays
        }()

        // 9. كفاية البيانات للتحليل والتوقع الزمني
        let hasMeasurableOutcome = (numericSummary != nil || milestoneSummary != nil)
        let hasAnySupportSignal = (!linkedTasks.isEmpty || !linkedHabits.isEmpty || activitySummary.totalUniqueEvents > 0 || !resolvedExtended.history.isEmpty)
        let hasSufficientDataForState = goal.isCompleted || goal.isPaused || goal.isArchived || goal.targetDate != nil || hasMeasurableOutcome || hasAnySupportSignal
        let hasSufficientDataForForecast: Bool = {
            guard let actual = actualProgress, actual > 0.02, !goal.isCompleted else { return false }
            guard elapsedDays >= 3 else { return false }
            let distinctActivityDays = max(resolvedExtended.history.count, activitySummary.totalUniqueEvents)
            return distinctActivityDays >= 2 || actual >= 0.15
        }()

        // 10. السرعة والتوقع الزمني (فقط عند توافر بيانات كافية)
        let velocity: GoalVelocity?
        let estimatedDate: Date?
        if hasSufficientDataForForecast, let actual = actualProgress, let rem = remainingProgress, rem > 0 {
            let dailyRate = actual / Double(elapsedDays)
            let numericRate = numericSummary.map { $0.currentValue / Double(elapsedDays) }
            velocity = GoalVelocity(
                dailyProgressRate: dailyRate,
                numericRatePerDay: numericRate,
                unit: numericSummary?.unit,
                sampleWindowDays: elapsedDays,
                isHeuristicEstimate: true
            )
            let estDays = min(max(Int(ceil(rem / max(dailyRate, 0.0001))), 1), 3650)
            estimatedDate = calendar.date(byAdding: .day, value: estDays, to: todayStart)
        } else {
            velocity = nil
            estimatedDate = nil
        }

        // 11. تحديد الحالة وفق ترتيب الأولوية الواضح
        let isOverdue = goal.isTargetOverdue(asOf: now, calendar: calendar)
        let isStalled: Bool = {
            guard !goal.isCompleted && !goal.isPaused && !goal.isArchived else { return false }
            if let actual = actualProgress, actual >= 1.0 { return false }
            let hasStartProgress = (actualProgress ?? 0) > 0 || activitySummary.totalUniqueEvents > 0 || completedTasksCount > 0
            if hasStartProgress {
                return daysSinceLastActivity >= 14
            }
            return elapsedDays >= 14
        }()

        let state: GoalHealthState = {
            if goal.isCompleted { return .completed }
            if goal.isPaused || goal.isArchived { return .paused }
            if isOverdue { return .overdue }
            if !hasSufficientDataForState { return .insufficientData }
            if isStalled { return .stalled }

            let hasStarted = (actualProgress ?? 0) > 0 || completedTasksCount > 0 || activitySummary.totalUniqueEvents > 0 || !resolvedExtended.history.isEmpty
            if !hasStarted {
                if let exp = expectedProgress, exp >= 0.30, elapsedDays >= 7 {
                    return .behindSchedule
                }
                return .notStarted
            }

            if let actual = actualProgress, let exp = expectedProgress {
                let gap = exp - actual
                if gap > 0.20 { return .behindSchedule }
                if gap > 0.08 { return .atRisk }
            }

            if !overdueTaskIDs.isEmpty || habitsNeedingRecovery > 0 || daysSinceLastActivity >= 7 {
                return .atRisk
            }

            return .onTrack
        }()

        // 12. مخاطر الموعد والصحة والزخم والاتساق
        let deadlineRisk: DeadlineRisk = {
            if goal.isCompleted { return .none }
            if goal.targetDate == nil { return .unknown }
            if isOverdue { return .overdue }
            switch state {
            case .overdue:
                return .overdue
            case .behindSchedule, .stalled:
                return .high
            case .atRisk:
                return .moderate
            case .insufficientData, .paused:
                return .unknown
            case .onTrack, .notStarted, .completed:
                if let daysLeft = goal.daysUntilTarget(asOf: now, calendar: calendar), daysLeft <= 7, (actualProgress ?? 0) < 0.8 {
                    return .moderate
                }
                return .low
            }
        }()

        let goalHealth: GoalHealth = {
            switch state {
            case .completed:        return .completed
            case .paused:           return .paused
            case .insufficientData: return .insufficientData
            case .overdue, .stalled, .behindSchedule: return .critical
            case .atRisk:           return .needsAttention
            case .onTrack, .notStarted: return .healthy
            }
        }()

        let goalMomentum: GoalMomentum = {
            if !hasSufficientDataForState || (elapsedDays < 3 && activitySummary.totalUniqueEvents == 0 && (actualProgress ?? 0) == 0) {
                return .insufficientData
            }
            if state == .stalled { return .stalled }
            if activitySummary.eventsLast14Days >= 4 || (daysSinceLastActivity <= 3 && (actualProgress ?? 0) > 0) {
                return .strong
            }
            if activitySummary.eventsLast14Days >= 1 || daysSinceLastActivity <= 7 {
                return .steady
            }
            return .slowing
        }()

        let progressConsistency: ProgressConsistency = {
            if !hasSufficientDataForState || elapsedDays < 5 {
                return .insufficientData
            }
            if activitySummary.eventsLast14Days >= 4 { return .consistent }
            if activitySummary.eventsLast14Days >= 1 || !resolvedExtended.history.isEmpty { return .intermittent }
            return .inactive
        }()

        // 13. الأدلة والتوصيات القابلة للتفسير
        var evidence: [String] = []
        if let numericSummary {
            evidence.append("التقدم الرقمي: \(Int(numericSummary.currentValue)) / \(Int(numericSummary.targetValue)) \(numericSummary.unit)")
        }
        if let milestoneSummary {
            evidence.append("المراحل المكتملة: \(milestoneSummary.completedCount) من \(milestoneSummary.totalCount)")
        }
        if taskSummary.totalCount > 0 {
            evidence.append("المهام المرتبطة: \(taskSummary.completedCount)/\(taskSummary.totalCount) (متأخر: \(taskSummary.overdueCount))")
        }
        if habitSummary.linkedHabitCount > 0 {
            evidence.append("العادات الداعمة: \(habitSummary.linkedHabitCount) (متعثرة: \(habitSummary.habitsNeedingRecoveryCount))")
        }
        evidence.append("أحداث النشاط الفريدة: \(activitySummary.totalUniqueEvents)")

        let recommendations = buildRecommendations(
            goal: goal,
            allGoals: allGoals,
            measurementKind: measurementKind,
            state: state,
            actualProgress: actualProgress,
            expectedProgress: expectedProgress,
            milestoneSummary: milestoneSummary,
            taskSummary: taskSummary,
            habitSummary: habitSummary,
            daysSinceLastActivity: daysSinceLastActivity,
            now: now,
            calendar: calendar
        )

        return GoalIntelligenceReport(
            goalID: goal.id,
            goalTitle: goal.title,
            measurementKind: measurementKind,
            state: state,
            actualProgress: actualProgress,
            expectedProgress: expectedProgress,
            remainingProgress: remainingProgress,
            numericSummary: numericSummary,
            milestoneSummary: milestoneSummary,
            taskSummary: taskSummary,
            habitSummary: habitSummary,
            progressVelocity: velocity,
            estimatedCompletionDate: estimatedDate,
            deadlineRisk: deadlineRisk,
            goalHealth: goalHealth,
            goalMomentum: goalMomentum,
            progressConsistency: progressConsistency,
            nextMilestone: milestoneSummary?.nextMilestone,
            overdueTasks: overdueTaskIDs,
            linkedActivitySummary: activitySummary,
            recommendations: recommendations,
            evidence: evidence,
            hasSufficientData: hasSufficientDataForState,
            isHeuristicEstimate: true
        )
    }

    // MARK: - أدوات داخلية للتحليل

    @MainActor
    private static func collectLinkedActivity(
        goal: Goal,
        linkedTaskIDs: Set<UUID>,
        linkedHabitIDs: Set<UUID>,
        now: Date,
        calendar: Calendar,
        defaults: UserDefaults
    ) -> LinkedActivitySummary {
        let linkedBookIDs = Set(
            LibraryPersistence.loadBooks(defaults: defaults)
                .filter { $0.linkedGoalID == goal.id }
                .map(\.id)
        )
        let linkedCourseLessonIDs = Set(
            LearningKnowledgeStore.loadCourses(defaults: defaults)
                .filter { $0.linkedGoalID == goal.id }
                .flatMap { $0.lessons.map(\.id) }
        )
        let linkedFocusIDs = Set(
            WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
                .filter { session in
                    if let tid = session.linkedTaskID, linkedTaskIDs.contains(tid) { return true }
                    if let hid = session.linkedHabitID, linkedHabitIDs.contains(hid) { return true }
                    return false
                }
                .map(\.id)
        )

        let events = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        var seenEventKeys: Set<String> = []
        var matched: [ActivityEvent] = []

        for event in events {
            guard seenEventKeys.insert(event.eventKey).inserted else { continue }
            let isRelevant: Bool
            switch event.domain {
            case .goal:
                isRelevant = event.entityID == goal.id
            case .task:
                isRelevant = event.entityID.map { linkedTaskIDs.contains($0) } ?? false
            case .habit:
                isRelevant = event.entityID.map { linkedHabitIDs.contains($0) } ?? false
            case .reading:
                isRelevant = event.entityID.map { linkedBookIDs.contains($0) || linkedHabitIDs.contains($0) } ?? false
            case .learning:
                isRelevant = event.entityID.map { linkedCourseLessonIDs.contains($0) } ?? false
            case .focus:
                isRelevant = event.entityID.map { linkedFocusIDs.contains($0) } ?? false
            default:
                isRelevant = false
            }
            if isRelevant {
                matched.append(event)
            }
        }

        let cutoff14 = calendar.date(byAdding: .day, value: -14, to: calendar.startOfDay(for: now)) ?? now
        let recentCount = matched.filter { $0.timestamp >= cutoff14 }.count
        let lastDate = matched.map(\.timestamp).max()
        let domains = Array(Set(matched.map(\.domain))).sorted { $0.rawValue < $1.rawValue }

        return LinkedActivitySummary(
            totalUniqueEvents: matched.count,
            eventsLast14Days: recentCount,
            lastActivityDate: lastDate,
            domains: domains
        )
    }

    private static func buildRecommendations(
        goal: Goal,
        allGoals: [Goal],
        measurementKind: GoalMeasurementKind,
        state: GoalHealthState,
        actualProgress: Double?,
        expectedProgress: Double?,
        milestoneSummary: MilestoneAnalysisSummary?,
        taskSummary: TaskSupportSummary,
        habitSummary: HabitSupportSummary,
        daysSinceLastActivity: Int,
        now: Date,
        calendar: Calendar
    ) -> [GoalActionRecommendation] {
        guard state != .completed && state != .paused else { return [] }
        var recs: [GoalActionRecommendation] = []

        if measurementKind == .completionBased || measurementKind == .taskSupported || measurementKind == .habitSupported {
            recs.append(GoalActionRecommendation(
                id: "clarify-\(goal.id.uuidString)",
                kind: .clarifyCompletionCriteria,
                title: "وضّح معيار قياس الهدف",
                reason: "الهدف لا يملك قيمة رقمية مستهدفة أو مراحل محددة لقياس التقدم الحقيقي.",
                evidence: "النوع الحالي: \(measurementKind.title)",
                suggestedAction: "أضف هدفاً رقمياً أو مراحل رئيسية لتمييز التقدم الفعلي عن المهام الداعمة.",
                confidence: .high,
                basis: .observedUserData,
                isOptionalRecommendation: true
            ))
        }

        if let next = milestoneSummary?.nextMilestone, taskSummary.openCount == 0 {
            recs.append(GoalActionRecommendation(
                id: "milestone-\(goal.id.uuidString)",
                kind: .breakDownNextMilestone,
                title: "قسّم المرحلة التالية إلى مهام صغيرة",
                reason: "توجد مرحلة قادمة غير مكتملة دون مهام مفتوحة مرتبطة بها.",
                evidence: "المرحلة التالية: «\(next.title)»",
                suggestedAction: "أنشئ مهمة تنفيذية واحدة قصيرة لبدء «\(next.title)».",
                confidence: .medium,
                basis: .designHeuristic,
                isOptionalRecommendation: true
            ))
        }

        if taskSummary.overdueCount > 0 {
            recs.append(GoalActionRecommendation(
                id: "overdue-tasks-\(goal.id.uuidString)",
                kind: .addressOverdueTasks,
                title: "عالج المهام المتأخرة (\(taskSummary.overdueCount))",
                reason: "تراكم المهام المتأخرة يعطّل زخم الهدف.",
                evidence: "\(taskSummary.overdueCount) مهمة مرتبطة تجاوزت موعدها.",
                suggestedAction: "أعد جدولة المهام المتأخرة أو اختصرها إلى خطوة قابلة للتنفيذ اليوم.",
                confidence: .high,
                basis: .observedUserData,
                isOptionalRecommendation: true
            ))
        }

        if habitSummary.habitsNeedingRecoveryCount > 0 {
            recs.append(GoalActionRecommendation(
                id: "habits-\(goal.id.uuidString)",
                kind: .reviewSupportingHabits,
                title: "راجع العادات الداعمة المتعثرة",
                reason: "بعض العادات المرتبطة بالهدف في حالة تراجع أو انقطاع.",
                evidence: "\(habitSummary.habitsNeedingRecoveryCount) من \(habitSummary.linkedHabitCount) عادة داعمة تحتاج خطة عودة.",
                suggestedAction: "استخدم النسخة المصغرة للعادة الداعمة لاستعادة الإيقاع.",
                confidence: .medium,
                basis: .observedUserData,
                isOptionalRecommendation: true
            ))
        }

        if state == .overdue || state == .behindSchedule {
            let daysLeft = goal.daysUntilTarget(asOf: now, calendar: calendar)
            let evidenceText: String
            if let daysLeft, daysLeft < 0 {
                evidenceText = "تجاوز الموعد المستهدف بـ \(abs(daysLeft)) يوماً."
            } else if let actual = actualProgress, let exp = expectedProgress {
                evidenceText = "التقدم الفعلي \(Int((actual * 100).rounded()))٪ مقابل \(Int((exp * 100).rounded()))٪ متوقعاً زمنياً."
            } else {
                evidenceText = "التقدم الحالي متأخر عن الجدول الزمني."
            }
            recs.append(GoalActionRecommendation(
                id: "deadline-\(goal.id.uuidString)",
                kind: .reviewDeadline,
                title: "أعد تقييم الموعد النهائي أو النطاق",
                reason: "الفجوة بين التقدم الفعلي والوقت المتبقي تتطلب تعديل الخطة.",
                evidence: evidenceText,
                suggestedAction: "مدّد الموعد النهائي بواقعية أو قلّص نطاق الهدف الحالي.",
                confidence: .high,
                basis: .observedUserData,
                isOptionalRecommendation: true
            ))
        }

        if state == .stalled {
            recs.append(GoalActionRecommendation(
                id: "stalled-\(goal.id.uuidString)",
                kind: .resumeStalledGoal,
                title: "استأنف الهدف بخطوة صغيرة",
                reason: "لم يُسجل تقدم أو نشاط مرتبط خلال \(daysSinceLastActivity) يوماً.",
                evidence: "آخر نشاط مسجل قبل \(daysSinceLastActivity) يوماً.",
                suggestedAction: "سجّل تحديثاً يدوياً إذا كان هناك تقدم غير مسجل، أو ابدأ بمهمة لمدة 10 دقائق.",
                confidence: .medium,
                basis: .observedUserData,
                isOptionalRecommendation: true
            ))
        }

        // لا يُقترح تقليل الأهداف النشطة إلا عند وجود دليل واضح على الازدحام والتعثر معاً
        let activeGoalsCount = allGoals.filter { $0.status == .active }.count
        if activeGoalsCount >= 5 && (state == .stalled || state == .behindSchedule || state == .overdue)
            && (taskSummary.overdueCount > 0 || habitSummary.habitsNeedingRecoveryCount > 0) {
            recs.append(GoalActionRecommendation(
                id: "load-\(goal.id.uuidString)",
                kind: .reduceActiveGoalLoad,
                title: "خفّف عدد الأهداف النشطة المتزامنة",
                reason: "تزامن \(activeGoalsCount) أهداف نشطة مع تعثر هذا الهدف وتراكم التزامات متأخرة.",
                evidence: "\(activeGoalsCount) أهداف نشطة + \(taskSummary.overdueCount) مهام متأخرة + \(habitSummary.habitsNeedingRecoveryCount) عادات متعثرة.",
                suggestedAction: "جمّد هدفاً ثانوياً مؤقتاً عبر حالة «متوقف» للتركيز على الأهم.",
                confidence: .medium,
                basis: .designHeuristic,
                isOptionalRecommendation: true
            ))
        }

        return recs
    }

    /// محول التوصيات إلى النظام الموحد (Phase 3D / 3G) مع إزالة التكرار وسقف 3 توصيات.
    static func unifiedRecommendations(
        from report: GoalIntelligenceReport,
        observedAt: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> [UnifiedRecommendation] {
        let endOfDay = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: observedAt)
        let candidates: [UnifiedRecommendation] = report.recommendations.map { rec in
            let priority: RecommendationPriority = {
                switch rec.kind {
                case .reviewDeadline, .addressOverdueTasks, .resumeStalledGoal:
                    return .primary
                case .reviewSupportingHabits, .breakDownNextMilestone, .reduceActiveGoalLoad:
                    return .secondary
                case .clarifyCompletionCriteria, .updateCurrentProgress:
                    return .low
                }
            }()
            let confidence: RecommendationConfidence = {
                switch rec.confidence {
                case .high:   return .high
                case .medium: return .medium
                case .low:    return .low
                }
            }()
            let basis: RecommendationBasis = rec.basis == .observedUserData ? .observedFact : .heuristicEstimate
            let sufficiency: RecommendationDataSufficiency = {
                if report.state == .insufficientData { return .insufficient }
                return report.hasSufficientData ? .sufficient : .limited
            }()
            return UnifiedRecommendation(
                id: rec.id,
                dedupKey: "goal:\(report.goalID.uuidString):\(rec.kind.rawValue)",
                sourceEngine: .goalIntelligence,
                category: .goal,
                title: rec.title,
                explanation: rec.reason,
                evidence: rec.evidence,
                priority: priority,
                confidence: confidence,
                dataSufficiency: sufficiency,
                basis: basis,
                suggestedAction: rec.suggestedAction,
                targetEntityID: report.goalID,
                observedContext: .goalDetail,
                observedAt: observedAt,
                validUntil: endOfDay,
                conflictGroup: rec.kind == .reduceActiveGoalLoad ? "goal:\(report.goalID.uuidString):scope" : nil,
                conflictPolarity: rec.kind == .reduceActiveGoalLoad ? "reduce" : nil,
                timeWindowLabel: "منذ إنشاء الهدف",
                priorityReason: priority == .primary ? "مرتبطة بتأخر الموعد أو تعثر التقدم الفعلي" : "توصية تنظيمية داعمة للهدف",
                invalidationCondition: "تتحدث عند تسجيل تقدم جديد أو تعديل الموعد النهائي"
            )
        }
        return RecommendationAggregator.aggregate(candidates, for: .goalDetail, asOf: observedAt, maxCount: 3)
    }
}

