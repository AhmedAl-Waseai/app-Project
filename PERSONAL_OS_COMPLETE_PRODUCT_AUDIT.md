# PERSONAL OS — التقرير الشامل لمراجعة المنتج والمعمارية والبيانات
**نطاق المراجعة:** تدقيق قراءة فقط (Read-Only) لقاعدة كود **Personal OS** (iPhone + iPad + macOS | SwiftUI + SwiftData)  
**تاريخ التدقيق:** 2026-12-10  
**ملاحظة منهجية:** كل النتائج الواردة أدناه مستندة مباشرة إلى فحص الملفات الفعلية في المشروع. لم يتم تعديل أي كود أو تنفيذ أي commit، وبسبب غياب `Xcode.app` في بيئة التحقق الآلي (`xcode-select -p` يشير إلى CommandLineTools)، تم تصنيف اختبارات التشغيل الفعلية على المحاكي كـ `Broken / Needs Verification` مع توثيق أخطاء البناء الظاهرة في لقطات Xcode المرفقة.

---

## 1. الملخص التنفيذي (Executive Summary)

يمتلك تطبيق **Personal OS** قاعدة هندسية متقدمة نسبياً مقارنة بحجمه، تضم **20 نموذج بيانات SwiftData** في `App/AppSchema.swift`، وأكثر من **15 مخزن UserDefaults** منظماً بصيغة JSON، ومحرك تنسيق مركزي حديث (`Core/Progress/ActivityProgressEngine.swift`)، ونظام ثيمات متجاوب (`Core/DesignSystem/AppTheme.swift`)، ومحلل التقاط سريع ثنائي اللغة (`Core/Capture/CaptureParser.swift`).

مع ذلك، كشفت المراجعة المعمارية عن **5 تحديات بنيوية رئيسية** تؤثر مباشرة على تجربة المستخدم، ودقة التقارير، واستقرار البناء:

1. **تضخم مركزية تبويب «العادات» (`HabitsView`):**  
   يقتصر شريط التنقل الرئيسي (`Core/Navigation/AppSection.swift`) على 6 أقسام فقط (`dashboard`, `tasks`, `habits`, `finance`, `sleep`, `goals`). نتيجةً لذلك، تحوّل `Features/Habits/HabitsView.swift` إلى حاوية ضخمة تستضيف **12 نافذة منبثقة (`.sheet`)** وتشمل: العادات، الروتين، الأذكار، قراءة PDF، تحديث تقدم الكتب، درع التعافي SOS، جلسات التركيز، تقارير العادات الشاملة والتفصيلية، وإدارة المجموعات.
2. **ازدواجية وتشتت في الوحدات الفرعية:**
   - **الروتين (Routines):** يظهر في `HabitsView.swift` (`HabitsRoutinesWorkspaceView`) وفي `GoalsView.swift` على حد سواء، ويُخزَّن داخل `GoalRoutinePersistence` في `UserDefaults`.
   - **القراءة والمكتبة:** يوجد نموذج متكامل للمكتبة (`LibraryBook`, `ReadingSessionRecord`, `LibraryPersistence`) متصل بـ `ActivityProgressEngine` و`BackupService`، لكنه **لا يملك أي شاشة عرض (`LibraryView`)** في الواجهة! بينما تعتمد واجهة القراءة الحالية (`PDFBookReaderView.swift`, `BookProgressUpdateSheet.swift`) على `SmartHabitProfile.bookConfig` المرتبط بالعادة فقط.
   - **مؤقت التركيز:** يوجد ملفان منفصلان: `Features/Habits/FocusTimerView.swift` و`HabitFocusTimerSheet` داخل `HabitsView.swift`.
