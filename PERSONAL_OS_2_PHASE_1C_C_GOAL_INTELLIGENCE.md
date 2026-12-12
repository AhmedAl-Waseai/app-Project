# Personal OS 2.0 — Phase 1C-C: Goal Intelligence Engine

## 1. الوضع السابق
كان `GoalIntelligenceEngine.swift` يقتصر على:
- حساب نسبة مركبة واحدة (`weightedFraction`) تدمج الهدف الرقمي والمعالم والمهام والعادات عبر `GoalIntelligenceStore` (`personalos.goals.weights.v1`).
- دالة `forecast(...)` لحساب سرعة يومية وتوقع تاريخ الإتمام، لكنها كانت:
  - تخلط بين إنجاز المهام الداعمة أو العادات وبين التقدم الحقيقي في نتيجة الهدف.
  - لا تميّز بين `overdue` و`stalled` و`paused` و`notStarted` و`behindSchedule`.
  - تُصدر توقعات زمنية حتى مع عمر قصير جداً للهدف أو بيانات غير كافية.
  - لا تستفيد من `ActivityLedgerPersistence` أو `HabitSmartEngine` / `HabitRecoveryEngine` ولا تصدر توصيات مفسرة.

## 2. المعمارية الجديدة
وُسّع `Features/Goals/Logic/GoalIntelligenceEngine.swift` ليضم محللاً حتمياً للقراءة فقط (`GoalIntelligenceEngine.analyze(...)`) يُرجع `GoalIntelligenceReport` دون تعديل `AppSchema` أو إنشاء مخازن موازية، مع الإبقاء على الدوال السابقة (`weightedFraction`, `forecast`, `GoalIntelligenceStore`) متوافقة رجعياً.

## 3. حالات الأهداف وترتيب الأولوية (`GoalHealthState`)
تُقيَّم الحالات غير المتداخلة بالترتيب التالي:
1. `completed`: `goal.isCompleted == true` (لا يتحقق تلقائياً بإكمال المهام).
2. `paused`: `goal.isPaused || goal.isArchived` (الهدف المتوقف لا يُصنَّف متعثراً أو متأخراً).
3. `overdue`: `goal.isTargetOverdue(asOf:now)` (تجاوز الموعد النهائي).
4. `insufficientData`: غياب معايير القياس والموعد والنشاط المرتبط.
5. `stalled`: غياب التقدم والنشاط المرتبط لمدة `>= 14` يوماً (لا يُفعَّل بالانقطاع القصير).
6. `notStarted`: عدم وجود تقدم أو نشاط مسجل بعد (أو `behindSchedule` إذا مضى `>= 7` أيام وتجاوز التقدم الزمني المتوقع 30٪).
7. `behindSchedule`: فجوة `> 20%` بين `expectedProgress` و`actualProgress`.
8. `atRisk`: فجوة مبكرة (`8%..20%`) أو مهام متأخرة أو عادات داعمة متعثرة أو ركود `7..13` يوماً.
9. `onTrack`: التقدم يسير بصورة متوافقة مع الخطة.

## 4. قياس التقدم والمؤشرات والتوقعات
- **فصل النتيجة عن الدعم**: `actualProgress: Double?` يُحسب فقط من القياس المباشر (`NumericTarget` أو `Milestones` بأوزانها أو حالة إكمال الهدف)، بينما تبقى المهام (`TaskSupportSummary`) والعادات (`HabitSupportSummary`) إشارات دعم منفصلة.
- **أوزان المراحل غير المتساوية**: يدعم المحرك `milestoneWeights: [UUID: Double]` لتسعير المراحل بأوزان متفاوتة دون تعديل `GoalMilestone` أو `AppSchema`.
- **حارس التوقعات**: لا تُحسب `progressVelocity` ولا `estimatedCompletionDate` إلا عند توافر تقدم فعلي (`> 0.02`) وعمر `>= 3` أيام وبيانات كافية (`>= 2` نقاط تاريخية أو تقدم `>= 15%`).
- **المؤشرات**: `DeadlineRisk`, `GoalHealth`, `GoalMomentum`, `ProgressConsistency`، وجميعها موسومة بـ `isHeuristicEstimate = true`.

## 5. أنواع الأهداف المدعومة وما لا يدعمه النموذج الحالي
- **المدعوم حالياً**: `numericTarget`, `milestoneBased`, `habitSupported`, `taskSupported`, `completionBased`.
- **فجوات النموذج الحالي (مقترحة مستقبلاً دون تعديل Schema الآن)**:
  - `GoalMilestone` لا يحتوي على `weight` أو `dueDate` محفوظين في SwiftData/Codable.
  - `DailyTask` يملك `day: Date` غير اختياري، لذا `withoutDueDateCount = 0` دائماً في المخطط الحالي.
  - `Goal` لا يملك حقل `startDate` منفصل عن `createdAt`.

## 6. قواعد التوصيات (`GoalActionRecommendation`)
توصيات اختيارية لا تُنفَّذ تلقائياً، ومربوطة بأدلة (`evidence`) ومستوى ثقة (`confidence`) وأساس (`observedUserData` / `designHeuristic`)، ولا تقترح تقليل الأهداف النشطة (`reduceActiveGoalLoad`) إلا عند تزامن `>= 5` أهداف نشطة مع تعثر الهدف ووجود مهام متأخرة أو عادات متعثرة.

## 7. مصادر البيانات ومنع التكرار
- يقرأ المحرك من: `Goal`, `GoalTaskLink`, `GoalRoutinePersistence`, `GoalLinkService`, `DomainRelationshipService`, `HabitSmartEngine`, `HabitRecoveryEngine`, `LibraryPersistence`, `LearningKnowledgeStore`, `WellbeingIntelligenceEngine`, و`ActivityLedgerPersistence` (مع إزالة تكرار `ActivityEvent` عبر `eventKey`).

## 8. الاختبارات المضافة ونتائج التحقق
أُضيفت 18 حالة اختبار (`testPhase1CC_*`) في `Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift`.
- **ما تم تشغيله**: فحص الصياغة النحوية عبر `swiftc -parse` ونجح برمز خروج `0`.
- **ما لم يُشغَّل**: اختبارات `xcodebuild test` لم تُشغَّل عبر CLI لعدم توفر Xcode الكامل (`xcode-select -p` يشير إلى `/Library/Developer/CommandLineTools`)؛ يلزم تشغيلها في Xcode (`Cmd + U`).

## 9. المخاطر والقرارات المؤجلة
- ربط `GoalIntelligenceReport` بواجهات `GoalDetailView` و`GoalsView` مؤجل لمرحلة الواجهات.
- تخزين أوزان المراحل المخصصة في `GoalIntelligenceStore` أو `AppSchema` مؤجل لحين الحاجة في الواجهة.
