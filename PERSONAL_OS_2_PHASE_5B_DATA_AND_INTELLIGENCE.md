# Personal OS 2 — Phase 5B: Data Flow & Intelligence Integration

## 1. مبدأ عدم تكرار المنطق
لم يتم إنشاء أي Intelligence Engine جديد؛ بل تم بناء طبقة التكييف للعرض `DashboardPresentationBuilder` (`Features/Dashboard/DashboardPresentation.swift`) لاستهلاك مخرجات المحركات الموحدة عبر `IntelligencePresentationStore`:
- `store.habitPresentations(...)` -> يستدعي `HabitRecoveryCoordinator.evaluateAll(...)` مرة واحدة.
- `store.dailyPlanPresentation(...)` -> يستدعي `DailyPlannerEngine.buildDayPlan(...)` و`DailyPlannerEngine.analyzeDay(...)` و`DailyPlannerEngine.unifiedRecommendations(...)`.
- `store.goalPresentation(...)` -> يستدعي `GoalIntelligenceEngine.analyze(...)` و`forecast(...)` و`unifiedRecommendations(...)`.
- `store.weeklyReviewPresentation(...)` -> يستدعي `WeeklyReviewEngine.analyze(...)` عند يوم المراجعة الأسبوعية فقط.

## 2. التوصية الأساسية الواحدة (`RecommendationAggregator`)
- تُجمع التوصيات من المخطط اليومي، وتعافي العادات (مع استثناء أيام الراحة والعادات المتوقفة مؤقتًا)، وأقرب هدف، والمراجعة الأسبوعية.
- تُستبعد التوصيات التي تجاهلها المستخدم لليوم عبر `DashboardRecommendationDismissalStore`.
- يُمرر الباقي إلى `RecommendationAggregator.aggregate(..., for: .dashboard, asOf: now, maxCount: 3)`.
- لا تُعرض إلا التوصية الأولى إذا كانت `priority == .primary` و`dataSufficiency != .insufficient`.

## 3. الحالات التكيفية الأربع (`DashboardAdaptiveState`)
1. **`emptyStart`**: عند خلو العادات والمهام والأهداف (`habits.isEmpty && tasks.isEmpty && goals.isEmpty`). تعرض `DashboardEmptyLaunchpad` من 3 خطوات بدون `0/0` أو توصيات مصطنعة.
2. **`busyDay`**: عند تفعيل `busyDayKey == today` أو عندما يكون حمل اليوم `.heavy` أو `.overloaded` في `DailyPlannerEngine`. تعرض النسخ المصغرة للعادات (`minimumText`) ومقترح `DailyPlannerEngine.rebalanceDay(...)` كإجراء اختياري فقط (`isAutomaticMutation == false`).
3. **`endOfDay`**: تحترم `quietHoursEnabled` + `quietStartMinutes` أو نافذة ما قبل النوم في `SleepSchedule` (مع مسار احتياطي بعد 8:00 مساءً عند عدم الضبط). تعرض ملخص ما أُنجز ومرشحي التأجيل للغد دون نقل تلقائي.
4. **`normalDay`**: الوضع الافتراضي المتوازن خلال اليوم.

## 4. فصل المقاييس والخصوصية
- **فصل التقدم**: `habitProgress` و`taskProgress` و`plannedProgress` مستقلة تمامًا؛ وعادات الراحة/المؤقتة تُحسب في `restOrPausedHabitsCount`.
- **الأهداف**: `directActualProgress` منفصل صراحةً عن `supportLinkedTasksDone/Total` و`supportHabitsNeedingRecovery`، ولا تُدرج الأهداف في `topPriorities`.
- **المالية**: تتحقق `buildFinanceGlimpse` من `financePrivacyLockEnabled` و`financeHideAmounts` وتخفي الأرقام (`••••`) عند التفعيل.
- **الأداء والكاش**: يعتمد `DashboardView` على `snapshotFingerprint` مع `.task(id:)` لإعادة البناء فقط عند تغيّر المدخلات الفعلية.
