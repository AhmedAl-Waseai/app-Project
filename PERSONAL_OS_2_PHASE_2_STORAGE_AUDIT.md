# Personal OS 2 — Phase 2A: Storage Audit & Source of Truth Inventory

**التاريخ:** 2026-12-10  
**النطاق:** فحص شامل لجميع طبقات التخزين الحالية (`SwiftData`، `UserDefaults`، `JSON`، `@AppStorage`، `App Group Widget Cache`، و`BackupService`).  
**المرجع التنفيذي:** `AppSchemaV10` (`App/AppSchemaVersions.swift` و`App/AppSchema.swift`) و`AppModelContainer` (`App/AppModelContainer.swift`).

---

## 1. ملخص تنفيذي للوضع الحالي

1. **قاعدة البيانات الأساسية (`SwiftData`):**
   - الإصدار الفعلي النشط هو **`AppSchemaV10`** (وليس V7 المذكور في بعض التعليقات القديمة).
   - يحتوي المخطط على **24 نموذج `@Model`**، مع `cloudKitDatabase: .none` وخطة ترحيل `AppMigrationPlan` (من V1 إلى V2 ترحيل مخصص `backfillV2`، ومن V2 إلى V10 مراحل `.lightweight`).
2. **التخزين الجانبي (`UserDefaults` + `JSON`):**
   - توجد **20+ مخزن JSON/تفضيلات** في `UserDefaults`، أُنشئ معظمها لتجنب تعديل نماذج SwiftData في مراحل سابقة أو لتخزين إعدادات وتفضيلات محلية.
   - معظم هذه المخازن تعمل بشكل سليم ومعزول، لكنها تعاني من **فجوات تغطية في النسخ الاحتياطي**، و**عدم تمرير معامل `defaults` في بعض الدوال**، و**غياب فحص سلامة شامل موحّد** عبر الطبقات.
3. **البيانات المشتقة والمخبأة (Derived & Cached):**
   - لقطات الودجت (`WidgetSnapshot` و`WidgetSnapshotV2`) مخبأة ومشتقة من SwiftData، لكنها تُعاد بناؤها حالياً عند **أي** حفظ في `ModelContext.didSave` (بما في ذلك حفظ معاملات المالية أو سجلات النوم التي لا تؤثر في الودجت).

---

## 2. تصنيف البيانات المعماري

| الفئة | الوصف | أمثلة فعلية في المشروع | هل يُعاد حسابها؟ | هل تُنسخ احتياطياً؟ |
| :--- | :--- | :--- | :--- | :--- |
| **Source Data (البيانات الأصلية)** | الكيانات والسجلات التي أنشأها المستخدم ولا يمكن استنتاجها من غيرها | `Habit`, `HabitLog`, `HabitSchedulePeriod`, `DailyTask`, `Goal`, `GoalTaskLink`, `SleepLog`, `FinanceAccount`, `FinanceCategory`, `FinanceTransaction`, `FinanceBudget`, `FinanceObligation`, `FinanceRecurringRule`, `FinanceDebt`, `FinanceDebtPayment`, `FinanceSavingsGoal`, `LibraryBook`, `ReadingSessionRecord`, `LearningCourse`, `KnowledgeEntry`, `FocusSessionRecord`, `WeeklyReviewEntry`, `PersonalCollection`, `Routine`, `RoutineDayLog`, `TaskIntelligenceMeta` | **لا** (غير قابلة لإعادة الحساب) | **نعم (إلزامي)** |
| **Event History (سجل الأحداث والمكافآت)** | الخط الزمني للأحداث الحديثة وسجل صرف الـ XP | `ActivityLedgerPersistence` (`events` بحد 1500 حدث + `rewardTransactions`)، `BadHabitRecoveryEvent`، `GoalHistoryEvent` | جزئياً (ملخصات التاريخ طويل المدى تُجمع من المصدر عبر `ActivityHistoryAggregator`) | **نعم** (مع احترام خصوصية التعافي) |
| **Preferences (تفضيلات المستخدم)** | إعدادات الواجهة، التذكيرات، ساعات الهدوء، الخصوصية، وتفضيلات التخطيط | `AppSettingsKeys`, `PlanningPreferencesStore`, `SleepSchedule`, `HabitExtendedMeta` | **لا** | **نعم** (الأساسية + التخطيط) |
| **Derived Data (بيانات مشتقة)** | مؤشرات وتقارير تُحسب وقت القراءة من المصدر | `HabitSmartEngine`, `HabitRecoveryEngine`, `GoalIntelligenceEngine`, `WeeklyReviewEngine`, `DailyPlannerEngine`, `FinanceAnalyticsEngine`, `ActivityHistoryAggregator` | **نعم** (قابلة لإعادة الحساب 100%) | **لا** |
| **Cached Data (بيانات مخبأة)** | نسخ مؤقتة لتسريع العرض أو الودجت | `WidgetSnapshot`, `WidgetSnapshotV2`, `@State` snapshots داخل `FinanceQuickEntryView` | **نعم** (تُبنى من المصدر عند الحاجة) | **لا** |

