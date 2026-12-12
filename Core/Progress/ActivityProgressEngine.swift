import Foundation
import SwiftData

/// المجالات المدعومة في محرك النشاط والتقدم الموحد.
nonisolated enum ActivityDomain: String, CaseIterable, Codable, Sendable {
    case habit
    case task
    case goal
    case reading
    case adhkar
    case focus
    case learning
    case routine
    case sleep
    case recovery

    var title: String {
        switch self {
        case .habit:    return "عادة"
        case .task:     return "مهمة"
        case .goal:     return "هدف"
        case .reading:  return "قراءة"
        case .adhkar:   return "أذكار"
        case .focus:    return "تركيز"
        case .learning: return "تعلّم"
        case .routine:  return "روتين"
        case .sleep:    return "نوم"
        case .recovery: return "تعافٍ"
        }
    }

    var systemImage: String {
        switch self {
        case .habit:    return "repeat"
        case .task:     return "checklist"
        case .goal:     return "target"
        case .reading:  return "book.pages.fill"
        case .adhkar:   return "moon.stars.fill"
        case .focus:    return "timer"
        case .learning: return "graduationcap.fill"
        case .routine:  return "sunrise.fill"
        case .sleep:    return "bed.double.fill"
        case .recovery: return "shield.lefthalf.filled"
        }
    }

    /// أحداث التعافي خاصة افتراضياً ولا تُعرض في السجل العام دون موافقة.
    var isPrivateByDefault: Bool {
        self == .recovery
    }
}

/// حدث نشاط فعلي مسجل في الخط الزمني الموحد.
nonisolated struct ActivityEvent: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    /// مفتاح فريد لمنع التكرار (Idempotency Key)، مثل `habit:<uuid>:<dayKey>`.
    var eventKey: String
    var domain: ActivityDomain
    var title: String
    var subtitle: String = ""
    var dayKey: String
    var timestamp: Date = .now
    var durationSeconds: Int = 0
    var quantity: Int = 0
    var unit: String = ""
    var entityID: UUID? = nil
    var isPrivate: Bool = false
}

/// سجل معاملة مكافأة (Reward Ledger) لمنع تكرار صرف الـ XP وتوضيح مصدر النقاط للمستخدم.
nonisolated struct RewardTransaction: Identifiable, Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable {
        case awarded
        case reverted
    }

    var id: UUID = UUID()
    /// مفتاح الحدث الأصلي لمنع صرف المكافأة أكثر من مرة.
    var sourceEventKey: String
    var domain: ActivityDomain
    var title: String
    var xpAmount: Int
    var createdAt: Date = .now
    var status: Status = .awarded
}

