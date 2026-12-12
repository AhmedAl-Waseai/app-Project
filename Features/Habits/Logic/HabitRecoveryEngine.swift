import Foundation

/// محرك ذكاء التعافي من الانقطاع (Phase 1C-B).
///
/// محلل حتمي للقراءة فقط يعمل فوق مخرجات `HabitSmartEngine` وسجلات `Habit` و`HabitSchedulePeriod`
/// دون تعديل إعدادات العادة أو جدولها أو قواعد الـ XP أو السلاسل تلقائياً.
///
/// - التمييز المنهجي:
///   - **الحقائق المرصودة (`RecoveryMetrics`)**: مرات تفويت التنفيذ المتوقع، وقت العودة بالأيام،
///     ونسبة الالتزام بعد العودة من السجل الفعلي مع استبعاد أيام الراحة والتوقف (`Habit+Pause`).
///   - **التقديرات التصميمية (`isHeuristicEstimate = true`)**: تصنيف حالة التعافي (`RecoveryState`)،
///     شدة الانقطاع (`LapseSeverity`)، وخطط العودة المقترحة (`RecoveryPlan`).
enum HabitRecoveryEngine {

    // MARK: - حالات التعافي

    enum RecoveryState: String, Equatable, Sendable {
        case insufficientData
        case paused
        case onTrack
        case atRisk
        case missed
        case recoverySuggested
        case recovering
        case recovered

        var title: String {
            switch self {
            case .insufficientData:  return "بيانات غير كافية"
            case .paused:            return "متوقفة مؤقتاً"
            case .onTrack:           return "على المسار"
            case .atRisk:            return "تراجع مبكر"
            case .missed:            return "فات موعد متوقع"
            case .recoverySuggested: return "تستحق خطة عودة"
            case .recovering:        return "في مرحلة العودة"
            case .recovered:         return "استعادت انتظامها"
            }
        }
    }

    enum LapseSeverity: String, Equatable, Sendable {
        case none
        case short
        case extended

        var title: String {
            switch self {
            case .none:     return "لا يوجد انقطاع"
            case .short:    return "انقطاع قصير"
            case .extended: return "انقطاع ممتد"
            }
        }
    }

    // MARK: - خطة العودة المقترحة (غير ملزمة ولا تعدّل العادة تلقائياً)

