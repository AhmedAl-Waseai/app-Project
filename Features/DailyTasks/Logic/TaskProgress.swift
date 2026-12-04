import Foundation

struct TaskProgress {
    let done: Int
    let total: Int

    var fraction: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }

    var isComplete: Bool {
        total > 0 && done == total
    }
}

extension Sequence where Element == DailyTask {
    func progress(on date: Date = .now) -> TaskProgress {
        let dayTasks = filter { $0.isDue(on: date) }
        return TaskProgress(done: dayTasks.filter { $0.isDone }.count, total: dayTasks.count)
    }

    func overdueCount(asOf date: Date = .now) -> Int {
        filter { $0.isOverdue(asOf: date) }.count
    }
}