/// تخزين نافذة الأحداث الحديثة ومعاملات المكافآت.
/// - ملاحظة معمارية (المرحلة 1A):
///   1. هذا المخزن يحتفظ بنافذة الأحداث الحديثة (بحد أقصى 1500 حدث) للخط الزمني السريع ومنع التكرار اللحظي.
///   2. السجلات الأصلية طويلة المدى تبقى في مخازنها التخصصية (SSOT) مثل SwiftData و`LibraryPersistence` و`WellbeingIntelligenceEngine`.
///   3. التحليلات والإحصاءات التاريخية الممتدة تُقرأ عبر `ActivityHistoryAggregator` مباشرة من المخازن التخصصية دون الاعتماد على سقف الـ 1500 حدث.
nonisolated enum ActivityLedgerPersistence {
    static let eventsKey = "personalos.activity.events.v1"
    static let transactionsKey = "personalos.rewards.transactions.v1"
    static let maxStoredEvents = 1500

    static func loadEvents(defaults: UserDefaults = .standard) -> [ActivityEvent] {
        guard let data = defaults.data(forKey: eventsKey),
              let decoded = try? JSONDecoder().decode([ActivityEvent].self, from: data) else {
            return []
        }
        return decoded
    }

    static func saveEvents(_ events: [ActivityEvent], defaults: UserDefaults = .standard) {
        let trimmed = events.count > maxStoredEvents
            ? Array(events.sorted { $0.timestamp > $1.timestamp }.prefix(maxStoredEvents))
            : events
        if let data = try? JSONEncoder().encode(trimmed) {
            defaults.set(data, forKey: eventsKey)
        }
    }

    static func loadTransactions(defaults: UserDefaults = .standard) -> [RewardTransaction] {
        guard let data = defaults.data(forKey: transactionsKey),
              let decoded = try? JSONDecoder().decode([RewardTransaction].self, from: data) else {
            return []
        }
        return decoded
    }

    static func saveTransactions(_ txs: [RewardTransaction], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(txs) {
            defaults.set(data, forKey: transactionsKey)
        }
    }

    /// يسجل الحدث ويصرف المكافأة **مرة واحدة فقط** لكل `eventKey`.
    @discardableResult
    static func recordIdempotent(
        event: ActivityEvent,
        xpAmount: Int,
        defaults: UserDefaults = .standard
    ) -> (recorded: Bool, xpAwarded: Int) {
        var events = loadEvents(defaults: defaults)
        let alreadyLoggedEvent = events.contains { $0.eventKey == event.eventKey }
        if !alreadyLoggedEvent {
            events.insert(event, at: 0)
            saveEvents(events, defaults: defaults)
        }

        var txs = loadTransactions(defaults: defaults)
        if let existingIdx = txs.firstIndex(where: { $0.sourceEventKey == event.eventKey }) {
            if txs[existingIdx].status == .awarded {
                // تم صرف المكافأة مسبقاً لهذا الحدث — نمنع التكرار.
                return (!alreadyLoggedEvent, 0)
            } else if xpAmount > 0 {
                // إعادة تفعيل معاملة كانت متراجعة دون إنشاء سجل مكرر.
                txs[existingIdx].status = .awarded
                txs[existingIdx].createdAt = event.timestamp
                saveTransactions(txs, defaults: defaults)
                return (true, txs[existingIdx].xpAmount)
            }
        }

        guard xpAmount > 0 else {
            return (!alreadyLoggedEvent, 0)
        }

        let tx = RewardTransaction(
            sourceEventKey: event.eventKey,
            domain: event.domain,
            title: event.title,
            xpAmount: xpAmount,
            createdAt: event.timestamp,
            status: .awarded
        )
        txs.insert(tx, at: 0)
        saveTransactions(txs, defaults: defaults)
        return (true, xpAmount)
    }

    /// يتراجع عن حدث عند إلغاء إنجاز دون فقدان سلامة السجل.
    static func revert(eventKey: String, defaults: UserDefaults = .standard) {
        var events = loadEvents(defaults: defaults)
        let hadEvent = events.contains { $0.eventKey == eventKey }
        if hadEvent {
            events.removeAll { $0.eventKey == eventKey }
            saveEvents(events, defaults: defaults)
        }

        var txs = loadTransactions(defaults: defaults)
        if let idx = txs.firstIndex(where: { $0.sourceEventKey == eventKey && $0.status == .awarded }) {
            txs[idx].status = .reverted
            saveTransactions(txs, defaults: defaults)
        }
    }

    static func publicTimeline(
        limit: Int = 100,
        includePrivate: Bool = false,
        defaults: UserDefaults = .standard
    ) -> [ActivityEvent] {
        loadEvents(defaults: defaults)
            .filter { includePrivate || !$0.isPrivate }
            .sorted { $0.timestamp > $1.timestamp }
            .prefix(limit)
            .map { $0 }
    }

    /// يزيل أحداث إكمال الهدف ومعالمه ويراجع مكافآتها عند حذف الهدف نهائياً.
    /// - Important: لا يمسّ أحداث المهام أو العادات أو الجلسات المرتبطة بالهدف.
    static func revertGoalEvents(goalID: UUID, defaults: UserDefaults = .standard) {
        let goalKey = "goal:\(goalID.uuidString)"
        let milestonePrefix = "goal_milestone:\(goalID.uuidString):"
        var events = loadEvents(defaults: defaults)
        let removedKeys = Set(events.lazy.map(\.eventKey).filter {
            $0 == goalKey || $0.hasPrefix(milestonePrefix)
        })
        guard !removedKeys.isEmpty else { return }

        events.removeAll { removedKeys.contains($0.eventKey) }
        saveEvents(events, defaults: defaults)

        var txs = loadTransactions(defaults: defaults)
        var changed = false
        for idx in txs.indices
        where removedKeys.contains(txs[idx].sourceEventKey) && txs[idx].status == .awarded {
            txs[idx].status = .reverted
            changed = true
        }
        if changed {
            saveTransactions(txs, defaults: defaults)
        }
    }

    static func totalLedgerXP(defaults: UserDefaults = .standard) -> Int {
        loadTransactions(defaults: defaults)
            .filter { $0.status == .awarded }
            .reduce(0) { $0 + max($1.xpAmount, 0) }
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: eventsKey)
        defaults.removeObject(forKey: transactionsKey)
    }
}

/// محرك التنسيق المركزي بين العادات والمهام والأهداف والقراءة والأذكار والروتين والمكافآت.
@MainActor
enum ActivityProgressEngine {

    struct ProgressOutcome: Equatable {
        var isCompleted: Bool
        var xpAwarded: Int
        var affectedGoalIDs: [UUID]
    }

    /// إكمال أو إلغاء إكمال عادة من أي شاشة (Dashboard, Habits, Widget, Siri, Routine) بشكل Idempotent.
    @discardableResult
    static func toggleHabit(
        _ habit: Habit,
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        source: String = "app",
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        let completed = HabitLogService.toggle(habit, on: day, in: context)
        RoutineEngine.syncFromHabitCompletion(habitID: habit.id, isCompleted: completed, on: day, defaults: defaults)
        let eventKey = "habit:\(habit.id.uuidString):\(day.rawValue)"

        if completed {
            let event = ActivityEvent(
                eventKey: eventKey,
                domain: .habit,
                title: habit.name,
                subtitle: "إكمال عادة (\(source))",
                dayKey: day.rawValue,
                timestamp: now,
                entityID: habit.id,
                isPrivate: false
            )
            let res = ActivityLedgerPersistence.recordIdempotent(
                event: event,
                xpAmount: RewardEngine.xpPerHabitLog,
                defaults: defaults
            )
            let linkedGoals = affectedGoals(forHabitID: habit.id, defaults: defaults)
            return ProgressOutcome(isCompleted: true, xpAwarded: res.xpAwarded, affectedGoalIDs: linkedGoals)
        } else {
            ActivityLedgerPersistence.revert(eventKey: eventKey, defaults: defaults)
            let linkedGoals = affectedGoals(forHabitID: habit.id, defaults: defaults)
            return ProgressOutcome(isCompleted: false, xpAwarded: 0, affectedGoalIDs: linkedGoals)
        }
    }

