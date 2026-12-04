import Foundation
import SwiftData
import SwiftUI

/// أولوية المهمة. الترتيب الرقمي: الأعلى أهم.
enum TaskPriority: Int, CaseIterable, Identifiable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .none: "بدون"
        case .low: "منخفضة"
        case .medium: "متوسطة"
        case .high: "عالية"
        }
    }

    var systemImage: String { "flag.fill" }

    var color: Color {
        switch self {
        case .none: AppColors.secondaryText
        case .low: AppColors.brightTeal
        case .medium: AppColors.luminousAmber
        case .high: AppColors.crimson
        }
    }
}

/// بيانات إضافية للمهمة (الأولوية حالياً)، مرتبطة بالمعرّف.
@Model
final class TaskMeta {
    var id: UUID = UUID()
    var taskID: UUID = UUID()
    var priorityRaw: Int = 0

    init(taskID: UUID, priorityRaw: Int = 0) {
        self.id = UUID()
        self.taskID = taskID
        self.priorityRaw = priorityRaw
    }

    var priority: TaskPriority {
        TaskPriority(rawValue: priorityRaw) ?? .none
    }
}

enum TaskPriorityService {

    static func meta(for taskID: UUID, in context: ModelContext) -> TaskMeta? {
        let id = taskID
        var descriptor = FetchDescriptor<TaskMeta>(predicate: #Predicate { $0.taskID == id })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    static func priority(for taskID: UUID, in context: ModelContext) -> TaskPriority {
        meta(for: taskID, in: context)?.priority ?? .none
    }

    /// يضبط الأولوية. «بدون» تحذف الصف بدل تخزينه.
    static func set(_ priority: TaskPriority, for taskID: UUID, in context: ModelContext) {
        let existing = meta(for: taskID, in: context)
        if priority == .none {
            if let existing { context.delete(existing) }
            return
        }
        if let existing {
            existing.priorityRaw = priority.rawValue
        } else {
            context.insert(TaskMeta(taskID: taskID, priorityRaw: priority.rawValue))
        }
    }

    static func remove(for taskID: UUID, in context: ModelContext) {
        if let existing = meta(for: taskID, in: context) {
            context.delete(existing)
        }
    }
}