    struct RecoveryAction: Identifiable, Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            case useMinimumVersion(text: String)
            case softenTargetTemporarily(suggestedWeeklyCount: Int)
            case adjustCueOrContext
            case tryAlternativeTimeWindow(HabitTimeWindow)
        }

        let id: String
        let kind: Kind
        let title: String
        let detail: String
    }

    struct RecoveryPlan: Equatable, Sendable {
        let severity: LapseSeverity
        let firstActionStep: String
        let targetRecoveryCompletions: Int
        let completedRecoverySteps: Int
        let completionCriteria: String
        let actions: [RecoveryAction]
        /// التوصيات قابلة للقبول أو الرفض من المستخدم ولا تُطبَّق تلقائياً على إعدادات العادة.
        let isRecommendationOnly: Bool
        let isHeuristicEstimate: Bool
    }

    // MARK: - المقاييس القابلة للتفسير

    struct RecoveryMetrics: Equatable, Sendable {
        let hasSufficientData: Bool
        /// متوسط الأيام من بداية الانقطاع حتى أول إنجاز عودة (من السجل الفعلي).
        let recoveryTimeDays: Double?
        /// نسبة حلقات التعافي التي حققت معيار الاستعادة خلال 14 يوماً.
        let recoverySuccessRate: Double?
        /// عدد مرات تفويت التنفيذ المتوقع خلال آخر 30 يوماً (باستثناء الراحة والتوقف واليوم المفتوح).
        let missedOpportunities: Int?
        /// نسبة الالتزام في الـ 14 يوماً التالية لآخر عودة (nil عند نقص البيانات اللاحقة).
        let consistencyAfterRecovery: Double?
        let observedEpisodeCount: Int
    }

    // MARK: - التقرير الكامل للتعافي

    struct HabitRecoveryReport: Equatable, Sendable {
        let habitID: UUID
        let habitName: String
        let asOfDay: DayKey
        let state: RecoveryState
        let lapseSeverity: LapseSeverity
        let consecutiveMissedExpected: Int
        let daysSinceLastCompletion: Int?
        let isTodayRestOrPaused: Bool
        let plan: RecoveryPlan?
        let metrics: RecoveryMetrics
        let summaryText: String
        let isHeuristicEstimate: Bool
    }

    // MARK: - التحليل الرئيسي

    static func analyze(
        habit: Habit,
        allHabits: [Habit] = [],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> HabitRecoveryReport {
        let smartReport = HabitSmartEngine.analyze(
            habit: habit,
            allHabits: allHabits,
            today: today,
            calendar: calendar,
            defaults: defaults
        )
        return analyze(
            habit: habit,
            smartReport: smartReport,
            today: today,
            calendar: calendar,
            defaults: defaults
        )
    }

    static func analyze(
        habit: Habit,
        smartReport: HabitSmartEngine.HabitIntelligenceReport,
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> HabitRecoveryReport {
        let isPausedToday = habit.isPaused(on: today)
        let isRestToday: Bool = {
            if isPausedToday { return true }
            switch smartReport.schedule.kind {
            case .daily, .flexibleWeekly:
                return false
            case .scheduledWeekdays:
                return !habit.isScheduled(on: today)
            }
        }()

        // 1. حالة التوقف المؤقت (إجازة / تخطي مبرر)
        if isPausedToday {
            let metrics = computeMetrics(
                habit: habit,
                schedule: smartReport.schedule,
                consistency: smartReport.consistency,
                today: today,
                calendar: calendar
            )
            return HabitRecoveryReport(
                habitID: habit.id,
                habitName: habit.name,
                asOfDay: today,
                state: .paused,
                lapseSeverity: .none,
                consecutiveMissedExpected: 0,
                daysSinceLastCompletion: daysSinceLastCompletion(habit: habit, asOf: today),
                isTodayRestOrPaused: true,
                plan: nil,
                metrics: metrics,
                summaryText: "العادة في وضع التوقف المؤقت ولا تُحتسب أيامها كفائتة.",
                isHeuristicEstimate: true
            )
        }

        // 2. حارس نقص البيانات: لا تُنتج أحكام تعافٍ أو مقاييس مضللة
        let hasMinimumData = hasSufficientHistory(habit: habit, smartReport: smartReport, today: today)
        if !hasMinimumData {
            return HabitRecoveryReport(
                habitID: habit.id,
                habitName: habit.name,
                asOfDay: today,
                state: .insufficientData,
                lapseSeverity: .none,
                consecutiveMissedExpected: 0,
                daysSinceLastCompletion: daysSinceLastCompletion(habit: habit, asOf: today),
                isTodayRestOrPaused: isRestToday,
                plan: nil,
                metrics: RecoveryMetrics(
                    hasSufficientData: false,
                    recoveryTimeDays: nil,
                    recoverySuccessRate: nil,
                    missedOpportunities: nil,
                    consistencyAfterRecovery: nil,
                    observedEpisodeCount: 0
                ),
                summaryText: "البيانات المتاحة غير كافية بعد لتقييم الانقطاع أو التعافي.",
                isHeuristicEstimate: true
            )
        }

        // 3. تحليل السجل الفعلي وحلقات الانقطاع حسب نوع الجدولة
        let metrics = computeMetrics(
            habit: habit,
            schedule: smartReport.schedule,
            consistency: smartReport.consistency,
            today: today,
            calendar: calendar
        )

        let lastDoneDaysAgo = daysSinceLastCompletion(habit: habit, asOf: today)

        switch smartReport.schedule.kind {
        case .flexibleWeekly(let weeklyTarget):
            return analyzeFlexibleWeekly(
                habit: habit,
                weeklyTarget: weeklyTarget,
                smartReport: smartReport,
                metrics: metrics,
                lastDoneDaysAgo: lastDoneDaysAgo,
                isRestToday: isRestToday,
                today: today,
                calendar: calendar
            )
        case .daily, .scheduledWeekdays:
            return analyzeScheduledHabit(
                habit: habit,
                smartReport: smartReport,
                metrics: metrics,
                lastDoneDaysAgo: lastDoneDaysAgo,
                isRestToday: isRestToday,
                today: today
            )
        }
    }

    static func habitsNeedingRecovery(
        from habits: [Habit],
        today: DayKey = DayKey.today(calendar: .gregorian()),
        calendar: Calendar = .gregorian(),
        defaults: UserDefaults = .standard
    ) -> [HabitRecoveryReport] {
        habits.compactMap { habit in
            guard !HabitManagementPersistence.isArchived(habit.id, defaults: defaults) else {
                return nil
            }
            let report = analyze(
                habit: habit,
                allHabits: habits,
                today: today,
                calendar: calendar,
                defaults: defaults
            )
            switch report.state {
            case .atRisk, .missed, .recoverySuggested, .recovering:
                return report
            case .insufficientData, .paused, .onTrack, .recovered:
                return nil
            }
        }
        .sorted { lhs, rhs in
            priorityRank(lhs.state) > priorityRank(rhs.state)
        }
    }

    // MARK: - تحليل العادات اليومية وذات الأيام المحددة

    private static func analyzeScheduledHabit(
        habit: Habit,
        smartReport: HabitSmartEngine.HabitIntelligenceReport,
        metrics: RecoveryMetrics,
        lastDoneDaysAgo: Int?,
        isRestToday: Bool,
        today: DayKey
    ) -> HabitRecoveryReport {
        let episodes = extractScheduledEpisodes(for: habit, endingOn: today)
        let latestEpisode = episodes.last

        // فحص إن كان المستخدم حالياً في انقطاع مفتوح (لم يرجع بعد)
        let trailingMisses = trailingConsecutiveMissedExpectedDays(for: habit, before: today)

        if trailingMisses > 0 {
            let severity: LapseSeverity = trailingMisses >= 3 ? .extended : .short
            let state: RecoveryState
            let summary: String

            if trailingMisses >= 3 {
                state = .recoverySuggested
                summary = "انقطاع ممتد (\(trailingMisses) مرات متوقعة فائتة) — يوصى بخطة عودة متدرجة."
            } else if trailingMisses == 1 && smartReport.schedule.isTodayScheduledOrEligible && !habit.isCompleted(on: today) {
                // تفويت واحد فقط مع وجود فرصة متاحة اليوم -> تحذير مبكر وليس فشلاً
                state = .atRisk
                summary = "فات موعد متوقع واحد؛ إنجاز خطوة صغيرة اليوم يمنع الانقطاع."
            } else {
                state = .missed
                summary = "فاتت \(trailingMisses) مرات متوقعة — يمكنك العودة بنسخة مصغرة دون ضغط."
            }

            let plan = buildRecoveryPlan(
                habit: habit,
                smartReport: smartReport,
                severity: severity,
                targetCompletions: 3,
                completedSteps: 0
            )

            return HabitRecoveryReport(
                habitID: habit.id,
                habitName: habit.name,
                asOfDay: today,
                state: state,
                lapseSeverity: severity,
                consecutiveMissedExpected: trailingMisses,
                daysSinceLastCompletion: lastDoneDaysAgo,
                isTodayRestOrPaused: isRestToday,
                plan: plan,
                metrics: metrics,
                summaryText: summary,
                isHeuristicEstimate: true
            )
        }

        // لا يوجد انقطاع مفتوح قبل اليوم، نتحقق إن كان هناك تعافٍ جارٍ أو مكتمل مؤخراً
        if let episode = latestEpisode,
           let returnDay = episode.returnDay,
           returnDay.distance(to: today) <= 21 {
            let completionsSinceReturn = countCompletedDays(for: habit, from: returnDay, to: today)
            let targetSteps = 3
            if completionsSinceReturn >= targetSteps {
                return HabitRecoveryReport(
                    habitID: habit.id,
                    habitName: habit.name,
                    asOfDay: today,
                    state: .recovered,
                    lapseSeverity: .none,
                    consecutiveMissedExpected: 0,
                    daysSinceLastCompletion: lastDoneDaysAgo,
                    isTodayRestOrPaused: isRestToday,
                    plan: nil,
                    metrics: metrics,
                    summaryText: "استعدت انتظامك بـ \(completionsSinceReturn) إنجازات بعد الانقطاع.",
                    isHeuristicEstimate: true
                )
            } else {
                let plan = buildRecoveryPlan(
                    habit: habit,
                    smartReport: smartReport,
                    severity: episode.missedCount >= 3 ? .extended : .short,
                    targetCompletions: targetSteps,
                    completedSteps: completionsSinceReturn
                )
                return HabitRecoveryReport(
                    habitID: habit.id,
                    habitName: habit.name,
                    asOfDay: today,
                    state: .recovering,
                    lapseSeverity: .none,
                    consecutiveMissedExpected: 0,
                    daysSinceLastCompletion: lastDoneDaysAgo,
                    isTodayRestOrPaused: isRestToday,
                    plan: plan,
                    metrics: metrics,
                    summaryText: "بدأت العودة بنجاح (\(completionsSinceReturn) من \(targetSteps) خطوات لاستعادة الإيقاع).",
                    isHeuristicEstimate: true
                )
            }
        }

        // لا توجد حلقة انقطاع مفتوحة، نتحقق من مؤشرات التراجع المبكر
        if smartReport.consistency.trend == .declining && smartReport.consistency.rate14Days < 0.65 {
            let plan = buildRecoveryPlan(
                habit: habit,
                smartReport: smartReport,
                severity: .short,
                targetCompletions: 2,
                completedSteps: 0
            )
            return HabitRecoveryReport(
                habitID: habit.id,
                habitName: habit.name,
                asOfDay: today,
                state: .atRisk,
                lapseSeverity: .none,
                consecutiveMissedExpected: 0,
                daysSinceLastCompletion: lastDoneDaysAgo,
                isTodayRestOrPaused: isRestToday,
                plan: plan,
                metrics: metrics,
                summaryText: "الالتزام متراجع خلال الأسبوعين الأخيرين؛ الحفاظ على النسخة المصغرة يثبّت الإيقاع.",
                isHeuristicEstimate: true
            )
        }

        return HabitRecoveryReport(
            habitID: habit.id,
            habitName: habit.name,
            asOfDay: today,
            state: .onTrack,
            lapseSeverity: .none,
            consecutiveMissedExpected: 0,
            daysSinceLastCompletion: lastDoneDaysAgo,
            isTodayRestOrPaused: isRestToday,
            plan: nil,
            metrics: metrics,
            summaryText: "العادة تسير بانتظام وفق جدولها الفعلي.",
            isHeuristicEstimate: true
        )
    }

    // MARK: - تحليل العادات الأسبوعية المرنة

    private static func analyzeFlexibleWeekly(
        habit: Habit,
        weeklyTarget: Int,
        smartReport: HabitSmartEngine.HabitIntelligenceReport,
        metrics: RecoveryMetrics,
        lastDoneDaysAgo: Int?,
        isRestToday: Bool,
        today: DayKey,
        calendar: Calendar
    ) -> HabitRecoveryReport {
        let weekSummaries = pastCompletedWeeks(for: habit, weeklyTarget: weeklyTarget, today: today, calendar: calendar)
        var consecutiveMissedWeeks = 0
        for week in weekSummaries.reversed() {
            if !week.targetMet {
                consecutiveMissedWeeks += 1
            } else {
                break
            }
        }

        let doneThisWeek = smartReport.schedule.weeklyDoneCount
        let targetMetThisWeek = smartReport.schedule.weeklyTargetMet

        // إذا انقطع في أسابيع سابقة، فهل عاد هذا الأسبوع؟
        if consecutiveMissedWeeks > 0 {
            let severity: LapseSeverity = consecutiveMissedWeeks >= 2 ? .extended : .short

            if targetMetThisWeek {
                return HabitRecoveryReport(
                    habitID: habit.id,
                    habitName: habit.name,
                    asOfDay: today,
                    state: .recovered,
                    lapseSeverity: .none,
                    consecutiveMissedExpected: 0,
                    daysSinceLastCompletion: lastDoneDaysAgo,
                    isTodayRestOrPaused: isRestToday,
                    plan: nil,
                    metrics: metrics,
                    summaryText: "حققت هدف هذا الأسبوع (\(doneThisWeek)/\(weeklyTarget)) واستعدت الانتظام.",
                    isHeuristicEstimate: true
                )
            }

            if doneThisWeek > 0 {
                let plan = buildRecoveryPlan(
                    habit: habit,
                    smartReport: smartReport,
                    severity: severity,
                    targetCompletions: weeklyTarget,
                    completedSteps: doneThisWeek
                )
                return HabitRecoveryReport(
                    habitID: habit.id,
                    habitName: habit.name,
                    asOfDay: today,
                    state: .recovering,
                    lapseSeverity: .none,
                    consecutiveMissedExpected: consecutiveMissedWeeks,
                    daysSinceLastCompletion: lastDoneDaysAgo,
                    isTodayRestOrPaused: isRestToday,
                    plan: plan,
                    metrics: metrics,
                    summaryText: "عدت للتنفيذ هذا الأسبوع (\(doneThisWeek)/\(weeklyTarget)).",
                    isHeuristicEstimate: true
                )
            }

            let state: RecoveryState = consecutiveMissedWeeks >= 2 ? .recoverySuggested : .missed
            let plan = buildRecoveryPlan(
                habit: habit,
                smartReport: smartReport,
                severity: severity,
                targetCompletions: weeklyTarget,
                completedSteps: 0
            )
            return HabitRecoveryReport(
                habitID: habit.id,
                habitName: habit.name,
                asOfDay: today,
                state: state,
                lapseSeverity: severity,
                consecutiveMissedExpected: consecutiveMissedWeeks,
                daysSinceLastCompletion: lastDoneDaysAgo,
                isTodayRestOrPaused: isRestToday,
                plan: plan,
                metrics: metrics,
                summaryText: consecutiveMissedWeeks >= 2
                    ? "تراجع الهدف الأسبوعي لأسبوعين متتاليين — يوصى بتخفيف الهدف مؤقتاً أو البدء بالنسخة المصغرة."
                    : "لم يكتمل هدف الأسبوع الماضي؛ الفرصة مفتوحة هذا الأسبوع.",
                isHeuristicEstimate: true
            )
        }

        // التحقق إن كان من المستحيل حسابياً تحقيق هدف الأسبوع الحالي بالأيام المتبقية
        let weekStart = startOfWeek(containing: today, calendar: calendar)
        let weekEnd = weekStart.adding(days: 6)
        var remainingEligibleDays = 0
        var cursor = today
        while cursor <= weekEnd {
            if habit.existed(on: cursor) && !habit.isPaused(on: cursor) && !habit.isCompleted(on: cursor) {
                remainingEligibleDays += 1
            }
            cursor = cursor.adding(days: 1)
        }

        if !targetMetThisWeek && (doneThisWeek + remainingEligibleDays < weeklyTarget) {
            let plan = buildRecoveryPlan(
                habit: habit,
                smartReport: smartReport,
                severity: .short,
                targetCompletions: weeklyTarget,
                completedSteps: doneThisWeek
            )
            return HabitRecoveryReport(
                habitID: habit.id,
                habitName: habit.name,
                asOfDay: today,
                state: .atRisk,
                lapseSeverity: .short,
                consecutiveMissedExpected: 0,
                daysSinceLastCompletion: lastDoneDaysAgo,
                isTodayRestOrPaused: isRestToday,
                plan: plan,
                metrics: metrics,
                summaryText: "الأيام المتبقية هذا الأسبوع قد لا تكفي للهدف الكامل — أنجز المتاح بالنسخة المصغرة.",
                isHeuristicEstimate: true
            )
        }

        return HabitRecoveryReport(
            habitID: habit.id,
            habitName: habit.name,
            asOfDay: today,
            state: .onTrack,
            lapseSeverity: .none,
            consecutiveMissedExpected: 0,
            daysSinceLastCompletion: lastDoneDaysAgo,
            isTodayRestOrPaused: isRestToday,
            plan: nil,
            metrics: metrics,
            summaryText: targetMetThisWeek
                ? "تحقق هدف الأسبوع المرن (\(doneThisWeek)/\(weeklyTarget))."
                : "العادة الأسبوعية المرنة تسير بصورة طبيعية (\(doneThisWeek)/\(weeklyTarget)).",
            isHeuristicEstimate: true
        )
    }

    // MARK: - بناء خطة التعافي المتدرجة

    private static func buildRecoveryPlan(
        habit: Habit,
        smartReport: HabitSmartEngine.HabitIntelligenceReport,
        severity: LapseSeverity,
        targetCompletions: Int,
        completedSteps: Int
    ) -> RecoveryPlan {
        var actions: [RecoveryAction] = []

        // 1. النسخة المصغرة دائماً كأسهل بوابة عودة
        let minText = smartReport.minimumAcceptable.hasExplicitMinimumVersion
            ? smartReport.minimumAcceptable.minimumText
            : "نسخة مصغرة (دقيقتان فقط من «\(habit.name)»)"
        actions.append(RecoveryAction(
            id: "min-\(habit.id.uuidString)",
            kind: .useMinimumVersion(text: minText),
            title: "ابدأ بالنسخة المصغرة",
            detail: "نفّذ: \(minText) لاستعادة الإيقاع دون إرهاق."
        ))

        // 2. تخفيف التكرار مؤقتاً عند الانقطاع الممتد للعادات المتكررة
        if severity == .extended && smartReport.schedule.scheduledDaysPerWeek >= 4 {
            let softened = max(2, min(3, smartReport.schedule.scheduledDaysPerWeek / 2))
            actions.append(RecoveryAction(
                id: "soften-\(habit.id.uuidString)",
                kind: .softenTargetTemporarily(suggestedWeeklyCount: softened),
                title: "تخفيف الحجم مؤقتاً (\(softened) مرات/أسبوع)",
                detail: "مقترح مؤقت لمرحلة العودة فقط دون تغيير إعدادات العادة تلقائياً."
            ))
        }

        // 3. اقتراح تحسين المحفز أو السياق إذا كان غائباً أو تكرر الانقطاع
        if !smartReport.triggerContext.hasCue || !smartReport.triggerContext.hasContextTag || severity == .extended {
            actions.append(RecoveryAction(
                id: "cue-\(habit.id.uuidString)",
                kind: .adjustCueOrContext,
                title: "مراجعة المحفز أو السياق",
                detail: smartReport.triggerContext.hasCue
                    ? "تحقق من ملاءمة المحفز الحالي «\(smartReport.triggerContext.cueText)» لظروفك الحالية."
                    : "اربط العادة بوقت أو حدث ثابت لتسهيل التذكر."
            ))
        }

        // 4. اقتراح وقت بديل فقط عند توفر أدلة كافية من سجل المستخدم
        if smartReport.triggerContext.reminderMatchesObservedWindow == false,
           let observed = smartReport.triggerContext.observedBestWindow {
            actions.append(RecoveryAction(
                id: "window-\(habit.id.uuidString)",
                kind: .tryAlternativeTimeWindow(observed),
                title: "تجربة نافذة \(observed.title)",
                detail: "تشير سجلاتك الفعلية (\(smartReport.triggerContext.observedWindowSampleCount) سجلات) إلى أن إنجازك يتركز في \(observed.title)."
            ))
        }

        let remaining = max(targetCompletions - completedSteps, 1)
        let criteria: String
        switch smartReport.schedule.kind {
        case .flexibleWeekly:
            criteria = "تنتهي خطة العودة عند تحقيق هدف الأسبوع (\(targetCompletions) إنجازات)."
        case .daily, .scheduledWeekdays:
            criteria = "تنتهي خطة العودة عند إتمام \(targetCompletions) مرات مجدولة (متبقٍ \(remaining))."
        }

        return RecoveryPlan(
            severity: severity,
            firstActionStep: minText,
            targetRecoveryCompletions: targetCompletions,
            completedRecoverySteps: completedSteps,
            completionCriteria: criteria,
            actions: actions,
            isRecommendationOnly: true,
            isHeuristicEstimate: true
        )
    }

    // MARK: - حساب المقاييس وحلقات الانقطاع

    private struct ScheduledEpisode {
        let startMissDay: DayKey
        let missedCount: Int
        let returnDay: DayKey?
        let recoveryDays: Int?
        let postReturnSuccess: Bool?
        let postReturnRate: Double?
    }

    private struct WeekSummary {
        let weekStart: DayKey
        let done: Int
        let target: Int
        var targetMet: Bool { done >= target }
    }

    private static func hasSufficientHistory(
        habit: Habit,
        smartReport: HabitSmartEngine.HabitIntelligenceReport,
        today: DayKey
    ) -> Bool {
        if smartReport.consistency.expected30Days >= 2 { return true }
        let completedTotal = habit.logs.count
        if completedTotal >= 2 { return true }
        return habit.createdDay.distance(to: today) >= 3 && smartReport.consistency.expected30Days >= 2
    }

    private static func computeMetrics(
        habit: Habit,
        schedule: HabitSmartEngine.ScheduleProfile,
        consistency: HabitSmartEngine.ConsistencyMetrics,
        today: DayKey,
        calendar: Calendar
    ) -> RecoveryMetrics {
        guard consistency.expected30Days >= 2 || habit.logs.count >= 2 else {
            return RecoveryMetrics(
                hasSufficientData: false,
                recoveryTimeDays: nil,
                recoverySuccessRate: nil,
                missedOpportunities: nil,
                consistencyAfterRecovery: nil,
                observedEpisodeCount: 0
            )
        }

        if case .flexibleWeekly(let weeklyTarget) = schedule.kind {
            let weeks = pastCompletedWeeks(for: habit, weeklyTarget: weeklyTarget, today: today, calendar: calendar)
            let missedWeeks = weeks.filter { !$0.targetMet }.count
            return RecoveryMetrics(
                hasSufficientData: true,
                recoveryTimeDays: nil,
                recoverySuccessRate: nil,
                missedOpportunities: missedWeeks,
                consistencyAfterRecovery: nil,
                observedEpisodeCount: missedWeeks
            )
        }

        let missed30 = countMissedExpectedDays(for: habit, lastDays: 30, endingOn: today)
        let episodes = extractScheduledEpisodes(for: habit, endingOn: today)
        let returnedEpisodes = episodes.filter { $0.returnDay != nil }

        let avgRecoveryDays: Double? = returnedEpisodes.isEmpty
            ? nil
            : Double(returnedEpisodes.compactMap(\.recoveryDays).reduce(0, +)) / Double(returnedEpisodes.count)

        let evaluableSuccess = returnedEpisodes.compactMap(\.postReturnSuccess)
        let successRate: Double? = evaluableSuccess.isEmpty
            ? nil
            : Double(evaluableSuccess.filter { $0 }.count) / Double(evaluableSuccess.count)

        let latestPostReturnRate = returnedEpisodes.last?.postReturnRate

        return RecoveryMetrics(
            hasSufficientData: true,
            recoveryTimeDays: avgRecoveryDays,
            recoverySuccessRate: successRate,
            missedOpportunities: missed30,
            consistencyAfterRecovery: latestPostReturnRate,
            observedEpisodeCount: episodes.count
        )
    }

    private static func extractScheduledEpisodes(for habit: Habit, endingOn today: DayKey) -> [ScheduledEpisode] {
        let start = max(habit.createdDay, today.adding(days: -59))
        guard start <= today else { return [] }

        var episodes: [ScheduledEpisode] = []
        var currentMissStart: DayKey? = nil
        var currentMissCount = 0

        var cursor = start
        while cursor <= today {
            if !habit.existed(on: cursor) || habit.isPaused(on: cursor) || !habit.isScheduled(on: cursor) {
                cursor = cursor.adding(days: 1)
                continue
            }

            if habit.isCompleted(on: cursor) {
                if let missStart = currentMissStart, currentMissCount >= 2 {
                    let recDays = max(1, missStart.distance(to: cursor))
                    let postStats = evaluatePostReturn(habit: habit, returnDay: cursor, asOf: today)
                    episodes.append(ScheduledEpisode(
                        startMissDay: missStart,
                        missedCount: currentMissCount,
                        returnDay: cursor,
                        recoveryDays: recDays,
                        postReturnSuccess: postStats.success,
                        postReturnRate: postStats.rate
                    ))
                }
                currentMissStart = nil
                currentMissCount = 0
            } else if cursor < today {
                if currentMissStart == nil {
                    currentMissStart = cursor
                }
                currentMissCount += 1
            }

            cursor = cursor.adding(days: 1)
        }

        if let missStart = currentMissStart, currentMissCount >= 2 {
            episodes.append(ScheduledEpisode(
                startMissDay: missStart,
                missedCount: currentMissCount,
                returnDay: nil,
                recoveryDays: nil,
                postReturnSuccess: false,
                postReturnRate: nil
            ))
        }

        return episodes
    }

    private static func evaluatePostReturn(
        habit: Habit,
        returnDay: DayKey,
        asOf today: DayKey
    ) -> (success: Bool?, rate: Double?) {
        let windowEnd = min(today, returnDay.adding(days: 13))
        var expected = 0
        var done = 0
        var cursor = returnDay
        while cursor <= windowEnd {
            if habit.existed(on: cursor) && !habit.isPaused(on: cursor) && habit.isScheduled(on: cursor) {
                if cursor < today || habit.isCompleted(on: cursor) {
                    expected += 1
                    if habit.isCompleted(on: cursor) {
                        done += 1
                    }
                }
            }
            cursor = cursor.adding(days: 1)
        }
        guard expected >= 2 else { return (nil, nil) }
        let rate = Double(done) / Double(expected)
        let success = done >= 3 || (expected >= 3 && rate >= 0.66)
        return (success, rate)
    }

    private static func trailingConsecutiveMissedExpectedDays(for habit: Habit, before today: DayKey) -> Int {
        // إذا أُنجز اليوم، فلا يوجد انقطاع مفتوح حالياً
        if habit.isCompleted(on: today) { return 0 }

        var missed = 0
        for offset in 1...60 {
            let cursor = today.adding(days: -offset)
            guard habit.existed(on: cursor) else { break }
            if habit.isPaused(on: cursor) || !habit.isScheduled(on: cursor) {
                continue
            }
            if habit.isCompleted(on: cursor) {
                break
            } else {
                missed += 1
            }
        }
        return missed
    }

    private static func countMissedExpectedDays(for habit: Habit, lastDays: Int, endingOn today: DayKey) -> Int {
        var missed = 0
        for offset in 1..<max(lastDays, 1) {
            let cursor = today.adding(days: -offset)
            guard habit.existed(on: cursor) else { break }
            if habit.isPaused(on: cursor) || !habit.isScheduled(on: cursor) {
                continue
            }
            if !habit.isCompleted(on: cursor) {
                missed += 1
            }
        }
        return missed
    }

    private static func countCompletedDays(for habit: Habit, from start: DayKey, to end: DayKey) -> Int {
        guard start <= end else { return 0 }
        var count = 0
        var cursor = start
        while cursor <= end {
            if habit.isCompleted(on: cursor) {
                count += 1
            }
            cursor = cursor.adding(days: 1)
        }
        return count
    }

    private static func daysSinceLastCompletion(habit: Habit, asOf today: DayKey) -> Int? {
        guard let last = habit.logs.compactMap(\.day).filter({ $0 <= today }).max() else {
            return nil
        }
        return max(0, last.distance(to: today))
    }

    private static func startOfWeek(containing day: DayKey, calendar: Calendar) -> DayKey {
        let offsetFromSunday = (day.weekday - 1 + 7) % 7
        return day.adding(days: -offsetFromSunday)
    }

    private static func pastCompletedWeeks(
        for habit: Habit,
        weeklyTarget: Int,
        today: DayKey,
        calendar: Calendar
    ) -> [WeekSummary] {
        let currentWeekStart = startOfWeek(containing: today, calendar: calendar)
        var summaries: [WeekSummary] = []

        for weekBack in (1...8).reversed() {
            let wStart = currentWeekStart.adding(days: -(weekBack * 7))
            let wEnd = wStart.adding(days: 6)
            guard wEnd >= habit.createdDay else { continue }

            var activeDays = 0
            var done = 0
            for offset in 0..<7 {
                let d = wStart.adding(days: offset)
                guard habit.existed(on: d), !habit.isPaused(on: d) else { continue }
                activeDays += 1
                if habit.isCompleted(on: d) {
                    done += 1
                }
            }
            guard activeDays >= 4 else { continue }
            let adjustedTarget = max(1, min(weeklyTarget, Int((Double(weeklyTarget) * Double(activeDays) / 7.0).rounded())))
            summaries.append(WeekSummary(weekStart: wStart, done: done, target: adjustedTarget))
        }
        return summaries
    }

    private static func priorityRank(_ state: RecoveryState) -> Int {
        switch state {
        case .recoverySuggested: return 4
        case .missed:            return 3
        case .atRisk:            return 2
        case .recovering:        return 1
        default:                 return 0
        }
    }
}