    /// تأكيد إكمال عادة دون إلغاء إذا كانت مكتملة مسبقاً (مفيد للودجت وSiri والروتين).
    @discardableResult
    static func markHabitCompleted(
        _ habit: Habit,
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        source: String = "app",
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        if !habit.isCompleted(on: day) {
            HabitLogService.insertLog(for: habit, on: day, in: context)
            HabitProgressService.didComplete(habit, on: day, in: context)
        }
        RoutineEngine.syncFromHabitCompletion(habitID: habit.id, isCompleted: true, on: day, defaults: defaults)
        let eventKey = "habit:\(habit.id.uuidString):\(day.rawValue)"
        let event = ActivityEvent(
            eventKey: eventKey,
            domain: .habit,
            title: habit.name,
            subtitle: "إكمال عادة (\(source))",
            dayKey: day.rawValue,
            timestamp: now,
            entityID: habit.id,
            isPrivate: false
        )
        let res = ActivityLedgerPersistence.recordIdempotent(
            event: event,
            xpAmount: RewardEngine.xpPerHabitLog,
            defaults: defaults
        )
        return ProgressOutcome(
            isCompleted: true,
            xpAwarded: res.xpAwarded,
            affectedGoalIDs: affectedGoals(forHabitID: habit.id, defaults: defaults)
        )
    }

    /// إكمال أو إلغاء إكمال مهمة يومية مع تحديث السجل والمكافآت والهدف المرتبط.
    @discardableResult
    static func toggleTask(
        _ task: DailyTask,
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        task.toggle(at: now)
        let day = DayKey(date: now, calendar: .gregorian())
        let eventKey = "task:\(task.id.uuidString)"
        let linkedGoalIDs = DomainRelationshipService.affectedGoalIDs(forTaskID: task.id, in: context)

        if task.isDone {
            let event = ActivityEvent(
                eventKey: eventKey,
                domain: .task,
                title: task.title,
                subtitle: "إنجاز مهمة",
                dayKey: day.rawValue,
                timestamp: now,
                entityID: task.id,
                isPrivate: false
            )
            let res = ActivityLedgerPersistence.recordIdempotent(
                event: event,
                xpAmount: RewardEngine.xpPerTask,
                defaults: defaults
            )
            TaskIntelligenceEngine.spawnNextOccurrenceIfNeeded(for: task, in: context, defaults: defaults)
            return ProgressOutcome(isCompleted: true, xpAwarded: res.xpAwarded, affectedGoalIDs: linkedGoalIDs)
        } else {
            ActivityLedgerPersistence.revert(eventKey: eventKey, defaults: defaults)
            return ProgressOutcome(isCompleted: false, xpAwarded: 0, affectedGoalIDs: linkedGoalIDs)
        }
    }

    /// تسجيل جلسة قراءة (رقمية أو ورقية) وتحديث الكتاب، العادة المرتبطة، الهدف المرتبط، والسجل الزمني والمكافآت.
    @discardableResult
    static func recordReadingSession(
        sessionID: UUID = UUID(),
        bookID: UUID?,
        habit: Habit?,
        pagesRead: Int,
        fromPage: Int?,
        toPage: Int?,
        durationSeconds: Int,
        isDigital: Bool,
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        let safePages = max(0, pagesRead)
        let safeSeconds = max(0, durationSeconds)
        let eventKey = "reading:\(sessionID.uuidString)"
        let isNewLedgerEvent = !ActivityLedgerPersistence.loadEvents(defaults: defaults).contains { $0.eventKey == eventKey }
        let resolvedBookID = bookID ?? habit.flatMap { h in
            LibraryPersistence.loadBooks(defaults: defaults).first(where: { $0.linkedHabitID == h.id })?.id
        }

        // 1. تحديث الكتاب في المكتبة المستقلة إن وجد (مع منع تضاعف الأثر لنفس sessionID)
        var bookTitle = habit?.name ?? "جلسة قراءة"
        if let bookID = resolvedBookID {
            let isNewBookSession = !LibraryPersistence.sessions(for: bookID, defaults: defaults).contains { $0.id == sessionID }
            if isNewBookSession {
                let session = ReadingSessionRecord(
                    id: sessionID,
                    bookID: bookID,
                    habitID: habit?.id,
                    dayKey: day.rawValue,
                    startedAt: now.addingTimeInterval(-TimeInterval(safeSeconds)),
                    durationSeconds: safeSeconds,
                    pagesRead: safePages,
                    fromPage: fromPage,
                    toPage: toPage,
                    isDigital: isDigital
                )
                LibraryPersistence.recordSession(session, defaults: defaults)
            }
            if let book = LibraryPersistence.book(for: bookID, defaults: defaults) {
                bookTitle = book.title
                if isNewBookSession && isNewLedgerEvent, let linkedGoalID = book.linkedGoalID, safePages > 0 {
                    GoalRoutinePersistence.updateExtendedData(for: linkedGoalID, defaults: defaults) { ext in
                        if var target = ext.target {
                            target.currentValue = min(target.currentValue + Double(safePages), max(target.targetValue, target.currentValue + Double(safePages)))
                            ext.target = target
                        }
                        ext.history.insert(
                            GoalHistoryEvent(title: "قراءة \(safePages) صفحة من «\(book.title)»", date: now),
                            at: 0
                        )
                    }
                }
            }
        }

        // 2. تحديث العادة المرتبطة وإضافة جلسة منفصلة (مرة واحدة لكل sessionID)
        if let habit {
            let isNewHabitSession = !HabitSmartPersistence.individualSessions(for: habit.id, on: day, defaults: defaults).contains { $0.id == sessionID }
            if isNewHabitSession && isNewLedgerEvent {
                let sessionRecord = HabitSessionRecord(
                    id: sessionID,
                    habitID: habit.id,
                    dayKey: day.rawValue,
                    startedAt: now.addingTimeInterval(-TimeInterval(safeSeconds)),
                    endedAt: now,
                    durationSeconds: safeSeconds,
                    pagesRead: safePages,
                    fromPage: fromPage,
                    toPage: toPage,
                    note: bookTitle
                )
                HabitSmartPersistence.addIndividualSession(sessionRecord, defaults: defaults)

                if safePages > 0 {
                    HabitProgressService.increment(by: safePages, for: habit, on: day, in: context)
                }
                if let toPage {
                    HabitSmartPersistence.updateProfile(for: habit.id, defaults: defaults) { profile in
                        profile.bookConfig.currentPage = max(profile.bookConfig.currentPage, toPage)
                    }
                }
                if HabitProgressService.target(for: habit.id, in: context) == nil, (safePages > 0 || safeSeconds >= 60) {
                    HabitLogService.insertLog(for: habit, on: day, in: context)
                }
            }
        }

        // 3. تسجيل الحدث في السجل الزمني وصرف XP مرة واحدة لهذه الجلسة
        let xp = (safePages > 0 || safeSeconds >= 60) ? 15 : 0
        let event = ActivityEvent(
            eventKey: eventKey,
            domain: .reading,
            title: bookTitle,
            subtitle: isDigital ? "قراءة رقمية" : "قراءة ورقية",
            dayKey: day.rawValue,
            timestamp: now,
            durationSeconds: safeSeconds,
            quantity: safePages,
            unit: "صفحة",
            entityID: resolvedBookID ?? habit?.id,
            isPrivate: false
        )
        let res = ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: xp, defaults: defaults)
        let affectedGoalIDs = DomainRelationshipService.affectedGoalIDs(
            forBookID: resolvedBookID,
            habitID: habit?.id,
            defaults: defaults
        )

