import Foundation

/// المحرك المصدر للتوصية الموحدة.
nonisolated enum RecommendationSourceEngine: String, Codable, Equatable, Sendable {
    case habitSmart
    case habitRecovery
    case goalIntelligence
    case weeklyReview
    case dailyPlanner
    case sleepInsights
    case wellbeing

    var title: String {
        switch self {
        case .habitSmart:       return "ذكاء العادات"
        case .habitRecovery:    return "تعافي العادات"
        case .goalIntelligence: return "ذكاء الأهداف"
        case .weeklyReview:     return "المراجعة الأسبوعية"
        case .dailyPlanner:     return "المخطط اليومي"
        case .sleepInsights:    return "رؤى النوم"
        case .wellbeing:        return "العافية والتركيز"
        }
    }
}

/// تصنيف التوصية عبر مجالات التطبيق.
nonisolated enum RecommendationCategory: String, Codable, Equatable, Sendable {
    case habit
    case recovery
    case goal
    case planning
    case review
    case sleep
    case workload

    var title: String {
        switch self {
        case .habit:    return "العادات"
        case .recovery: return "التعافي"
        case .goal:     return "الأهداف"
        case .planning: return "التخطيط"
        case .review:   return "المراجعة"
        case .sleep:    return "النوم"
        case .workload: return "الحمل اليومي"
        }
    }
}

