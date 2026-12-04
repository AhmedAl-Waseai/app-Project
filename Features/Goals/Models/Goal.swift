import Foundation
import SwiftData

enum GoalStatus: String, CaseIterable, Identifiable {
    case active
    case paused
    case completed
    case archived

    var id: String { rawValue }

    var title: String {
        switch self {
        case .active:    "نشط"
        case .paused:    "متوقف"
        case .completed: "مكتمل"
        case .archived:  "مؤرشف"
        }
    }
}

/// هدف طويل المدى تُشتق نسبته من المهام المرتبطة به، والمعالم، والأهداف القابلة للقياس، والعادات المرتبطة.
///
/// لا يحمل `Goal` علاقة مباشرة بـ `DailyTask`؛ الربط يتم عبر `GoalTaskLink`
/// حتى لا تتغيّر بنية `DailyTask` أو بيانات المهام الحالية أثناء الترحيل.
@Model
final class Goal {
    var id: UUID = UUID()
    var title: String = ""
    var details: String = ""
    var targetDate: Date? = nil
    var createdAt: Date = Date.now
    var statusRaw: String = GoalStatus.active.rawValue
    var completedAt: Date? = nil

    init(
        title: String,
        details: String = "",
        targetDate: Date? = nil,
        createdAt: Date = .now
    ) {
        self.title = title
        self.details = details
        self.targetDate = targetDate
        self.createdAt = createdAt
    }

    var status: GoalStatus {
        get { GoalStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    var isCompleted: Bool { status == .completed }
    var isPaused: Bool { status == .paused }
    var isArchived: Bool { status == .archived }
}
