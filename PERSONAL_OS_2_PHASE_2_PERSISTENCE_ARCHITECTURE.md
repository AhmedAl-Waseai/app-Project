# Personal OS 2 — Phase 2B: Persistence Architecture & Source of Truth

**التاريخ:** 2026-12-10  
**الهدف:** توحيد مصدر الحقيقة (SSOT) لكل نطاق، وتحديد حدود المخازن، وتأسيس فحص سلامة البيانات والاتساق المرجعي (`DataIntegrityService`).

---

## 1. قواعد مصدر الحقيقة الموحد (Single Source of Truth)

| النطاق | مصدر الحقيقة الوحيد (SSOT) | المخازن المشتقة / المساعدة | القاعدة الصارمة |
| :--- | :--- | :--- | :--- |
| **العادات** | `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry` (SwiftData) | `HabitManagementPersistence`, `HabitReminderPersistence`, `HabitSmartPersistence`, `BadHabitRecoveryPersistence` | جميع تعديلات الإنجاز تمر عبر `ActivityProgressEngine` + `HabitLogService` لمنع التكرار وتحديث الروتين والسجل. |
| **المهام** | `DailyTask`, `TaskMeta` (SwiftData) | `TaskPlanMetaStore`, `TaskIconStore`, `DailyPriorityStore`, `TaskIntelligencePersistence` | الأولويات والمهام الفرعية والتكرار تُقرأ من `TaskIntelligencePersistence` وتُنظف عند الحذف عبر `DomainRelationshipService`. |
| **الأهداف والروتين** | `Goal`, `GoalTaskLink` (SwiftData) + `GoalRoutinePersistence` | `GoalIntelligenceStore` (أوزان التحليل) | `GoalTaskLink` هو SSOT لعلاقة `Task ↔ Goal`؛ و`GoalExtendedData.linkedHabitIDs` هو SSOT لعلاقة `Habit ↔ Goal`. |
| **المالية** | 11 نموذج SwiftData (`FinanceAccount`..`FinanceSavingsGoal`) | `FinanceExpansionEngine` (روابط الادخار وأسعار الصرف) | لا تُحذف أي معاملة مالية عند فقدان تصنيف أو محفظة؛ يُفك المرجع المكسور إلى `nil` مع الحفاظ على السجل المالي. |
| **النوم** | `SleepLog`, `SleepSchedule`, `SleepHabitLink` (SwiftData) | `@AppStorage("sleep.challenge*")` | `SleepStoreService` هو المسار الموحد للكتابة، وتُمنع السجلات المكررة لنفس `dayKey`. |
| **المكتبة والتعلّم والمجموعات** | `LibraryPersistence`, `LearningKnowledgeStore`, `CollectionsStore` | — | جميع الروابط مع الأهداف والعادات تُنظف عبر `DomainRelationshipService`. |
| **التركيز والرفاهية** | `WellbeingIntelligenceEngine` (`FocusSessionRecord`) | `ActivityLedgerPersistence` | جلسات التركيز تُسجل عبر `ActivityProgressEngine.recordFocusSession`. |
| **الأحداث والمكافآت** | `ActivityLedgerPersistence` (نافذة 1500 حدث + سجل XP) + `RewardPersistence` | `ActivityHistoryAggregator` (تجميع طويل المدى من المصدر) | التحليلات التاريخية الممتدة لا تعتمد على سقف الـ 1500 حدث بل تقرأ من المخازن التخصصية. |
| **الودجت والتخطيط** | `PlanningPreferencesStore` (تفضيلات) | `WidgetSnapshot` / `WidgetSnapshotV2` (Cache مشتق فقط) | الودجت مخبأة بالكامل وقابلة لإعادة البناء في أي وقت من SwiftData. |

---

## 2. طبقة سلامة البيانات (`DataIntegrityService`)

أُضيفت خدمة `DataIntegrityService` في `Core/Progress/DomainRelationshipService.swift` لتنفيذ فحص وإصلاح غير هدّام (`auditAndRepair(in:defaults:now:)`) يشمل:
1. إزالة سجلات العادات المكررة لنفس اليوم (`HabitLogService.dedupeAll`).
2. إزالة سجلات النوم المكررة لنفس `dayKey` وإصلاح `durationMinutes` إذا كانت `<= 0` مع `wakeTime > bedtime`.
3. تنظيف جميع الروابط اليتيمة والمكررة عبر `DomainRelationshipService.pruneOrphansAndDuplicates` (`GoalTaskLink`, `GoalExtendedData.linkedHabitIDs`, `RoutineStep.linkedHabitID`, `SleepHabitLink`, `LibraryBook`, `LearningCourse`, `KnowledgeEntry`, `CollectionsStore`, `FocusSessionRecord`).
4. إزالة السجلات المساعدة اليتيمة (`HabitConfig`, `HabitProgressEntry`, `TaskMeta`, `TaskIntelligencePersistence`, `GoalIntelligenceStore`, `FinanceExpansionEngine.goalLinksKey`) عند حذف الكيان الأب، وضبط القيم غير الصالحة (`targetCount < 1` إلى `1`، `count < 0` إلى `0`).
5. إصلاح الحالات غير المتسقة (`DailyTask.isDone` أو `Goal.status == .completed` مع `completedAt == nil`).
6. تصفية مراجع `FinanceTransaction` المكسورة (`categoryID`, `accountID`, `targetAccountID` غير موجودة) إلى `nil` دون حذف المعاملة المالية، وإبلاغ `unrepairableWarnings` لأي مبلغ سالب.
7. إزالة التكرار في `ActivityLedgerPersistence` (`eventKey` و`sourceEventKey`).
