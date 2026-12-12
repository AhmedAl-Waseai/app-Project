# PERSONAL OS — DATA OWNERSHIP AND RELATIONSHIPS
## مصفوفة مصدر الحقيقة الواحد (SSOT)، حدود التخزين، وسياسة تنظيف الأيتام

---

## 1. الحالة الراهنة لنماذج SwiftData (`AppSchemaV7` — 20 نموذجاً)

| المجال | نماذج `SwiftData` المعتمدة في `AppSchemaV7` | المخازن الموازية في `UserDefaults` / الملفات | التقييم المعماري |
|---|---|---|---|
| **Habits** | `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry`, `ItemGroup` | `HabitManagementPersistence` (أرشفة/هدف أسبوعي/أيام راحة)، `HabitSmartPersistence` (بروفايل ذكي/إعدادات كتاب)، `BadHabitRecoveryPersistence` | **مشتت:** بيانات جوهرية (الأرشفة، نوع العادة السلبية، التعافي) مخزنة في `UserDefaults` بالرغم من وجود `HabitConfig`. |
| **Tasks** | `DailyTask`, `TaskMeta` | `TaskPlanMetaStore` (تذكير، مدة مقدرة)، `TaskIconStore`، `DailyPriorityStore` | **مشتت:** `TaskMeta` موجود في SwiftData لكنه يغطي الأولوية فقط بينما باقي البيانات الوصفية في `UserDefaults`. |
| **Goals & Routines** | `Goal`, `GoalTaskLink` | `GoalRoutinePersistence` (`GoalExtendedData`, `Routine`, `RoutineLog`) | **فجوة SSOT:** الروتينات وروابط الأهداف بالعادات (`linkedHabitIDs`) والأهداف الكمية في `UserDefaults` بالكامل. |
| **Library & Reading** | *(لا يوجد نموذج SwiftData)* | `LibraryPersistence` (`LibraryBook`, `ReadingSessionRecord`) + ملفات PDF في `Application Support/PersonalOSBooks/` | **فجوة SSOT:** مكتبة الكتب وجلسات القراءة كاملة في `UserDefaults`. |
| **Adhkar & Activity** | *(لا يوجد نموذج SwiftData)* | `AdhkarProgressStore`, `AdhkarHistoryStore`, `ActivityLedgerPersistence` (حد 1500 حدث) | **فجوة SSOT:** السجل الموحد محدود بـ 1500 حدث في `UserDefaults`. |
| **Sleep** | `SleepLog`, `SleepSchedule`, `SleepHabitLink` | `SleepSettingsKeys` (تفضيلات فقط) | **ممتاز:** نموذج SSOT نظيف داخل SwiftData. |
| **Finance** | `FinanceAccount`, `FinanceCategory`, `FinanceTransaction`, `FinanceDayStatus`, `FinanceCategorizationRule`, `FinanceBudget`, `FinanceObligation` | `AppSettingsKeys` (عملة، نمط الدخل، إخفاء الأرصدة) | **ممتاز:** أنظف وحدة علائقية في المشروع (مع وجود روابط `UUID` ناعمة تحتاج فحص أيتام عند حذف حساب أو تصنيف). |

---

## 2. حدود التخزين المعتمدة (SwiftData vs. UserDefaults)

- **يُحفظ في `SwiftData` حصراً (بيانات المستخدم الدائمة والعلائقية):**
  - جميع الكيانات الأساسية وسجلاتها التاريخية (`Habit`, `DailyTask`, `Goal`, `SleepLog`, `Finance*`).
  - الروتينات وخطواتها وسجلاتها (`Routine`, `RoutineStep`, `RoutineLog`).
  - الكتب وجلسات القراءة والملاحظات (`LibraryBook`, `ReadingSessionRecord`, `BookNote`).
  - السجل الموحد للنشاط ومكافآته (`ActivityEventRecord`, `RewardTransaction`) لإلغاء حد 1500 حدث.
  - سجلات التعافي والأذكار التاريخية.
