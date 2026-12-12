# Personal OS 2 — Today Page Regression, Adhkar & Layout Tests
## تقرير اختبارات التحقق (XCTest)

- **ملف الاختبارات:** `Tests/PersonalOSTests/Phase5BDashboardTests.swift`

---

## 1. الاختبارات المضافة والمغطاة

### أ. اختبارات Regression لاستعادة الميزات المفقودة
1. `testRestoredMomentumScoreAndWeeklyRhythmAreComputedFromActiveHabitsAndTasks`:
   - تتحقق من حساب `avgMomentumScore` للـ 7 أيام، ووجود 7 نقاط في `weeklyRhythm` (مع `isToday == true` لليوم الأخير)، وحساب `weeklyCompletionPercent`.
2. `testRestoredDeadlinesSummaryCountsOverdueAndUpcomingTasks`:
   - تتحقق من عدّ المهام المتأخرة (`overdueTasksCount`) والقادمة خلال 7 أيام (`upcomingDeadlinesCount`) وترتيب `upcomingDeadlineTasks`.
3. `testGoalGlimpseIncludesPendingLinkedTasksWhileKeepingDirectProgressSeparate`:
   - تتحقق من وجود `pendingLinkedTasks` لإكمالها مباشرًة من بطاقة الهدف مع بقاء `directActualProgress == nil` دون خلط إشارات الدعم بالتقدم المباشر.

### ب. اختبارات تفاعل الأذكار ومنع التكرار
4. `testAdhkarHabitDetectionMatchesArabicNamesAndExecutionMode`:
   - تتحقق من تمييز `AdhkarPeriod.isAdhkarHabit` و`matchingHabitName` لعادات أذكار الصباح والمساء دون الخلط مع العادات العادية.
5. `testResolvingAdhkarPeriodDoesNotCompleteHabitOrAwardXP`:
   - تتحقق من أن مجرد فتح/تحديد فترة الأذكار لا يكمّل العادة ولا يضيف نقاط XP.

### ج. اختبارات التخطيط والذكاء وخصوصية المالية
6. `testFinanceQuickNetVisibleWhenUnlocked` (بالإضافة لاختبارات الحالات التكيفية الأربع، إخفاء التوصية ليوم واحد، قفل خصوصية المالية، وإبطال الكاش في `Phase5BDashboardTests`).

---

## 2. حالة التحقق الفعلي

- **فحص الصياغة البرمجية (`xcrun swiftc -parse`):** تم بنجاح (`exit_code: 0`) على جميع ملفات لوحة اليوم السبعة وملف `Phase5BDashboardTests.swift`.
- **بناء Xcode (`Cmd + B`) وتشغيل الاختبارات (`Cmd + U`):** لم يُنفّذا داخل هذه البيئة لأن `xcode-select` يشير إلى `CommandLineTools` وليس إلى `Xcode.app`؛ يجب تشغيل `Cmd + B` و`Cmd + U` في Xcode على جهازك للتأكد النهائي من النجاح الكامل.
