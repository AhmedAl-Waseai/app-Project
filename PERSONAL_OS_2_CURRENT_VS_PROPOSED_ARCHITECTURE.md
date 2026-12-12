# PERSONAL OS 2.0 — CURRENT VS PROPOSED ARCHITECTURE
**المرجع العلمي:** `PERSONAL_OS_2_BEHAVIOR_SCIENCE_AND_UNIFIED_PRODUCT_ARCHITECTURE.md`  
**الهدف:** اختبار النموذج الهجين الطبقي المقترح مقابل الكود الفعلي، عبر 8 سيناريوهات واقعية وكشف فجوات النموذج الحالي.

---

## 1. مقارنة المعمارية الحالية بالمعمارية الهجينة المقترحة

```mermaid
flowchart TB
    subgraph Current["الوضع الحالي في الكود"]
        C_App["AppSection (6 أقسام فقط)"] --> C_Dash["DashboardView (تستضيف 5 مراكز فرعية)"]
        C_Hab["HabitsView (العادات + الروتين + الشيتات)"] --> C_APE["ActivityProgressEngine"]
        C_Task["DailyTasksView + AddTaskIntent (تجاوز جزئي)"] --> C_APE
        C_Well["Wellbeing / Focus (معزولة عن Ledger)"] -.->|غير متصل| C_APE
        C_APE --> C_Ledger["ActivityLedgerPersistence (حد 1500 في UserDefaults)"]
        C_SD["SwiftData V10 (24 نموذج)"] --- C_UD["20+ مخزن UserDefaults"]
    end

    subgraph Proposed["النموذج الهجين الطبقي المقترح (2.0)"]
        P_Comp["طبقة البوصلة والنتائج: LifeArea -> Goal (Outcome/Input/Process) + WOOP"]
        P_Exec["طبقة التنفيذ الموحدة: Habit (Cue/Minimum/Recovery) + Task + Routine + Studios"]
        P_Time["طبقة الزمن والأثر: Today Capacity + Planner + Uncapped ActivityLedger"]
        P_Comp <-->|روابط اختيارية Many-to-Many| P_Exec
        P_Exec -->|أحداث موحدة Idempotent| P_Time
        P_Time -->|تغذية راجعة وتكيّف| P_Comp
    end
```

---

## 2. اختبار النموذج الهجين مقابل السيناريوهات الثمانية الواقعية

