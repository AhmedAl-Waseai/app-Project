import Foundation

extension Goal {

    @MainActor
    func progress(tasks: [DailyTask], links: [GoalTaskLink]) -> GoalProgress {
        GoalProgress(tasks: GoalLinkService.linkedTasks(for: self, tasks: tasks, links: links))
    }

    func isTargetOverdue(asOf date: Date = .now, calendar: Calendar = .current) -> Bool {
        guard status == .active, let targetDate else { return false }
        return targetDate < calendar.startOfDay(for: date)
    }

    /// عدد الأيام المتبقية للموعد المستهدف (سالب إذا فات).
    func daysUntilTarget(asOf date: Date = .now, calendar: Calendar = .current) -> Int? {
        guard let targetDate else { return nil }
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: targetDate)
        ).day
    }
}

// MARK: - Phase 05: Extended Goals (Targets, Milestones, Linked Habits, History) & Routines

struct GoalMeasurableTarget: Codable, Equatable {
    var targetValue: Double
    var currentValue: Double
    var unit: String

    var fraction: Double {
        guard targetValue > 0 else { return 0 }
        return min(max(currentValue / targetValue, 0), 1)
    }

    var isReached: Bool {
        targetValue > 0 && currentValue >= targetValue
    }
}

struct GoalMilestone: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var isCompleted: Bool = false
    var completedAt: Date? = nil
}

struct GoalHistoryEvent: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var date: Date = .now
}

struct GoalExtendedData: Codable, Equatable {
    var target: GoalMeasurableTarget? = nil
    var milestones: [GoalMilestone] = []
    var linkedHabitIDs: [UUID] = []
    var history: [GoalHistoryEvent] = []
}

struct GoalRecommendation: Identifiable, Equatable {
    let id: String
    let title: String
    let details: String
    let suggestedTarget: GoalMeasurableTarget?
    let linkedHabitID: UUID?
}

enum RoutineKind: String, CaseIterable, Identifiable, Codable {
    case morning
    case evening
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: "صباحي"
        case .evening: "مسائي"
        case .custom: "مخصص"
        }
    }

    var systemImage: String {
        switch self {
        case .morning: "sunrise.fill"
        case .evening: "moon.stars.fill"
        case .custom: "sparkles"
        }
    }
}

struct RoutineStep: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var durationMinutes: Int = 5
    var linkedHabitID: UUID? = nil
}

struct Routine: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var kind: RoutineKind = .morning
    var weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    var steps: [RoutineStep] = []
    var isTemplate: Bool = false
    var createdAt: Date = .now

    var totalDurationMinutes: Int {
        steps.reduce(0) { $0 + max($1.durationMinutes, 0) }
    }

    func isScheduled(on day: DayKey) -> Bool {
        guard !weekdays.isEmpty else { return true }
        return weekdays.contains(day.weekday)
    }

    func validate() -> Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !steps.isEmpty && !weekdays.isEmpty
    }
}

struct RoutineDayLog: Codable, Equatable {
    var completedStepIDs: Set<UUID> = []
    var skippedStepIDs: Set<UUID> = []
    var completedAt: Date? = nil

    func fraction(for routine: Routine) -> Double {
        guard !routine.steps.isEmpty else { return 0 }
        let handled = routine.steps.filter {
            completedStepIDs.contains($0.id) || skippedStepIDs.contains($0.id)
        }.count
        return Double(handled) / Double(routine.steps.count)
    }

    func isComplete(for routine: Routine) -> Bool {
        guard !routine.steps.isEmpty else { return false }
        return routine.steps.allSatisfy {
            completedStepIDs.contains($0.id) || skippedStepIDs.contains($0.id)
        }
    }
}

struct GoalRoutineStoreState: Codable, Equatable {
    var goalExtras: [String: GoalExtendedData] = [:]
    var routines: [Routine] = []
    var routineLogs: [String: RoutineDayLog] = [:]
}

enum GoalRoutinePersistence {
    private static let storageKey = "personalos.goals_routines.state.v1"

    static func load(defaults: UserDefaults = .standard) -> GoalRoutineStoreState {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(GoalRoutineStoreState.self, from: data) else {
            return GoalRoutineStoreState()
        }
        return decoded
    }

