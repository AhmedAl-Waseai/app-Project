import CryptoKit
import Foundation
import SwiftData

/// تصدير واستيراد كل بيانات التطبيق في ملف JSON واحد (v10).
///
/// الاستيراد **دمج** وليس استبدالاً: لا يحذف شيئاً موجوداً أبداً. ما كان
/// موجوداً بالمعرّف نفسه يُتجاهل (وتُضاف إليه أيام الإنجاز الناقصة فقط للعادات)،
/// وما كان جديداً يُضاف. يدعم ملفات v1 إلى v10 بسلاسة.
@MainActor
enum BackupService {

    nonisolated struct Summary: Equatable {
        var groupsAdded = 0
        var habitsAdded = 0
        var habitsMerged = 0
        var logsAdded = 0
        var tasksAdded = 0
        var goalsAdded = 0
        var linksAdded = 0
        var routinesAdded = 0
        var sleepLogsAdded = 0
        var sleepSchedulesAdded = 0
        var sleepLinksAdded = 0
        var financeAccountsAdded = 0
        var financeCategoriesAdded = 0
        var financeTransactionsAdded = 0
        var financeDayStatusesAdded = 0
        var financeRulesAdded = 0
        var financeBudgetsAdded = 0
        var financeObligationsAdded = 0
        var financeRecurringRulesAdded = 0
        var financeDebtsAdded = 0
        var financeDebtPaymentsAdded = 0
        var financeSavingsGoalsAdded = 0
        var libraryBooksAdded = 0
        var readingSessionsAdded = 0
        var habitSessionRecordsAdded = 0
        var adhkarSessionsAdded = 0
        var activityEventsAdded = 0
        var rewardTransactionsAdded = 0
        var learningCoursesAdded = 0
        var knowledgeEntriesAdded = 0
        var analyticsReviewsAdded = 0
        var focusSessionsAdded = 0
        var financeGoalLinksAdded = 0
        var collectionsAdded = 0
        var intentionsAdded = 0
        var reflectionsAdded = 0
        var eveningReviewsAdded = 0
        var weeklyDraftsAdded = 0

        var isEmpty: Bool {
            groupsAdded == 0 && habitsAdded == 0 && logsAdded == 0
                && tasksAdded == 0 && goalsAdded == 0 && linksAdded == 0 && routinesAdded == 0
                && sleepLogsAdded == 0 && sleepSchedulesAdded == 0 && sleepLinksAdded == 0
                && financeAccountsAdded == 0 && financeCategoriesAdded == 0
                && financeTransactionsAdded == 0 && financeDayStatusesAdded == 0
                && financeRulesAdded == 0 && financeBudgetsAdded == 0
                && financeObligationsAdded == 0
                && financeRecurringRulesAdded == 0 && financeDebtsAdded == 0
                && financeDebtPaymentsAdded == 0 && financeSavingsGoalsAdded == 0
                && libraryBooksAdded == 0 && readingSessionsAdded == 0
                && habitSessionRecordsAdded == 0 && adhkarSessionsAdded == 0
                && activityEventsAdded == 0 && rewardTransactionsAdded == 0
                && learningCoursesAdded == 0 && knowledgeEntriesAdded == 0
                && analyticsReviewsAdded == 0 && focusSessionsAdded == 0
                && financeGoalLinksAdded == 0 && collectionsAdded == 0
                && intentionsAdded == 0 && reflectionsAdded == 0
                && eveningReviewsAdded == 0 && weeklyDraftsAdded == 0
        }
    }

    nonisolated struct ValidationReport: Equatable, Sendable {
        let version: Int
        let schemaVersion: Int?
        let appVersion: String?
        let exportedAt: Date
        let hasIntegrityMetadata: Bool
        let isIntegrityVerified: Bool
        let totalRecordCount: Int
    }

    nonisolated enum BackupError: LocalizedError, Equatable {
        case unreadable
        case wrongFormat
        case invalidVersion(Int)
        case newerVersion(Int)
        case corruptedIntegrity

        var errorDescription: String? {
            switch self {
            case .unreadable:
                "الملف غير مقروء أو تالف."
            case .wrongFormat:
                "هذا ليس ملف نسخة احتياطية من Personal OS."
            case .invalidVersion(let version):
                "رقم إصدار النسخة الاحتياطية غير صالح (\(version))."
            case .newerVersion(let version):
                "النسخة من إصدار أحدث (\(version)). حدّث التطبيق أولاً."
            case .corruptedIntegrity:
                "فشل التحقق من سلامة النسخة الاحتياطية (البصمة أو عدد السجلات غير متطابق)."
            }
        }
    }

    // MARK: - التحقق والبصمة

    private static func buildRecordCounts(for file: BackupFile) -> [String: Int] {
        [
            "groups": file.groups.count,
            "habits": file.habits.count,
            "tasks": file.tasks.count,
            "goals": file.goals.count,
            "goalLinks": file.goalLinks.count,
            "routines": file.routines?.count ?? 0,
            "sleepLogs": file.sleepLogs?.count ?? 0,
            "financeTransactions": file.financeTransactions?.count ?? 0,
            "financeAccounts": file.financeAccounts?.count ?? 0,
            "financeCategories": file.financeCategories?.count ?? 0,
            "libraryBooks": file.libraryBooks?.count ?? 0,
            "learningCourses": file.learningCourses?.count ?? 0,
            "focusSessions": file.focusSessions?.count ?? 0,
            "collections": file.collections?.count ?? 0
        ]
    }

    private static func buildSectionsList(for file: BackupFile) -> [String] {
        var list: [String] = []
        if !file.groups.isEmpty { list.append("groups") }
        if !file.habits.isEmpty { list.append("habits") }
        if !file.tasks.isEmpty { list.append("tasks") }
        if !file.goals.isEmpty { list.append("goals") }
        if !file.goalLinks.isEmpty { list.append("goalLinks") }
        if !(file.routines ?? []).isEmpty { list.append("routines") }
        if !(file.sleepLogs ?? []).isEmpty { list.append("sleep") }
        if !(file.financeAccounts ?? []).isEmpty || !(file.financeTransactions ?? []).isEmpty { list.append("finance") }
        if !(file.libraryBooks ?? []).isEmpty { list.append("library") }
        if !(file.learningCourses ?? []).isEmpty || !(file.knowledgeEntries ?? []).isEmpty { list.append("learning") }
        if !(file.focusSessions ?? []).isEmpty { list.append("wellbeing") }
        if !(file.collections ?? []).isEmpty { list.append("collections") }
        if file.appSettings != nil { list.append("appSettings") }
        if file.planningPreferences != nil { list.append("planningPreferences") }
        if !(file.intentionsInbox ?? []).isEmpty { list.append("intentionsInbox") }
        if !(file.executionReflections ?? []).isEmpty { list.append("executionReflections") }
        if !(file.eveningReviews ?? []).isEmpty { list.append("eveningReviews") }
        if !(file.weeklyPlanDrafts ?? []).isEmpty { list.append("weeklyPlanDrafts") }
        return list
    }

    private static func computeChecksum(for file: BackupFile) throws -> String {
        var copy = file
        copy.integrity = nil
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let canonicalData = try encoder.encode(copy)
        let digest = SHA256.hash(data: canonicalData)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func validate(_ data: Data) throws -> ValidationReport {
        let (file, report) = try decodeAndValidate(data)
        _ = file
        return report
    }

    private static func decodeAndValidate(_ data: Data) throws -> (file: BackupFile, report: ValidationReport) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let file: BackupFile
        do {
            file = try decoder.decode(BackupFile.self, from: data)
        } catch {
            throw BackupError.unreadable
        }

        guard file.format == BackupFile.formatName else { throw BackupError.wrongFormat }
        guard file.version >= 1 else { throw BackupError.invalidVersion(file.version) }
        guard file.version <= BackupFile.currentVersion else {
            throw BackupError.newerVersion(file.version)
        }

        var integrityVerified = true
        if let integrity = file.integrity {
            let expectedCounts = buildRecordCounts(for: file)
            if integrity.recordCounts != expectedCounts {
                throw BackupError.corruptedIntegrity
            }
            let computed = try computeChecksum(for: file)
            if integrity.checksumSHA256 != computed {
                throw BackupError.corruptedIntegrity
            }
        } else {
            integrityVerified = false
        }

        let totalCount = buildRecordCounts(for: file).values.reduce(0, +)
        let report = ValidationReport(
            version: file.version,
            schemaVersion: file.schemaVersion,
            appVersion: file.appVersion,
            exportedAt: file.exportedAt,
            hasIntegrityMetadata: file.integrity != nil,
            isIntegrityVerified: integrityVerified,
            totalRecordCount: totalCount
        )
        return (file, report)
    }

    // MARK: - التصدير

