import Foundation

/// تقدّم هدف مشتق من المهام المرتبطة به.
struct GoalProgress {
    let done: Int
    let total: Int

    init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }

    init(tasks: [DailyTask]) {
        self.done = tasks.filter(\.isDone).count
        self.total = tasks.count
    }

    var fraction: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }

    var isComplete: Bool {
        total > 0 && done == total
    }
}