    static func save(_ state: GoalRoutineStoreState, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    static func extendedData(for goalID: UUID, defaults: UserDefaults = .standard) -> GoalExtendedData {
        load(defaults: defaults).goalExtras[goalID.uuidString] ?? GoalExtendedData()
    }

    static func updateExtendedData(
        for goalID: UUID,
        defaults: UserDefaults = .standard,
        mutate: (inout GoalExtendedData) -> Void
    ) {
        var state = load(defaults: defaults)
        var extra = state.goalExtras[goalID.uuidString] ?? GoalExtendedData()
        mutate(&extra)
        state.goalExtras[goalID.uuidString] = extra
        save(state, defaults: defaults)
    }

    static func logKey(routineID: UUID, day: DayKey) -> String {
        "\(routineID.uuidString)|\(day.rawValue)"
    }
}

enum GoalSmartEngine {
    /// نسبة التقدم الشاملة للهدف: تدمج الهدف القابل للقياس + المعالم + المهام المرتبطة + العادات المرتبطة (آخر 7 أيام).
    @MainActor
    static func combinedFraction(
        for goal: Goal,
        tasks: [DailyTask],
        links: [GoalTaskLink],
        habits: [Habit],
        extended: GoalExtendedData,
        today: DayKey = DayKey.today(calendar: .gregorian())
    ) -> Double {
        if goal.isCompleted { return 1.0 }

        var signals: [Double] = []

        if let target = extended.target, target.targetValue > 0 {
            signals.append(target.fraction)
        }

        if !extended.milestones.isEmpty {
            let done = extended.milestones.filter(\.isCompleted).count
            signals.append(Double(done) / Double(extended.milestones.count))
        }

        let taskProg = goal.progress(tasks: tasks, links: links)
        if taskProg.total > 0 {
            signals.append(taskProg.fraction)
        }

        if !extended.linkedHabitIDs.isEmpty {
            let linked = habits.filter { extended.linkedHabitIDs.contains($0.id) }
            if !linked.isEmpty {
                let avg = linked.map { $0.completion(lastDays: 7, endingOn: today).fraction }.reduce(0, +) / Double(linked.count)
                signals.append(avg)
            }
        }

        guard !signals.isEmpty else { return 0 }
        return signals.reduce(0, +) / Double(signals.count)
    }

    /// توصيات ذكية لأهداف طويلة المدى بناءً على عادات المستخدم الحالية.
    static func recommendedGoals(from habits: [Habit], existingGoals: [Goal]) -> [GoalRecommendation] {
        let existingTitles = Set(existingGoals.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) })
        var recs: [GoalRecommendation] = []

        for habit in habits {
            let lower = habit.name.lowercased()
            if (lower.contains("قراء") || lower.contains("كتاب") || lower.contains("read"))
                && !existingTitles.contains("قراءة 12 كتاباً هذا العام") {
                recs.append(GoalRecommendation(
                    id: "rec-read-\(habit.id.uuidString)",
                    title: "قراءة 12 كتاباً هذا العام",
                    details: "مبني على عادتك: \(habit.name)",
                    suggestedTarget: GoalMeasurableTarget(targetValue: 12, currentValue: 0, unit: "كتاب"),
                    linkedHabitID: habit.id
                ))
            } else if (lower.contains("رياض") || lower.contains("مشي") || lower.contains("جري") || lower.contains("run"))
                && !existingTitles.contains("إتمام 100 كم مشي وجري") {
                recs.append(GoalRecommendation(
                    id: "rec-run-\(habit.id.uuidString)",
                    title: "إتمام 100 كم مشي وجري",
                    details: "مبني على عادتك: \(habit.name)",
                    suggestedTarget: GoalMeasurableTarget(targetValue: 100, currentValue: 0, unit: "كم"),
                    linkedHabitID: habit.id
                ))
            } else if (lower.contains("قرآن") || lower.contains("صلا") || lower.contains("أذكار"))
                && !existingTitles.contains("ختم القرآن الكريم بتدبر") {
                recs.append(GoalRecommendation(
                    id: "rec-quran-\(habit.id.uuidString)",
                    title: "ختم القرآن الكريم بتدبر",
                    details: "مبني على عادتك: \(habit.name)",
                    suggestedTarget: GoalMeasurableTarget(targetValue: 30, currentValue: 0, unit: "جزء"),
                    linkedHabitID: habit.id
                ))
            }
        }

        return Array(recs.prefix(3))
    }

    /// تقسيم أي هدف إلى خطوات صغيرة قابلة للتنفيذ.
    static func smallStepBreakdown(for title: String) -> [GoalMilestone] {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = clean.isEmpty ? "الهدف" : clean
        return [
            GoalMilestone(title: "تحديد نقطة البداية لـ «\(subject)»"),
            GoalMilestone(title: "تجهيز الأدوات والوقت اليومي (15 دقيقة)"),
            GoalMilestone(title: "إتمام أول أسبوع من التطبيق"),
            GoalMilestone(title: "مراجعة التقدم وتعديل الخطة")
        ]
    }
}

