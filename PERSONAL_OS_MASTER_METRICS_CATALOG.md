# PERSONAL OS — MASTER METRICS CATALOG
## كتالوج المؤشرات والمعادلات الموحد (Reporting & Analytics Specification)

---

## 1. المبدأ الحاكم للدقة التحليلية

كل رقم يظهر في `DashboardView` أو `HabitReportView` أو `SleepView` أو `FinanceView` أو `WeeklyReview` أو `PersonalOSWidgets` يجب أن يتبع **تعريفاً واحداً ومعادلة واحدة موثقة**، دون خلط بين البيانات المؤكدة والمتوقعة، ودون احتساب العادات المؤرشفة في التزام اليوم.

---

## 2. جدول المؤشرات الموحد عبر المجالات الـ 8

| المجال | اسم المؤشر | المعادلة الدقيقة (Formula) | مصدر البيانات الفعلي | استثناءات وحالات حدّية |
|---|---|---|---|---|
| **Habits** | **التزام اليوم (`dailyProgress`)** | `done / total` للعادات **غير المؤرشفة** المجدولة في `DayKey` عبر `HabitSchedulePeriod` | `Habit.logs` + `HabitProgressEntry` + `HabitManagementPersistence.isArchived` | العادات المؤرشفة مستبعدة في كل من لوحة التحكم و`HabitReport` (تم التحقق في `Phase12BackupAndCountsTests`). |
| **Habits** | **السلسلة الحالية (`currentStreak`)** | عدد الأيام المجدولة المتتالية المكتملة رجوعاً من `today` (أو آخر يوم مجدول مكتمل قبل اليوم إذا لم ينتهِ اليوم بعد) | `Habit.logs` + `HabitSchedulePeriod` + `restWeekdays` | أيام الراحة المخططة (`plannedRestWeekdays`) لا تكسر السلسلة. |
| **Habits** | **الفرق الأسبوعي (`weeklyDelta`)** | `last7.fraction - previous7.fraction` | `HabitReport.swift` | يعود `nil` إذا كان `previous7.total == 0` أو `last7.total == 0`. |
| **Tasks** | **إنجاز مهام اليوم (`tasks.progress`)** | `done / total` للمهام المستحقة اليوم أو المتأخرة (`isDue || isOverdue`) | `DailyTask` | المهام المستقبلية (`isUpcoming`) لا تدخل في المقام اليومي. |
| **Goals** | **تقدم الهدف (`Goal.progress`)** | المهام المنجزة المرتبطة عبر `GoalTaskLink` / إجمالي المهام المرتبطة؛ أو `currentValue / targetValue` للهدف الكمي | `Goal`, `GoalTaskLink`, `GoalExtendedData.target` | إذا لم توجد مهام مرتبطة ولا هدف كمي، يعتمد على `goal.isCompleted`. |
| **Reading** | **تقدم الكتاب والصفحات اليومية** | مجموع `ReadingSessionRecord.pagesRead` و`durationSeconds` لليوم والكتاب | `LibraryPersistence` + `HabitProgressService` | منع التكرار عبر `sessionID` في `ActivityProgressEngine.recordReadingSession`. |
| **Adhkar** | **إنجاز فترة الأذكار** | `completedItems / totalItems` لفترة (صباح/مساء/نوم) في `DayKey` | `AdhkarProgressStore` + `AdhkarHistoryStore` | الإكمال الجزئي لا يمنح XP ولا يكمل العادة المرتبطة. |
| **Sleep** | **متوسط النوم والانتظام (`SleepAnalyticsService`)** | المتوسط: مجموع `durationMinutes / count` (آخر 7 أو 30 يوماً). الانتظام: انحراف دائري حول منتصف الليل (`1 - meanAbsDev / 120`) × 100 | `SleepLog` + `SleepSchedule` | حساب الانتظام يتطلب سجلين فأكثر؛ استخدام المتوسط الدائري يمنع خطأ منتصف الليل (23:50 vs 00:10). |
| **Sleep** | **تحقيق هدف النوم** | نسبة الليالي التي حققت `durationMinutes >= targetDurationMinutes` خلال آخر 30 يوماً | `SleepAnalyticsService.summarize` | يُقارن كل سجل بجدول يوم الأسبوع الفعلي الخاص به. |
| **Finance** | **صافي التدفق الشهري (`netCashFlow`)** | `confirmedIncome - totalExpenses` (المؤكدة فقط) | `FinanceAnalyticsEngine.summarizeMonth` | المعاملات `expected` و`estimated` و`transfer` مستبعدة من صافي التدفق؛ المصروفات المتوقعة تُعرض منفصلة. |
| **Finance** | **الميزانية اليومية المتاحة** | `(liquidBalance - unpaidObligations) / remainingDaysInMonth` | `FinanceAnalyticsEngine.dailySpendableBudget` | يضمن `remainingDays >= 1`. |
| **Finance** | **نطاق الدخل المتوقع** | `currentTotal + (p25..p75 * remainingDays)` | `FinanceAnalyticsEngine.expectedMonthlyIncomeRange` | لا يظهر إلا عند توفر `>= 14` يوماً مسجلاً في الشهر (الدخل + `FinanceDayStatus`). |
| **Rewards** | **إجمالي النقاط (`totalXP`)** | `max(rawXP + ledgerExtraXP, peakXP)` | `RewardEngine.evaluate` | `ledgerExtraXP` يستبعد `.habit`, `.task`, `.goal` لمنع العدّ المزدوج. |

---

## 3. فجوات الجاهزية التحليلية (Reporting Readiness Gaps)

1. **حد 1500 حدث في `ActivityLedgerPersistence`:** أي تقرير سنوي أو ربع سنوي يعتمد على `ActivityEventRecord` (مثل جلسات القراءة أو التركيز) سيفقد البيانات الأقدم من 1500 حدث حتى يُنقل إلى SwiftData (مخطط V10).
2. **المراجعة الأسبوعية (`WeeklyReview`):** تعرض حالياً 3 أرقام فقط في بطاقة سريعة بـ `DashboardView` (الالتزام، المهام، متوسط النوم). يجب ترقيتها إلى شاشة مراجعة أسبوعية متكاملة تشمل: مقارنة الأسبوع بالسابق، صافي التدفق المالي الأسبوعي، العادات المتعثرة، تقدم الأهداف، وتخطيط أولويات الأسبوع القادم.
3. **غياب لوحة التحليلات الموحدة (Cross-Domain Correlations):** الارتباط بين جودة النوم وإنتاجية المهام/العادات أو بين التركيز والإنفاق موجودة كأفكار في `macOSAIAnalystCard` فقط وتحتاج مركز تحليلات موحد عبر المنصات.
