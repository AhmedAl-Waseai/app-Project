# Personal OS 2 — Phase 5B: Test Report

## 1. التحقق الآلي المنفّذ
- **فحص الصياغة النحوية (`swiftc -parse`)**:
  - تم تشغيل `swiftc -parse` على جميع الملفات الجديدة والمعدّلة في Phase 5B (8 ملفات Swift)، والنتيجة: `exit_code: 0` بدون أخطاء صياغية.
- **تسجيل المشروع (`project.xcproj`)**:
  - تم تسجيل `DashboardPresentation.swift`، ومكونات `Features/Dashboard/Components/*.swift` الأربعة في هدف `app Project/compile-sources`، وتسجيل `Phase5BDashboardTests.swift` في هدف `PersonalOSTests/compile-sources`.

## 2. تغطية اختبارات `Phase5BDashboardTests.swift`
1. **الحالات التكيفية الأربع**:
   - `testEmptyStartStateProducesNoFabricatedRecommendations`: التحقق من `.emptyStart` وعدم توليد توصيات مصطنعة.
   - `testNormalDayStateDuringMidday`: التحقق من `.normalDay` وفصل العادات والمهام.
   - `testBusyDayStateUsesMinimumVersionsAndSurfacesOptionalRebalanceWithoutAutoMutation`: التحقق من `.busyDay` والنسخ المصغّرة ومقترح التخفيف الاختياري دون تعديل تلقائي على المهام.
   - `testEndOfDayRespectsConfiguredQuietHoursAndOffersOptionalDeferral`: التحقق من `.endOfDay` واحترام `quietHoursEnabled` وظهور مرشحي التأجيل دون نقل تلقائي.
2. **فصل التقدم والعادات والمهام والأهداف**:
   - `testGoalDirectProgressIsSeparatedFromLinkedTasksSupportSignals`: التحقق من عدم احتساب المهام المكتملة المرتبطة كتقدم مباشر للهدف، وعدم إدراج الأهداف كمهام في الأولويات.
   - `testRestDayHabitsAreCountedSeparatelyWithoutGeneratingAlerts`: التحقق من احتساب عادات أيام الراحة في `restOrPausedHabitsCount`.
3. **التوصيات والخصوصية والكاش**:
   - `testRecommendationDismissalPersistsForTodayOnly`: التحقق من تجاهل التوصية لليوم الحالي فقط.
   - `testFinancePrivacyLockMasksAmountsInDashboardGlimpse`: التحقق من إخفاء الأرقام المالية عند تفعيل القفل أو الإخفاء.
   - `testPresentationStoreInvalidationRefreshesCachedState`: التحقق من تحديث الكاش بعد `invalidateAll()`.

## 3. ما يلزم تشغيله في Xcode
- تشغيل البناء الكامل (`Cmd + B`) والاختبارات (`Cmd + U`) في Xcode للتحقق من الربط الكامل بين الأهداف على macOS وiOS Simulator.
