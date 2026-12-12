# PERSONAL OS — MASTER DATA FLOW
## تدفق البيانات الموحّد، مسارات التجاوز، ونظام المكافآت وتقدم الأهداف

---

## 1. التدفق المرجعي الموحّد (Canonical Execution Pipeline)

القاعدة الذهبية في Personal OS هي أن **أي تغيير في حالة الإنجاز** يجب أن يمر عبر مسار حتمي واحد:

```
[UI / Widget / AppIntent / QuickCapture / PDFReader / Adhkar]
                         │
                         ▼
             ActivityProgressEngine
   ┌─────────────────────┼─────────────────────┐
   ▼                     ▼                     ▼
SwiftData Models    ActivityLedger        Domain Sync
(HabitLog, Task,    (Events + XP Tx       (RoutineEngine,
 ProgressEntry)      Idempotent Keys)      LibraryBook, GoalTarget)
                         │
                         ▼
               WidgetSync.refresh(in:)
         (WidgetSnapshotBuilder → App Group)
```

---

## 2. مسارات التجاوز المؤكدة في الكود الحالي (Confirmed Bypass Paths)

| # | نقطة التجاوز | الملف والسطر المرجعي | ما يحدث حالياً | الأثر الفعلي | الإصلاح المطلوب |
|---|---|---|---|---|---|
| 1 | **`AddTaskIntent`** | `Features/AppIntents/PersonalOSIntents.swift` | يُدرج `DailyTask` في `ModelContext` ويحفظ مباشرة دون استدعاء `WidgetSync.refresh(in: context)`. | لا يتحدث `TasksWidget` / `TodayWidget` بعد إضافة مهمة عبر Siri أو Shortcuts حتى يفتح المستخدم التطبيق. | استدعاء `WidgetSync.refresh(in: context)` بعد `context.save()` في `AddTaskIntent` (P0). |
| 2 | **العادات بعدد في `HabitCheckControl`** | `Features/Habits/HabitCheckControl.swift` | دوال `tapCounted` و`change(by:)` و`reset()` تستدعي `HabitProgressService.increment` / `setCount` مباشرة دون `ActivityProgressEngine`. | عند إكمال الهدف اليومي لعادة بعدد (أو التراجع عنه بالضغط المطوّل) من لوحة التحكم أو قائمة العادات، لا يُسجل الحدث في `ActivityLedgerPersistence` ولا تُمنح/تُسحب نقاط XP ولا يتزامن `RoutineEngine.syncFromHabitCompletion`. | تمرير إكمال/إلغاء إكمال العادة بعدد عبر `ActivityProgressEngine` (P0). |
| 3 | **إضافة مهمة سريعة في `DashboardView`** | `Features/Dashboard/DashboardView.swift` (`addQuickDashboardTask`) | تُدرج `DailyTask` وتحفظ مباشرة دون `WidgetSync.refresh(in: context)`. | تأخر تحديث الودجت بمهمة اليوم الجديدة. | استدعاء `WidgetSync.refresh(in: context)` أو دالة مساعدة موحّدة (P0/P1). |
| 4 | **مطابقة الأذكار بالاسم** | `Core/Progress/ActivityProgressEngine.swift` (`completeAdhkarSession`) | في حال عدم تمرير عادة مرتبطة صراحةً، يعود للبحث بـ `AdhkarPeriod.matchingHabitName(habit.name)`. | تغيير اسم العادة يدوياً يكسر الربط التلقائي مع جلسات الأذكار. | إضافة `linkedAdhkarPeriod: AdhkarPeriod?` صريح على العادة أو `HabitSmartProfile` (P1/P2). |

---

## 3. تدقيق نظام المكافآت وتقدم الأهداف (Rewards & Goal Progress)

### 3.1 تحليل نموذج `RewardEngine` الحالي (`Habit+Logic.swift`)
- **النموذج الحالي هجين (Hybrid):**
  1. يحسب `rawXP` مباشرة من بيانات SwiftData الحالية:
     - `HabitLog` × `15 XP`
     - `DailyTask.isDone` × `10 XP`
     - `Goal.isCompleted` × `50 XP`
     - مكافآت الاستمرارية والشارات (`badgeBonusXP`).
  2. يضيف `ledgerExtraXP` من `ActivityLedgerPersistence.loadTransactions()` مع فلترة صريحة:
     ```swift
     .filter { $0.status == .awarded && $0.domain != .habit && $0.domain != .task && $0.domain != .goal }
     ```
     وهذا **منع العدّ المزدوج** الذي كان مذكوراً في التدقيقات القديمة.
  3. يحفظ `peakXP` في `UserDefaults` بحيث لا ينخفض المستوى الإجمالي (`totalXP = max(rawXP + ledgerExtraXP, peakXP)`).
- **الفجوة المتبقية:**
  - لأن `ActivityLedgerPersistence` يطبق حد `maxStoredEvents = 1500`، ولأن `Habit/Task/Goal` تحسب من النماذج الحالية بينما `Reading/Routine` تحسب من `RewardTransaction`، فإن حذف مهمة منجزة لا يخصم XP بسبب `peakXP`، وقد تختلف تفاصيل السجل التاريخي للـ XP عن `totalXP` على المدى الطويل.
- **التوصية:** الإبقاء على الفلترة الحالية مؤقتاً في P0، ثم التحول في P2 إلى سجل `RewardTransaction` دائم في SwiftData لكل الأحداث مع `peakXP` كخيار قابل للتهيئة أو أرشفة سنوية.

### 3.2 تدفق تقدم الأهداف (`Goal`)
- يدعم الهدف مسارين متكاملين:
  1. **المهام المرتبطة (`GoalTaskLink`):** `goal.progress(tasks:links:)` يحسب نسبة المهام المنجزة.
  2. **الهدف القابل للقياس والعادات المرتبطة (`GoalExtendedData`):**
     - `ActivityProgressEngine.recordReadingSession` يحدّث `GoalMeasurableTarget.currentValue` تلقائياً للكتب المرتبطة بالهدف.
     - `ActivityProgressEngine.markHabitCompleted` يعيد قائمة `affectedGoalIDs` المرتبطة بالعادة عبر `GoalRoutinePersistence.extendedData`.
- **الفجوة:** `GoalExtendedData` مخزنة في `UserDefaults`؛ لذا يجب نقلها في خطة الترحيل المستقبلية إلى `SwiftData` وتنظيفها فوراً عند حذف الهدف أو العادة (P0).

---

## 4. تدفق البيانات للودجات (`WidgetSync` → `PersonalOSWidgets`)

1. أي عملية حفظ في `ActivityProgressEngine` أو المحررات تستدعي `WidgetSync.refresh(in: context)`.
2. `WidgetSnapshotBuilder` يجمع ملخصات: اليوم (`TodayWidget`)، المهام (`TasksWidget`)، القراءة (`ReadingWidget`)، الأذكار (`AdhkarWidget`)، وأقرب هدف (`GoalWidget`).
3. تُكتب اللقطة بصيغة `WidgetSnapshotV2` إلى App Group المشترك، ثم يُستدعى `WidgetCenter.shared.reloadAllTimelines()`.
4. الضغط على أي عنصر في الودجت يفتح التطبيق عبر `personalos://` ويتولى `DeepLinkRouter` توجيه `AppRouter`.
