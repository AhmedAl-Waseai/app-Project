# Personal OS 2 — Phase 3A: Intelligence Integration Audit

**تاريخ التدقيق:** 2026-12-10  
**النطاق:** فحص التكامل الفعلي بين محركات المرحلة الأولى (Phase 1A–1D) ومعمارية البيانات (Phase 2) وطبقة العرض (Views) عبر `macOS` و`iOS`.

---

## 1. ملخص تنفيذي للحالة الحالية

أظهر الفحص المباشر للكود الفعلي أن جميع المحركات التخصصية (Phase 1A–1D) مكتملة ومختبرة على مستوى المنطق والاختبارات، لكنها تعاني من **فجوة تكاملية واضحة في طبقة العرض والتنسيق المشترك**:

1. **فجوة استهلاك الواجهات (UI Consumption Gap):**
   - `WeeklyReviewEngine.analyze` لا يُستدعى في أي شاشة (`0` مستهلكين في `Features/*View*.swift`)؛ إذ تعتمد `AnalyticsCenterView` على `AnalyticsCenterEngine.buildSnapshot` فقط.
   - `DailyPlannerEngine.buildPlan` و`analyzeDay` و`rebalanceDay` و`suggestNextAction` لا تُستدعى في `DailyPlannerView`، التي تكتفي بالواجهة القديمة `buildDayPlan` و`buildMonthCalendar`.
   - `HabitRecoveryEngine.analyze` و`HabitSmartEngine.analyze` لا يُستهلكان في أي واجهة؛ إذ تقرأ `PerHabitDetailReportView` و`HabitsView` من `HabitSmartPersistence` و`BadHabitRecoveryPersistence` مباشرة.
   - `GoalIntelligenceEngine.analyze` لا يُستهلك في `GoalsView` أو `GoalDetailView` (تستهلكان فقط `weightedFraction` و`forecast`).
2. **تكرار الحساب داخل `body` (View Body Re-computation):**
   - عدة واجهات (`AnalyticsCenterView`، `DailyPlannerView`، `GoalDetailView`، `GoalsView`، `DashboardView`، `WellbeingCenterView`، `PerHabitDetailReportView`) تستدعي دوال المحركات أو تقرأ `UserDefaults` داخل خصائص محسوبة (`computed properties`) يُعاد تقييمها عدة مرات في كل تمريرة `body`.
3. **غياب نظام التوصيات الموحد (Fragmented Recommendations):**
   - توجد 4 نماذج توصيات منفصلة: `HabitSmartEngine.HabitImprovementSuggestion`، `HabitRecoveryEngine.RecoveryPlan`، `GoalIntelligenceEngine.GoalActionRecommendation`، `WeeklyReviewEngine.WeeklyRecommendation`، `DailyPlannerEngine.DailyPlanningRecommendation`، إضافة إلى `AnalyticsCenterEngine.ReviewSuggestion`.
   - لا يوجد معرّف موحد أو آلية منع تكرار (Deduplication) أو سقف موحد حسب السياق.
4. **تكرار التحليل بين المحركات:**
   - استدعاء `HabitRecoveryEngine.analyze(habit:...)` دون تمرير `smartReport` يعيد تشغيل `HabitSmartEngine.analyze`، كما أن استدعاء كل محرك على حدة داخل المخطط أو المراجعة يكرر تحليل نفس العادات والأهداف.

---

## 2. جدول فحص المحركات الإلزامي (Engine Integration Matrix)