/// أولوية التوصية (بحد أقصى توصية primary واحدة لكل سياق عرض).
nonisolated enum RecommendationPriority: Int, Codable, Equatable, Comparable, Sendable {
    case primary = 3
    case secondary = 2
    case low = 1

    static func < (lhs: RecommendationPriority, rhs: RecommendationPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// مستوى الثقة النوعي (بدون نسب مئوية مصطنعة).
nonisolated enum RecommendationConfidence: Int, Codable, Equatable, Comparable, Sendable {
    case high = 3
    case medium = 2
    case low = 1

    static func < (lhs: RecommendationConfidence, rhs: RecommendationConfidence) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// كفاية البيانات الداعمة للتوصية.
nonisolated enum RecommendationDataSufficiency: Int, Codable, Equatable, Comparable, Sendable {
    case sufficient = 3
    case limited = 2
    case insufficient = 1

    static func < (lhs: RecommendationDataSufficiency, rhs: RecommendationDataSufficiency) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// أساس الدليل: التمييز الصريح بين الحقيقة المرصودة، والاستنتاج التحليلي، والاحتمال المبدئي.
nonisolated enum RecommendationBasis: String, Codable, Equatable, Sendable {
    case observedFact
    case heuristicEstimate
    case possibility

    var title: String {
        switch self {
        case .observedFact:      return "حقيقة مرصودة"
        case .heuristicEstimate: return "استنتاج تحليلي"
        case .possibility:       return "احتمال مبدئي"
        }
    }
}

/// السياق الذي تُعرض فيه التوصية.
nonisolated enum RecommendationContext: String, Codable, Equatable, Sendable {
    case dailyPlan
    case habitDetail
    case goalDetail
    case weeklyReview
    case dashboard
}

/// توصية موحدة غير ملزمة عبر جميع محركات Personal OS (Phase 3G + D4-A).
/// لا تطبّق أي تعديل تلقائي على العادات أو الأهداف أو المهام أو XP/Streaks.
nonisolated struct UnifiedRecommendation: Identifiable, Equatable, Sendable {
    let id: String
    /// مفتاح منع التكرار عبر المحركات (مثل `habit:<uuid>:recovery` أو `goal:<uuid>:deadline`).
    let dedupKey: String
    let sourceEngine: RecommendationSourceEngine
    let category: RecommendationCategory
    let title: String
    let explanation: String
    let evidence: String
    let priority: RecommendationPriority
    let confidence: RecommendationConfidence
    let dataSufficiency: RecommendationDataSufficiency
    let basis: RecommendationBasis
    let suggestedAction: String?
    let targetEntityID: UUID?
    let observedContext: RecommendationContext
    let observedAt: Date
    let validUntil: Date?
    let isOptional: Bool
    /// مجموعة التعارض (عند وجود توصيتين بنفس `conflictGroup` وبقطبية مختلفة، تُرجَّح الأعلى فقط).
    let conflictGroup: String?
    /// اتجاه التوصية داخل مجموعة التعارض (مثل `reduce` مقابل `expand`).
    let conflictPolarity: String?
    /// النافذة الزمنية التي استند إليها الدليل (مثل `آخر 14 يوماً` أو `اليوم`).
    let timeWindowLabel: String?
    /// تفسير سبب ترتيب الأولوية.
    let priorityReason: String?
    /// متى تصبح هذه التوصية غير صالحة أو بحاجة لإعادة تقييم.
    let invalidationCondition: String?

    init(
        id: String,
        dedupKey: String? = nil,
        sourceEngine: RecommendationSourceEngine,
        category: RecommendationCategory,
        title: String,
        explanation: String,
        evidence: String,
        priority: RecommendationPriority,
        confidence: RecommendationConfidence,
        dataSufficiency: RecommendationDataSufficiency = .sufficient,
        basis: RecommendationBasis,
        suggestedAction: String?,
        targetEntityID: UUID? = nil,
        observedContext: RecommendationContext,
        observedAt: Date = .now,
        validUntil: Date? = nil,
        isOptional: Bool = true,
        conflictGroup: String? = nil,
        conflictPolarity: String? = nil,
        timeWindowLabel: String? = nil,
        priorityReason: String? = nil,
        invalidationCondition: String? = nil
    ) {
        self.id = id
        self.dedupKey = dedupKey ?? id
        self.sourceEngine = sourceEngine
        self.category = category
        self.title = title
        self.explanation = explanation
        self.evidence = evidence
        self.priority = priority
        self.confidence = confidence
        self.dataSufficiency = dataSufficiency
        self.basis = basis
        self.suggestedAction = suggestedAction
        self.targetEntityID = targetEntityID
        self.observedContext = observedContext
        self.observedAt = observedAt
        self.validUntil = validUntil
        self.isOptional = isOptional
        self.conflictGroup = conflictGroup
        self.conflictPolarity = conflictPolarity
        self.timeWindowLabel = timeWindowLabel
        self.priorityReason = priorityReason
        self.invalidationCondition = invalidationCondition
    }
}

/// مجمّع ومنقّح التوصيات الموحد (Deduplication + Validity + Conflict Resolution + Priority Ordering + Cap).
nonisolated enum RecommendationAggregator {

    static func aggregate(
        _ candidates: [UnifiedRecommendation],
        for context: RecommendationContext,
        asOf now: Date = .now,
        maxCount: Int = 3,
        validEntityIDs: Set<UUID>? = nil
    ) -> [UnifiedRecommendation] {
        guard maxCount > 0 else { return [] }

        // 1. استبعاد التوصيات المنتهية الصلاحية أو المرتبطة بكيانات محذوفة/مؤرشفة
        let active = candidates.filter { rec in
            if let validUntil = rec.validUntil, validUntil < now {
                return false
            }
            if let validEntityIDs, let entityID = rec.targetEntityID, !validEntityIDs.contains(entityID) {
                return false
            }
            return true
        }

        // 2. إذا وُجدت توصيات ببيانات كافية أو محدودة، نستبعد توصيات نقص البيانات المزعجة
        let hasSupported = active.contains { $0.dataSufficiency != .insufficient }
        let sufficiencyFiltered = hasSupported
            ? active.filter { $0.dataSufficiency != .insufficient }
            : active

        // 3. إزالة التكرار عبر `dedupKey` مع ترجيح الأعلى كفايةً وأولويةً وثقةً وحداثةً
        var bestByDedupKey: [String: UnifiedRecommendation] = [:]
        for rec in sufficiencyFiltered {
            if let existing = bestByDedupKey[rec.dedupKey] {
                if isBetter(rec, than: existing, in: context) {
                    bestByDedupKey[rec.dedupKey] = rec
                }
            } else {
                bestByDedupKey[rec.dedupKey] = rec
            }
        }

        // 4. كشف وحل التوصيات المتعارضة (نفس conflictGroup بقطبية متعاكسة)
        var resolvedByConflict: [UnifiedRecommendation] = []
        var bestByConflictGroup: [String: UnifiedRecommendation] = [:]
        for rec in bestByDedupKey.values {
            guard let group = rec.conflictGroup else {
                resolvedByConflict.append(rec)
                continue
            }
            if let existing = bestByConflictGroup[group] {
                if isBetter(rec, than: existing, in: context) {
                    bestByConflictGroup[group] = rec
                }
            } else {
                bestByConflictGroup[group] = rec
            }
        }
        resolvedByConflict.append(contentsOf: bestByConflictGroup.values)

        // 5. ترتيب حتمي وتطبيق السقف مع ضمان عدم ترقية توصية منخفضة الثقة أو ناقصة البيانات إلى primary
        let sorted = resolvedByConflict.sorted { lhs, rhs in
            if lhs.dataSufficiency != rhs.dataSufficiency { return lhs.dataSufficiency > rhs.dataSufficiency }
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            if lhs.confidence != rhs.confidence { return lhs.confidence > rhs.confidence }
            let lContextMatch = lhs.observedContext == context
            let rContextMatch = rhs.observedContext == context
            if lContextMatch != rContextMatch { return lContextMatch }
            if abs(lhs.observedAt.timeIntervalSince(rhs.observedAt)) > 1 {
                return lhs.observedAt > rhs.observedAt
            }
            let lRank = sourceRank(lhs.sourceEngine, in: context)
            let rRank = sourceRank(rhs.sourceEngine, in: context)
            if lRank != rRank { return lRank > rRank }
            return lhs.id < rhs.id
        }

        let capped = Array(sorted.prefix(maxCount))
        var hasAssignedPrimary = false
        return capped.map { rec in
            let canBePrimary = rec.dataSufficiency != .insufficient && rec.confidence != .low
            let normalizedPriority: RecommendationPriority
            if rec.dataSufficiency == .insufficient {
                normalizedPriority = .low
            } else if !hasAssignedPrimary && canBePrimary && (rec.priority == .primary || rec.priority == .secondary) {
                normalizedPriority = .primary
                hasAssignedPrimary = true
            } else if rec.priority == .primary {
                normalizedPriority = .secondary
            } else {
                normalizedPriority = rec.priority
            }

            return UnifiedRecommendation(
                id: rec.id,
                dedupKey: rec.dedupKey,
                sourceEngine: rec.sourceEngine,
                category: rec.category,
                title: rec.title,
                explanation: rec.explanation,
                evidence: rec.evidence,
                priority: normalizedPriority,
                confidence: rec.confidence,
                dataSufficiency: rec.dataSufficiency,
                basis: rec.basis,
                suggestedAction: rec.suggestedAction,
                targetEntityID: rec.targetEntityID,
                observedContext: context,
                observedAt: rec.observedAt,
                validUntil: rec.validUntil,
                isOptional: true,
                conflictGroup: rec.conflictGroup,
                conflictPolarity: rec.conflictPolarity,
                timeWindowLabel: rec.timeWindowLabel,
                priorityReason: rec.priorityReason,
                invalidationCondition: rec.invalidationCondition
            )
        }
    }

    private static func isBetter(
        _ candidate: UnifiedRecommendation,
        than existing: UnifiedRecommendation,
        in context: RecommendationContext
    ) -> Bool {
        if candidate.dataSufficiency != existing.dataSufficiency {
            return candidate.dataSufficiency > existing.dataSufficiency
        }
        if candidate.priority != existing.priority {
            return candidate.priority > existing.priority
        }
        if candidate.confidence != existing.confidence {
            return candidate.confidence > existing.confidence
        }
        let cMatch = candidate.observedContext == context
        let eMatch = existing.observedContext == context
        if cMatch != eMatch { return cMatch }
        if abs(candidate.observedAt.timeIntervalSince(existing.observedAt)) > 1 {
            return candidate.observedAt > existing.observedAt
        }
        return sourceRank(candidate.sourceEngine, in: context) > sourceRank(existing.sourceEngine, in: context)
    }

    private static func sourceRank(
        _ engine: RecommendationSourceEngine,
        in context: RecommendationContext
    ) -> Int {
        switch context {
        case .dailyPlan:
            switch engine {
            case .dailyPlanner:     return 5
            case .habitRecovery:    return 4
            case .goalIntelligence: return 3
            case .habitSmart:       return 2
            default:                return 1
            }
        case .weeklyReview:
            switch engine {
            case .weeklyReview:     return 5
            case .goalIntelligence: return 4
            case .habitRecovery:    return 3
            default:                return 1
            }
        case .habitDetail:
            switch engine {
            case .habitRecovery:    return 5
            case .habitSmart:       return 4
            default:                return 1
            }
        case .goalDetail:
            switch engine {
            case .goalIntelligence: return 5
            case .habitRecovery:    return 3
            default:                return 1
            }
        case .dashboard:
            switch engine {
            case .dailyPlanner:     return 5
            case .habitRecovery:    return 4
            case .goalIntelligence: return 3
            case .weeklyReview:     return 2
            default:                return 1
            }
        }
    }
}