3. **انقسام طبقة التخزين بين SwiftData وUserDefaults:**  
   لتجنب ترحيل مخطط `AppSchema` المجمّد، جرى تخزين كيانات أساسية كاملة في `UserDefaults` (`GoalRoutinePersistence`, `HabitSmartPersistence`, `LibraryPersistence`, `BadHabitRecoveryPersistence`, `AdhkarHistoryStore`, `ActivityLedgerPersistence`, `RewardPersistence`, `DailyPriorityStore`, `TaskPlanMetaStore`, `TaskIconStore`). هذا التصميم يحفظ استقرار المخطط حالياً، لكنه **يعطل مزامنة iCloud/CloudKit المستقبلية** لهذه البيانات ويجعل العلاقات بينها غير محمية بقيود قاعدة البيانات.
4. **ثغرات في مسارات البيانات الموحدة (`ActivityProgressEngine`):**
   - `AddTaskIntent` في `Features/AppIntents/PersonalOSIntents.swift` ينشئ `DailyTask` مباشرة عبر `ModelContext` دون المرور بـ `ActivityProgressEngine` أو `WidgetSync` أو `TaskPlanMetaStore`.
   - `RewardEngine.evaluate(...)` يحسب الـ XP الإجمالي من السجلات الخام (`Habit.logs`, `DailyTask.isDone`, `Goal.isCompleted`) مع إضافة رصيد المعاملات غير المتعلقة بها من `RewardTransaction`، مما يعني وجود **مصدرين لحساب النقاط** بدلاً من الاعتماد الكامل على دفتر `RewardTransaction` فقط.
5. **أعطال بناء حالية موثقة (`Broken / Needs Verification`):**  
   أظهر الفحص (ولقطات Xcode المرفقة) عدة أخطاء بناء يجب معالجتها قبل أي إصدار:
   - `WidgetSync.swift:51` و`HabitReminder.swift:330`: استدعاء `HabitManagementPersistence.meta(for:).kind` بينما `HabitExtendedMeta` لا يملك خاصية `kind` (خاصية `kind` موجودة في `HabitConfig` / `HabitProgressService.kind(for:in:)`).
   - `HabitsView.swift:2182`: وجود placeholder غير مكتمل (`code`) في `case .negative:` داخل `HabitFocusTimerSheet.completeAndDismiss()`.
   - `BadHabitSOSView.swift:61`: `Cannot find 'AppGlassSurface' in scope`.
   - `ActivityProgressEngine.swift:348`: `LibraryPersistence.books(...)` بدلاً من `LibraryPersistence.loadBooks(...)`.
   - `UnifiedSystemIntegrationTests.swift`: استدعاءات توقيعات غير متطابقة (`HabitProgressService.setTarget`, `GoalTargetConfig`, `metricName` في `GoalMeasurableTarget`).

---

## 2. التناقضات بين الوثائق والكود الفعلي

| الموضوع | ما تقوله الوثائق | الواقع الفعلي في الكود |
|---|---|---|
| **النسخ الاحتياطي للمالية والنوم** | ذُكر في `PERSONAL_OS_PRODUCT_ROADMAP.md` (قبل التحديثات) أن النسخ الاحتياطي v4 لا يشمل المالية وأن واجهة الإعدادات لا تذكر النوم والمالية. | `BackupFile.currentVersion` وصل إلى **v6**، و`BackupService.swift` يصدّر ويستورد النماذج المالية السبعة والنوم والمكتبة والأذكار والتعافي والسجل الموحد؛ كما حُدّث نص التذييل في `SettingsView.swift` ليذكر «بياناتك المالية وسجلات النوم». |
| **مكتبتي (My Library)** | توحي ملفات `LibraryModels.swift` و`BackupModels.swift` و`ActivityProgressEngine.swift` بوجود مكتبة كتب متكاملة. | النموذج والتخزين والنسخ الاحتياطي موجودة بالكامل، **لكن لا توجد أي شاشة UI للمكتبة** (`LibraryPersistence` غير مستدعاة في أي View). |
| **الحالة التجميعية للبناء والاختبار** | تشير بعض تقارير التقدم (`PROJECT_PROGRESS.md`, `PHASE_HANDOFF.md`) إلى اكتمال التكامل الموحد. | هناك 5 ملفات على الأقل بها أخطاء ترجمة حالية تمنع بناء الهدف الرئيسي وهدف الاختبارات في Xcode كما يظهر في الكود واللقطات. |
| **الـ Widgets ومزامنة iCloud** | `Widgets/PersonalOSWidgets.swift` و`AppConfig.swift` موجودان في المستودع. | الـ Widget يحتاج إنشاء Target وApp Group يدوياً في Xcode (`Widgets/SETUP.md`)، و`AppConfig.cloudKitContainerID` ما زال `nil` (المزامنة معطلة). |

