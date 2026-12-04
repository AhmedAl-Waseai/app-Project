import Foundation
import SwiftData

/// ربط مهمة واحدة بهدف واحد. مرجعان بالمعرّف بدل علاقة SwiftData، حتى تبقى
/// بنية `DailyTask` ومخزن V2 السابق دون تغيير.
@Model
final class GoalTaskLink {
    var id: UUID = UUID()
    var goalID: UUID = UUID()
    var taskID: UUID = UUID()
    var createdAt: Date = Date.now

    init(goalID: UUID, taskID: UUID, createdAt: Date = .now) {
        self.goalID = goalID
        self.taskID = taskID
        self.createdAt = createdAt
    }
}
