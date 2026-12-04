import Foundation

/// صياغة عربية سليمة للأعداد القليلة والمتوسطة.
enum ArabicCount {
    static func tasks(_ count: Int) -> String {
        switch count {
        case 1: "مهمة واحدة"
        case 2: "مهمتان"
        case 3...10: "\(count) مهام"
        default: "\(count) مهمة"
        }
    }

    static func habits(_ count: Int) -> String {
        switch count {
        case 1: "عادة واحدة"
        case 2: "عادتان"
        case 3...10: "\(count) عادات"
        default: "\(count) عادة"
        }
    }

    static func remainingTasks(_ count: Int) -> String {
        switch count {
        case 0: "لا مهام متبقية"
        case 1: "باقي مهمة واحدة"
        case 2: "باقي مهمتان"
        case 3...10: "باقي \(count) مهام"
        default: "باقي \(count) مهمة"
        }
    }

    static func remainingHabits(_ count: Int) -> String {
        switch count {
        case 0: "لا عادات متبقية"
        case 1: "باقي عادة واحدة"
        case 2: "باقي عادتان"
        case 3...10: "باقي \(count) عادات"
        default: "باقي \(count) عادة"
        }
    }

    static func overdueTasks(_ count: Int) -> String {
        switch count {
        case 1: "مهمة واحدة متأخرة"
        case 2: "مهمتان متأخرتان"
        case 3...10: "\(count) مهام متأخرة"
        default: "\(count) مهمة متأخرة"
        }
    }

    static func streakDays(_ count: Int) -> String {
        switch count {
        case 1: "يوم واحد"
        case 2: "يومان"
        case 3...10: "\(count) أيام"
        default: "\(count) يوماً"
        }
    }
}
