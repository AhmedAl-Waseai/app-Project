# Personal OS 2.0 — Phase 1D: Daily Planner Engine

## 1. الوضع السابق قبل المرحلة 1D
- كان [`Features/Planner/DailyPlannerEngine.swift`](Features/Planner/DailyPlannerEngine.swift) يقتصر على طبقة Phase 4 الأساسية (`buildDayPlan`, `detectConflicts`, `buildMonthCalendar`, `scheduleTask`, `unscheduleTask`) لدمج المهام والعادات ذات الأوقات الثابتة في كتل زمنية بسيطة.
- لم يكن هناك تنسيق موحد يجمع الأهداف والروتين وجلسات التركيز وساعات الهدوء/النوم وحالة التعافي للعادات أو تقييم الحمل اليومي وإعادة التخطيط عند تعطل اليوم.

## 2. المعمارية الحالية
- تم توسيع [`Features/Planner/DailyPlannerEngine.swift`](Features/Planner/DailyPlannerEngine.swift) كمحرك تنسيق تحليلي **للقراءة فقط (Read-Only)** وحتمي، مع الحفاظ التام على جميع واجهات Phase 4 المتوافقة مع [`Features/Planner/DailyPlannerView.swift`](Features/Planner/DailyPlannerView.swift) و[`Tests/PersonalOSTests/Phase4PlannerTests.swift`](Tests/PersonalOSTests/Phase4PlannerTests.swift).
- لا ينشئ المحرك أي نسخ موازية من المهام أو العادات أو الأهداف، ولا يعدّل SwiftData أو XP أو Streak تلقائياً؛ بل يعيد خططاً وتوصيات اختيارية (`isOptionalRecommendation = true`, `isAutomaticMutation = false`).

## 3. مصادر البيانات
- **المهام**: `DailyTask`, `TaskPriority`, `TaskPlanMetaStore` (`reminderMinutes`, `estimatedMinutes`), و`TaskIntelligenceEngine.isBlocked`.
- **العادات والتعافي**: `Habit`, `HabitSmartEngine`, `HabitRecoveryEngine`, و`HabitManagementPersistence`.
- **الأهداف والروابط**: `Goal`, `GoalTaskLink`, `GoalRoutinePersistence`, `DomainRelationshipService`, و`GoalIntelligenceEngine`.
- **الروتين والتركيز والنوم والإعدادات**: `Routine`, `RoutineDayLog`, `WellbeingIntelligenceEngine.loadFocusSessions`, `SleepLog`, `DailyPriorityStore`, و`AppSettingsKeys` (`busyDayKey`, `quietHoursEnabled`, `quietStartMinutes`, `quietEndMinutes`).

## 4. النماذج المستخدمة أو المضافة
- **نماذج Phase 4 المحفوظة**: `PlannerBlockKind`, `PlannerTimeBlock`, `UnscheduledPlannerItem`, `PlannerConflict`, `DayPlanSummary`, `DayCalendarSummary`.
- **نماذج Phase 1D المضافة**:
  - `PlannedItemSourceType`, `PlannedCompletionStatus`, `DailyPlanningStatus`, `DailyWorkloadLevel`.
  - `PlanningPreferences`, `PlanningPreferencesStore`.
  - `PlannedItem`, `PlanningTimeBlock`, `AvailableTimeBreakdown`, `TimeWindowSlot`.
  - `DailyWorkloadAssessment`, `DailyCompletionSummary`, `UnfinishedItemsAnalysis`.
  - `DailyNextBestAction`, `RescheduleSuggestion`, `RebalanceProposal`, `DailyPlanningRecommendation`.
  - `DailyPlan`, `DayAnalysisReport`.

## 5. طريقة بناء الخطة (`buildPlan` & `analyzeDay`)
1. تحميل تفضيلات التخطيط (`PlanningPreferencesStore`) وحالة اليوم المشغول (`busyDayKey`) والأولويات المثبتة (`DailyPriorityStore`).
2. تحليل الأهداف النشطة عبر `GoalIntelligenceEngine` لاختيار أبرز الأهداف (`maxDailyHighlightedGoals = 2`) دون تشتيت.
3. تجميع المهام المستحقة لليوم (أو المتأخرة لليوم الحالي) والعادات المؤهلة لليوم والروتينات المجدولة.
4. فرز العناصر وتحويل العناصر ذات الأوقات الثابتة إلى `PlanningTimeBlock`، وحساب النوافذ الفارغة والوقت الاحتياطي (`AvailableTimeBreakdown`)، ثم تقدير الحمل اليومي (`DailyWorkloadAssessment`) واقتراح الخطوة التالية والتوصيات.

## 6. منطق ترتيب الأولويات
- المهام المحظورة (`isBlocked`) تنخفض أولويتها حتى لا تُقترح كخطوة تنفيذ فورية.
- ترتفع الأولوية بناءً على: التثبيت اليومي (`isPinnedPriority`)، التأخر (`isOverdue`)، مستوى الأولوية (`TaskPriority`)، حالة التعافي للعادة (`HabitRecoveryEngine`)، وارتباط العنصر بأهداف تحتاج انتباهاً عبر `DomainRelationshipService` دون افتراض أن كل مهمة مرتبطة بهدف عاجلة تلقائياً.

