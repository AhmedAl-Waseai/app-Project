import Foundation

/// معرفات أنواع الودجت المشتركة بين التطبيق وامتداد الودجت (`PersonalOSWidgetsExtension`).
/// فعّل Target Membership لهذا الملف في الهدفين (`app Project` و`PersonalOSWidgetsExtension`)
/// لضمان تطابق `reloadTimelines(ofKind:)` مع `kind` كل ودجت حرفياً.
nonisolated enum WidgetKinds {
    static let today = "PersonalOSToday"
    static let tasks = "PersonalOSTasks"
    static let goal = "PersonalOSGoal"
    static let adhkar = "PersonalOSAdhkar"
    static let reading = "PersonalOSReading"

    static let all: [String] = [today, tasks, goal, adhkar, reading]
}