        return ProgressOutcome(
            isCompleted: true,
            xpAwarded: res.xpAwarded,
            affectedGoalIDs: affectedGoalIDs
        )
    }

    /// تسجيل إتمام جلسة أذكار ومزامنتها مع عادات الأذكار المرتبطة (دون قيد مفتاح مستقل للفترة).
    @discardableResult
    static func completeAdhkarSession(
        period: AdhkarPeriod,
        completedItems: Int,
        totalItems: Int,
        durationSeconds: Int = 0,
        linkedHabits: [Habit] = [],
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        let isCompleted = totalItems > 0 && completedItems >= totalItems
        let record = AdhkarSessionRecord(
            period: period,
            dayKey: day.rawValue,
            completedItems: completedItems,
            totalItems: totalItems,
            durationSeconds: durationSeconds,
            isCompleted: isCompleted,
            updatedAt: now
        )
        AdhkarHistoryStore.recordSession(record, defaults: defaults)

        var totalXP = 0
        var goalIDs: [UUID] = []
        if isCompleted {
            for habit in linkedHabits {
                let profile = HabitSmartPersistence.profile(for: habit.id, defaults: defaults)
                let matchesPeriod = profile.adhkarPeriod == period || AdhkarPeriod.matchingHabitName(habit.name) == period
                if matchesPeriod {
                    let outcome = markHabitCompleted(
                        habit,
                        on: day,
                        source: "adhkar",
                        in: context,
                        defaults: defaults,
                        now: now
                    )
                    totalXP += outcome.xpAwarded
                    goalIDs.append(contentsOf: outcome.affectedGoalIDs)
                }
            }
        }

        return ProgressOutcome(
            isCompleted: isCompleted,
            xpAwarded: totalXP,
            affectedGoalIDs: Array(Set(goalIDs))
        )
    }

    /// تسجيل حدث تعافٍ (رغبة، مقاومة، أو انتكاسة) مع الحفاظ على الخصوصية والسجل التاريخي دون مكافأة أو عقوبة غير مناسبة.
    @discardableResult
    static func recordRecoveryEvent(
        habit: Habit,
        kind: BadHabitRecoveryEvent.Kind,
        trigger: EmotionalTrigger? = nil,
        urgeIntensity: Int? = nil,
        note: String = "",
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        let eventRecord = BadHabitRecoveryEvent(
            dayKey: day.rawValue,
            timestamp: now,
            kind: kind,
            trigger: trigger,
            urgeIntensity: urgeIntensity,
            note: note
        )
        BadHabitRecoveryPersistence.logEvent(eventRecord, for: habit.id, defaults: defaults)

        switch kind {
        case .cravingLogged:
            break
        case .urgeResisted:
            HabitLogService.insertLog(for: habit, on: day, in: context)
        case .slipLogged:
            // يحذف سجل اليوم فقط ويحافظ على التاريخ السابق كاملاً.
            HabitLogService.removeLogs(for: habit, on: day, in: context)
        }

        let ledgerEvent = ActivityEvent(
            eventKey: "recovery:\(eventRecord.id.uuidString)",
            domain: .recovery,
            title: habit.name,
            subtitle: kind.title,
            dayKey: day.rawValue,
            timestamp: now,
            entityID: habit.id,
            isPrivate: true
        )
        _ = ActivityLedgerPersistence.recordIdempotent(event: ledgerEvent, xpAmount: 0, defaults: defaults)

        return ProgressOutcome(
            isCompleted: habit.isCompleted(on: day),
            xpAwarded: 0,
            affectedGoalIDs: affectedGoals(forHabitID: habit.id, defaults: defaults)
        )
    }

    /// ضبط التقدم العددي/الزمني لعادة ومزامنة الروتين وسجل النشاط والمكافآت عند الإكمال أو التراجع.
    @discardableResult
    static func setCountedHabitProgress(
        _ value: Int,
        for habit: Habit,
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        source: String = "countedControl",
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        HabitProgressService.setCount(value, for: habit, on: day, in: context)
        let isCompleted = habit.isCompleted(on: day)
        RoutineEngine.syncFromHabitCompletion(habitID: habit.id, isCompleted: isCompleted, on: day, defaults: defaults)
        let eventKey = "habit:\(habit.id.uuidString):\(day.rawValue)"

        if isCompleted {
            let event = ActivityEvent(
                eventKey: eventKey,
                domain: .habit,
                title: habit.name,
                subtitle: "إكمال عادة بعدد (\(source))",
                dayKey: day.rawValue,
                timestamp: now,
                entityID: habit.id,
                isPrivate: false
            )
            let res = ActivityLedgerPersistence.recordIdempotent(
                event: event,
                xpAmount: RewardEngine.xpPerHabitLog,
                defaults: defaults
            )
            return ProgressOutcome(
                isCompleted: true,
                xpAwarded: res.xpAwarded,
                affectedGoalIDs: affectedGoals(forHabitID: habit.id, defaults: defaults)
            )
        } else {
            ActivityLedgerPersistence.revert(eventKey: eventKey, defaults: defaults)
            return ProgressOutcome(
                isCompleted: false,
                xpAwarded: 0,
                affectedGoalIDs: affectedGoals(forHabitID: habit.id, defaults: defaults)
            )
        }
    }

    @discardableResult
    static func incrementCountedHabit(
        by delta: Int = 1,
        for habit: Habit,
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        source: String = "countedControl",
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        let current = HabitProgressService.count(for: habit.id, on: day, in: context)
        return setCountedHabitProgress(
            current + delta,
            for: habit,
            on: day,
            source: source,
            in: context,
            defaults: defaults,
            now: now
        )
    }

    // MARK: - تنظيف المراجع اليتيمة عند الحذف (Orphan Cleanup)

    static func cleanupOrphansForDeletedHabit(
        id habitID: UUID,
        in context: ModelContext,
        defaults: UserDefaults = .standard
    ) {
        DomainRelationshipService.cleanupForDeletedHabit(id: habitID, in: context, defaults: defaults)
    }

    static func cleanupOrphansForDeletedGoal(
        id goalID: UUID,
        defaults: UserDefaults = .standard
    ) {
        DomainRelationshipService.cleanupForDeletedGoal(id: goalID, defaults: defaults)
        ActivityLedgerPersistence.revertGoalEvents(goalID: goalID, defaults: defaults)
    }

    static func cleanupOrphansForDeletedTask(
        id taskID: UUID,
        defaults: UserDefaults = .standard
    ) {
        DomainRelationshipService.cleanupForDeletedTask(id: taskID, defaults: defaults)
    }

    private static func affectedGoals(forHabitID habitID: UUID, defaults: UserDefaults) -> [UUID] {
        DomainRelationshipService.affectedGoalIDs(forHabitID: habitID, defaults: defaults)
    }

    // MARK: - المرحلة 1A: إغلاق مسارات التجاوز (Focus, Learning, Routine, Goals, Sleep)

    /// تسجيل جلسة تركيز عبر `WellbeingIntelligenceEngine` (SSOT) وتنسيق السجل والمكافآت.
    @discardableResult
    static func recordFocusSession(
        title: String,
        durationMinutes: Int,
        linkedTaskID: UUID? = nil,
        linkedHabitID: UUID? = nil,
        now: Date = .now,
        calendar: Calendar = .gregorian(),
        in context: ModelContext? = nil,
        defaults: UserDefaults = .standard
    ) -> (record: FocusSessionRecord, outcome: ProgressOutcome) {
        let record = WellbeingIntelligenceEngine.recordFocusSession(
            title: title,
            durationMinutes: durationMinutes,
            linkedTaskID: linkedTaskID,
            linkedHabitID: linkedHabitID,
            now: now,
            calendar: calendar,
            defaults: defaults
        )
        let eventKey = "focus:\(record.id.uuidString)"
        let xp = record.durationMinutes >= 5 ? 10 : 0
        let event = ActivityEvent(
            eventKey: eventKey,
            domain: .focus,
            title: record.title,
            subtitle: "جلسة تركيز (\(record.durationMinutes) د)",
            dayKey: record.dayKey,
            timestamp: record.completedAt,
            durationSeconds: record.durationMinutes * 60,
            quantity: record.durationMinutes,
            unit: "دقيقة",
            entityID: record.id,
            isPrivate: false
        )
        let res = ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: xp, defaults: defaults)
        let linkedGoals = DomainRelationshipService.affectedGoalIDs(forFocusSession: record, in: context, defaults: defaults)
        return (
            record,
            ProgressOutcome(isCompleted: true, xpAwarded: res.xpAwarded, affectedGoalIDs: linkedGoals)
        )
    }

    /// تبديل إكمال درس ضمن دورة تعلّمية عبر `LearningKnowledgeStore` (SSOT) وتحديث السجل والهدف المرتبط.
    @discardableResult
    static func toggleLearningLesson(
        _ lessonID: UUID,
        in courseID: UUID,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> (course: LearningCourse?, outcome: ProgressOutcome) {
        guard let updatedCourse = LearningKnowledgeStore.toggleLesson(lessonID, in: courseID, defaults: defaults) else {
            return (nil, ProgressOutcome(isCompleted: false, xpAwarded: 0, affectedGoalIDs: []))
        }
        let lesson = updatedCourse.lessons.first(where: { $0.id == lessonID })
        let isCompleted = lesson?.isCompleted ?? false
        let day = DayKey(date: now, calendar: .gregorian())
        let eventKey = "learning:\(courseID.uuidString):\(lessonID.uuidString)"
        let linkedGoals = DomainRelationshipService.affectedGoalIDs(forCourse: updatedCourse, defaults: defaults)

        if isCompleted {
            let lessonTitle = lesson?.title ?? updatedCourse.title
            let event = ActivityEvent(
                eventKey: eventKey,
                domain: .learning,
                title: lessonTitle,
                subtitle: "درس من «\(updatedCourse.title)»",
                dayKey: day.rawValue,
                timestamp: now,
                durationSeconds: max(0, lesson?.durationMinutes ?? 0) * 60,
                entityID: lessonID,
                isPrivate: false
            )
            let res = ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: 10, defaults: defaults)
            if res.recorded, let goalID = updatedCourse.linkedGoalID {
                GoalRoutinePersistence.updateExtendedData(for: goalID, defaults: defaults) { ext in
                    ext.history.insert(
                        GoalHistoryEvent(title: "إتمام درس «\(lessonTitle)» في «\(updatedCourse.title)»", date: now),
                        at: 0
                    )
                }
            }
            return (updatedCourse, ProgressOutcome(isCompleted: true, xpAwarded: res.xpAwarded, affectedGoalIDs: linkedGoals))
        } else {
            ActivityLedgerPersistence.revert(eventKey: eventKey, defaults: defaults)
            return (updatedCourse, ProgressOutcome(isCompleted: false, xpAwarded: 0, affectedGoalIDs: linkedGoals))
        }
    }

    /// تبديل خطوة روتين ومزامنة العادة المرتبطة بها وتسجيل إتمام الروتين الكامل في السجل.
    @discardableResult
    static func toggleRoutineStep(
        _ stepID: UUID,
        in routine: Routine,
        habits: [Habit] = [],
        on day: DayKey = DayKey.today(calendar: .gregorian()),
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> (log: RoutineDayLog, outcome: ProgressOutcome) {
        let log = RoutineEngine.toggleStep(stepID, in: routine, on: day, defaults: defaults)
        let stepDone = log.completedStepIDs.contains(stepID)
        var totalXP = 0
        var goalIDs: [UUID] = []

        if let step = routine.steps.first(where: { $0.id == stepID }) {
            goalIDs.append(contentsOf: DomainRelationshipService.affectedGoalIDs(forRoutineStep: step, defaults: defaults))
            if let habitID = step.linkedHabitID,
               let linkedHabit = habits.first(where: { $0.id == habitID }) {
                if stepDone {
                    let habitOut = markHabitCompleted(linkedHabit, on: day, source: "routine", in: context, defaults: defaults, now: now)
                    totalXP += habitOut.xpAwarded
                    goalIDs.append(contentsOf: habitOut.affectedGoalIDs)
                } else if linkedHabit.isCompleted(on: day) {
                    let habitOut = toggleHabit(linkedHabit, on: day, source: "routine", in: context, defaults: defaults, now: now)
                    goalIDs.append(contentsOf: habitOut.affectedGoalIDs)
                }
            }
        }

        let routineEventKey = "routine:\(routine.id.uuidString):\(day.rawValue)"
        let routineComplete = log.isComplete(for: routine)
        if routineComplete {
            let event = ActivityEvent(
                eventKey: routineEventKey,
                domain: .routine,
                title: routine.title,
                subtitle: "إتمام روتين \(routine.kind.title)",
                dayKey: day.rawValue,
                timestamp: now,
                durationSeconds: routine.totalDurationMinutes * 60,
                entityID: routine.id,
                isPrivate: false
            )
            let res = ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: 20, defaults: defaults)
            totalXP += res.xpAwarded
        } else {
            ActivityLedgerPersistence.revert(eventKey: routineEventKey, defaults: defaults)
        }

        return (
            log,
            ProgressOutcome(isCompleted: routineComplete, xpAwarded: totalXP, affectedGoalIDs: Array(Set(goalIDs)))
        )
    }

    /// تبديل إكمال معلم داخل هدف وتحديث سجل النشاط.
    @discardableResult
    static func toggleGoalMilestone(
        _ milestoneID: UUID,
        for goalID: UUID,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        var isCompleted = false
        var milestoneTitle = "معلم هدف"

        GoalRoutinePersistence.updateExtendedData(for: goalID, defaults: defaults) { ext in
            guard let idx = ext.milestones.firstIndex(where: { $0.id == milestoneID }) else { return }
            ext.milestones[idx].isCompleted.toggle()
            ext.milestones[idx].completedAt = ext.milestones[idx].isCompleted ? now : nil
            isCompleted = ext.milestones[idx].isCompleted
            milestoneTitle = ext.milestones[idx].title
            if isCompleted {
                ext.history.insert(GoalHistoryEvent(title: "إنجاز معلم: \(milestoneTitle)", date: now), at: 0)
            }
        }

        let eventKey = "goal_milestone:\(goalID.uuidString):\(milestoneID.uuidString)"
        if isCompleted {
            let day = DayKey(date: now, calendar: .gregorian())
            let event = ActivityEvent(
                eventKey: eventKey,
                domain: .goal,
                title: milestoneTitle,
                subtitle: "إنجاز معلم هدف",
                dayKey: day.rawValue,
                timestamp: now,
                entityID: goalID,
                isPrivate: false
            )
            _ = ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: 0, defaults: defaults)
        } else {
            ActivityLedgerPersistence.revert(eventKey: eventKey, defaults: defaults)
        }

        return ProgressOutcome(isCompleted: isCompleted, xpAwarded: 0, affectedGoalIDs: [goalID])
    }

    /// حذف معلم من الهدف مع التراجع عن حدثه إن كان مكتملاً، دون المساس ببقية الأحداث.
    @discardableResult
    static func deleteGoalMilestone(
        _ milestoneID: UUID,
        for goalID: UUID,
        defaults: UserDefaults = .standard
    ) -> Bool {
        var removedCompleted = false
        var removed = false

        GoalRoutinePersistence.updateExtendedData(for: goalID, defaults: defaults) { ext in
            guard let idx = ext.milestones.firstIndex(where: { $0.id == milestoneID }) else { return }
            removedCompleted = ext.milestones[idx].isCompleted
            ext.milestones.remove(at: idx)
            removed = true
        }

        if removedCompleted {
            let eventKey = "goal_milestone:\(goalID.uuidString):\(milestoneID.uuidString)"
            ActivityLedgerPersistence.revert(eventKey: eventKey, defaults: defaults)
        }
        return removed
    }

    /// تحديث حالة هدف (نشط/مكتمل/متوقف/مؤرشف) عبر المسار الموحد مع تسجيل/التراجع عن حدث الهدف.
    @discardableResult
    static func setGoalStatus(
        _ goal: Goal,
        to newStatus: GoalStatus,
        in context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) -> ProgressOutcome {
        let statusChanged = goal.status != newStatus
        if statusChanged {
            goal.status = newStatus
            goal.completedAt = newStatus == .completed ? now : nil
            GoalRoutinePersistence.updateExtendedData(for: goal.id, defaults: defaults) { ext in
                ext.history.insert(GoalHistoryEvent(title: "تغيير الحالة إلى «\(newStatus.title)»", date: now), at: 0)
            }
        }

        let eventKey = "goal:\(goal.id.uuidString)"
        if newStatus == .completed {
            let day = DayKey(date: now, calendar: .gregorian())
            let event = ActivityEvent(
                eventKey: eventKey,
                domain: .goal,
                title: goal.title,
                subtitle: "إكمال هدف",
                dayKey: day.rawValue,
                timestamp: now,
                entityID: goal.id,
                isPrivate: false
            )
            let res = ActivityLedgerPersistence.recordIdempotent(
                event: event,
                xpAmount: RewardEngine.xpPerGoal,
                defaults: defaults
            )
            return ProgressOutcome(isCompleted: true, xpAwarded: res.xpAwarded, affectedGoalIDs: [goal.id])
        } else {
            ActivityLedgerPersistence.revert(eventKey: eventKey, defaults: defaults)
            return ProgressOutcome(isCompleted: false, xpAwarded: 0, affectedGoalIDs: [goal.id])
        }
    }

    /// تسجيل ليلة نوم عبر `SleepStoreService` (SSOT) وتسجيل الحدث في السجل الزمني الموحد.
    @discardableResult
    static func recordSleepLog(
        bedtime: Date,
        wakeTime: Date,
        qualityRating: Int? = nil,
        notes: String = "",
        source: SleepSource = .manual,
        externalSourceName: String = "",
        healthKitUUID: String? = nil,
        interruptions: [SleepInterruption] = [],
        stagesSummary: [SleepStageSummary]? = nil,
        timeZone: TimeZone = .current,
        in context: ModelContext,
        defaults: UserDefaults = .standard
    ) throws -> (log: SleepLog, outcome: ProgressOutcome) {
        let log = try SleepStoreService.createLog(
            bedtime: bedtime,
            wakeTime: wakeTime,
            qualityRating: qualityRating,
            notes: notes,
            source: source,
            externalSourceName: externalSourceName,
            healthKitUUID: healthKitUUID,
            interruptions: interruptions,
            stagesSummary: stagesSummary,
            timeZone: timeZone,
            in: context
        )
        let event = ActivityEvent(
            eventKey: "sleep:\(log.dayKey)",
            domain: .sleep,
            title: "نوم (\(log.durationMinutes / 60)س \(log.durationMinutes % 60)د)",
            subtitle: source.rawValue,
            dayKey: log.dayKey,
            timestamp: wakeTime,
            durationSeconds: log.durationMinutes * 60,
            quantity: log.durationMinutes,
            unit: "دقيقة",
            entityID: log.id,
            isPrivate: false
        )
        _ = ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: 0, defaults: defaults)
        return (log, ProgressOutcome(isCompleted: true, xpAwarded: 0, affectedGoalIDs: []))
    }

    /// تحديث سجل نوم قائم عبر `SleepStoreService` (SSOT) وتحديث حدث السجل دون تكرار أو صرف XP.
    @discardableResult
    static func updateSleepLog(
        _ log: SleepLog,
        bedtime: Date,
        wakeTime: Date,
        qualityRating: Int?,
        notes: String,
        interruptions: [SleepInterruption],
        timeZone: TimeZone = .current,
        in context: ModelContext,
        defaults: UserDefaults = .standard
    ) throws -> ProgressOutcome {
        let oldDayKey = log.dayKey
        try SleepStoreService.updateLog(
            log,
            bedtime: bedtime,
            wakeTime: wakeTime,
            qualityRating: qualityRating,
            notes: notes,
            interruptions: interruptions,
            timeZone: timeZone,
            in: context
        )
        if log.dayKey != oldDayKey {
            ActivityLedgerPersistence.revert(eventKey: "sleep:\(oldDayKey)", defaults: defaults)
        }
        let eventKey = "sleep:\(log.dayKey)"
        var events = ActivityLedgerPersistence.loadEvents(defaults: defaults)
        if let idx = events.firstIndex(where: { $0.eventKey == eventKey }) {
            events[idx].title = "نوم (\(log.durationMinutes / 60)س \(log.durationMinutes % 60)د)"
            events[idx].timestamp = wakeTime
            events[idx].durationSeconds = log.durationMinutes * 60
            events[idx].quantity = log.durationMinutes
            events[idx].entityID = log.id
            ActivityLedgerPersistence.saveEvents(events, defaults: defaults)
        } else {
            let event = ActivityEvent(
                eventKey: eventKey,
                domain: .sleep,
                title: "نوم (\(log.durationMinutes / 60)س \(log.durationMinutes % 60)د)",
                subtitle: log.source.rawValue,
                dayKey: log.dayKey,
                timestamp: wakeTime,
                durationSeconds: log.durationMinutes * 60,
                quantity: log.durationMinutes,
                unit: "دقيقة",
                entityID: log.id,
                isPrivate: false
            )
            _ = ActivityLedgerPersistence.recordIdempotent(event: event, xpAmount: 0, defaults: defaults)
        }
        return ProgressOutcome(isCompleted: true, xpAwarded: 0, affectedGoalIDs: [])
    }

    /// حذف سجل نوم عبر `SleepStoreService` (SSOT) والتراجع عن حدثه في السجل الزمني.
    static func deleteSleepLog(
        _ log: SleepLog,
        in context: ModelContext,
        defaults: UserDefaults = .standard
    ) throws {
        let dayKey = log.dayKey
        try SleepStoreService.deleteLog(log, in: context)
        ActivityLedgerPersistence.revert(eventKey: "sleep:\(dayKey)", defaults: defaults)
    }
}

