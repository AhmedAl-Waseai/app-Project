import Foundation
import SwiftData

/// تصدير واستيراد كل بيانات التطبيق في ملف JSON واحد (v3).
///
/// الاستيراد **دمج** وليس استبدالاً: لا يحذف شيئاً موجوداً أبداً. ما كان
/// موجوداً بالمعرّف نفسه يُتجاهل (وتُضاف إليه أيام الإنجاز الناقصة فقط للعادات)،
/// وما كان جديداً يُضاف. يدعم ملفات v1 وv2 وv3 بسلاسة.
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

        var isEmpty: Bool {
            groupsAdded == 0 && habitsAdded == 0 && logsAdded == 0
                && tasksAdded == 0 && goalsAdded == 0 && linksAdded == 0 && routinesAdded == 0
                && sleepLogsAdded == 0 && sleepSchedulesAdded == 0 && sleepLinksAdded == 0
        }
    }

    nonisolated enum BackupError: LocalizedError {
        case unreadable
        case wrongFormat
        case newerVersion(Int)

        var errorDescription: String? {
            switch self {
            case .unreadable:
                "الملف غير مقروء أو تالف."
            case .wrongFormat:
                "هذا ليس ملف نسخة احتياطية من Personal OS."
            case .newerVersion(let version):
                "النسخة من إصدار أحدث (\(version)). حدّث التطبيق أولاً."
            }
        }
    }

    // MARK: - التصدير

    static func export(from context: ModelContext, now: Date = .now) throws -> Data {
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

        let configByHabit = Dictionary(configs.map { ($0.habitID, $0) }, uniquingKeysWith: { first, _ in first })
        let entriesByHabit = Dictionary(grouping: entries, by: \.habitID)
        let priorityByTask = Dictionary(metas.map { ($0.taskID, $0.priorityRaw) }, uniquingKeysWith: { first, _ in first })
        let routineState = GoalRoutinePersistence.load()
        let rewardState = RewardPersistence.load()

        let file = BackupFile(
            format: BackupFile.formatName,
            version: BackupFile.currentVersion,
            exportedAt: now,
            groups: groups.map {
                BackupGroup(
                    id: $0.id, name: $0.name, icon: $0.icon, colorName: $0.colorName,
                    sortOrder: $0.sortOrder, createdAt: $0.createdAt
                )
            },
            habits: habits.map { habit in
                let cfg = configByHabit[habit.id]
                let extMeta = HabitManagementPersistence.meta(for: habit.id)
                let extraReminders = HabitReminderPersistence.extraReminders(for: habit.id)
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
                    extraReminders: extraReminders.isEmpty ? nil : extraReminders
                )
            },
            tasks: tasks.map {
                BackupTask(
                    id: $0.id, title: $0.title, day: $0.day, isDone: $0.isDone,
                    completedAt: $0.completedAt, groupID: $0.groupID, createdAt: $0.createdAt,
                    priority: priorityByTask[$0.id]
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
            }
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(file)
    }

    // MARK: - الاستيراد

    @discardableResult
    static func restore(_ data: Data, into context: ModelContext) throws -> Summary {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let file: BackupFile
        do {
            file = try decoder.decode(BackupFile.self, from: data)
        } catch {
            throw BackupError.unreadable
        }
        guard file.format == BackupFile.formatName else { throw BackupError.wrongFormat }
        guard file.version <= BackupFile.currentVersion else {
            throw BackupError.newerVersion(file.version)
        }

        var summary = Summary()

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
                    HabitManagementPersistence.setArchived(true, for: habit.id)
                }
                if let weekly = item.weeklyTarget {
                    HabitManagementPersistence.setWeeklyTarget(weekly, for: habit.id)
                }
                if let restDays = item.plannedRestWeekdays {
                    HabitManagementPersistence.setPlannedRestWeekdays(restDays, for: habit.id)
                }
                if let extra = item.extraReminders {
                    HabitReminderPersistence.setExtraReminders(extra, for: habit.id)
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
            for item in file.tasks where !knownTaskIDs.contains(item.id) {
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

            // الإصدار 3: دمج الروتين ومعالم الأهداف وسجل المكافآت دون حذف الموجود.
            if file.routines != nil || file.routineLogs != nil || file.goalExtended != nil {
                var state = GoalRoutinePersistence.load()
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
                GoalRoutinePersistence.save(state)
            }

            if let incomingReward = file.rewardState {
                var currentReward = RewardPersistence.load()
                currentReward.peakXP = max(currentReward.peakXP, incomingReward.peakXP)
                currentReward.records.bestStreak = max(currentReward.records.bestStreak, incomingReward.records.bestStreak)
                currentReward.records.bestDayCompletions = max(currentReward.records.bestDayCompletions, incomingReward.records.bestDayCompletions)
                currentReward.records.totalActiveDays = max(currentReward.records.totalActiveDays, incomingReward.records.totalActiveDays)
                currentReward.records.bestWeekCompletions = max(currentReward.records.bestWeekCompletions, incomingReward.records.bestWeekCompletions)
                for (badgeID, date) in incomingReward.unlockedDates where currentReward.unlockedDates[badgeID] == nil {
                    currentReward.unlockedDates[badgeID] = date
                }
                RewardPersistence.save(currentReward)
            }

            // الإصدار 4: دمج سجلات وجداول وروابط النوم دون حذف الموجود أو تكرار السجلات.
            let existingSleepLogs = try context.fetch(FetchDescriptor<SleepLog>())
            var knownSleepIDs = Set(existingSleepLogs.map(\.id))
            var knownHKIDs = Set(existingSleepLogs.compactMap(\.healthKitUUID))
            for item in file.sleepLogs ?? [] {
                if knownSleepIDs.contains(item.id) { continue }
                if let hk = item.healthKitUUID, knownHKIDs.contains(hk) { continue }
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

            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        return summary
    }
}
