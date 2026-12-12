# PERSONAL OS 2.0 — DATA MIGRATION & COMPATIBILITY ANALYSIS
**المرجع الفعلي:** `App/AppSchema.swift`، `App/AppSchemaVersions.swift`، `App/AppModelContainer.swift`، `Features/Settings/Backup/BackupModels.swift`، `BackupService.swift`  
**ملاحظة:** هذه الوثيقة للتحليل والتخطيط فقط؛ لم تُنشأ أي Migration ولم يُعدَّل `AppSchema`.

---

## 1. تدقيق سلامة البيانات ومصدر الحقيقة الواحد (SSOT)

### أ. الوضع الفعلي لـ Single Source of Truth
1. **نواة مزدوجة غير متماثلة:**
   - تعيش الكيانات الأساسية في **`AppSchemaV10` (24 `@Model` في SwiftData)**، بينما تعيش امتدادات حاسمة (الروتين، المكتبة، الدورات والمعرفة، جلسات التركيز، أوزان الأهداف ومعالمها، المراجعات التحليلية، التعافي، السجل الموحد، وبيانات تخطيط المهام) في **أكثر من 20 مخزن JSON داخل `UserDefaults`**.
2. **تعارض حساب المكافآت (`RewardEngine` vs `ActivityLedgerPersistence`):**
   - في `Features/Habits/Logic/Habit+Logic.swift:724-728`، يحسب `RewardEngine.evaluate` النقاط عبر جمع `rawXP` (بإعادة عدّ `Habit.logs` و`DailyTask.isDone` و`Goal.isCompleted`) + `badgeBonusXP` + `ledgerExtraXP` (للمجالات الأخرى فقط)، ثم أخذ `max(state.peakXP, ...)`.
   - **النتيجة:** إذا حُذفت عادة أو مهمة قديمة، يحافظ `peakXP` على الرقم، لكن دفتر `RewardTransaction` لا يطابق `totalXP` محاسبياً 1:1.
3. **سقف السجل الزمني (`maxStoredEvents = 1500`):**
   - `ActivityLedgerPersistence.saveEvents` (`ActivityProgressEngine.swift:77-83`) يقص السجل عند 1500 حدث، ما يجعله غير صالح كمصدر وحيد للتقارير السنوية.

### ب. Idempotency ومنع التكرار
- **المسارات الآمنة:** `ActivityProgressEngine` يضمن Idempotency عبر مفاتيح مثل `habit:<uuid>:<dayKey>` و`task:<uuid>` و`reading:<sessionID>` و`recovery:<eventID>`.
- **مسارات التجاوز (Bypass Risks):**
  - `AddTaskIntent` (`PersonalOSIntents.swift:28-32`) يدرج `DailyTask` مباشرة دون تسجيل في `ActivityLedgerPersistence`.
  - `WellbeingIntelligenceEngine.recordFocusSession` و`LogFocusSessionIntent` لا يولدان `ActivityEvent` ولا يمران عبر `ActivityProgressEngine`.
  - `SleepLog` (يدوي أو HealthKit) لا يولّد `ActivityEvent`.

---

## 2. العلاقات الاختيارية والإلزامية وسلامة الحذف (Orphan Records)

| الكيان المحذوف | أين يتم التنظيف فعلياً؟ | الفجوات المتبقية (Orphan Risks) |
| :--- | :--- | :--- |
| **`Habit`** | `HabitsView.swift:1614` -> `ActivityProgressEngine.cleanupOrphansForDeletedHabit` | ينظف `GoalExtendedData`، `RoutineStep`، `SleepHabitLink`، `LibraryBook`، `DailyPriorityStore`، و`LearningKnowledgeStore`. **لكن** حذف العادة من أي مسار لا يمر بـ `HabitsView` (أو بقايا `WellbeingIntelligenceEngine.FocusSessionRecord.linkedHabitID`) قد يترك معرفات يتيمة. |
| **`Goal`** | `GoalsView.swift:932` -> `ActivityProgressEngine.cleanupOrphansForDeletedGoal` | لا يحذف `GoalTaskLink` تلقائياً عبر SwiftData Cascade (يتطلب حذفاً صريحاً في `GoalsView`)، و`LearningKnowledgeStore.unlinkGoal` يترك `FocusSessionRecord` بلا تنظيف إذا رُبط مستقبلاً. |
| **`DailyTask`** | `DailyTasksView.swift:2016` -> `ActivityProgressEngine.cleanupOrphansForDeletedTask` | إذا حُذفت المهمة أثناء Undo الإضافة السريعة في `AppRootView.swift`، لا تُستدعى `cleanupOrphansForDeletedTask` (تُنفَّذ كتل `undoBlocks` المحدودة فقط). كما أن `FocusSessionRecord.linkedTaskID` لا يُنظف عند حذف المهمة. |