| # | السيناريو الواقعي | كيف يتعامل معه الكود الحالي؟ | الفجوة المكتشفة في الكود الحالي | كيف يحلّه النموذج الهجين 2.0؟ |
|---|---|---|---|---|
| **1** | **مستخدم لديه عادة مستقلة لا ترتبط بهدف** | **مدعوم:** `Habit` لا يحمل علاقة إلزامية مع `Goal` (`Habit.swift`). | إذا أراد المستخدم تصنيفها ضمن "مجال حياة" (صحة/روحانيات) دون `ItemGroup` عام، لا يوجد كيان `LifeArea`. | تبقى العادة مستقلة تماماً، مع إمكانية إسنادها اختيارياً إلى `LifeArea` أو تركها حرة. |
| **2** | **هدف يتكون من عدة عادات ومهام ومشاريع** | **مدعوم جزئياً:** `GoalTaskLink` يربط المهام، و`GoalExtendedData.linkedHabitIDs` يربط العادات في `UserDefaults`. | **لا يوجد كيان `Project` مستقل**؛ المهام ترتبط بالهدف مباشرة أو عبر `ItemGroup`، كما أن رابط العادات يعيش في `UserDefaults` وليس `SwiftData`. | إضافة كيان `Project` اختياري كحاوية وسطى بين `Goal` و`DailyTask`، وترقية `GoalHabitLink` إلى `SwiftData`. |
| **3** | **عادة واحدة تخدم هدفين** | **مدعوم نظرياً بصعوبة:** يمكن وضع `habitID` في `GoalExtendedData.linkedHabitIDs` لهدفين مختلفين، و`affectedGoals(forHabitID:)` يعيد `[UUID]`. | لا توجد أوزان مساهمة لكل هدف (`Contribution Weight`)، و`GoalIntelligenceEngine` يقيس العادة بـ **آخر 7 أيام فقط** بغض النظر عن عمر الهدف. | علاقة `GoalHabitLink` (`Many-to-Many`) مع وزن/مساهمة مخصصة، وقياس تراكمي للعادة ضمن نافذة الهدف. |
| **4** | **مهمة مرتبطة بمشروع وهدف** | **غير مكتمل:** ترتبط بـ `Goal` عبر `GoalTaskLink` فقط (`GoalTaskLink.swift`). | غياب طبقة `Project` يجعل المهام الطويلة أو المترابطة تتبعثر داخل قائمة المهام اليومية أو تحت `ItemGroup` غير الدلالي. | ربط المهمة بـ `Project?` (اختياري)، ومنه تلقائياً أو مباشرة بالهدف (`Goal`). |
| **5** | **هدف يعتمد على نتيجة رقمية وليس عدد المهام** | **مدعوم:** `GoalExtendedData.target` (`GoalMeasurableTarget`) + `GoalIntelligenceEngine.weightedFraction`. | في `GoalIntelligenceEngine.swift:127-166` إذا أُضيفت مهام للهدف إلى جانب `target`، تُدمج النسبتان بمتوسط موزون قد يرفع نسبة الهدف لمجرد إنجاز مهام إدارية دون تحرك الرقم الفعلي! | فصل **مؤشر النتيجة (Lag/Outcome)** عن **صحة التنفيذ (Lead/Process)** في عرضين متجاورين، وعدم خلط نسبة المهام برقم النتيجة إذا اختار المستخدم نمط `Metric-Driven`. |
| **6** | **نشاط تخصصي (مثل القراءة أو التركيز) يساهم في عادة وهدف دون تكرار الإدخال** | **مدعوم للقراءة فقط:** `ActivityProgressEngine.recordReadingSession` يحدّث `LibraryBook` + `Goal` + `Habit` + `ActivityEvent` في ضغطة واحدة. | **مكسور في التركيز والنوم والتعلم:** `WellbeingIntelligenceEngine.recordFocusSession` و`LearningKnowledgeStore.toggleLesson` و`SleepLog` **لا تمر** عبر `ActivityProgressEngine` ولا تغذي العادات أو الأهداف تلقائياً. | تعميم نمط `recordReadingSession` عبر واجهة موحدة `ActivityProgressEngine.recordDomainSession(...)` تشمل التركيز والتعلم والنوم. |
| **7** | **مستخدم ينقطع عن عادة ثم يعود إليها** | **مدعوم جزئياً:** `Habit+Logic.swift:192-215` يوفر `isAtRisk` («لا تفوّتها مرتين»)، و`BadHabitSOSView` يحافظ على التاريخ عند `slipLogged`. | `Habit.currentStreak` يصفر عند فوات يوم مجدول غير معوّض، ولا يوجد في `HabitLog` تمييز بين **الإنجاز الكامل** و**الحد الأدنى** و**التخطي المبرر (Grace/Rest)**، ولا آلية لاقتراح تصغير العادة بعد 3 تعثرات. | ترقية `HabitLog` ليشمل `completionState` (`target` / `minimum` / `graceRest`)، واستبدال السلسلة الصارمة بمؤشر `HabitStrength` و`Bounce-Back` التكيفي. |
| **8** | **مستخدم يغير هدفه دون فقد سجلاته السابقة** | **مدعوم جزئياً:** `GoalStatus` يحتوي `paused / archived`، وحذف الهدف يستدعي `cleanupOrphansForDeletedGoal`. | عند أرشفة هدف أو تغيير عاداته المرتبطة، `GoalIntelligenceEngine` يحسب العادة من آخر 7 أيام فقط لا من سجل الهدف التاريخي، وإذا استُبدلت `linkedHabitIDs` يضيع أثر المساهمة السابقة من التقييم. | حفظ لقطات مرحلية أو تقييد احتساب مساهمة العادة بفترة ارتباطها (`linkedAt` .. `unlinkedAt`) ضمن `GoalHabitLink`. |

---

## 3. خلاصة الملاءمة المعمارية
النموذج الهجين الطبقي **لا يتعارض** مع فلسفة `Core` و`ActivityProgressEngine` الحالية، بل يمثل **الامتداد الطبيعي** لما بدأه المشروع بالفعل في `ActivityProgressEngine.swift`، مع معالجة ثلاث فجوات جذرية: (1) نقل العلاقات والبيانات الأساسية من `UserDefaults` إلى `SwiftData`، (2) توحيد مسارات `Focus/Learning/Sleep` مع المحرك المركزي، (3) ترقية نموذج `HabitLog` و`Goal` ليدعما علم السلوك.
