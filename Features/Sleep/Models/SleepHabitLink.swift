import Foundation
import SwiftData

/// دور العادة المرتبطة بالنوم (اختياري بالكامل ولا يُفرض على المستخدم).
nonisolated enum SleepHabitRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case windDown
    case earlyWake
    case morningRoutine
    case sleepRelated

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .windDown:       return isEnglish ? "Wind-down Routine" : "روتين ما قبل النوم"
        case .earlyWake:      return isEnglish ? "Early Wake-up" : "الاستيقاظ المبكر"
        case .morningRoutine: return isEnglish ? "Morning Routine" : "العادات الصباحية"
        case .sleepRelated:   return isEnglish ? "Sleep-related Habit" : "عادة مرتبطة بالنوم"
        }
    }

    var systemImage: String {
        switch self {
        case .windDown:       return "moon.stars.fill"
        case .earlyWake:      return "sunrise.fill"
        case .morningRoutine: return "sun.max.fill"
        case .sleepRelated:   return "bed.double.fill"
        }
    }
}

/// ربط اختياري بين عادة قائمة وجدول النوم.
@Model
final class SleepHabitLink {
    var id: UUID = UUID()
    var habitID: UUID = UUID()
    var roleRaw: String = SleepHabitRole.sleepRelated.rawValue
    var createdAt: Date = Date.now

    init(
        id: UUID = UUID(),
        habitID: UUID,
        role: SleepHabitRole = .sleepRelated,
        createdAt: Date = .now
    ) {
        self.id = id
        self.habitID = habitID
        self.roleRaw = role.rawValue
        self.createdAt = createdAt
    }

    var role: SleepHabitRole {
        get { SleepHabitRole(rawValue: roleRaw) ?? .sleepRelated }
        set { roleRaw = newValue.rawValue }
    }
}