    static func export(
        from context: ModelContext,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) throws -> Data {
        let groups = try context.fetch(FetchDescriptor<ItemGroup>(sortBy: [SortDescriptor(\.sortOrder)]))
        let habits = try context.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.createdAt)]))
        let tasks = try context.fetch(FetchDescriptor<DailyTask>(sortBy: [SortDescriptor(\.createdAt)]))
        let goals = try context.fetch(FetchDescriptor<Goal>(sortBy: [SortDescriptor(\.createdAt)]))
        let links = try context.fetch(FetchDescriptor<GoalTaskLink>(sortBy: [SortDescriptor(\.createdAt)]))
        let configs = try context.fetch(FetchDescriptor<HabitConfig>())
        let entries = try context.fetch(FetchDescriptor<HabitProgressEntry>())
        let metas = try context.fetch(FetchDescriptor<TaskMeta>())
        let sleepLogs = try context.fetch(FetchDescriptor<SleepLog>(sortBy: [SortDescriptor(\.wakeTime)]))
        let sleepSchedules = try context.fetch(FetchDescriptor<SleepSchedule>())
        let sleepHabitLinks = try context.fetch(FetchDescriptor<SleepHabitLink>())

        let financeAccounts = try context.fetch(FetchDescriptor<FinanceAccount>(sortBy: [SortDescriptor(\.sortOrder)]))
        let financeCategories = try context.fetch(FetchDescriptor<FinanceCategory>(sortBy: [SortDescriptor(\.sortOrder)]))
        let financeTransactions = try context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date)]))
        let financeDayStatuses = try context.fetch(FetchDescriptor<FinanceDayStatus>())
        let financeRules = try context.fetch(FetchDescriptor<FinanceCategorizationRule>())
        let financeBudgets = try context.fetch(FetchDescriptor<FinanceBudget>())
        let financeObligations = try context.fetch(FetchDescriptor<FinanceObligation>(sortBy: [SortDescriptor(\.dueDate)]))
        let financeRecurringRules = try context.fetch(FetchDescriptor<FinanceRecurringRule>(sortBy: [SortDescriptor(\.createdAt)]))
        let financeDebts = try context.fetch(FetchDescriptor<FinanceDebt>(sortBy: [SortDescriptor(\.createdAt)]))
        let financeDebtPayments = try context.fetch(FetchDescriptor<FinanceDebtPayment>(sortBy: [SortDescriptor(\.date)]))
        let financeSavingsGoals = try context.fetch(FetchDescriptor<FinanceSavingsGoal>(sortBy: [SortDescriptor(\.createdAt)]))

        let configByHabit = Dictionary(configs.map { ($0.habitID, $0) }, uniquingKeysWith: { first, _ in first })
        let entriesByHabit = Dictionary(grouping: entries, by: \.habitID)
        let priorityByTask = Dictionary(metas.map { ($0.taskID, $0.priorityRaw) }, uniquingKeysWith: { first, _ in first })
        let routineState = GoalRoutinePersistence.load(defaults: defaults)
        let rewardState = RewardPersistence.load(defaults: defaults)

        let priorityData = defaults.data(forKey: DailyPriorityStore.storageKey) ?? Data()
        let priorityPins = DailyPriorityStore.decode(priorityData)
        let iconData = defaults.data(forKey: TaskIconStore.storageKey) ?? Data()
        let taskIcons = TaskIconStore.decode(iconData)

        let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.0"

        var file = BackupFile(
            format: BackupFile.formatName,
            version: BackupFile.currentVersion,
            exportedAt: now,
            schemaVersion: 10,
            appVersion: appVersion,
            sections: nil,
            integrity: nil,
            groups: groups.map {
                BackupGroup(
                    id: $0.id, name: $0.name, icon: $0.icon, colorName: $0.colorName,
                    sortOrder: $0.sortOrder, createdAt: $0.createdAt
                )
            },
            habits: habits.map { habit in
                let cfg = configByHabit[habit.id]
                let extMeta = HabitManagementPersistence.meta(for: habit.id, defaults: defaults)
                let extraReminders = HabitReminderPersistence.extraReminders(for: habit.id, defaults: defaults)
                return BackupHabit(
                    id: habit.id,
                    name: habit.name,
                    icon: habit.icon,
                    colorName: habit.colorName,
                    createdAt: habit.createdAt,
                    createdDayKey: habit.createdDay.rawValue,
                    targetWeekdays: habit.targetWeekdays,
                    reminderMinutes: habit.reminderMinutes,
                    identity: habit.identity,
                    cue: habit.cue,
                    minimumVersion: habit.minimumVersion,
                    groupID: habit.groupID,
                    schedulePeriods: habit.schedulePeriods.compactMap { period in
                        guard let start = period.startDay else { return nil }
                        return BackupPeriod(startDayKey: start.rawValue, weekdays: period.weekdays)
                    },
                    logDays: Set(habit.logs.compactMap { $0.day?.rawValue }).sorted(),
                    countTarget: cfg.flatMap { $0.isCounted ? $0.targetCount : nil },
                    countUnit: cfg.flatMap { $0.isCounted ? $0.unit : nil },
                    progress: (entriesByHabit[habit.id] ?? [])
                        .sorted { $0.dayKey < $1.dayKey }
                        .map { BackupProgress(dayKey: $0.dayKey, count: $0.count, note: $0.note) },
                    kindRaw: cfg?.kindRaw,
                    isArchived: extMeta.isArchived ? true : nil,
                    weeklyTarget: extMeta.weeklyTarget,
                    plannedRestWeekdays: extMeta.plannedRestWeekdays.isEmpty ? nil : extMeta.plannedRestWeekdays,
                    extraReminders: extraReminders.isEmpty ? nil : extraReminders,
                    isPriorityToday: priorityPins.habitIDs.contains(habit.id) ? true : nil
                )
            },
            tasks: tasks.map { task in
                let planMeta = TaskPlanMetaStore.load(for: task.id, defaults: defaults)
                return BackupTask(
                    id: task.id, title: task.title, day: task.day, isDone: task.isDone,
                    completedAt: task.completedAt, groupID: task.groupID, createdAt: task.createdAt,
                    priority: priorityByTask[task.id],
                    reminderMinutes: planMeta.reminderMinutes,
                    estimatedMinutes: planMeta.estimatedMinutes,
                    isPriorityToday: priorityPins.taskIDs.contains(task.id) ? true : nil,
                    iconSymbol: taskIcons[task.id]
                )
            },
            goals: goals.map {
                BackupGoal(
                    id: $0.id, title: $0.title, details: $0.details, targetDate: $0.targetDate,
                    createdAt: $0.createdAt, statusRaw: $0.statusRaw, completedAt: $0.completedAt
                )
            },
            goalLinks: links.map {
                BackupGoalLink(id: $0.id, goalID: $0.goalID, taskID: $0.taskID, createdAt: $0.createdAt)
            },
            routines: routineState.routines.isEmpty ? nil : routineState.routines,
            routineLogs: routineState.routineLogs.isEmpty ? nil : routineState.routineLogs,
            goalExtended: routineState.goalExtras.isEmpty ? nil : routineState.goalExtras,
            rewardState: rewardState.peakXP > 0 ? rewardState : nil,
            sleepLogs: sleepLogs.isEmpty ? nil : sleepLogs.map {
                BackupSleepLog(
                    id: $0.id,
                    dayKey: $0.dayKey,
                    bedtime: $0.bedtime,
                    wakeTime: $0.wakeTime,
                    durationMinutes: $0.durationMinutes,
                    qualityRating: $0.qualityRating,
                    notes: $0.notes,
                    sourceRaw: $0.sourceRaw,
                    externalSourceName: $0.externalSourceName,
                    healthKitUUID: $0.healthKitUUID,
                    interruptions: $0.interruptions.isEmpty ? nil : $0.interruptions,
                    stagesSummary: $0.stagesSummary,
                    createdAt: $0.createdAt,
                    updatedAt: $0.updatedAt
                )
            },
            sleepSchedules: sleepSchedules.isEmpty ? nil : sleepSchedules.map {
                BackupSleepSchedule(
                    id: $0.id,
                    weekday: $0.weekday,
                    targetBedtimeMinutes: $0.targetBedtimeMinutes,
                    targetWakeTimeMinutes: $0.targetWakeTimeMinutes,
                    targetDurationMinutes: $0.targetDurationMinutes,
                    bedtimeReminderEnabled: $0.bedtimeReminderEnabled,
                    bedtimeReminderLeadMinutes: $0.bedtimeReminderLeadMinutes,
                    isEnabled: $0.isEnabled,
                    updatedAt: $0.updatedAt
                )
            },
            sleepHabitLinks: sleepHabitLinks.isEmpty ? nil : sleepHabitLinks.map {
                BackupSleepHabitLink(id: $0.id, habitID: $0.habitID, roleRaw: $0.roleRaw, createdAt: $0.createdAt)
            },
            financeAccounts: financeAccounts.isEmpty ? nil : financeAccounts.map {
                BackupFinanceAccount(
                    id: $0.id, name: $0.name, kindRaw: $0.kindRaw,
                    initialBalance: $0.initialBalance, isArchived: $0.isArchived,
                    sortOrder: $0.sortOrder, createdAt: $0.createdAt
                )
            },
            financeCategories: financeCategories.isEmpty ? nil : financeCategories.map {
                BackupFinanceCategory(
                    id: $0.id, key: $0.key, nameAr: $0.nameAr, nameEn: $0.nameEn,
                    kindRaw: $0.kindRaw, icon: $0.icon, colorName: $0.colorName,
                    parentCategoryID: $0.parentCategoryID, keywordsRaw: $0.keywordsRaw,
                    isSystem: $0.isSystem, isUncategorized: $0.isUncategorized,
                    sortOrder: $0.sortOrder, createdAt: $0.createdAt
                )
            },
            financeTransactions: financeTransactions.isEmpty ? nil : financeTransactions.map {
                BackupFinanceTransaction(
                    id: $0.id, typeRaw: $0.typeRaw, statusRaw: $0.statusRaw,
                    amount: $0.amount, date: $0.date, dayKey: $0.dayKey,
                    title: $0.title, notes: $0.notes, categoryID: $0.categoryID,
                    subcategoryName: $0.subcategoryName, accountID: $0.accountID,
                    targetAccountID: $0.targetAccountID, workType: $0.workType,
                    jobsCount: $0.jobsCount, hoursWorked: $0.hoursWorked,
                    wasAutoCategorized: $0.wasAutoCategorized,
                    recurringRuleID: $0.recurringRuleID,
                    generatedKey: $0.generatedKey.isEmpty ? nil : $0.generatedKey,
                    createdAt: $0.createdAt, updatedAt: $0.updatedAt
                )
            },
            financeDayStatuses: financeDayStatuses.isEmpty ? nil : financeDayStatuses.map {
                BackupFinanceDayStatus(
                    id: $0.id, dayKey: $0.dayKey, statusRaw: $0.statusRaw,
                    notes: $0.notes, updatedAt: $0.updatedAt
                )
            },
            financeCategorizationRules: financeRules.isEmpty ? nil : financeRules.map {
                BackupFinanceCategorizationRule(
                    id: $0.id, normalizedKeyword: $0.normalizedKeyword,
                    categoryID: $0.categoryID, transactionTypeRaw: $0.transactionTypeRaw,
                    hitCount: $0.hitCount, updatedAt: $0.updatedAt
                )
            },
            financeBudgets: financeBudgets.isEmpty ? nil : financeBudgets.map {
                BackupFinanceBudget(
                    id: $0.id, categoryID: $0.categoryID, monthlyLimit: $0.monthlyLimit,
                    isEnabled: $0.isEnabled, updatedAt: $0.updatedAt
                )
            },
            financeObligations: financeObligations.isEmpty ? nil : financeObligations.map {
                BackupFinanceObligation(
                    id: $0.id, title: $0.title, amount: $0.amount, dueDate: $0.dueDate,
                    categoryID: $0.categoryID, isPaid: $0.isPaid, createdAt: $0.createdAt,
                    paidTransactionID: $0.paidTransactionID, accountID: $0.accountID,
                    recurrenceRaw: $0.recurrenceRaw, recurrenceAnchorDay: $0.recurrenceAnchorDay,
                    generatedFromID: $0.generatedFromID
                )
            },
            financeRecurringRules: financeRecurringRules.isEmpty ? nil : financeRecurringRules.map {
                BackupFinanceRecurringRule(
                    id: $0.id, title: $0.title, amount: $0.amount, typeRaw: $0.typeRaw,
                    categoryID: $0.categoryID, accountID: $0.accountID,
                    targetAccountID: $0.targetAccountID, frequencyRaw: $0.frequencyRaw,
                    anchorDay: $0.anchorDay, startDate: $0.startDate, endDate: $0.endDate,
                    lastGeneratedDayKey: $0.lastGeneratedDayKey,
                    requiresConfirmation: $0.requiresConfirmation, isEnabled: $0.isEnabled,
                    createdAt: $0.createdAt
                )
            },
            financeDebts: financeDebts.isEmpty ? nil : financeDebts.map {
                BackupFinanceDebt(
                    id: $0.id, personName: $0.personName, directionRaw: $0.directionRaw,
                    principal: $0.principal, dueDate: $0.dueDate, notes: $0.notes,
                    isSettled: $0.isSettled, createdAt: $0.createdAt
                )
            },
            financeDebtPayments: financeDebtPayments.isEmpty ? nil : financeDebtPayments.map {
                BackupFinanceDebtPayment(
                    id: $0.id, debtID: $0.debtID, amount: $0.amount, date: $0.date,
                    accountID: $0.accountID, transactionID: $0.transactionID, notes: $0.notes
                )
            },
            financeSavingsGoals: financeSavingsGoals.isEmpty ? nil : financeSavingsGoals.map {
                BackupFinanceSavingsGoal(
                    id: $0.id, title: $0.title, targetAmount: $0.targetAmount,
                    targetDate: $0.targetDate, linkedAccountID: $0.linkedAccountID,
                    manualSaved: $0.manualSaved, createdAt: $0.createdAt,
                    isCompleted: $0.isCompleted
                )
            },
            smartHabitProfiles: {
                let profiles = HabitSmartPersistence.loadAllProfiles(defaults: defaults)
                return profiles.isEmpty ? nil : profiles
            }(),
            habitSessionLogs: {
                let logs = HabitSmartPersistence.loadAllSessions(defaults: defaults)
                return logs.isEmpty ? nil : logs
            }(),
            habitSessionRecords: {
                let records = HabitSmartPersistence.loadAllIndividualSessions(defaults: defaults)
                return records.isEmpty ? nil : records
            }(),
            libraryBooks: {
                let books = LibraryPersistence.loadBooks(defaults: defaults)
                return books.isEmpty ? nil : books
            }(),
            readingSessions: {
                let sessions = LibraryPersistence.loadSessions(defaults: defaults)
                return sessions.isEmpty ? nil : sessions
            }(),
            adhkarSessions: {
                let adhkar = AdhkarHistoryStore.loadAll(defaults: defaults)
                return adhkar.isEmpty ? nil : adhkar
            }(),
            recoveryProfiles: {
                let privacy = BadHabitRecoveryPersistence.privacySettings(defaults: defaults)
                guard privacy.includeInBackup else { return nil }
                let profiles = BadHabitRecoveryPersistence.loadAllProfiles(defaults: defaults)
                return profiles.isEmpty ? nil : profiles
            }(),
            recoveryEvents: {
                let privacy = BadHabitRecoveryPersistence.privacySettings(defaults: defaults)
                guard privacy.includeInBackup else { return nil }
                let events = BadHabitRecoveryPersistence.loadAllEvents(defaults: defaults)
                return events.isEmpty ? nil : events
            }(),
            activityEvents: {
                let privacy = BadHabitRecoveryPersistence.privacySettings(defaults: defaults)
                let events = ActivityLedgerPersistence.loadEvents(defaults: defaults)
                    .filter { privacy.includeInBackup || $0.domain != .recovery }
                return events.isEmpty ? nil : events
            }(),
            rewardTransactions: {
                let txs = ActivityLedgerPersistence.loadTransactions(defaults: defaults)
                return txs.isEmpty ? nil : txs
            }(),
            appSettings: exportAppSettings(defaults: defaults),
            learningCourses: {
                let courses = LearningKnowledgeStore.loadCourses(defaults: defaults)
                return courses.isEmpty ? nil : courses
            }(),
            knowledgeEntries: {
                let entries = LearningKnowledgeStore.loadKnowledge(defaults: defaults)
                return entries.isEmpty ? nil : entries
            }(),
            analyticsReviews: {
                let reviews = AnalyticsCenterEngine.loadReviews(defaults: defaults)
                return reviews.isEmpty ? nil : reviews
            }(),
            focusSessions: {
                let sessions = WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
                return sessions.isEmpty ? nil : sessions
            }(),
            financeSavingsGoalLinks: {
                let links = FinanceExpansionEngine.loadGoalLinks(defaults: defaults)
                return links.isEmpty ? nil : links
            }(),
            financeCurrencyRates: {
                guard defaults.data(forKey: FinanceExpansionEngine.currencyRatesKey) != nil else { return nil }
                let rates = FinanceExpansionEngine.loadRates(defaults: defaults)
                return rates.isEmpty ? nil : rates
            }(),
            collections: {
                let items = CollectionsStore.loadAll(defaults: defaults)
                return items.isEmpty ? nil : items
            }(),
            taskIntelligence: {
                let intel = TaskIntelligencePersistence.loadAll(defaults: defaults)
                return intel.isEmpty ? nil : intel
            }(),
            goalSignalWeights: {
                let weights = GoalIntelligenceStore.loadAll(defaults: defaults)
                return weights.isEmpty ? nil : weights
            }(),
            planningPreferences: {
                guard defaults.data(forKey: PlanningPreferencesStore.storageKey) != nil else { return nil }
                return PlanningPreferencesStore.load(defaults: defaults)
            }(),
            intentionsInbox: {
                let items = IntentionsInboxStore.loadAll(defaults: defaults)
                return items.isEmpty ? nil : items
            }(),
            executionReflections: {
                let items = ExecutionReflectionStore.loadAll(defaults: defaults)
                return items.isEmpty ? nil : items
            }(),
            eveningReviews: {
                let items = EveningReviewStore.loadAll(defaults: defaults)
                return items.isEmpty ? nil : items
            }(),
            weeklyPlanDrafts: {
                let items = WeeklyPlanDraftStore.loadAll(defaults: defaults)
                return items.isEmpty ? nil : items
            }()
        )

        file.sections = buildSectionsList(for: file)
        let checksum = try computeChecksum(for: file)
        file.integrity = BackupIntegrityMetadata(
            checksumSHA256: checksum,
            recordCounts: buildRecordCounts(for: file)
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(file)
    }

    // MARK: - الاستيراد

    @discardableResult
    static func restore(
        _ data: Data,
        into context: ModelContext,
        defaults: UserDefaults = .standard
    ) throws -> Summary {
        let (file, _) = try decodeAndValidate(data)

        var summary = Summary()

        // لقطة احتياطية لمفاتيح UserDefaults قبل التعديل لضمان التراجع الآمن عند الفشل
        let trackedDefaultsKeys: [String] = [
            DailyPriorityStore.storageKey,
            TaskIconStore.storageKey,
            TaskIntelligencePersistence.storageKey,
            GoalIntelligenceStore.storageKey,
            PlanningPreferencesStore.storageKey,
            WellbeingIntelligenceEngine.focusSessionsKey,
            FinanceExpansionEngine.goalLinksKey,
            FinanceExpansionEngine.currencyRatesKey,
            ActivityLedgerPersistence.eventsKey,
            ActivityLedgerPersistence.transactionsKey,
            AnalyticsCenterEngine.reviewsStorageKey,
            IntentionsInboxStore.storageKey,
            ExecutionReflectionStore.storageKey,
            EveningReviewStore.storageKey,
            WeeklyPlanDraftStore.storageKey
        ]
        var defaultsSnapshot: [String: Any?] = [:]
        for key in trackedDefaultsKeys {
            defaultsSnapshot[key] = defaults.object(forKey: key)
        }

        var priorityData = defaults.data(forKey: DailyPriorityStore.storageKey) ?? Data()
        var iconData = defaults.data(forKey: TaskIconStore.storageKey) ?? Data()

        do {
            // المجموعات: نطابق بالمعرّف أو بالاسم حتى لا تتكرر المجموعات الافتراضية.
            let existingGroups = try context.fetch(FetchDescriptor<ItemGroup>())
            var groupIDMap: [UUID: UUID] = [:]
            for item in file.groups {
                if let same = existingGroups.first(where: { $0.id == item.id }) {
                    groupIDMap[item.id] = same.id
                } else if let named = existingGroups.first(where: { $0.name == item.name }) {
                    groupIDMap[item.id] = named.id
                } else {
                    let group = ItemGroup(
                        name: item.name, icon: item.icon,
                        colorName: item.colorName, sortOrder: item.sortOrder
                    )
                    group.id = item.id
                    group.createdAt = item.createdAt
                    context.insert(group)
                    groupIDMap[item.id] = item.id
                    summary.groupsAdded += 1
                }
            }

            // العادات
            let existingHabits = try context.fetch(FetchDescriptor<Habit>())
            let habitsByID = Dictionary(
                existingHabits.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )

            for item in file.habits {
                if let habit = habitsByID[item.id] {
                    let have = Set(habit.logs.compactMap { $0.day?.rawValue })
                    var added = 0
                    for key in Set(item.logDays) where !have.contains(key) {
                        guard let day = DayKey(rawValue: key) else { continue }
                        let log = HabitLog(dayKey: day)
                        context.insert(log)
                        log.habit = habit
                        added += 1
                    }
                    if added > 0 {
                        summary.habitsMerged += 1
                        summary.logsAdded += added
                    }
                    for entry in item.progress ?? [] {
                        guard let day = DayKey(rawValue: entry.dayKey),
                              HabitProgressService.entry(for: habit.id, on: day, in: context) == nil
                        else { continue }
                        context.insert(
                            HabitProgressEntry(habitID: habit.id, dayKey: entry.dayKey, count: entry.count, note: entry.note)
                        )
                    }
                    if item.isPriorityToday == true {
                        DailyPriorityStore.setHabit(habit.id, pinned: true, in: &priorityData)
                    }
                    continue
                }

                let habit = Habit(
                    name: item.name,
                    icon: item.icon,
                    colorName: item.colorName,
                    targetWeekdays: item.targetWeekdays,
                    groupID: item.groupID.flatMap { groupIDMap[$0] },
                    createdAt: item.createdAt,
                    reminderMinutes: item.reminderMinutes,
                    identity: item.identity,
                    cue: item.cue,
                    minimumVersion: item.minimumVersion
                )
                habit.id = item.id
                if DayKey(rawValue: item.createdDayKey) != nil {
                    habit.createdDayKey = item.createdDayKey
                }
                context.insert(habit)

                var periodsAdded = 0
                for period in item.schedulePeriods {
                    guard let start = DayKey(rawValue: period.startDayKey) else { continue }
                    let model = HabitSchedulePeriod(startDayKey: start, weekdays: period.weekdays)
                    context.insert(model)
                    model.habit = habit
                    periodsAdded += 1
                }
                if periodsAdded == 0 {
                    habit.seedInitialSchedulePeriod(in: context)
                }

                for key in Set(item.logDays) {
                    guard let day = DayKey(rawValue: key) else { continue }
                    let log = HabitLog(dayKey: day)
                    context.insert(log)
                    log.habit = habit
                    summary.logsAdded += 1
                }
                summary.habitsAdded += 1

                if let kindRaw = item.kindRaw, kindRaw != HabitConfig.kindDone {
                    context.insert(
                        HabitConfig(
                            habitID: habit.id,
                            kindRaw: kindRaw,
                            targetCount: item.countTarget ?? 1,
                            unit: item.countUnit ?? ""
                        )
                    )
                } else if let target = item.countTarget {
                    context.insert(
                        HabitConfig(
                            habitID: habit.id,
                            kindRaw: HabitConfig.kindCounted,
                            targetCount: target,
                            unit: item.countUnit ?? ""
                        )
                    )
                }
                if item.isArchived == true {
                    HabitManagementPersistence.setArchived(true, for: habit.id, defaults: defaults)
                }
                if let weekly = item.weeklyTarget {
                    HabitManagementPersistence.setWeeklyTarget(weekly, for: habit.id, defaults: defaults)
                }
                if let restDays = item.plannedRestWeekdays {
                    HabitManagementPersistence.setPlannedRestWeekdays(restDays, for: habit.id, defaults: defaults)
                }
                if let extra = item.extraReminders {
                    HabitReminderPersistence.setExtraReminders(extra, for: habit.id, defaults: defaults)
                }
                if item.isPriorityToday == true {
                    DailyPriorityStore.setHabit(habit.id, pinned: true, in: &priorityData)
                }
                for entry in item.progress ?? [] where DayKey(rawValue: entry.dayKey) != nil {
                    context.insert(
                        HabitProgressEntry(habitID: habit.id, dayKey: entry.dayKey, count: entry.count, note: entry.note)
                    )
                }
            }

            // المهام
            let existingTasks = try context.fetch(FetchDescriptor<DailyTask>())
            var knownTaskIDs = Set(existingTasks.map(\.id))
            for item in file.tasks {
                if item.isPriorityToday == true {
                    DailyPriorityStore.setTask(item.id, pinned: true, in: &priorityData)
                }
                if let symbol = item.iconSymbol, TaskIconStore.icon(for: item.id, in: iconData) == nil {
                    TaskIconStore.setIcon(symbol, for: item.id, in: &iconData)
                }
                if item.reminderMinutes != nil || item.estimatedMinutes != nil {
                    let existingMeta = TaskPlanMetaStore.load(for: item.id, defaults: defaults)
                    if existingMeta.reminderMinutes == nil && existingMeta.estimatedMinutes == nil {
                        TaskPlanMetaStore.save(
                            TaskPlanMetaStore.Meta(
                                reminderMinutes: item.reminderMinutes,
                                estimatedMinutes: item.estimatedMinutes
                            ),
                            for: item.id,
                            defaults: defaults
                        )
                    }
                }
                guard !knownTaskIDs.contains(item.id) else { continue }

                let task = DailyTask(
                    title: item.title,
                    day: item.day,
                    groupID: item.groupID.flatMap { groupIDMap[$0] }
                )
                task.id = item.id
                task.isDone = item.isDone
                task.completedAt = item.completedAt
                task.createdAt = item.createdAt
                context.insert(task)
                if let raw = item.priority, let level = TaskPriority(rawValue: raw), level != .none {
                    TaskPriorityService.set(level, for: task.id, in: context)
                }
                knownTaskIDs.insert(item.id)
                summary.tasksAdded += 1
            }

            // الأهداف
            let existingGoals = try context.fetch(FetchDescriptor<Goal>())
            var knownGoalIDs = Set(existingGoals.map(\.id))
            for item in file.goals where !knownGoalIDs.contains(item.id) {
                let goal = Goal(
                    title: item.title,
                    details: item.details,
                    targetDate: item.targetDate,
                    createdAt: item.createdAt
                )
                goal.id = item.id
                goal.statusRaw = item.statusRaw
                goal.completedAt = item.completedAt
                context.insert(goal)
                knownGoalIDs.insert(item.id)
                summary.goalsAdded += 1
            }

            // روابط المهام بالأهداف: لا نضيف رابطاً لهدف أو مهمة غير موجودة.
            let existingLinks = try context.fetch(FetchDescriptor<GoalTaskLink>())
            var knownLinkIDs = Set(existingLinks.map(\.id))
            var knownPairs = Set(existingLinks.map { "\($0.goalID.uuidString)|\($0.taskID.uuidString)" })
            for item in file.goalLinks {
                let pair = "\(item.goalID.uuidString)|\(item.taskID.uuidString)"
                guard !knownLinkIDs.contains(item.id),
                      !knownPairs.contains(pair),
                      knownGoalIDs.contains(item.goalID),
                      knownTaskIDs.contains(item.taskID) else { continue }

                let link = GoalTaskLink(goalID: item.goalID, taskID: item.taskID, createdAt: item.createdAt)
                link.id = item.id
                context.insert(link)
                knownLinkIDs.insert(item.id)
                knownPairs.insert(pair)
                summary.linksAdded += 1
            }

            // الإصدار 3: دمج الروتين ومعالم الأهداف وسجل المكافآت دون حذف الموجود (مع تمرير defaults).
            if file.routines != nil || file.routineLogs != nil || file.goalExtended != nil {
                var state = GoalRoutinePersistence.load(defaults: defaults)
                let existingRoutineIDs = Set(state.routines.map(\.id))
                for routine in file.routines ?? [] where !existingRoutineIDs.contains(routine.id) {
                    state.routines.append(routine)
                    summary.routinesAdded += 1
                }
                for (key, log) in file.routineLogs ?? [:] where state.routineLogs[key] == nil {
                    state.routineLogs[key] = log
                }
                for (goalKey, ext) in file.goalExtended ?? [:] where state.goalExtras[goalKey] == nil {
                    state.goalExtras[goalKey] = ext
                }
                GoalRoutinePersistence.save(state, defaults: defaults)
            }

            if let incomingReward = file.rewardState {
                var currentReward = RewardPersistence.load(defaults: defaults)
                currentReward.peakXP = max(currentReward.peakXP, incomingReward.peakXP)
                currentReward.records.bestStreak = max(currentReward.records.bestStreak, incomingReward.records.bestStreak)
                currentReward.records.bestDayCompletions = max(currentReward.records.bestDayCompletions, incomingReward.records.bestDayCompletions)
                currentReward.records.totalActiveDays = max(currentReward.records.totalActiveDays, incomingReward.records.totalActiveDays)
                currentReward.records.bestWeekCompletions = max(currentReward.records.bestWeekCompletions, incomingReward.records.bestWeekCompletions)
                for (badgeID, date) in incomingReward.unlockedDates where currentReward.unlockedDates[badgeID] == nil {
                    currentReward.unlockedDates[badgeID] = date
                }
                RewardPersistence.save(currentReward, defaults: defaults)
            }

            // الإصدار 4: دمج سجلات وجداول وروابط النوم دون حذف الموجود أو تكرار السجلات.
            let existingSleepLogs = try context.fetch(FetchDescriptor<SleepLog>())
            var knownSleepIDs = Set(existingSleepLogs.map(\.id))
            var knownHKIDs = Set(existingSleepLogs.compactMap(\.healthKitUUID))
            var knownSleepDays = Set(existingSleepLogs.map(\.dayKey))
            for item in file.sleepLogs ?? [] {
                if knownSleepIDs.contains(item.id) { continue }
                if let hk = item.healthKitUUID, knownHKIDs.contains(hk) { continue }
                if !item.dayKey.isEmpty, knownSleepDays.contains(item.dayKey) { continue }
                let log = SleepLog(
                    id: item.id,
                    dayKey: item.dayKey,
                    bedtime: item.bedtime,
                    wakeTime: item.wakeTime,
                    durationMinutes: item.durationMinutes,
                    qualityRating: item.qualityRating,
                    notes: item.notes,
                    source: SleepSource(rawValue: item.sourceRaw) ?? .manual,
                    externalSourceName: item.externalSourceName,
                    healthKitUUID: item.healthKitUUID,
                    interruptions: item.interruptions ?? [],
                    stagesSummary: item.stagesSummary,
                    createdAt: item.createdAt,
                    updatedAt: item.updatedAt
                )
                context.insert(log)
                knownSleepIDs.insert(item.id)
                if !item.dayKey.isEmpty { knownSleepDays.insert(item.dayKey) }
                if let hk = item.healthKitUUID { knownHKIDs.insert(hk) }
                summary.sleepLogsAdded += 1
            }

            let existingSleepSchedules = try context.fetch(FetchDescriptor<SleepSchedule>())
            let knownScheduleWeekdays = Set(existingSleepSchedules.map { $0.weekday })
            for item in file.sleepSchedules ?? [] where !knownScheduleWeekdays.contains(item.weekday) {
                let sched = SleepSchedule(
                    id: item.id,
                    weekday: item.weekday,
                    targetBedtimeMinutes: item.targetBedtimeMinutes,
                    targetWakeTimeMinutes: item.targetWakeTimeMinutes,
                    targetDurationMinutes: item.targetDurationMinutes,
                    bedtimeReminderEnabled: item.bedtimeReminderEnabled,
                    bedtimeReminderLeadMinutes: item.bedtimeReminderLeadMinutes,
                    isEnabled: item.isEnabled,
                    updatedAt: item.updatedAt
                )
                context.insert(sched)
                summary.sleepSchedulesAdded += 1
            }

            let existingSleepLinks = try context.fetch(FetchDescriptor<SleepHabitLink>())
            let knownSleepHabitIDs = Set(existingSleepLinks.map(\.habitID))
            for item in file.sleepHabitLinks ?? [] where !knownSleepHabitIDs.contains(item.habitID) {
                let link = SleepHabitLink(
                    id: item.id,
                    habitID: item.habitID,
                    role: SleepHabitRole(rawValue: item.roleRaw) ?? .sleepRelated,
                    createdAt: item.createdAt
                )
                context.insert(link)
                summary.sleepLinksAdded += 1
            }

            // الإصدار 5: دمج النماذج المالية السبعة دون حذف الموجود.
            let existingAccounts = try context.fetch(FetchDescriptor<FinanceAccount>())
            var accountIDMap: [UUID: UUID] = [:]
            var knownAccountIDs = Set(existingAccounts.map(\.id))
            for acc in existingAccounts { accountIDMap[acc.id] = acc.id }
            for item in file.financeAccounts ?? [] {
                if knownAccountIDs.contains(item.id) { continue }
                if let sameNamed = existingAccounts.first(where: { $0.name == item.name && $0.kindRaw == item.kindRaw }) {
                    accountIDMap[item.id] = sameNamed.id
                    continue
                }
                let account = FinanceAccount(
                    id: item.id,
                    name: item.name,
                    kind: FinanceAccountKind(rawValue: item.kindRaw) ?? .cash,
                    initialBalance: item.initialBalance,
                    isArchived: item.isArchived,
                    sortOrder: item.sortOrder,
                    createdAt: item.createdAt
                )
                context.insert(account)
                knownAccountIDs.insert(item.id)
                accountIDMap[item.id] = item.id
                summary.financeAccountsAdded += 1
            }

            let existingCategories = try context.fetch(FetchDescriptor<FinanceCategory>())
            var categoryIDMap: [UUID: UUID] = [:]
            var knownCategoryIDs = Set(existingCategories.map(\.id))
            for cat in existingCategories { categoryIDMap[cat.id] = cat.id }
            for item in file.financeCategories ?? [] {
                if knownCategoryIDs.contains(item.id) { continue }
                if !item.key.isEmpty, let sameKey = existingCategories.first(where: { $0.key == item.key }) {
                    categoryIDMap[item.id] = sameKey.id
                    continue
                }
                let category = FinanceCategory(
                    id: item.id,
                    key: item.key,
                    nameAr: item.nameAr,
                    nameEn: item.nameEn,
                    kind: FinanceTransactionType(rawValue: item.kindRaw) ?? .expense,
                    icon: item.icon,
                    colorName: item.colorName,
                    parentCategoryID: item.parentCategoryID.flatMap { categoryIDMap[$0] ?? $0 },
                    keywords: item.keywordsRaw.split(separator: "|").map(String.init),
                    isSystem: item.isSystem,
                    isUncategorized: item.isUncategorized,
                    sortOrder: item.sortOrder,
                    createdAt: item.createdAt
                )
                context.insert(category)
                knownCategoryIDs.insert(item.id)
                categoryIDMap[item.id] = item.id
                summary.financeCategoriesAdded += 1
            }

            let existingTransactions = try context.fetch(FetchDescriptor<FinanceTransaction>())
            var knownTxIDs = Set(existingTransactions.map(\.id))
            for item in file.financeTransactions ?? [] where !knownTxIDs.contains(item.id) {
                let tx = FinanceTransaction(
                    id: item.id,
                    type: FinanceTransactionType(rawValue: item.typeRaw) ?? .expense,
                    status: FinanceConfirmationStatus(rawValue: item.statusRaw) ?? .confirmed,
                    amount: item.amount,
                    date: item.date,
                    dayKey: item.dayKey,
                    title: item.title,
                    notes: item.notes,
                    categoryID: item.categoryID.flatMap { categoryIDMap[$0] ?? $0 },
                    subcategoryName: item.subcategoryName,
                    accountID: item.accountID.flatMap { accountIDMap[$0] ?? $0 },
                    targetAccountID: item.targetAccountID.flatMap { accountIDMap[$0] ?? $0 },
                    workType: item.workType,
                    jobsCount: item.jobsCount,
                    hoursWorked: item.hoursWorked,
                    wasAutoCategorized: item.wasAutoCategorized,
                    recurringRuleID: item.recurringRuleID,
                    generatedKey: item.generatedKey ?? "",
                    createdAt: item.createdAt,
                    updatedAt: item.updatedAt
                )
                context.insert(tx)
                knownTxIDs.insert(item.id)
                summary.financeTransactionsAdded += 1
            }

            let existingDayStatuses = try context.fetch(FetchDescriptor<FinanceDayStatus>())
            var knownDayStatusIDs = Set(existingDayStatuses.map(\.id))
            var knownDayStatusKeys = Set(existingDayStatuses.map(\.dayKey))
            for item in file.financeDayStatuses ?? [] {
                if knownDayStatusIDs.contains(item.id) || knownDayStatusKeys.contains(item.dayKey) { continue }
                let status = FinanceDayStatus(
                    id: item.id,
                    dayKey: item.dayKey,
                    status: VariableDayStatusKind(rawValue: item.statusRaw) ?? .noWork,
                    notes: item.notes,
                    updatedAt: item.updatedAt
                )
                context.insert(status)
                knownDayStatusIDs.insert(item.id)
                knownDayStatusKeys.insert(item.dayKey)
                summary.financeDayStatusesAdded += 1
            }

            let existingRules = try context.fetch(FetchDescriptor<FinanceCategorizationRule>())
            var knownRuleIDs = Set(existingRules.map(\.id))
            var knownRulePairs = Set(existingRules.map { "\($0.normalizedKeyword)|\($0.transactionTypeRaw)" })
            for item in file.financeCategorizationRules ?? [] {
                let pair = "\(item.normalizedKeyword)|\(item.transactionTypeRaw)"
                if knownRuleIDs.contains(item.id) || knownRulePairs.contains(pair) { continue }
                let mappedCategoryID = categoryIDMap[item.categoryID] ?? item.categoryID
                let rule = FinanceCategorizationRule(
                    id: item.id,
                    normalizedKeyword: item.normalizedKeyword,
                    categoryID: mappedCategoryID,
                    transactionType: FinanceTransactionType(rawValue: item.transactionTypeRaw) ?? .expense,
                    hitCount: item.hitCount,
                    updatedAt: item.updatedAt
                )
                context.insert(rule)
                knownRuleIDs.insert(item.id)
                knownRulePairs.insert(pair)
                summary.financeRulesAdded += 1
            }

            let existingBudgets = try context.fetch(FetchDescriptor<FinanceBudget>())
            var knownBudgetIDs = Set(existingBudgets.map(\.id))
            var knownBudgetCategories = Set(existingBudgets.map(\.categoryID))
            for item in file.financeBudgets ?? [] {
                let mappedCategoryID = categoryIDMap[item.categoryID] ?? item.categoryID
                if knownBudgetIDs.contains(item.id) || knownBudgetCategories.contains(mappedCategoryID) { continue }
                let budget = FinanceBudget(
                    id: item.id,
                    categoryID: mappedCategoryID,
                    monthlyLimit: item.monthlyLimit,
                    isEnabled: item.isEnabled,
                    updatedAt: item.updatedAt
                )
                context.insert(budget)
                knownBudgetIDs.insert(item.id)
                knownBudgetCategories.insert(mappedCategoryID)
                summary.financeBudgetsAdded += 1
            }

            let existingObligations = try context.fetch(FetchDescriptor<FinanceObligation>())
            var knownObligationIDs = Set(existingObligations.map(\.id))
            for item in file.financeObligations ?? [] where !knownObligationIDs.contains(item.id) {
                let obligation = FinanceObligation(
                    id: item.id,
                    title: item.title,
                    amount: item.amount,
                    dueDate: item.dueDate,
                    categoryID: item.categoryID.flatMap { categoryIDMap[$0] ?? $0 },
                    isPaid: item.isPaid,
                    createdAt: item.createdAt,
                    paidTransactionID: item.paidTransactionID,
                    accountID: item.accountID.flatMap { accountIDMap[$0] ?? $0 },
                    recurrence: FinanceObligationRecurrence(rawValue: item.recurrenceRaw ?? "")
                        ?? .none,
                    recurrenceAnchorDay: max(0, item.recurrenceAnchorDay ?? 0),
                    generatedFromID: item.generatedFromID
                )
                context.insert(obligation)
                knownObligationIDs.insert(item.id)
                summary.financeObligationsAdded += 1
            }

            let existingRecurringRules = try context.fetch(FetchDescriptor<FinanceRecurringRule>())
            var knownRecurringIDs = Set(existingRecurringRules.map(\.id))
            for item in file.financeRecurringRules ?? [] where !knownRecurringIDs.contains(item.id) {
                let rule = FinanceRecurringRule(
                    id: item.id,
                    title: item.title,
                    amount: item.amount,
                    type: FinanceTransactionType(rawValue: item.typeRaw) ?? .expense,
                    categoryID: item.categoryID.flatMap { categoryIDMap[$0] ?? $0 },
                    accountID: item.accountID.flatMap { accountIDMap[$0] ?? $0 },
                    targetAccountID: item.targetAccountID.flatMap { accountIDMap[$0] ?? $0 },
                    frequency: FinanceRecurringFrequency(rawValue: item.frequencyRaw) ?? .monthly,
                    anchorDay: item.anchorDay,
                    startDate: item.startDate,
                    endDate: item.endDate,
                    lastGeneratedDayKey: item.lastGeneratedDayKey,
                    requiresConfirmation: item.requiresConfirmation,
                    isEnabled: item.isEnabled,
                    createdAt: item.createdAt
                )
                context.insert(rule)
                knownRecurringIDs.insert(item.id)
                summary.financeRecurringRulesAdded += 1
            }

            let existingDebts = try context.fetch(FetchDescriptor<FinanceDebt>())
            var knownDebtIDs = Set(existingDebts.map(\.id))
            for item in file.financeDebts ?? [] where !knownDebtIDs.contains(item.id) {
                let debt = FinanceDebt(
                    id: item.id,
                    personName: item.personName,
                    direction: FinanceDebtDirection(rawValue: item.directionRaw) ?? .owedToMe,
                    principal: item.principal,
                    dueDate: item.dueDate,
                    notes: item.notes,
                    isSettled: item.isSettled,
                    createdAt: item.createdAt
                )
                context.insert(debt)
                knownDebtIDs.insert(item.id)
                summary.financeDebtsAdded += 1
            }

            let existingDebtPayments = try context.fetch(FetchDescriptor<FinanceDebtPayment>())
            var knownDebtPaymentIDs = Set(existingDebtPayments.map(\.id))
            for item in file.financeDebtPayments ?? [] where !knownDebtPaymentIDs.contains(item.id) {
                let payment = FinanceDebtPayment(
                    id: item.id,
                    debtID: item.debtID,
                    amount: item.amount,
                    date: item.date,
                    accountID: item.accountID.flatMap { accountIDMap[$0] ?? $0 },
                    transactionID: item.transactionID,
                    notes: item.notes
                )
                context.insert(payment)
                knownDebtPaymentIDs.insert(item.id)
                summary.financeDebtPaymentsAdded += 1
            }

            let existingSavingsGoals = try context.fetch(FetchDescriptor<FinanceSavingsGoal>())
            var knownSavingsGoalIDs = Set(existingSavingsGoals.map(\.id))
            for item in file.financeSavingsGoals ?? [] where !knownSavingsGoalIDs.contains(item.id) {
                let goal = FinanceSavingsGoal(
                    id: item.id,
                    title: item.title,
                    targetAmount: item.targetAmount,
                    targetDate: item.targetDate,
                    linkedAccountID: item.linkedAccountID.flatMap { accountIDMap[$0] ?? $0 },
                    manualSaved: item.manualSaved,
                    createdAt: item.createdAt,
                    isCompleted: item.isCompleted
                )
                context.insert(goal)
                knownSavingsGoalIDs.insert(item.id)
                summary.financeSavingsGoalsAdded += 1
            }

            try context.save()

            // الإصدار 6: دمج العادات الذكية والجلسات والمكتبة والأذكار والتعافي والسجل الموحد دون تكرار.
            if let incomingProfiles = file.smartHabitProfiles, !incomingProfiles.isEmpty {
                var existing = HabitSmartPersistence.loadAllProfiles(defaults: defaults)
                for (key, profile) in incomingProfiles where existing[key] == nil {
                    existing[key] = profile
                }
                HabitSmartPersistence.saveAllProfiles(existing, defaults: defaults)
            }

            if let incomingSessionLogs = file.habitSessionLogs, !incomingSessionLogs.isEmpty {
                var existing = HabitSmartPersistence.loadAllSessions(defaults: defaults)
                for (habitKey, daysDict) in incomingSessionLogs {
                    var currentDays = existing[habitKey] ?? [:]
                    for (dayKey, log) in daysDict where currentDays[dayKey] == nil {
                        currentDays[dayKey] = log
                    }
                    existing[habitKey] = currentDays
                }
                HabitSmartPersistence.saveAllSessions(existing, defaults: defaults)
            }

            if let incomingRecords = file.habitSessionRecords, !incomingRecords.isEmpty {
                var existing = HabitSmartPersistence.loadAllIndividualSessions(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                for rec in incomingRecords where !knownIDs.contains(rec.id) {
                    existing.append(rec)
                    knownIDs.insert(rec.id)
                    summary.habitSessionRecordsAdded += 1
                }
                HabitSmartPersistence.saveAllIndividualSessions(existing, defaults: defaults)
            }

            if let incomingBooks = file.libraryBooks, !incomingBooks.isEmpty {
                var existing = LibraryPersistence.loadBooks(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                for book in incomingBooks where !knownIDs.contains(book.id) {
                    existing.append(book)
                    knownIDs.insert(book.id)
                    summary.libraryBooksAdded += 1
                }
                LibraryPersistence.saveBooks(existing, defaults: defaults)
            }

            if let incomingReading = file.readingSessions, !incomingReading.isEmpty {
                var existing = LibraryPersistence.loadSessions(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                for session in incomingReading where !knownIDs.contains(session.id) {
                    existing.append(session)
                    knownIDs.insert(session.id)
                    summary.readingSessionsAdded += 1
                }
                LibraryPersistence.saveSessions(existing, defaults: defaults)
            }

            if let incomingAdhkar = file.adhkarSessions, !incomingAdhkar.isEmpty {
                var existing = AdhkarHistoryStore.loadAll(defaults: defaults)
                var knownKeys = Set(existing.map { "\($0.period.rawValue)|\($0.dayKey)" })
                for rec in incomingAdhkar {
                    let key = "\(rec.period.rawValue)|\(rec.dayKey)"
                    if !knownKeys.contains(key) {
                        existing.append(rec)
                        knownKeys.insert(key)
                        summary.adhkarSessionsAdded += 1
                    }
                }
                AdhkarHistoryStore.saveAll(existing, defaults: defaults)
            }

            if let incomingRecoveryProfiles = file.recoveryProfiles, !incomingRecoveryProfiles.isEmpty {
                var existing = BadHabitRecoveryPersistence.loadAllProfiles(defaults: defaults)
                for (key, profile) in incomingRecoveryProfiles where existing[key] == nil {
                    existing[key] = profile
                }
                BadHabitRecoveryPersistence.saveAllProfiles(existing, defaults: defaults)
            }

            if let incomingRecoveryEvents = file.recoveryEvents, !incomingRecoveryEvents.isEmpty {
                var existing = BadHabitRecoveryPersistence.loadAllEvents(defaults: defaults)
                for (habitKey, incomingList) in incomingRecoveryEvents {
                    var currentList = existing[habitKey] ?? []
                    var knownIDs = Set(currentList.map(\.id))
                    for ev in incomingList where !knownIDs.contains(ev.id) {
                        currentList.append(ev)
                        knownIDs.insert(ev.id)
                    }
                    existing[habitKey] = currentList
                }
                BadHabitRecoveryPersistence.saveAllEvents(existing, defaults: defaults)
            }

            if let incomingEvents = file.activityEvents, !incomingEvents.isEmpty {
                var existing = ActivityLedgerPersistence.loadEvents(defaults: defaults)
                var knownKeys = Set(existing.map(\.eventKey))
                for ev in incomingEvents where !knownKeys.contains(ev.eventKey) {
                    existing.append(ev)
                    knownKeys.insert(ev.eventKey)
                    summary.activityEventsAdded += 1
                }
                ActivityLedgerPersistence.saveEvents(existing, defaults: defaults)
            }

            if let incomingTxs = file.rewardTransactions, !incomingTxs.isEmpty {
                var existing = ActivityLedgerPersistence.loadTransactions(defaults: defaults)
                var knownKeys = Set(existing.map(\.sourceEventKey))
                for tx in incomingTxs where !knownKeys.contains(tx.sourceEventKey) {
                    existing.append(tx)
                    knownKeys.insert(tx.sourceEventKey)
                    summary.rewardTransactionsAdded += 1
                }
                ActivityLedgerPersistence.saveTransactions(existing, defaults: defaults)
            }

            if !priorityData.isEmpty {
                defaults.set(priorityData, forKey: DailyPriorityStore.storageKey)
            }
            if !iconData.isEmpty {
                defaults.set(iconData, forKey: TaskIconStore.storageKey)
            }
            if let appSettings = file.appSettings {
                restoreAppSettings(appSettings, defaults: defaults)
            }

            // الإصدار 9: دمج مخازن المراحل 6–9 (التعلّم والمعرفة، المراجعات، التركيز، توسعات المالية، المجموعات).
            if let incomingCourses = file.learningCourses, !incomingCourses.isEmpty {
                var existing = LearningKnowledgeStore.loadCourses(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                for course in incomingCourses where !knownIDs.contains(course.id) {
                    existing.append(course)
                    knownIDs.insert(course.id)
                    summary.learningCoursesAdded += 1
                }
                LearningKnowledgeStore.saveCourses(existing, defaults: defaults)
            }

            if let incomingKnowledge = file.knowledgeEntries, !incomingKnowledge.isEmpty {
                var existing = LearningKnowledgeStore.loadKnowledge(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                for entry in incomingKnowledge where !knownIDs.contains(entry.id) {
                    existing.append(entry)
                    knownIDs.insert(entry.id)
                    summary.knowledgeEntriesAdded += 1
                }
                LearningKnowledgeStore.saveKnowledge(existing, defaults: defaults)
            }

            if let incomingReviews = file.analyticsReviews, !incomingReviews.isEmpty {
                let existing = AnalyticsCenterEngine.loadReviews(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                var knownPeriods = Set(existing.map(\.periodKey))
                for review in incomingReviews where !knownIDs.contains(review.id) && !knownPeriods.contains(review.periodKey) {
                    AnalyticsCenterEngine.saveReview(review, defaults: defaults)
                    knownIDs.insert(review.id)
                    knownPeriods.insert(review.periodKey)
                    summary.analyticsReviewsAdded += 1
                }
            }

            if let incomingFocus = file.focusSessions, !incomingFocus.isEmpty {
                var existing = WellbeingIntelligenceEngine.loadFocusSessions(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                for session in incomingFocus where !knownIDs.contains(session.id) {
                    existing.append(session)
                    knownIDs.insert(session.id)
                    summary.focusSessionsAdded += 1
                }
                if let encoded = try? JSONEncoder().encode(existing) {
                    defaults.set(encoded, forKey: WellbeingIntelligenceEngine.focusSessionsKey)
                }
            }

            if let incomingGoalLinks = file.financeSavingsGoalLinks, !incomingGoalLinks.isEmpty {
                var existing = FinanceExpansionEngine.loadGoalLinks(defaults: defaults)
                for (savingsKey, mainKey) in incomingGoalLinks where existing[savingsKey] == nil {
                    existing[savingsKey] = mainKey
                    summary.financeGoalLinksAdded += 1
                }
                if let encoded = try? JSONEncoder().encode(existing) {
                    defaults.set(encoded, forKey: FinanceExpansionEngine.goalLinksKey)
                }
            }

            if let incomingRates = file.financeCurrencyRates, !incomingRates.isEmpty {
                if defaults.data(forKey: FinanceExpansionEngine.currencyRatesKey) == nil {
                    FinanceExpansionEngine.saveRates(incomingRates, defaults: defaults)
                } else {
                    var existing = FinanceExpansionEngine.loadRates(defaults: defaults)
                    for rate in incomingRates where !existing.contains(where: { $0.code.caseInsensitiveCompare(rate.code) == .orderedSame }) {
                        existing.append(rate)
                    }
                    FinanceExpansionEngine.saveRates(existing, defaults: defaults)
                }
            }

            if let incomingCollections = file.collections, !incomingCollections.isEmpty {
                var existing = CollectionsStore.loadAll(defaults: defaults)
                var knownIDs = Set(existing.map(\.id))
                for collection in incomingCollections where !knownIDs.contains(collection.id) {
                    existing.append(collection)
                    knownIDs.insert(collection.id)
                    summary.collectionsAdded += 1
                }
                CollectionsStore.saveAll(existing, defaults: defaults)
            }

            // الإصدار 10: دمج ذكاء المهام، أوزان الأهداف، وتفضيلات التخطيط اليومي دون استبدال الموجود.
            if let incomingTaskIntel = file.taskIntelligence, !incomingTaskIntel.isEmpty {
                var existing = TaskIntelligencePersistence.loadAll(defaults: defaults)
                for (taskKey, meta) in incomingTaskIntel where existing[taskKey] == nil {
                    existing[taskKey] = meta
                }
                TaskIntelligencePersistence.saveAll(existing, defaults: defaults)
            }

            if let incomingWeights = file.goalSignalWeights, !incomingWeights.isEmpty {
                var existing = GoalIntelligenceStore.loadAll(defaults: defaults)
                for (goalKey, weights) in incomingWeights where existing[goalKey] == nil {
                    existing[goalKey] = weights
                }
                GoalIntelligenceStore.saveAll(existing, defaults: defaults)
            }

            if let incomingPlanningPrefs = file.planningPreferences,
               defaults.data(forKey: PlanningPreferencesStore.storageKey) == nil {
                PlanningPreferencesStore.save(incomingPlanningPrefs, defaults: defaults)
            }

            if let incomingIntentions = file.intentionsInbox, !incomingIntentions.isEmpty {
                summary.intentionsAdded = IntentionsInboxStore.mergeFromBackup(incomingIntentions, defaults: defaults)
            }
            if let incomingReflections = file.executionReflections, !incomingReflections.isEmpty {
                summary.reflectionsAdded = ExecutionReflectionStore.mergeFromBackup(incomingReflections, defaults: defaults)
            }
            if let incomingEvening = file.eveningReviews, !incomingEvening.isEmpty {
                summary.eveningReviewsAdded = EveningReviewStore.mergeFromBackup(incomingEvening, defaults: defaults)
            }
            if let incomingDrafts = file.weeklyPlanDrafts, !incomingDrafts.isEmpty {
                summary.weeklyDraftsAdded = WeeklyPlanDraftStore.mergeFromBackup(incomingDrafts, defaults: defaults)
            }

        } catch {
            context.rollback()
            for (key, value) in defaultsSnapshot {
                if let value {
                    defaults.set(value, forKey: key)
                } else {
                    defaults.removeObject(forKey: key)
                }
            }
            throw error
        }

        return summary
    }

    private static func exportAppSettings(defaults: UserDefaults) -> BackupAppSettings? {
        let settings = BackupAppSettings(
            languageRaw: defaults.string(forKey: AppSettingsKeys.language),
            visualThemeRaw: defaults.string(forKey: AppSettingsKeys.visualTheme),
            appearanceRaw: defaults.string(forKey: AppSettingsKeys.appearance),
            textSizeRaw: defaults.string(forKey: AppSettingsKeys.textSize),
            gamificationEnabled: defaults.object(forKey: AppSettingsKeys.gamificationEnabled) as? Bool,
            virtualGardenEnabled: defaults.object(forKey: AppSettingsKeys.virtualGardenEnabled) as? Bool,
            quietHoursEnabled: defaults.object(forKey: AppSettingsKeys.quietHoursEnabled) as? Bool,
            quietStartMinutes: defaults.object(forKey: AppSettingsKeys.quietStartMinutes) as? Int,
            quietEndMinutes: defaults.object(forKey: AppSettingsKeys.quietEndMinutes) as? Int,
            financePrivacyLockEnabled: defaults.object(forKey: AppSettingsKeys.financePrivacyLockEnabled) as? Bool,
            financeHideAmounts: defaults.object(forKey: AppSettingsKeys.financeHideAmounts) as? Bool,
            widgetHideTitles: defaults.object(forKey: AppSettingsKeys.widgetHideTitles) as? Bool,
            notificationSoundID: defaults.string(forKey: AppSettingsKeys.notificationSoundID),
            adhkarNotificationSoundID: defaults.string(forKey: AppSettingsKeys.adhkarNotificationSoundID),
            adhkarMorningEnabled: defaults.object(forKey: AppSettingsKeys.adhkarMorningEnabled) as? Bool,
            adhkarMorningMinutes: defaults.object(forKey: AppSettingsKeys.adhkarMorningMinutes) as? Int,
            adhkarEveningEnabled: defaults.object(forKey: AppSettingsKeys.adhkarEveningEnabled) as? Bool,
            adhkarEveningMinutes: defaults.object(forKey: AppSettingsKeys.adhkarEveningMinutes) as? Int,
            weeklyReviewRestWeekday: defaults.object(forKey: AppSettingsKeys.weeklyReviewRestWeekday) as? Int,
            userDisplayName: defaults.string(forKey: AppSettingsKeys.userDisplayName),
            busyDayKey: defaults.string(forKey: AppSettingsKeys.busyDayKey),
            dashboardCardOrder: defaults.string(forKey: AppSettingsKeys.dashboardCardOrder),
            hiddenDashboardCards: defaults.string(forKey: AppSettingsKeys.hiddenDashboardCards),
            sectionOrder: defaults.string(forKey: AppSettingsKeys.sectionOrder),
            financeIncomePattern: defaults.string(forKey: AppSettingsKeys.financeIncomePattern),
            financeCurrencyCode: defaults.string(forKey: AppSettingsKeys.financeCurrencyCode),
            financeEmergencyTarget: defaults.object(forKey: AppSettingsKeys.financeEmergencyTarget) as? Double,
            financeObligationRemindersEnabled: defaults.object(forKey: AppSettingsKeys.financeObligationRemindersEnabled) as? Bool,
            financeObligationReminderDaysBefore: defaults.object(forKey: AppSettingsKeys.financeObligationReminderDaysBefore) as? Int,
            financeObligationReminderMinutes: defaults.object(forKey: AppSettingsKeys.financeObligationReminderMinutes) as? Int,
            financeObligationReminderIncludeAmount: defaults.object(forKey: AppSettingsKeys.financeObligationReminderIncludeAmount) as? Bool,
            pinnedMainGoalID: defaults.string(forKey: AppSettingsKeys.pinnedMainGoalID),
            dashboardCollapsedTimelinePeriods: defaults.string(forKey: AppSettingsKeys.dashboardCollapsedTimelinePeriods),
            weekStartWeekdayOverride: defaults.object(forKey: AppSettingsKeys.weekStartWeekdayOverride) as? Int
        )
        return settings == BackupAppSettings() ? nil : settings
    }

    private static func restoreAppSettings(_ settings: BackupAppSettings, defaults: UserDefaults) {
        if let v = settings.languageRaw, defaults.string(forKey: AppSettingsKeys.language) == nil {
            defaults.set(v, forKey: AppSettingsKeys.language)
        }
        if let v = settings.visualThemeRaw, defaults.string(forKey: AppSettingsKeys.visualTheme) == nil {
            defaults.set(v, forKey: AppSettingsKeys.visualTheme)
        }
        if let v = settings.appearanceRaw, defaults.string(forKey: AppSettingsKeys.appearance) == nil {
            defaults.set(v, forKey: AppSettingsKeys.appearance)
        }
        if let v = settings.textSizeRaw, defaults.string(forKey: AppSettingsKeys.textSize) == nil {
            defaults.set(v, forKey: AppSettingsKeys.textSize)
        }
        if let v = settings.gamificationEnabled, defaults.object(forKey: AppSettingsKeys.gamificationEnabled) == nil {
            defaults.set(v, forKey: AppSettingsKeys.gamificationEnabled)
        }
        if let v = settings.virtualGardenEnabled, defaults.object(forKey: AppSettingsKeys.virtualGardenEnabled) == nil {
            defaults.set(v, forKey: AppSettingsKeys.virtualGardenEnabled)
        }
        if let v = settings.quietHoursEnabled, defaults.object(forKey: AppSettingsKeys.quietHoursEnabled) == nil {
            defaults.set(v, forKey: AppSettingsKeys.quietHoursEnabled)
        }
        if let v = settings.quietStartMinutes, defaults.object(forKey: AppSettingsKeys.quietStartMinutes) == nil {
            defaults.set(v, forKey: AppSettingsKeys.quietStartMinutes)
        }
        if let v = settings.quietEndMinutes, defaults.object(forKey: AppSettingsKeys.quietEndMinutes) == nil {
            defaults.set(v, forKey: AppSettingsKeys.quietEndMinutes)
        }
        if let v = settings.financePrivacyLockEnabled, defaults.object(forKey: AppSettingsKeys.financePrivacyLockEnabled) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financePrivacyLockEnabled)
        }
        if let v = settings.financeHideAmounts, defaults.object(forKey: AppSettingsKeys.financeHideAmounts) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeHideAmounts)
        }
        if let v = settings.widgetHideTitles, defaults.object(forKey: AppSettingsKeys.widgetHideTitles) == nil {
            defaults.set(v, forKey: AppSettingsKeys.widgetHideTitles)
        }
        if let v = settings.notificationSoundID, defaults.string(forKey: AppSettingsKeys.notificationSoundID) == nil {
            defaults.set(v, forKey: AppSettingsKeys.notificationSoundID)
        }
        if let v = settings.adhkarNotificationSoundID, defaults.string(forKey: AppSettingsKeys.adhkarNotificationSoundID) == nil {
            defaults.set(v, forKey: AppSettingsKeys.adhkarNotificationSoundID)
        }
        if let v = settings.adhkarMorningEnabled, defaults.object(forKey: AppSettingsKeys.adhkarMorningEnabled) == nil {
            defaults.set(v, forKey: AppSettingsKeys.adhkarMorningEnabled)
        }
        if let v = settings.adhkarMorningMinutes, defaults.object(forKey: AppSettingsKeys.adhkarMorningMinutes) == nil {
            defaults.set(v, forKey: AppSettingsKeys.adhkarMorningMinutes)
        }
        if let v = settings.adhkarEveningEnabled, defaults.object(forKey: AppSettingsKeys.adhkarEveningEnabled) == nil {
            defaults.set(v, forKey: AppSettingsKeys.adhkarEveningEnabled)
        }
        if let v = settings.adhkarEveningMinutes, defaults.object(forKey: AppSettingsKeys.adhkarEveningMinutes) == nil {
            defaults.set(v, forKey: AppSettingsKeys.adhkarEveningMinutes)
        }
        if let v = settings.weeklyReviewRestWeekday, defaults.object(forKey: AppSettingsKeys.weeklyReviewRestWeekday) == nil {
            defaults.set(v, forKey: AppSettingsKeys.weeklyReviewRestWeekday)
        }
        if let v = settings.userDisplayName, defaults.string(forKey: AppSettingsKeys.userDisplayName) == nil {
            defaults.set(v, forKey: AppSettingsKeys.userDisplayName)
        }
        if let v = settings.busyDayKey, defaults.string(forKey: AppSettingsKeys.busyDayKey) == nil {
            defaults.set(v, forKey: AppSettingsKeys.busyDayKey)
        }
        if let v = settings.dashboardCardOrder, defaults.string(forKey: AppSettingsKeys.dashboardCardOrder) == nil {
            defaults.set(v, forKey: AppSettingsKeys.dashboardCardOrder)
        }
        if let v = settings.hiddenDashboardCards, defaults.string(forKey: AppSettingsKeys.hiddenDashboardCards) == nil {
            defaults.set(v, forKey: AppSettingsKeys.hiddenDashboardCards)
        }
        if let v = settings.sectionOrder, defaults.string(forKey: AppSettingsKeys.sectionOrder) == nil {
            defaults.set(v, forKey: AppSettingsKeys.sectionOrder)
        }
        if let v = settings.financeIncomePattern, defaults.string(forKey: AppSettingsKeys.financeIncomePattern) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeIncomePattern)
        }
        if let v = settings.financeCurrencyCode, defaults.string(forKey: AppSettingsKeys.financeCurrencyCode) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeCurrencyCode)
        }
        if let v = settings.financeEmergencyTarget, defaults.object(forKey: AppSettingsKeys.financeEmergencyTarget) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeEmergencyTarget)
        }
        if let v = settings.financeObligationRemindersEnabled, defaults.object(forKey: AppSettingsKeys.financeObligationRemindersEnabled) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeObligationRemindersEnabled)
        }
        if let v = settings.financeObligationReminderDaysBefore, defaults.object(forKey: AppSettingsKeys.financeObligationReminderDaysBefore) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeObligationReminderDaysBefore)
        }
        if let v = settings.financeObligationReminderMinutes, defaults.object(forKey: AppSettingsKeys.financeObligationReminderMinutes) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeObligationReminderMinutes)
        }
        if let v = settings.financeObligationReminderIncludeAmount, defaults.object(forKey: AppSettingsKeys.financeObligationReminderIncludeAmount) == nil {
            defaults.set(v, forKey: AppSettingsKeys.financeObligationReminderIncludeAmount)
        }
        if let v = settings.pinnedMainGoalID, defaults.string(forKey: AppSettingsKeys.pinnedMainGoalID) == nil {
            defaults.set(v, forKey: AppSettingsKeys.pinnedMainGoalID)
        }
        if let v = settings.dashboardCollapsedTimelinePeriods, defaults.string(forKey: AppSettingsKeys.dashboardCollapsedTimelinePeriods) == nil {
            defaults.set(v, forKey: AppSettingsKeys.dashboardCollapsedTimelinePeriods)
        }
        if let v = settings.weekStartWeekdayOverride, defaults.object(forKey: AppSettingsKeys.weekStartWeekdayOverride) == nil {
            defaults.set(v, forKey: AppSettingsKeys.weekStartWeekdayOverride)
        }
    }
}
