# PERSONAL OS 2 — PHASE 3E: Weekly Review Integration

## 1. ما تم تكامله في `WeeklyReviewEngine.swift`
- **تمريرة واحدة للعادات والتعافي**: يقوم `WeeklyReviewEngine.analyze(startDay:endDay:...)` بتشغيل `HabitRecoveryCoordinator.evaluateAll(...)` مرة واحدة فقط لكل تحليل أسبوعي، ثم يمرر `habitSnapshots` إلى:
  - `buildHabitSection(...)`
  - `buildGoalSection(...)` (ومنها إلى `GoalIntelligenceEngine.analyze`)
  - `buildRecoveryAndBalanceSection(...)`
- **منع تكرار الحسابات**: لم يعد قسم التعافي والتوازن يعيد استدعاء `HabitRecoveryEngine.analyze` لكل عادة بعد أن تم تقييمها في `buildHabitSection`.
- **تكافؤ الفترات في المقارنة**: يستمر `compare(...)` في رفض المقارنات غير المتكافئة (< 3 أيام للأسبوع الجزئي أو اختلاف عدد الأيام) لحماية دقة الأرقام.
- **محول التوصيات الموحد**: تمت إضافة `WeeklyReviewEngine.unifiedRecommendations(from:observedAt:calendar:)` بمفاتيح `dedupKey` متوافقة مع محركات الأهداف والعادات.
