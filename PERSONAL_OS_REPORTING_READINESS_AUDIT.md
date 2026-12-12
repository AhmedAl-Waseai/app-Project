# PERSONAL OS — تدقيق جاهزية التقارير والتحليلات (Reporting Readiness Audit)

تجيب هذه الوثيقة على السؤال المحوري: **هل يمكن بناء تقارير دقيقة وشاملة وموحدة اعتماداً على البيانات الحالية؟**

---

## 1. تقييم الجاهزية حسب كل مجال

| المجال | التقارير الموجودة حالياً | جودة البيانات المصدرية | الفجوات والعوائق أمام الدقة الكاملة |
|---|---|---|---|
| **العادات (`Habits`)** | `HabitReportView` (يومي/أسبوعي/شهري/سنوي + تصدير CSV), `PerHabitDetailReportView` | **عالية** (`HabitLog` يعتمد `DayKey` + `HabitSchedulePeriod` يحفظ تغيرات الجدول التاريخية). | أحياناً لا تستثني الحسابات المجمعة العادات المؤرشفة (`HabitManagementPersistence.isArchived`) بشكل موحد في كل اللوحات. |
| **المهام (`Tasks`)** | عدادات الإنجاز في `DashboardView` و`DailyTasksView` | **متوسطة** (`DailyTask` يملك `day`, `isDone`, `completedAt`). | لا يوجد حقل `completedDayKey` نصي مستقل مثل العادات، بل يعتمد على `Date` (`completedAt` / `day`) مما قد يتأثر بتغير المنطقة الزمنية؛ كما أن `estimatedMinutes` في `UserDefaults` غير مستغل في تقارير الوقت. |
| **الأهداف (`Goals`)** | شريط التقدم في `GoalsView` و`GoalDetailView` | **متوسطة** (`Goal` + `GoalTaskLink` + `GoalExtendedData`). | التقدم الكلي (`GoalSmartEngine.combinedFraction`) يأخذ متوسطاً غير موزون بين الأهداف الرقمية، المعالم، المهام، وآخر 7 أيام من العادات؛ مما قد يظهر قفزات غير بديهية للمستخدم. |
| **القراءة (`Reading`)** | عرض في `PerHabitDetailReportView` | **منخفضة–متوسطة** (مشتتة بين `HabitSmartPersistence` و`LibraryPersistence`). | لو قرأ المستخدم كتاباً غير مرتبط بعادة أو أراد تقريراً سنوياً لإجمالي الكتب المقروءة (`LibraryBook`)، لا توجد شاشة تقارير مجمعة للمكتبة، كما أن `ActivityProgressEngine.swift:348` به خطأ ترجمة يمنع ربط القراءة بالكتاب تلقائياً. |
| **الأذكار (`Adhkar`)** | ملخصات في `AdhkarHistoryStore` | **متوسطة** (`AdhkarSessionRecord` بـ `id = period|dayKey`). | اعتماد المفتاح `period|dayKey` يدمج كل مجموعات الأذكار لنفس الفترة في سجل واحد يومياً ولا يفصل بين جلسات متكررة لنفس الفترة في نفس اليوم. |
| **التعافي (`Recovery`)** | إحصاءات الصمود في `BadHabitRecoveryPersistence.recoveryStats` | **عالية** (يحسب الأيام النظيفة، الرغبات المقاومة، المحفز الأكثر تكراراً، وأنجح البدائل). | محجوب عن التقارير العامة بالخصوصية (`isPrivate = true`) وهو مطلوب، لكنه حالياً معطل بنائياً بسبب خطأ `AppGlassSurface` و`.kind`. |
| **النوم (`Sleep`)** | `SleepChartsView` + `SleepAnalyticsService` + `SleepInsightsEngine` | **عالية جداً** (`SleepLog` يعتمد `dayKey` ليوم الاستيقاظ + يدعم الانقطاعات ومراحل HealthKit). | جاهزة تماماً لتقارير الاتساق، عجز النوم، وربط جودة النوم بالعادات المسائية. |
| **المالية (`Finance`)** | `FinanceMonthlyReportView` + `FinanceAnalyticsEngine` | **عالية جداً** (يفصل الدخل المؤكد عن المتوقع والتقديري، يستبعد التحويلات، ويتتبع أيام الدخل المتغير). | جاهزة بالكامل؛ القيد الوحيد هو عدم وجود ربط بأهداف الادخار في `Goals`. |

---

## 2. عوائق أمام «مركز التقارير الشامل الموحد» (Cross-Domain Reporting)

1. **حد السجل الزمني (`maxStoredEvents = 1500` في `ActivityLedgerPersistence`):**
   - يحتفظ السجل الزمني الموحد بآخر **1500 حدث فقط** ويحذف الأقدم تلقائياً عند الحفظ (`saveEvents`). بالنسبة لمستخدم نشط (10–15 حدثاً يومياً)، سيمتلئ السجل خلال **3 إلى 5 أشهر**، وبالتالي **لا يمكن الاعتماد على `ActivityLedgerPersistence` وحده في تقارير سنوية**، بل يجب الرجوع للجداول الأصلية (`HabitLog`, `DailyTask`, `SleepLog`, `FinanceTransaction`).
2. **انقسام حساب المكافآت (`RewardEngine` vs `RewardTransaction`):**
   - `RewardEngine.evaluate` يحسب نقاط العادات والمهام والأهداف بإعادة عدّ كل السجلات الحالية (`totalHabitLogs * 15 + completedTasksCount * 10 + ...`) ثم يضيف `peakXP` ويجلب من `RewardTransaction` فقط ما ليس من نطاقات العادة/المهمة/الهدف.
   - النتيجة: لو حُذفت عادة أو مهمة، يحفظ `peakXP` أعلى رصيد، بينما جدول `RewardTransaction` في السجل يعرض حركات `awarded` / `reverted` قد لا تطابق الرقم الإجمالي في `RewardSummary.totalXP` بدقة محاسبية 1:1.
3. **بيانات غير مستغلة في التقارير الحالية:**
   - `TaskPlanMetaStore.estimatedMinutes` (الوقت المقدر للمهام): غير مستخدم في قياس «الساعات المخططة مقابل المنجزة».
   - `SleepHabitLink`: مسجلة في قاعدة البيانات، لكن لا يوجد تقرير يظهر تأثير عادة «تهدئة ما قبل النوم» على متوسط مدة النوم أو جودته فعلياً.
   - `Habit.cue` و`Habit.identity`: نصيان فقط دون تصنيف أو ربط تحليلي.