- **يُحفظ في `UserDefaults` فقط (التفضيلات وحالة الواجهة):**
  - `AppSettingsKeys` (الثيم، اللغة، تفضيلات الإشعارات، إخفاء الأرصدة، وضع اليوم المزدحم لليوم).
  - `QuickCaptureKeys` (آخر تبويب مختار).
  - حالة التوسيع/الطي المؤقتة في الواجهة.

---

## 3. سياسة تنظيف المراجع اليتيمة (Orphan Cleanup Policy)

عند حذف أي كيان رئيسي، يجب تنظيف كافة روابطه في نفس المعاملة أو دالة الحذف الموحّدة (`EntityCleanupService`):

| الكيان المحذوف | المراجع اليتيمة التي يجب تنظيفها فوراً | الحالة الحالية في الكود |
|---|---|---|
| **`Habit`** | 1. `HabitProgressService` + `HabitSmartPersistence` + `BadHabitRecoveryPersistence` + `PDFBookStorage` <br>2. `GoalRoutinePersistence` (`linkedHabitIDs` و`RoutineStep.linkedHabitID`) <br>3. `SleepHabitLink` في SwiftData <br>4. `LibraryBook.linkedHabitID = nil` <br>5. `DailyPriorityStore.habitIDs` | **جزئي:** الخطوة 1 فقط منفذة في `HabitsView.delete`. الخطوات 2–5 **مفقودة** (تُنفذ في P0). |
| **`Goal`** | 1. `GoalTaskLink` في SwiftData <br>2. `GoalRoutinePersistence.goalExtras[goal.id]` <br>3. `LibraryBook.linkedGoalID = nil` | **جزئي:** الخطوة 1 فقط منفذة في `GoalsView.delete`. الخطوات 2–3 **مفقودة** (تُنفذ في P0). |
| **`DailyTask`** | 1. `GoalTaskLink` + `TaskPriorityService` <br>2. `TaskPlanMetaStore` <br>3. `TaskIconStore` <br>4. `DailyPriorityStore.taskIDs` | **جزئي:** الخطوة 1 فقط منفذة في `DailyTasksView.delete`. الخطوات 2–4 **مفقودة** (تُنفذ في P0). |
| **`LibraryBook`** | ملف PDF في `PDFBookStorage` (إن لم يكن مشتركاً)، وجلسات القراءة المرتبطة به، و`HabitBookConfig` المرتبط به | يحتاج واجهة `MyLibraryView` + دالة حذف نظيفة (P1). |

---

## 4. خطة ترحيل SwiftData المرحلية (Migration Plan — تتطلب موافقة المالك)

> **تنبيه:** لا يُنفذ أي تغيير على `AppSchemaVersions.swift` إلا بعد موافقة المالك الصريحة واختبار نسخة الترحيل على قاعدة بيانات حقيقية في Xcode.

- **الإصدار الحالي:** `AppSchemaV7` (20 نموذجاً، آخرها حقول `FinanceObligation` الذكية).
- **`AppSchemaV8` (توحيد المهام والعادات والروتينات):**
  - توسيع `TaskMeta` ليشمل `reminderMinutes`, `estimatedMinutes`, `iconName`, `isDailyPriority` (ترحيل من `TaskPlanMetaStore`, `TaskIconStore`, `DailyPriorityStore`).
  - توسيع `HabitConfig` ليشمل `isArchived`, `weeklyTarget`, `restWeekdays`, `linkedAdhkarPeriodRaw`.
  - إضافة نماذج `RoutineModel`, `RoutineStepModel`, `RoutineLogModel` (ترحيل من `GoalRoutinePersistence`).
- **`AppSchemaV9` (المكتبة والتعلم والمعرفة):**
  - إضافة `LibraryBookModel`, `ReadingSessionModel`, `BookNoteModel` (ترحيل من `LibraryPersistence`).
- **`AppSchemaV10` (السجل الدائم والتعافي والأذكار والتهيئة لـ CloudKit):**
  - إضافة `ActivityEventModel`, `RewardTransactionModel`, `AdhkarSessionModel`, `RecoveryEventModel`.
  - إزالة قيود `@Attribute(.unique)` غير المتوافقة مع `CloudKit` واستبدالها بفهرسة/منع تكرار برمجي حتمي قبل تفعيل `AppConfig.cloudKitContainerID`.
