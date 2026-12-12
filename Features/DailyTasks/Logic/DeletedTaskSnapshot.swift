import Foundation
import SwiftData

/// لقطة عن المهمة المحذوفة لاستعادتها بالكامل.
struct DeletedTaskSnapshot {
    let title: String
    let day: Date
    let groupID: UUID?
    let goalID: UUID?
    let createdAt: Date
    let isDone: Bool
    let completedAt: Date?
    let priority: TaskPriority

    init(_ task: DailyTask, goalID: UUID? = nil, priority: TaskPriority = .none) {
        title = task.title
        day = task.day
        groupID = task.groupID
        self.goalID = goalID
        createdAt = task.createdAt
        isDone = task.isDone
        completedAt = task.completedAt
        self.priority = priority
    }

    @discardableResult
    func restore(in context: ModelContext) -> DailyTask {
        let task = DailyTask(title: title, day: day, groupID: groupID)
        task.createdAt = createdAt
        task.isDone = isDone
        task.completedAt = completedAt
        context.insert(task)
        TaskPriorityService.set(priority, for: task.id, in: context)
        if let goalID {
            context.insert(GoalTaskLink(goalID: goalID, taskID: task.id))
        }
        return task
    }
}