// MARK: - طبقة التجميع التاريخي المستقلة عن سقف الـ 1500 حدث (Layer 3)

nonisolated struct HistoricalActivitySummary: Equatable, Sendable {
    var habitCompletions: Int
    var completedTasks: Int
    var completedGoals: Int
    var readingPages: Int
    var readingMinutes: Int
    var focusMinutes: Int
    var adhkarSessions: Int
    var sleepNights: Int
    var sleepMinutes: Int
    var recentLedgerEventCount: Int
}

/// يقرأ الإحصاءات التاريخية مباشرة من المخازن التخصصية (SSOT) لضمان عدم تأثر التحليلات بسقف الـ 1500 حدث في `ActivityLedgerPersistence`.
@MainActor
enum ActivityHistoryAggregator {
    static func summarize(
        from startDay: DayKey,
        to endDay: DayKey,
        habits: [Habit],
        tasks: [DailyTask],
        goals: [Goal],
        sleepLogs: [SleepLog],
        defaults: UserDefaults = .standard
    ) -> HistoricalActivitySummary {
        let validKeys = Set(DayKey.sequence(from: startDay, to: endDay).map(\.rawValue))

        let habitCompletions = habits.reduce(0) { total, habit in
            total + habit.logs.filter { log in
                guard let day = log.day else { return false }
                return day >= startDay && day <= endDay
            }.count
        }

        let completedTasks = tasks.filter { task in
            guard task.isDone else { return false }
            let dk = DayKey(date: task.completedAt ?? task.day, calendar: .gregorian())
            return dk >= startDay && dk <= endDay
        }.count

        let completedGoals = goals.filter { goal in
            guard goal.isCompleted else { return false }
            let dk = DayKey(date: goal.completedAt ?? goal.createdAt, calendar: .gregorian())
            return dk >= startDay && dk <= endDay
        }.count

        let existingBookIDs = Set(LibraryPersistence.loadBooks(defaults: defaults).map(\.id))
        let readingSessions = LibraryPersistence.loadSessions(defaults: defaults).filter {
            existingBookIDs.contains($0.bookID) && validKeys.contains($0.dayKey)
        }
        let readingPages = readingSessions.reduce(0) { $0 + $1.pagesRead }
        let readingMinutes = readingSessions.reduce(0) { $0 + $1.durationSeconds } / 60

        let focusMinutes = WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
            .filter { validKeys.contains($0.dayKey) }
            .reduce(0) { $0 + $1.durationMinutes }

        let adhkarSessions = AdhkarHistoryStore.loadAll(defaults: defaults)
            .filter { $0.isCompleted && validKeys.contains($0.dayKey) }
            .count

        let filteredSleep = sleepLogs.filter { validKeys.contains($0.dayKey) }
        let sleepNights = filteredSleep.count
        let sleepMinutes = filteredSleep.reduce(0) { $0 + $1.durationMinutes }

        let recentLedgerEventCount = ActivityLedgerPersistence.loadEvents(defaults: defaults).count

        return HistoricalActivitySummary(
            habitCompletions: habitCompletions,
            completedTasks: completedTasks,
            completedGoals: completedGoals,
            readingPages: readingPages,
            readingMinutes: readingMinutes,
            focusMinutes: focusMinutes,
            adhkarSessions: adhkarSessions,
            sleepNights: sleepNights,
            sleepMinutes: sleepMinutes,
            recentLedgerEventCount: recentLedgerEventCount
        )
    }
}
