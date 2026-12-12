# PERSONAL OS 2 — PHASE 3F: Daily Planner Integration

## 1. ما تم تكامله في `DailyPlannerEngine.swift`
- **تمريرة واحدة عبر `HabitRecoveryCoordinator`**: يحسب `buildPlan(...)` لقطات العادات والتعافي مرة واحدة عبر `HabitRecoveryCoordinator.evaluateAll(...)`، ويمررها إلى:
  - `GoalIntelligenceEngine.analyze(..., habitSnapshots: habitSnapshots)`
  - `isHabitEligibleForDayPlan(..., snapshot: snap)`
  - حلقة بناء عناصر العادات مع تطبيق النسخة المصغرة تلقائياً في أيام الانشغال أو التعافي.
- **عدم اختراع مدد غير موجودة**: المهام التي لا تملك `estimatedMinutes` في `TaskPlanMetaStore` تحتفظ بـ `estimatedDurationMinutes = nil` و`isDurationEstimated = false` في `PlannedItem`.
- **حماية النوم وساعات الهدوء وإعادة التوازن غير المعدِّلة**: `rebalanceDay(...)` يحترم `effectiveQuietOrSleepWindow` ويضبط `protectedQuietAndSleep = true` و`isAutomaticMutation = false`.
- **التوصيات الموحدة**: تمت إضافة `DailyPlannerEngine.unifiedRecommendations(from:habitSnapshots:goalReports:observedAt:calendar:)` لدمج توصيات المخطط والعادات والأهداف في سياق `.dailyPlan` دون تكرار.
