# PERSONAL OS — MASTER DEVELOPMENT ROADMAP
## خارطة الطريق التنفيذية الشاملة (P0 – P3) وبوابات الموافقة

---

## ملخص المراحل (Phases Overview)

| المرحلة | التركيز الرئيسي | الحالة / بوابة الموافقة |
|---|---|---|
| **P0 — Immediate Safe Integrity Fixes** | إصلاح ثغرات التدفق وتنظيف الأيتام غير الكاسرة دون تغيير مخطط SwiftData أو الملاحة | **جاهز للتنفيذ الفوري (يُنفذ الجزء الآمن الآن)** |
| **P1 — Core UX Cleanup, Library & Privacy UI** | تفكيك `HabitsView`، توحيد `Routines` و`FocusTimer`، إطلاق `MyLibraryView`، وإضافة واجهة `RecoveryPrivacySettings` وتحذير النسخ الاحتياطي + توسيع Backup v7 | **يتطلب مراجعة أولوية التنفيذ مع المالك** |
| **P2 — Unified IA, Planner/Calendar, Analytics & SwiftData V8–V10** | الملاحة الخماسية (iPhone/iPad/macOS)، المخطط اليومي والتقويم الموحد، المراجعة الأسبوعية الكاملة، وترحيل `SwiftData` (`V8`–`V10`) + حزمة `.posbackup` المشفرة | **بوابة موافقة إلزامية** (ترحيل SwiftData + تغيير IA) |
| **P3 — Ecosystem Expansion** | تفعيل `CloudKit`، وحدات `Learning` و`Personal Knowledge` و`Collections`، وتطبيق `Apple Watch` | **بوابة موافقة إلزامية** (بنية السحابة والمنصات الجديدة) |

---

## P0 — حزمة الإصلاحات الفورية الآمنة (Safe Non-Breaking Integrity Batch)

- **النطاق (Scope):**
  1. إصلاح `AddTaskIntent` في `Features/AppIntents/PersonalOSIntents.swift` لاستدعاء `WidgetSync.refresh(in: context)` بعد الحفظ.
  2. إصلاح `HabitCheckControl.swift` لتمرير إكمال/إلغاء إكمال العادات بعدد (`tapCounted`, `change(by:)`, `reset()`) عبر `ActivityProgressEngine` حتى تتسجل في `ActivityLedgerPersistence` وتتزامن مع `RoutineEngine` والودجات.
  3. إصلاح تنظيف المراجع اليتيمة (Orphan Cleanup) عند الحذف في:
     - `HabitsView.delete(_ habit:)` → تنظيف `GoalRoutinePersistence` (`linkedHabitIDs` و`RoutineStep.linkedHabitID`)، `SleepHabitLink`، `LibraryBook.linkedHabitID`، و`DailyPriorityStore.habitIDs`.
     - `GoalsView.delete(_ goal:)` → تنظيف `GoalRoutinePersistence.goalExtras` و`LibraryBook.linkedGoalID`.
     - `DailyTasksView.delete(_ task:)` → تنظيف `TaskPlanMetaStore`، `TaskIconStore`، و`DailyPriorityStore.taskIDs`.
- **الملفات المستهدفة:** `PersonalOSIntents.swift`, `HabitCheckControl.swift`, `ActivityProgressEngine.swift`, `HabitsView.swift`, `GoalsView.swift`, `DailyTasksView.swift`, `UnifiedSystemIntegrationTests.swift`.
- **معايير القبول (Acceptance Criteria):** نجاح `swiftc -parse` عبر جميع الملفات، وعدم بقاء أي `UUID` يتيم في `UserDefaults` أو `SleepHabitLink` بعد الحذف، ومزامنة العادات بعدد مع السجل الموحد.
- **التراجع (Rollback):** التعديلات محصورة في دوال محددة ولا تمس مخطط قاعدة البيانات، لذا يمكن عكس أي ملف بأمان تام.

---

## P1 — تنظيف التجربة وإكمال الفجوات الوظيفية (UX & Privacy Completion)

- **النطاق:**
  1. استخراج `HabitSheetsCoordinator` من `HabitsView.swift` وتوحيد `RoutinesWorkspaceView` في `Features/Routines/` وحذف `HabitFocusTimerSheet` لصالح `FocusTimerView.swift`.
  2. بناء `MyLibraryView.swift` وإتاحتها من واجهة القراءة/النمو مع ربط `PDFReaderView`.
  3. إضافة قسم **خصوصية التعافي** (`RecoveryPrivacySettings`) وتحذير التشفير في `SettingsView.swift`، وإضافة `AppSettingsKeys` و`AdhkarProgressStore` إلى `BackupService`.
  4. إضافة `linkedAdhkarPeriod` صريح على `HabitSmartProfile` بدلاً من الاعتماد على مطابقة اسم العادة في الأذكار.
  5. عزل استعلامات `@Query` في `DashboardView` داخل مكونات فرعية لتقليل إعادة الرسم.
- **الاعتماديات:** اكتمال P0.

---

## P2 — إعادة هيكلة الملاحة وترحيل البيانات (IA Overhaul + SwiftData V8–V10)

> **بوابة الموافقة 1 (IA & Navigation Gate):** موافقة المالك على الانتقال من `AppSection` السباعي إلى الركائز الخمس (`اليوم`، `التخطيط`، `العادات`، `النمو`، `الحياة`) وتفعيل `NavigationSplitView` على iPad.  
> **بوابة الموافقة 2 (SwiftData Migration Gate):** موافقة المالك على إضافة `AppSchemaV8`–`V10` واختبار الترحيل في Xcode على نسخة بيانات حقيقية قبل الدمج.

- **النطاق:**
  1. تنفيذ البنية المعلوماتية الجديدة على iPhone وiPad (`NavigationSplitView`) وmacOS (`⌘K` + Multi-Window).
  2. بناء `UnifiedCalendarView` و`DailyPlannerView` (Time-blocking) و`WeeklyReviewView` الكاملة و`UnifiedAnalyticsCenterView`.
  3. ترحيل `UserDefaults` العلائقية (`TaskPlanMetaStore`, `GoalRoutinePersistence`, `LibraryPersistence`, `ActivityLedgerPersistence`) إلى `SwiftData` (`AppSchemaV8`–`V10`).
  4. إطلاق حزمة النسخ الاحتياطي المشفرة `.posbackup` شاملةً ملفات PDF الفعلية.

---

## P3 — التوسع السحابي والمنظومة الشاملة (CloudKit + Knowledge + Watch)

> **بوابة الموافقة 3 (CloudKit Gate):** موافقة المالك على تفعيل `AppConfig.cloudKitContainerID` بعد التحقق من خلو جميع نماذج `SwiftData` من قيود `.unique` غير المتوافقة مع CloudKit.

- **النطاق:**
  1. تفعيل المزامنة عبر iCloud (`CloudKit`).
  2. إطلاق وحدات `Learning` و`Personal Knowledge` و`Collections` و`Challenges`.
  3. تطوير تطبيق `Apple Watch` المرافق لعرض تقدم اليوم وتسجيل العادات والأذكار سريعاً.
