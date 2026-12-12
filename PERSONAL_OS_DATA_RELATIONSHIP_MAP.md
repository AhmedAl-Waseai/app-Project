# PERSONAL OS — خريطة العلاقات بين البيانات (Data Relationship Map)

توضّح هذه الوثيقة كيفية ترابط الكيانات عبر `SwiftData` و`UserDefaults`، وتكشف العلاقات المفقودة أو المعرضة للتيتّم (Orphaned References).

---

## 1. مخطط العلاقات الشامل (Mermaid ER Diagram)

```mermaid
erDiagram
    ItemGroup ||--o{ Habit : "groupID (UUID ref)"
    ItemGroup ||--o{ DailyTask : "groupID (UUID ref)"

    Habit ||--o{ HabitLog : "logs (cascade)"
    Habit ||--o{ HabitSchedulePeriod : "schedulePeriods (cascade)"
    Habit ||--o| HabitConfig : "habitID (UUID ref)"
    Habit ||--o{ HabitProgressEntry : "habitID (UUID ref)"
    Habit ||--o| SmartHabitProfile : "habitID (UD)"
    Habit ||--o{ HabitSessionRecord : "habitID (UD)"
    Habit ||--o| HabitExtendedMeta : "habitID (UD)"
    Habit ||--o| BadHabitRecoveryProfile : "habitID (UD)"
    Habit ||--o{ BadHabitRecoveryEvent : "habitID (UD)"
    Habit ||--o{ SleepHabitLink : "habitID (UUID ref)"

    DailyTask ||--o| TaskMeta : "taskID (UUID ref)"
    DailyTask ||--o| TaskPlanMeta : "taskID (UD)"
    DailyTask ||--o{ GoalTaskLink : "taskID (UUID ref)"

    Goal ||--o{ GoalTaskLink : "goalID (UUID ref)"
    Goal ||--o| GoalExtendedData : "goalID (UD)"
    GoalExtendedData }o--o{ Habit : "linkedHabitIDs (UD)"

    Routine ||--o{ RoutineStep : "steps (UD)"
    RoutineStep }o--o| Habit : "linkedHabitID (UD)"
    Routine ||--o{ RoutineDayLog : "routineLogs (UD)"

    LibraryBook ||--o{ ReadingSessionRecord : "bookID (UD)"
    LibraryBook }o--o| Habit : "linkedHabitID (UD)"
    LibraryBook }o--o| Goal : "linkedGoalID (UD)"

    FinanceAccount ||--o{ FinanceTransaction : "accountID / targetAccountID"
    FinanceCategory ||--o{ FinanceCategory : "parentCategoryID"
    FinanceCategory ||--o{ FinanceTransaction : "categoryID"
    FinanceCategory ||--o{ FinanceBudget : "categoryID"
    FinanceCategory ||--o{ FinanceObligation : "categoryID"
    FinanceCategory ||--o{ FinanceCategorizationRule : "categoryID"

    ActivityEvent }o--o| RewardTransaction : "eventKey == sourceEventKey"
```

---

## 2. تحليل نوع الروابط ومواطن الضعف

### أ. روابط SwiftData الحقيقية مقابل الروابط الضعيفة (Weak UUID References)
- **العلاقة الوحيدة المحمية بـ `@Relationship(deleteRule: .cascade)`:** هي `Habit -> HabitLog` و`Habit -> HabitSchedulePeriod`.
- **جميع الروابط الأخرى تعتمد على `UUID` بدون Cascade من قاعدة البيانات:**
  - `HabitConfig.habitID`, `HabitProgressEntry.habitID`, `SleepHabitLink.habitID`
  - `TaskMeta.taskID`, `GoalTaskLink.taskID`, `GoalTaskLink.goalID`
  - `FinanceTransaction.categoryID`, `accountID`, `targetAccountID`
- **مخاطرة التيتّم (Orphan Risk):**
  - عند حذف `Habit`: يتولى `HabitsView.delete(_:)` تنظيف `HabitProgressService`, `HabitSmartPersistence`, `BadHabitRecoveryPersistence`, و`PDFBookStorage` يدوياً. **لكن** إذا حُذفت العادة من مكان آخر أو لم تُمسح `SleepHabitLink` / `GoalExtendedData.linkedHabitIDs` / `RoutineStep.linkedHabitID`، تبقى معرفات يتيمة في المخازن.
  - عند حذف `DailyTask`: يوجد `DeletedTaskSnapshot` الذي يحفظ `GoalTaskLink` عند الحذف للاستعادة عبر `Undo`. لكن في `AppRootView` عند Undo للإضافة السريعة، تُحذف المهمة مباشرة.
  - عند حذف `Goal`: لا يُحذف `GoalTaskLink` أو `GoalExtendedData` في `GoalRoutinePersistence` تلقائياً في كل المسارات إذا لم يُمرر عبر دالة التنظيف.
  - عند حذف `FinanceCategory` أو `FinanceAccount`: تُترك `categoryID` / `accountID` في `FinanceTransaction` أو يتم التعامل معها بالرجوع لتصنيف «غير مصنف».

### ب. روابط غير مكتملة (Incomplete Relationships)
1. **`Adhkar` ↔ `Habit`:**
   - يرتبط ذكر اليوم بالعادة عبر `SmartHabitProfile.adhkarPeriod` أو **مطابقة نص اسم العادة** (`AdhkarPeriod.matchingHabitName(habit.name)`). إذا غير المستخدم اسم العادة أو أنشأ عادتين لأذكار الصباح، يعتمد الربط على تطابق النص أو الخاصية في `UserDefaults`.
2. **`LibraryBook` ↔ `SmartHabitProfile.bookConfig`:**
   - توجد بيئتان متوازيتان للكتب: `BookHabitConfig` داخل عادة القراءة، و`LibraryBook` في `LibraryPersistence`. الربط بينهما يعتمد على تطابق `linkedHabitID` فقط بدون مزامنة تلقائية عند تعديل العنوان أو ملف الـ PDF من إعدادات العادة.
3. **`SleepLog` ↔ `Habit` / `DailyTask`:**
   - يوجد `SleepHabitLink` لربط عادة بنوم المستخدم (تهدئة/استيقاظ مبكر/صباح)، لكن هذا الربط لا يسجل أحداثاً تلقائية في `ActivityProgressEngine` ولا ينعكس على إنجاز العادة عند تسجيل النوم.
4. **`FinanceTransaction` ↔ `Goal`:**
   - لا يوجد ربط بين «هدف مالي / ادخاري» في قسم `Goals` وبين `FinanceAccount` (من نوع `.savings`) أو `FinanceTransaction`؛ مما يمنع التحديث التلقائي لأهداف الادخار.