| Engine | Current State | Consumers | Missing Integration | Required Action |
| :--- | :--- | :--- | :--- | :--- |
| `ActivityProgressEngine` | مكتمل ونشط (SSOT للتعديل وسجل الأحداث) | `DashboardView`, `DailyPlannerView`, `HabitsView`, `GoalsView`, `GoalDetailView`, `SleepView`, `AdhkarView`, `FocusTimerView`, `WeeklyReviewEngine` | بعض تعديلات الأهداف/العادات في `GoalDetailView` و`PerHabitDetailReportView` تقرأ/تحدّث `Persistence` مباشرة؛ لا توجد قناة تحديث موحدة للعرض | الإبقاء عليه كـ SSOT للتعديل وتوحيد القراءة العرضية عبر طبقة Presentation |
| `DomainRelationshipService` | مكتمل ونشط (ربط Many-to-Many وتنظيف الأيتام) | `GoalIntelligenceEngine`, `DailyPlannerEngine`, `BackupService` | الواجهات (`GoalsView`, `GoalDetailView`) ما زالت تقرأ `GoalLinkService` و`GoalRoutinePersistence.extendedData` مباشرة في `body` | استهلاك العلاقات والملخصات عبر `GoalPresentation` و`DailyPlanPresentation` |
| `HabitSmartEngine` | مكتمل (Phase 1C-A): `analyze`, `resolveScheduleProfile`, `computeConsistency`, `assessMaturity`, `generateSuggestions` + دوال إرثية | `HabitRecoveryEngine`, `GoalIntelligenceEngine`, `WeeklyReviewEngine`, `DailyPlannerEngine`, `DashboardView` (إرثي), `HabitReportView` (إرثي) | تقرير `analyze(...)` الكامل غير مستهلك في أي واجهة؛ `PerHabitDetailReportView` لا تعرض النضج أو الاقتراحات الذكية | توحيد الاستهلاك عبر `HabitRecoveryCoordinator` (3C) و`HabitPresentation` (3H) |
| `HabitRecoveryEngine` | مكتمل (Phase 1C-B): `analyze`, `habitsNeedingRecovery`, خطط عودة ومقاييس | `GoalIntelligenceEngine`, `WeeklyReviewEngine`, `DailyPlannerEngine` | لا يوجد أي مستهلك في طبقة العرض؛ لا يوجد جسر مع نظام توصيات موحد | توحيد التنفيذ مع `HabitSmartEngine` في `HabitRecoveryCoordinator` (3C) وتحويل خطط التعافي لتوصيات موحدة (3G) |
| `GoalIntelligenceEngine` | مكتمل (Phase 1C-C): `analyze` + `weightedFraction` و`forecast` | `WeeklyReviewEngine`, `DailyPlannerEngine`, `GoalsView` (جزئي), `GoalDetailView` (جزئي), `AnalyticsCenterEngine` (جزئي) | تقرير `analyze(...)` الكامل (`GoalHealthState`, `GoalHealth`, `GoalMomentum`, `recommendations`) غير مستهلك في الواجهات؛ إعادة حساب في `body` | ربطه بـ `HabitRecoveryCoordinator` (3D)، تصدير التوصيات للنظام الموحد (3G)، وبناء `GoalPresentation` (3H) |
| `WeeklyReviewEngine` | مكتمل (Phase 1C-D): `analyze`, `compare` | اختبارات `UnifiedSystemIntegrationTests` فقط | لا يُستدعى في `AnalyticsCenterView` أو `AnalyticsCenterEngine`؛ توصياته منفصلة عن التوصيات الموحدة | دمجه مع `HabitRecoveryCoordinator` والتوصيات الموحدة (3E, 3G) وعرضه عبر `WeeklyReviewPresentation` (3H) |
| `DailyPlannerEngine` | مكتمل (Phase 1D): `buildPlan`, `analyzeDay`, `rebalanceDay`, `suggestNextAction` + دوال إرثية | `DailyPlannerView` (يستدعي `buildDayPlan` و`buildMonthCalendar` فقط) | محرك 1D (`buildPlan`, `analyzeDay`, `rebalanceDay`) غير موصول بـ `DailyPlannerView`؛ إعادة حساب متكررة في `body` | ربطه بـ `HabitRecoveryCoordinator` والتوصيات الموحدة (3F, 3G) وبناء `DailyPlanPresentation` (3H) |
| `AnalyticsCenterEngine` | مكتمل ونشط (لقطات يوم/أسبوع/شهر/سنة + `WeeklyReviewEntry`) | `AnalyticsCenterView` | يكرر حساب التزام العادات والمهام واقتراحات المراجعة بشكل منفصل عن `WeeklyReviewEngine` | الإبقاء عليه للنطاقات غير الأسبوعية وحفظ المراجعات، وربط لقطة الأسبوع بـ `WeeklyReviewEngine` |
| `SleepAnalyticsService` & `SleepInsightsEngine` | مكتملان ونشطان | `SleepView`, `SleepChartsView`, `DashboardView`, `HabitReportView`, `WeeklyReviewEngine` | استدعاءات متكررة لـ `summarize` داخل `body` في عدة شاشات | تمرير الإشارات الجاهزة عبر طبقة العرض دون إعادة حساب في `body` |
| `WellbeingIntelligenceEngine` | مكتمل ونشط (جلسات التركيز وأنماط النوم) | `WellbeingCenterView`, `WeeklyReviewEngine`, `DailyPlannerEngine`, `GoalIntelligenceEngine` | `WellbeingCenterView` يعيد حساب الأنماط والرؤى داخل `body` | توفير لقطة عرض مخزنة مؤقتاً في Presentation Readiness |
| `TaskIntelligenceEngine` | مكتمل ونشط (الاعتماديات، المهام المحظورة، المهام الفرعية) | `DailyPlannerEngine`, `DailyTasksView` | إشارات المهام المحظورة غير ظاهرة بشكل موحد في التوصيات المشتركة | عكس المهام المحظورة/المتأخرة في `GoalIntelligenceEngine` و`DailyPlannerEngine` |