enum RoutineEngine {
    static let builtInTemplates: [Routine] = [
        Routine(
            title: "روتين الصباح النشط",
            kind: .morning,
            weekdays: [1, 2, 3, 4, 5, 6, 7],
            steps: [
                RoutineStep(title: "شرب كوب ماء فور الاستيقاظ", durationMinutes: 2),
                RoutineStep(title: "صلاة الفجر والأذكار", durationMinutes: 15),
                RoutineStep(title: "تمدد خفيف أو مشي", durationMinutes: 10),
                RoutineStep(title: "تحديد أهم 3 أولويات لليوم", durationMinutes: 5)
            ],
            isTemplate: true
        ),
        Routine(
            title: "روتين المساء الهادئ",
            kind: .evening,
            weekdays: [1, 2, 3, 4, 5, 6, 7],
            steps: [
                RoutineStep(title: "مراجعة إنجازات اليوم", durationMinutes: 5),
                RoutineStep(title: "تجهيز ملابس ومهام الغد", durationMinutes: 5),
                RoutineStep(title: "قراءة 10 صفحات بعيداً عن الشاشات", durationMinutes: 15)
            ],
            isTemplate: true
        ),
        Routine(
            title: "روتين التركيز العميق",
            kind: .custom,
            weekdays: [1, 2, 3, 4, 5],
            steps: [
                RoutineStep(title: "إغلاق الإشعارات وتجهيز المكتب", durationMinutes: 3),
                RoutineStep(title: "جلسة عمل عميق بدون مقاطعة", durationMinutes: 25),
                RoutineStep(title: "استراحة قصيرة وتدوين الملاحظات", durationMinutes: 5)
            ],
            isTemplate: true
        )
    ]

    static func toggleStep(
        _ stepID: UUID,
        in routine: Routine,
        on day: DayKey,
        defaults: UserDefaults = .standard
    ) -> RoutineDayLog {
        var state = GoalRoutinePersistence.load(defaults: defaults)
        let key = GoalRoutinePersistence.logKey(routineID: routine.id, day: day)
        var log = state.routineLogs[key] ?? RoutineDayLog()

        if log.completedStepIDs.contains(stepID) {
            log.completedStepIDs.remove(stepID)
        } else {
            log.completedStepIDs.insert(stepID)
            log.skippedStepIDs.remove(stepID)
        }
        log.completedAt = log.isComplete(for: routine) ? .now : nil
        state.routineLogs[key] = log
        GoalRoutinePersistence.save(state, defaults: defaults)
        return log
    }

    static func skipStep(
        _ stepID: UUID,
        in routine: Routine,
        on day: DayKey,
        defaults: UserDefaults = .standard
    ) -> RoutineDayLog {
        var state = GoalRoutinePersistence.load(defaults: defaults)
        let key = GoalRoutinePersistence.logKey(routineID: routine.id, day: day)
        var log = state.routineLogs[key] ?? RoutineDayLog()

        if log.skippedStepIDs.contains(stepID) {
            log.skippedStepIDs.remove(stepID)
        } else {
            log.skippedStepIDs.insert(stepID)
            log.completedStepIDs.remove(stepID)
        }
        log.completedAt = log.isComplete(for: routine) ? .now : nil
        state.routineLogs[key] = log
        GoalRoutinePersistence.save(state, defaults: defaults)
        return log
    }

    static func saveAsTemplate(_ routine: Routine, defaults: UserDefaults = .standard) {
        var state = GoalRoutinePersistence.load(defaults: defaults)
        var copy = routine
        copy.id = UUID()
        copy.isTemplate = true
        state.routines.append(copy)
        GoalRoutinePersistence.save(state, defaults: defaults)
    }

    /// مزامنة ثنائية الاتجاه: عند إكمال أو إلغاء إكمال عادة، تُحدَّث خطوات الروتين المرتبطة بها في اليوم نفسه.
    static func syncFromHabitCompletion(
        habitID: UUID,
        isCompleted: Bool,
        on day: DayKey,
        defaults: UserDefaults = .standard
    ) {
        var state = GoalRoutinePersistence.load(defaults: defaults)
        var changed = false

        for routine in state.routines where !routine.isTemplate && routine.isScheduled(on: day) {
            let matchingSteps = routine.steps.filter { $0.linkedHabitID == habitID }
            guard !matchingSteps.isEmpty else { continue }
            let key = GoalRoutinePersistence.logKey(routineID: routine.id, day: day)
            var log = state.routineLogs[key] ?? RoutineDayLog()

            for step in matchingSteps {
                if isCompleted {
                    if !log.completedStepIDs.contains(step.id) {
                        log.completedStepIDs.insert(step.id)
                        log.skippedStepIDs.remove(step.id)
                        changed = true
                    }
                } else {
                    if log.completedStepIDs.contains(step.id) {
                        log.completedStepIDs.remove(step.id)
                        changed = true
                    }
                }
            }
            log.completedAt = log.isComplete(for: routine) ? .now : nil
            state.routineLogs[key] = log
        }

        if changed {
            GoalRoutinePersistence.save(state, defaults: defaults)
        }
    }
}
