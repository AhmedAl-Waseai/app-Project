# PERSONAL OS — تدقيق تدفق البيانات (Data Flow Audit)

تتبع هذه الوثيقة مسارات البيانات من لحظة إدخالها من أي واجهة إلى التخزين، ومن ثم إلى المحركات التحليلية، الودجت، الإشعارات، والنسخ الاحتياطي.

---

## 1. مخطط التدفق العام (System Data Flow)

```mermaid
flowchart LR
    subgraph Entry["نقاط الإدخال"]
        UI_Dash["DashboardView"]
        UI_Habits["HabitsView / CheckControl / FocusTimer"]
        UI_Tasks["DailyTasksView / TaskRow"]
        UI_Quick["QuickComposerOverlay"]
        UI_Siri["PersonalOSIntents (Siri)"]
        UI_Notif["HabitReminder (Notification Action)"]
        UI_Read["PDFBookReaderView / BookProgressUpdateSheet"]
        UI_Adhkar["AdhkarView"]
        UI_SOS["BadHabitSOSView"]
        UI_Sleep["SleepView / HealthKit"]
        UI_Fin["FinanceView / FinanceQuickEntry"]
    end

    subgraph Engine["طبقة التنسيق المركزي"]
        APE["ActivityProgressEngine"]
        Ledger["ActivityLedgerPersistence (Events + RewardTransactions)"]
    end

    subgraph Storage["طبقة التخزين"]
        SD["SwiftData (20 @Model)"]
        UD["UserDefaults (15+ JSON Stores)"]
        PDF["PDFBookStorage (Files)"]
    end

    subgraph Outputs["المخرجات والمستهلكون"]
        RE["RewardEngine"]
        GSE["GoalSmartEngine"]
        WS["WidgetSync -> WidgetSnapshot (AppGroup)"]
        RPT["HabitReport / FinanceAnalytics / SleepAnalytics"]
        BKP["BackupService (JSON v6)"]
    end

    UI_Dash --> APE
    UI_Habits --> APE
    UI_Tasks --> APE
    UI_Quick -->|"Habit Session / Task"| APE
    UI_Siri -->|"CompleteHabitIntent"| APE
    UI_Siri -->|"AddTaskIntent (تجاوز مباشر)"| SD
    UI_Notif --> APE
    UI_Read --> APE
    UI_Adhkar --> APE
    UI_SOS --> APE

    UI_Quick -->|"Sleep / Finance / Goal"| SD
    UI_Sleep --> SD
    UI_Fin --> SD
    UI_Read --> PDF

    APE --> Ledger
    APE --> SD
    APE --> UD

    SD --> RE
    Ledger --> RE
    SD --> GSE
    UD --> GSE
    SD --> WS
    UD --> WS
    SD --> RPT
    UD --> RPT
    Ledger --> RPT
    SD --> BKP
    UD --> BKP
    Ledger --> BKP
```

---

## 2. مسارات الإدخال والمزامنة التفصيلية

### أ. المسارات الموحدة عبر `ActivityProgressEngine` (تعمل بتناغم)
1. **تبديل/إكمال العادة (`toggleHabit` / `markHabitCompleted`):**
   - المصادر: `DashboardView`, `TodayFocusCard`, `HabitsView`, `HabitCheckControl`, `HabitRow`, `CompleteHabitIntent`, إشعار `habitReminderCompleted`.
   - التأثير: يحدث `HabitLogService` (SwiftData) ← يزامن خطوات الروتين عبر `RoutineEngine.syncFromHabitCompletion` ← يسجل أو يتراجع عن `ActivityEvent` (`habit:<id>:<dayKey>`) و`RewardTransaction` (15 XP) ← يحدّث `WidgetSync` عبر `ModelContext.didSave`.
2. **المهام (`toggleTask`):**
   - المصادر: `DashboardView`, `DailyTasksView`, `TaskRow`, `GoalsView`.
   - التأثير: يقلب `DailyTask.isDone` ← يسجل أو يتراجع عن `ActivityEvent` (`task:<id>`) و`RewardTransaction` (10 XP) ← تنعكس النسبة تلقائياً في `GoalSmartEngine` عبر `GoalTaskLink`.
3. **القراءة (`recordReadingSession`):**
   - المصادر: `PDFBookReaderView`, `BookProgressUpdateSheet`.
   - التأثير: يسجل `ReadingSessionRecord` في `LibraryPersistence` (إذا وُجد `bookID`) + يحدث `GoalExtendedData.target` و`history` للهدف المرتبط بالكتاب + يضيف `HabitSessionRecord` في `HabitSmartPersistence` + يزيد `HabitProgressService` + يسجل `ActivityEvent` (`reading:<sessionID>`) و15 XP.
4. **الأذكار (`completeAdhkarSession`):**
   - المصدر: `AdhkarView`.
   - التأثير: يحفظ التقدم اليومي في `AdhkarProgressStore` ← يسجل `AdhkarSessionRecord` في `AdhkarHistoryStore` ← عند الاكتمال، يكمل العادات المرتبطة فقط عبر `markHabitCompleted`.
5. **التعافي (`recordRecoveryEvent`):**
   - المصدر: `BadHabitSOSView`.
   - التأثير: يسجل `BadHabitRecoveryEvent` (رغبة/مقاومة/انتكاسة) ← `urgeResisted` يسجل يوم نظيف، `slipLogged` يحذف سجل اليوم فقط مع الحفاظ على التاريخ ← يسجل `ActivityEvent` بـ `isPrivate = true` و**0 XP**.

### ب. مسارات تتجاوز المحرك المركزي (Bypass Paths)
1. **`AddTaskIntent` (`Features/AppIntents/PersonalOSIntents.swift`):**
   - يدرج `DailyTask` مباشرة في `ModelContext` ويحفظه. **لا يمر** عبر `ActivityProgressEngine`، ولا ينشئ `ActivityEvent` لإنشاء المهمة، ولا يستدعي `WidgetSync.refresh`.
2. **العادات العددية والزمنية في `HabitCheckControl` و`HabitsView`:**
   - استدعاء `HabitProgressService.increment` أو `setCount` يحدّث `HabitProgressEntry` ويكمل `HabitLog` إذا بلغ الهدف، لكنه في بعض المواضع لا يمرر حدث التراجع عبر `ActivityProgressEngine.toggleHabit` عند إنقاص العداد تحت الهدف، مما قد يترك `RewardTransaction` مفعلاً أو غير متزامن إذا لم يتم تمرير التراجع.
3. **المالية (`FinanceView` / `FinanceQuickEntryView`) والنوم (`SleepView` / `SleepHealthKitService`):**
   - **المالية:** لا تدخل إطلاقاً في `ActivityLedgerPersistence` (منطقي ومقبول لخصوصية المال وعدم خلطه بـ XP).
   - **النوم:** رغم وجود `ActivityDomain.sleep` في `ActivityProgressEngine.swift`، إلا أن `SleepLogEditorView` و`SleepHealthKitService` لا يسجلان أحداثاً في `ActivityLedgerPersistence`.
4. **إنشاء الأهداف والمهام والعادات من نماذج التحرير الكاملة (`AddEditHabitView`, `AddEditTaskView`, `GoalEditorView`):**
   - تحفظ مباشرة في SwiftData (عبر `ModelContext`)، وهو سلوك صحيح لإنشاء الكيانات، بينما الإنجاز نفسه هو الذي يمر بالمحرك.
