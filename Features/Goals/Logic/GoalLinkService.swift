import Foundation
import SwiftData

/// مسار واحد لربط المهام بالأهداف وفك الارتباط.
///
/// العلاقة مخزّنة في `GoalTaskLink` كمعرّفين، لذلك نمنع التكرار على مستوى
/// التطبيق: كل مهمة لها هدف واحد على الأكثر، وأي روابط قديمة تُزال قبل
/// إضافة الرابط الجديد.
@MainActor
enum GoalLinkService {

    static func goalID(for task: DailyTask, in links: [GoalTaskLink]) -> UUID? {
        links.first { $0.taskID == task.id }?.goalID
    }

    static func goal(for task: DailyTask, goals: [Goal], links: [GoalTaskLink]) -> Goal? {
        guard let id = goalID(for: task, in: links) else { return nil }
        return goals.first { $0.id == id }
    }

    static func linkedTasks(
        for goal: Goal,
        tasks: [DailyTask],
        links: [GoalTaskLink]
    ) -> [DailyTask] {
        let ids = Set(links.lazy.filter { $0.goalID == goal.id }.map(\.taskID))
        return tasks.filter { ids.contains($0.id) }
    }

    /// يجعل للمهمة هدفاً واحداً فقط، ويزيل أي روابط مكررة أو قديمة.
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