---

## 3. نقاط الضعف المكتشفة في البنية الحالية

1. **بنية المشروع (`app Project.xcodeproj/project.xcproj`):**
   - المشروع يستخدم قائمة ملفات صريحة (`"kind": "group"`) في `project.xcproj` (وليس مجلدات متزامنة تلقائياً). لذا أي ملف Swift جديد يُضاف في Phase 3 يجب تسجيله بدقة في `project.xcproj` مع الحفاظ على صيغة الملف الصالحة.
2. **تعدد استدعاءات القراءة في الواجهات:**
   - مثال واضح في `AnalyticsCenterView.swift`: الخاصية المحسوبة `snapshot` تستدعي `AnalyticsCenterEngine.buildSnapshot(...)` في كل مرة يُقرأ فيها `snapshot` داخل `body`.
   - مثال في `DailyPlannerView.swift`: `dayPlan` و`monthSummaries` يعيدان تشغيل المحرك في كل إعادة رسم.
   - مثال في `GoalDetailView.swift`: `combinedFraction` و`forecast` يستدعيان `GoalIntelligenceEngine` في كل قراءة داخل `body`.
3. **تضارب التوصيات المحتمل:**
   - عند تعثر عادة مرتبطة بهدف متعثر ضمن أسبوع مزدحم، قد يولّد كل من `HabitSmartEngine` و`HabitRecoveryEngine` و`GoalIntelligenceEngine` و`WeeklyReviewEngine` و`DailyPlannerEngine` توصية حول نفس الكيان بصياغات مختلفة دون إزالة التكرار.

---

## 4. قرارات التصميم المعتمدة للانتقال إلى Phase 3B–3H

1. **الحفاظ على المحركات المتخصصة كما هي دون دمجها في محرك عملاق:** سننشئ طبقة تنسيق خفيفة (`Core/Intelligence/`) تضم:
   - `UnifiedRecommendation.swift` (نموذج التوصية الموحد + `RecommendationAggregator` لإزالة التكرار والترتيب والسقف).
   - `HabitRecoveryCoordinator.swift` (تنسيق تحليل `HabitSmartEngine` + `HabitRecoveryEngine` في تمريرة واحدة).
   - `IntelligencePresentationStore.swift` (طبقة الجاهزية للعرض `@Observable @MainActor` + نماذج العرض الخفيفة `DailyPlanPresentation`, `HabitPresentation`, `GoalPresentation`, `WeeklyReviewPresentation`).
2. **عدم تعديل `AppSchema` أو صيغة النسخ الاحتياطي:** جميع نماذج Phase 3 هي نماذج مشتقة للقراءة فقط في الذاكرة.
3. **حفظ التوافق الرجعي الكامل:** الإبقاء على الدوال الحالية في كل المحركات حتى لا تتأثر أي شاشة أو اختبار قائم.