---

## 3. ملخص حالة الميزات (Overview)

- **Implemented (مكتملة فعلياً):** لوحة التحكم (`DashboardView`), المهام اليومية (`DailyTasksView`), العادات الأساسية والعددية (`HabitsView`), المالية الشاملة (`FinanceView`), النوم (`SleepView`), الأهداف (`GoalsView`), المجموعات (`GroupsManagerView`), الإضافة السريعة (`QuickComposerOverlay`), الإعدادات والمظهر (`SettingsView`, `AppearanceCustomizationView`), النسخ الاحتياطي JSON v6 (`BackupService`), المراجعة الأسبوعية (`DashboardView`), نظام المكافآت والحديقة الافتراضية (`RewardEngine`), التذكيرات وساعات الهدوء (`HabitReminder`, `AdhkarReminderService`, `SleepReminderService`), الأذكار (`AdhkarView`), درع التعافي (`BadHabitSOSView`).
- **Partially Implemented (جزئية):** الروتين (مكرر بين قسمين)، القراءة والكتب (مقسمة بين عادة القراءة و`LibraryBook` بلا شاشة مكتبة)، الإشعارات الموحدة، التحديات (ثابتة برمجياً وليست قابلة للإنشاء)، Siri & App Intents (مهمة/عادة فقط).
- **Exists but Not Integrated (موجودة غير مدمجة):** `LibraryPersistence` / `LibraryBook` في الواجهة، `Widgets/PersonalOSWidgets.swift` كـ Target مفعل.
- **Planned / Missing (مخططة أو مفقودة):** التقويم الشهري/الزمني الموحد (`Calendar`)، مخطط اليوم بالساعات (`Daily Planner / Time-blocking`)، وحدة التعلم (`Learning`)، المعرفة الشخصية والملاحظات (`Personal Knowledge`)، المجموعات المخصصة/القوائم (`Collections`)، مزامنة `iCloud / CloudKit`، تطبيق `Apple Watch`.
- **Broken / Needs Verification:** أخطاء الترجمة المذكورة أعلاه + عدم تنفيذ `Cmd+U` على Simulator بعد.

---

## 4. خارطة الملفات المرجعية للتدقيق

توزع التفاصيل الكاملة هذا التقرير عبر 7 وثائق متخصصة في جذر المشروع:
1. `PERSONAL_OS_FEATURE_INVENTORY.md` — الجرد الشامل لكل ميزة (30+ مجالاً).
2. `PERSONAL_OS_INFORMATION_ARCHITECTURE_AUDIT.md` — مراجعة البنية المعلوماتية وأماكن الميزات.
3. `PERSONAL_OS_COMPLETE_DATA_DICTIONARY.md` — قاموس البيانات الكامل (SwiftData + UserDefaults + Files).
4. `PERSONAL_OS_DATA_RELATIONSHIP_MAP.md` — خريطة العلاقات ومخطط ER.
5. `PERSONAL_OS_DATA_FLOW_AUDIT.md` — مسارات تدفق البيانات من الإدخال إلى التقارير والنسخ الاحتياطي.
6. `PERSONAL_OS_REPORTING_READINESS_AUDIT.md` — جاهزية التقارير والتحليلات ودقة الأرقام.
7. `PERSONAL_OS_PRIVACY_AND_DATA_AUDIT.md` — تدقيق الخصوصية والأمان والنسخ الاحتياطي والحذف.
