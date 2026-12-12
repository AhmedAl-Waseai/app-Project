import Foundation
import SwiftData

/// مسار واحد لربط المهام بالأهداف وفك الارتباط.
///
/// العلاقة مخزّنة في `GoalTaskLink` كمعرّفين (`goalID`, `taskID`)، وتدعم:
/// - التوافق الرجعي لواجهة الهدف الواحد (`goalID`, `setGoal`).
/// - الربط المتعدد Many-to-Many (`goalIDs`, `setGoals`, `linkTask`, `unlinkTask`) مع منع التكرار.
@MainActor
enum GoalLinkService {

    static func goalID(for task: DailyTask, in links: [GoalTaskLink]) -> UUID? {
        links.first { $0.taskID == task.id }?.goalID
    }

    /// يعيد جميع معرّفات الأهداف المرتبطة بالمهمة (Many-to-Many) دون تكرار.
    static func goalIDs(for task: DailyTask, in links: [GoalTaskLink]) -> [UUID] {
        goalIDs(forTaskID: task.id, in: links)
    }

    /// يعيد جميع معرّفات الأهداف المرتبطة بمعرّف مهمة (Many-to-Many) دون تكرار.
    static func goalIDs(forTaskID taskID: UUID, in links: [GoalTaskLink]) -> [UUID] {
        var seen: Set<UUID> = []
        var result: [UUID] = []
        for link in links where link.taskID == taskID {
            if seen.insert(link.goalID).inserted {
                result.append(link.goalID)
            }
        }
        return result
    }

    static func goal(for task: DailyTask, goals: [Goal], links: [GoalTaskLink]) -> Goal? {
        guard let id = goalID(for: task, in: links) else { return nil }
        return goals.first { $0.id == id }
    }

    /// يعيد جميع الأهداف المرتبطة بالمهمة (Many-to-Many).
    static func goals(for task: DailyTask, goals: [Goal], links: [GoalTaskLink]) -> [Goal] {
        let ids = Set(goalIDs(for: task, in: links))
        return goals.filter { ids.contains($0.id) }
    }

    static func linkedTasks(
        for goal: Goal,
        tasks: [DailyTask],
        links: [GoalTaskLink]
    ) -> [DailyTask] {
        let ids = Set(links.lazy.filter { $0.goalID == goal.id }.map(\.taskID))
        return tasks.filter { ids.contains($0.id) }
    }

    /// يجعل للمهمة هدفاً واحداً فقط (توافق رجعي)، ويزيل أي روابط مكررة أو قديمة.
    @discardableResult
    static func setGoal(
        _ goalID: UUID?,
        for task: DailyTask,
        in context: ModelContext,
        links: [GoalTaskLink]
    ) -> Int {
        let removed = removeLinks(forTaskID: task.id, from: links, in: context)
        if let goalID {
            context.insert(GoalTaskLink(goalID: goalID, taskID: task.id))
        }
        return removed
    }

    /// يضبط قائمة الأهداف المرتبطة بمهمة واحدة (Many-to-Many) دون تكرار.
    static func setGoals(
        _ goalIDs: [UUID],
        for task: DailyTask,
        in context: ModelContext,
        links: [GoalTaskLink]
    ) {
        _ = removeLinks(forTaskID: task.id, from: links, in: context)
        var seen: Set<UUID> = []
        for goalID in goalIDs where seen.insert(goalID).inserted {
            context.insert(GoalTaskLink(goalID: goalID, taskID: task.id))
        }
    }

    /// يضيف ربطاً بين مهمة وهدف (Many-to-Many) مع منع التكرار.
    @discardableResult
    static func linkTask(
        _ taskID: UUID,
        toGoalID goalID: UUID,
        in context: ModelContext,
        links: [GoalTaskLink]
    ) -> Bool {
        guard !links.contains(where: { $0.taskID == taskID && $0.goalID == goalID }) else {
            return false
        }
        context.insert(GoalTaskLink(goalID: goalID, taskID: taskID))
        return true
    }

    /// يفك ربط مهمة بهدف محدد دون حذف المهمة أو الهدف.
    @discardableResult
    static func unlinkTask(
        _ taskID: UUID,
        fromGoalID goalID: UUID,
        in context: ModelContext,
        links: [GoalTaskLink]
    ) -> Int {
        let matches = links.filter { $0.taskID == taskID && $0.goalID == goalID }
        for link in matches {
            context.delete(link)
        }
        return matches.count
    }

    @discardableResult
    static func removeLinks(
        forTaskID taskID: UUID,
        from links: [GoalTaskLink],
        in context: ModelContext
    ) -> Int {
        let matches = links.filter { $0.taskID == taskID }
        for link in matches {
            context.delete(link)
        }
        return matches.count
    }

    @discardableResult
    static func removeLinks(
        forGoalID goalID: UUID,
        from links: [GoalTaskLink],
        in context: ModelContext
    ) -> Int {
        let matches = links.filter { $0.goalID == goalID }
        for link in matches {
            context.delete(link)
        }
        return matches.count
    }

    /// إزالة الروابط المكررة لزوج `(goalID, taskID)` مع الإبقاء على أقدم رابط.
    @discardableResult
    static func deduplicateLinks(
        in context: ModelContext,
        links: [GoalTaskLink]
    ) -> Int {
        struct Pair: Hashable {
            let goalID: UUID
            let taskID: UUID
        }
        var seen: Set<Pair> = []
        var removed = 0
        for link in links.sorted(by: { $0.createdAt < $1.createdAt }) {
            let pair = Pair(goalID: link.goalID, taskID: link.taskID)
            if !seen.insert(pair).inserted {
                context.delete(link)
                removed += 1
            }
        }
        return removed
    }

    /// إزالة الروابط التي فقدت مهمتها أو هدفها (حماية من بيانات قديمة أو جزئية).
    @discardableResult
    static func pruneOrphans(
        goals: [Goal],
        tasks: [DailyTask],
        links: [GoalTaskLink],
        in context: ModelContext
    ) -> Int {
        let goalIDs = Set(goals.map(\.id))
        let taskIDs = Set(tasks.map(\.id))
        let orphans = links.filter { !goalIDs.contains($0.goalID) || !taskIDs.contains($0.taskID) }
        for link in orphans {
            context.delete(link)
        }
        return orphans.count
    }
}