---

## 3. جدول المراجعة التفصيلي لكل نطاق (Domain Audit Matrix)

| النطاق | مصدر التخزين الحالي | مصدر الحقيقة المقترح (SSOT) | المشاكل المكتشفة | الإجراء في المرحلة 2 |
| :--- | :--- | :--- | :--- | :--- |
| **العادات وسجلاتها** | SwiftData: `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry` | SwiftData (`Habit` + `HabitLog` + `HabitConfig` + `HabitProgressEntry`) | احتمال بقاء `HabitLog` مكررة لنفس اليوم أو مراجع يتيمة لـ `HabitConfig`/`HabitProgressEntry` | دمج فحص التكرار والروابط اليتيمة في `DataIntegrityService` |
| **إعدادات العادات الذكية والتعافي** | UserDefaults JSON: `HabitManagementPersistence`, `HabitReminderPersistence`, `HabitSmartPersistence`, `BadHabitRecoveryPersistence` | المخازن الحالية لكل نطاق مع توحيد الحذف عبر `DomainRelationshipService` | مخزنة خارج SwiftData؛ بعض المفاتيح تتطلب تنظيفاً عند حذف العادة | إبقاء المخازن (لتجنب تعديل Schema بلا داعٍ) وإضافة فحص تنظيف يتيم شامل |
| **المهام والأولويات والتكرار** | SwiftData: `DailyTask`, `TaskMeta` + UserDefaults: `TaskPlanMetaStore`, `TaskIconStore`, `DailyPriorityStore`, `TaskIntelligencePersistence` | SwiftData (`DailyTask` + `TaskMeta`) + مخازن الميتاداتا المساعدة المرتبطة بـ `taskID` | **`TaskIntelligencePersistence`** (المهام الفرعية، التكرار، الاعتماديات `blockedByTaskIDs`) **غير مشمولة في `BackupFile`**! | إضافة `TaskIntelligenceMeta` إلى `BackupFile` وفحص الدورات والمراجع اليتيمة في `DataIntegrityService` |
| **الأهداف والروتين** | SwiftData: `Goal`, `GoalTaskLink` + UserDefaults: `GoalRoutinePersistence`, `GoalIntelligenceStore` | SwiftData (`Goal`, `GoalTaskLink`) + `GoalRoutinePersistence` للروتين والمعالم | 1) `BackupService` يستدعي `GoalRoutinePersistence.load()/save()` **بدون تمرير `defaults`**.<br>2) `GoalIntelligenceStore` (`personalos.goals.weights.v1`) **غير مشمول في النسخ الاحتياطي** | 1) إصلاح تمرير `defaults` في `BackupService`.<br>2) إضافة `goalSignalWeights` إلى `BackupFile`.<br>3) فحص روابط `GoalTaskLink` و`linkedHabitIDs` |
| **التخطيط اليومي والتركيز** | UserDefaults: `PlanningPreferencesStore`, `WellbeingIntelligenceEngine` (`FocusSessionRecord`), `AppSettingsKeys.busyDayKey` | `PlanningPreferencesStore` (تفضيلات)، `WellbeingIntelligenceEngine` (جلسات التركيز)، `DailyPriorityStore` | **`PlanningPreferencesStore`** (أوزان الطاقة، حدود الحمل، وقت اليوم) **غير مشمول في `BackupFile`** | إضافة `planningPreferences` إلى `BackupFile` وحفظ التناسق |
| **النظام المالي** | SwiftData (11 نموذجاً: `FinanceAccount`..`FinanceSavingsGoal`) + UserDefaults: `FinanceExpansionEngine` + `AppSettingsKeys.finance*` | SwiftData للنماذج الـ 11 + `FinanceExpansionEngine` للروابط والعملات | 1) إعدادات المالية (`financeIncomePattern`, `financeCurrencyCode`, `financeEmergencyTarget`, تذكيرات الالتزامات) ناقصة من `BackupAppSettings`.<br>2) احتمال بقاء مراجع يتيمة (`categoryID`, `accountID`, `debtID`) | استكمال `BackupAppSettings` + فحص سلامة المراجع المالية في `DataIntegrityService` + تحسين `FinanceQuickEntryView` |
| **النوم** | SwiftData: `SleepLog`, `SleepSchedule`, `SleepHabitLink` + `@AppStorage("sleep.challenge*")` | SwiftData عبر `SleepStoreService` | 1) تكرار محتمل لـ `dayKey` في `SleepLog` عند التعديل المباشر.<br>2) `SleepHabitLink` يتيم إذا حُذفت العادة خارج المسار الموحد | فحص تكرار `dayKey` وروابط `SleepHabitLink` اليتيمة في `DataIntegrityService` |
| **المكتبة والتعلّم والمعرفة والمجموعات** | UserDefaults JSON: `LibraryPersistence`, `LearningKnowledgeStore`, `CollectionsStore` | المخازن التخصصية الحالية عبر `ActivityProgressEngine` و`DomainRelationshipService` | مخزنة بالكامل في `UserDefaults`؛ مترابطة عبر UUIDs مع `Goal`/`Habit` | مغطاة في `BackupFile` v9؛ إضافة فحص المراجع اليتيمة ضمن `DataIntegrityService` |
| **الأذكار والمراجعة الأسبوعية** | UserDefaults JSON: `AdhkarHistoryStore`, `AdhkarProgressStore`, `AnalyticsCenterEngine` | `AdhkarHistoryStore` و`AnalyticsCenterEngine` | `AdhkarProgressStore` حالة مؤقتة لليوم فقط؛ `AnalyticsCenterEngine` يحفظ المراجعات اليدوية | الإبقاء على التصميم الحالي؛ `analyticsReviews` مشمولة في النسخ الاحتياطي |
| **الأحداث والمكافآت** | UserDefaults JSON: `ActivityLedgerPersistence`, `RewardPersistence` | `ActivityLedgerPersistence` (أحداث حديثة بحد 1500 + سجل XP) + `ActivityHistoryAggregator` (تجميع طويل المدى) | 1) `BackupService` يستدعي `RewardPersistence.load()/save()` **بدون تمرير `defaults`**.<br>2) احتمال تكرار `eventKey` أو `sourceEventKey` بعد استيراد قديم | 1) إصلاح تمرير `defaults`.<br>2) إزالة التكرار في `ActivityLedgerPersistence` عند الاستيراد والفحص |
| **الودجت واللقطات المخبأة** | App Group `UserDefaults`: `WidgetSnapshot`, `WidgetSnapshotV2` | **مشتق ومخبأ (Derived Cache)** من SwiftData | `AppRootView` يستدعي `WidgetSync.scheduleRefresh` على **كل** `ModelContext.didSave` بدون تصفية نوع النموذج المتغير | تصفية إشعار `ModelContext.didSave` لتحديث الودجت فقط عند تغيّر نماذج ذات صلة |
| **النسخ الاحتياطي (`BackupService`)** | `BackupFile` (الإصدار الحالي `9`، بينما التوثيق يذكر `v7`) | `BackupFile` v10 مع Metadata + Checksum + تغطية كاملة | غياب `schemaVersion`, `appVersion`, `integrity` Checksum، فحص ما قبل الاستيراد، وتمرير `defaults` | ترقية `BackupModels` و`BackupService` في Phase 2C مع التوافق الكامل مع v1–v9 |

---

## 4. أولويات التنفيذ في المراحل التالية
- **Phase 2B:** توحيد قواعد SSOT، وإضافة `DataIntegrityService` للفحص والإصلاح الآمن، وتثبيت استراتيجية `AppSchemaV10` و`AppMigrationPlan`.
- **Phase 2C:** ترقية `BackupFile` إلى v10 (مع Meta + Checksum + الحقول الناقصة)، وإصلاح تمرير `defaults`، وإضافة التحقق المسبق والتراجع الآمن.
- **Phase 2D:** تقليل التحديثات غير الضرورية في `ModelContext.didSave` (`AppRootView` / `WidgetSync`) وتحسين `FinanceQuickEntryView`، وتوثيق جاهزية iCloud المستقبلية.
- **Phase 2E:** اختبارات XCTest شاملة + `swiftc -parse` + التقرير النهائي وبوابة المراجعة.