## 7. آلية الجدولة الزمنية
- الكتل ذات الأوقات الصريحة (`reminderMinutes` للمهام أو العادات، أو أوقات الروتين الصباحي/المسائي) تُوضع في `timeBlocks` ويُفحص تداخلها عبر `detectSchedulingConflicts`.
- العناصر بدون وقت صريح تبقى في `unscheduledItems` دون إجبار المستخدم على جدول زمني كامل.
- عند طلب جدولة عنصر (`rescheduleItem`)، يبحث المحرك عن أول نافذة فارغة كافية في `freeWindows`، وإلا يقترح الترحيل لليوم التالي.

## 8. تكامل العادات والأهداف والمهام
- يحترم المحرك أيام الراحة، الإيقاف المؤقت (`isPaused`)، والعادات الأسبوعية المرنة (`flexibleWeekly`) التي استوفت هدف الأسبوع بالفعل.
- في أيام الضغط (`isBusyDay`) أو عند دخول العادة في مرحلة التعافي (`HabitRecoveryEngine`)، يبرز النسخة المصغرة (`minimumVersion`) مع صياغة نية تنفيذية (`implementationIntention`) عند توفر `cue`.
- يربط العناصر بالأهداف عبر `DomainRelationshipService` دون اعتبار إنجاز مهمة مساندة إكمالاً للهدف.

## 9. تكامل الروتين والتركيز
- تُضمّن الروتينات المجدولة لليوم مع احتساب المدة المتبقية للخطوات غير المكتملة فقط.
- تبقى مزامنة الخطوات المرتبطة بعادات خاضعة لمسار `ActivityProgressEngine` دون أي تسجيل أحداث مكررة أثناء التخطيط.
- تُحتسب دقائق جلسات التركيز المسجلة اليوم في `plannedFocusDurationMinutes` و`DailyWorkloadAssessment`.

## 10. منطق إعادة التخطيط (`rebalanceDay`)
- يبدأ إعادة التوازن من اللحظة الحالية (`fromMinute`) حتى نهاية اليوم المحمية بساعات الهدوء والنوم.
- يخصم نسبة الوقت الاحتياطي (`bufferRatio`) أولاً، ثم يحتفظ بأعلى العناصر أولوية ضمن المتبقي فقط، ويقترح ترحيل الفائض إلى الغد (`RescheduleSuggestion`) منعاً لتكديس المهام في المساء.

## 11. تحليل الحمل اليومي (`estimateDailyLoad`)
- يميّز بين المدد المعروفة (`plannedKnownMinutes`) والعناصر ذات المدة غير المعروفة (`unknownDurationItemCount`) دون اختراع مدد دقيقة غير موجودة.
- يصنّف الحمل إلى `light`، `balanced`، `heavy`، `overloaded`، أو `insufficientData` مع تتبع عدد التبديلات السياقية (`contextSwitchCount`).

## 12. التوصيات الذكية (`generatePlanningRecommendations`)
- بحد أقصى **3 توصيات** في اليوم (وتوصية `primary` واحدة كحد أقصى).
- كل توصية مدعومة بالسبب والدليل (`supportingEvidence`) والإجراء المقترح، وموسومة كاختيارية (`isOptionalRecommendation = true`) دون تطبيق تلقائي.

## 13. المبادئ السلوكية المستخدمة ومراجعها
- **Implementation Intentions (نيات التنفيذ — Gollwitzer, 1999)**: صياغة ربط السلوك بالمحفز والمكان/الوقت (`عند <cue>: <السلوك>`) عند توفر المحفز الفعلي.
- **حاجز الوقت الاحتياطي (Time Buffer & Planning Fallacy Mitigation — Kahneman & Tversky)**: حجز 20% كهامش أمان افتراضي لتقليل فشل الخطة عند التأخر البسيط.
- **نموذج التعافي المرن (Tiny / Minimum Viable Habit — Fogg, BJ)**: إبراز النسخة المصغرة للعادة أثناء الضغط أو بعد الانقطاع لحماية الاستمرارية دون إحباط.
- **مبادئ تصميمية داخلية (Design Heuristics)**: حد أقصى هدفين بارزين يومياً لتقليل تشتت الانتباه، وحد أقصى 3 توصيات، ومنع تكديس المهام المتأخرة في المساء.

## 14. الاختبارات المضافة
- تمت إضافة **30 اختبار XCTest** (`testPhase1D_01_EmptyDay` حتى `testPhase1D_30_DayKeyAndCalendarTimezoneHandling`) في [`Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift`](Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift) تغطي جميع السيناريوهات الثلاثين المطلوبة في المواصفات.

## 15. نتائج الفحص الساكن
- تم تشغيل `swiftc -parse` على `DailyPlannerEngine.swift`، `DailyPlannerView.swift`، `Phase4PlannerTests.swift`، و`UnifiedSystemIntegrationTests.swift`.
- نظراً لكون `xcode-select -p` مضبوطاً على `/Library/Developer/CommandLineTools`، لم تُشغّل اختبارات `xcodebuild test` من الطرفية.

## 16. القيود والمخاطر
- حسابات الحمل اليومي والخطوة التالية مبنية على قواعد استدلالية (`isHeuristicEstimate = true`) وتعتمد على دقة المدد التقديرية التي يدخلها المستخدم.
- لم تُجرَ أي تعديلات على `AppSchema` أو واجهات المستخدم في هذه المرحلة.

## 17. القرارات المؤجلة
- ربط `rebalanceDay` و`suggestNextAction` وبطاقات التوصيات في واجهة `DailyPlannerView` (مؤجل لمرحلة الواجهات).
- إضافة مزامنة تقويم خارجي (EventKit) أو توسيع نموذج `PlanningPreferences` في SwiftData عند الحاجة مستقبلاً.
