# PERSONAL OS 2 — PHASE 3H: Presentation Readiness

## 1. طبقة العرض الموحدة (`Core/Intelligence/IntelligencePresentationStore.swift`)
تم إنشاء نماذج عرض خفيفة (`Equatable`, `Sendable`):
- `HabitPresentation`
- `GoalPresentation`
- `DailyPlanPresentation`
- `WeeklyReviewPresentation`

ويديرها `IntelligencePresentationStore` (`@Observable @MainActor`) مع آلية كاش تعتمد على بصمة مدخلات خفيفة (Signature) ودالة `invalidateAll()` بحيث لا تعيد واجهات SwiftUI تشغيل المحركات الثقيلة في كل دورة `body`.

## 2. الواجهات المربوطة دون تغيير الهوية أو التنقل
- `Features/Planner/DailyPlannerView.swift`: ربط `dayPlan` بـ `presentationStore.dailyPlanPresentation(...)`.
- `Features/Analytics/AnalyticsCenterView.swift`: توفير `weeklyReviewPresentation` عبر `presentationStore.weeklyReviewPresentation(...)`.
- `Features/Goals/GoalDetailView.swift`: توفير `goalPresentation` عبر `presentationStore.goalPresentation(...)`.
- `Features/Habits/PerHabitDetailReportView.swift`: توفير `habitPresentation` عبر `presentationStore.habitPresentations(...)`.

تم تسجيل جميع ملفات `Core/Intelligence/*.swift` في `app Project.xcodeproj/project.xcproj` تحت مجموعة `Core/Intelligence` وعضوية هدف `"app Project/compile-sources"`.
