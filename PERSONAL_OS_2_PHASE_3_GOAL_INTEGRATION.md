# PERSONAL OS 2 — PHASE 3D: Goal Intelligence Integration

## 1. ما تم تكامله في `GoalIntelligenceEngine.swift`
- **استهلاك `HabitRecoveryCoordinator`**: تم تحديث `GoalIntelligenceEngine.analyze(...)` لقبول `habitSnapshots: [UUID: HabitGuidanceSnapshot]? = nil` وتمريره من المحركات المستهلكة (`WeeklyReviewEngine` و`DailyPlannerEngine` و`IntelligencePresentationStore`)، مع Fallback تلقائي إلى `HabitRecoveryCoordinator.evaluate` عند الاستدعاء المباشر.
- **الفصل الصارم بين التقدم الفعلي والإشارات الداعمة**: تظل `actualProgress` محصورة في التقدم القابل للقياس (الهدف الرقمي أو المراحل أو الإكمال المباشر)، ولا تُضاف المهام أو العادات الداعمة إليها لتفادي تضخيم نسبة الإنجاز.
- **حماية التوقعات عند نقص البيانات**: `hasSufficientDataForForecast` يتحقق من `actual > 0.02` و`elapsedDays >= 3` وتوفر أحداث كافية قبل إصدار `progressVelocity` أو `estimatedCompletionDate`.
- **محول التوصيات الموحد**: تمت إضافة `GoalIntelligenceEngine.unifiedRecommendations(from:observedAt:calendar:)` لتحويل توصيات الهدف إلى `UnifiedRecommendation` عبر `RecommendationAggregator`.
