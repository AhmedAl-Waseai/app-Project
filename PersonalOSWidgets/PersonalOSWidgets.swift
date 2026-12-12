import WidgetKit
import SwiftUI

/// حزمة الودجتات الخمس لـ Personal OS (هدف الودجت فقط).
@main
struct PersonalOSWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        TasksWidget()
        GoalWidget()
        AdhkarWidget()
        ReadingWidget()
    }
}