---

## 3. تدقيق النسخ الاحتياطي والاستعادة (`BackupFile` v8)

| المخزن | مشمول في `BackupFile v8`؟ | المخاطر عند الترحيل أو الاستعادة |
| :--- | :---: | :--- |
| نماذج SwiftData الـ 24 | ✅ نعم | آمن؛ الاستعادة تعتمد Merge بالـ UUID. |
| `GoalRoutine`, `HabitSmart`, `Library`, `AdhkarHistory`, `Recovery` (مشروط), `ActivityLedger`, `AppSettings` | ✅ نعم | ثبات ممتاز؛ التصدير ما زال JSON غير مشفر (`Plaintext`) للبيانات المالية والشخصية. |
| `GoalIntelligenceStore` (`personalos.goals.weights.v1`) | ❌ **لا** | تُفقد أوزان الأهداف المخصصة عند النقل لجهاز جديد. |
| `LearningKnowledgeStore` (الدورات والمعرفة) | ❌ **لا** | **خطر فقدان بيانات عالية القيمة** (الملاحظات والاقتباسات والدورات). |
| `WellbeingIntelligenceEngine` (جلسات التركيز) | ❌ **لا** | يُفقد سجل جلسات التركيز عند الاستعادة. |
| `AnalyticsCenterEngine` (`WeeklyReviewEntry`) | ❌ **لا** | تُفقد المراجعات الأسبوعية والشهرية المكتوبة. |
| `CollectionsStore` | ❌ **لا** | تُفقد المجموعات المخصصة عند النقل. |
| ملفات PDF (`PDFBookStorage`) | ❌ **لا** (الاسم فقط) | عند الاستعادة على جهاز آخر، يظهر الكتاب بدون ملف الـ PDF. |

---

## 4. خارطة قابلية الترحيل من `AppSchemaV10` والتوافق مع CloudKit

### أ. قاعدة الترحيل الآمنة من `AppSchemaV10`
- نظراً لأن `AppSchemaV10` هو الإصدار الفعلي الحالي في `AppSchemaVersions.swift`، فإن أي ترقية مستقبلية في Personal OS 2.0 تبدأ من **`AppSchemaV11` فصاعداً** (ولا تعود إلى V2 أو V8).
- **للحفاظ على Lightweight Migration آمنة:**
  1. جميع الحقول الجديدة على `Habit` و`DailyTask` و`Goal` يجب أن تملك قيماً افتراضية صريحة أو تكون `Optional`.
  2. نماذج الربط الجديدة (`GoalHabitLink`, `Project`, `LifeArea`, `Routine`, `LibraryBook`, `LearningCourse`, `KnowledgeEntry`) تُضاف ككيانات جديدة مستقلة في `V11/V12` مع مرحلة ترحيل مخصصة (`.custom`) لمرة واحدة تنقل بيانات `UserDefaults` إلى `SwiftData` مع الحفاظ على نفس الـ `UUID` ومنع التكرار (Idempotent Backfill) بعد أخذ نسخة احتياطية تلقائية.

### ب. متطلبات الجاهزية لـ CloudKit (`AppConfig.cloudKitContainerID`)
لتفعيل المزامنة عبر iCloud مستقبلاً دون أخطاء Runtime من CoreData/SwiftData، يجب استيفاء 4 شروط قبل تغيير `cloudKitContainerID` من `nil`:
1. **ترحيل كافة البيانات الأساسية من `UserDefaults` إلى `SwiftData`** (لأن `UserDefaults.standard` لا يتزامن بين الأجهزة).
2. **التزام قيود CloudKit في جميع `@Model`:** كل خاصية غير اختيارية يجب أن تحمل قيمة افتراضية، وكل علاقة (`@Relationship`) يجب أن تكون اختيارية أو لها عكس واضح، مع تجنب `@Attribute(.unique)` غير المدعوم في CloudKit (وهذا محقق جزئياً في النماذج الحالية التي تعتمد UUIDs دون `.unique`).
3. **إلغاء توليد البيانات الافتراضية المتكرر (`GroupSeeder` / `FinanceCategory`):** استخدام معرفات حتمية (Deterministic UUIDs) أو فحص التزامن الأول لمنع تكرار المجموعات والتصنيفات عند فتح جهاز ثانٍ.
4. **بوابة تحقق مستقلة:** عدم تفعيل `AppConfig.cloudKitContainerID` قبل اجتياز اختبارات الترحيل والنسخ الاحتياطي كاملة.
