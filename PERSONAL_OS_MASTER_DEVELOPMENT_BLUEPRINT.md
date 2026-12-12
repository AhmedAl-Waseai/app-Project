# PERSONAL OS — MASTER DEVELOPMENT BLUEPRINT
## المرجع الهندسي والمنتجي الموحّد (iPhone + iPad + macOS | SwiftUI + SwiftData)

> **تاريخ المراجعة:** 2026-12-10  
> **المرجع النهائي:** الكود الفعلي الحالي في المستودع (`main` + التعديلات الجارية)، مع مطابقة الوثائق الثمانية الإلزامية ووثائق المشروع الأساسية.  
> **حالة التحقق من البناء:** تم التحقق من سلامة الصياغة (`swiftc -parse` ناجح عبر 189+ ملف Swift). بيئة التحقق الحالية تحتوي على `CommandLineTools` فقط دون `Xcode.app`، لذا فإن اختبارات `XCTest` وبناء `PersonalOSWidgets` وقياس الذاكرة بـ `Instruments` مصنّفة صراحةً كـ **Needs Runtime Verification / Not Measured**.

---

## 1. الرؤية التنفيذية (Executive Vision)

**Personal OS** هو نظام تشغيل شخصي متكامل لإدارة الحياة (Life Operating System) يعمل أصلياً على **iPhone و iPad و macOS** باستخدام **SwiftUI + SwiftData**، ويجمع بين:
- **التنفيذ اليومي:** لوحة القيادة (`DashboardView`)، المهام (`DailyTasksView`)، العادات (`HabitsView`)، الروتينات (`Routines`)، والالتقاط السريع (`QuickCapture`).
- **الاتجاه طويل المدى:** الأهداف (`GoalsView`) وربطها بالمهام والعادات والقراءة.
- **النمو والمعرفة:** الأذكار (`Adhkar`)، القراءة وملفات PDF (`PDFReaderView`)، المكتبة (`LibraryPersistence` — بحاجة واجهة)، وخطط التعلم والمعرفة الشخصية.
- **الصحة والتوازن:** النوم (`Sleep`) والتعافي من العادات السلبية (`BadHabitRecovery`).
- **الاستقرار المالي:** المالية الشخصية (`Finance`) مع دعم الدخل المتغير والالتزامات الذكية.
- **التحفيز والتحليل:** التحليلات (`Analytics`)، المراجعة الأسبوعية (`WeeklyReview`)، المكافآت (`RewardsCenterView`)، والودجات (`PersonalOSWidgets`) واختصارات Siri (`AppIntents`).

الهدف من هذا المخطط ليس إضافة ميزات متفرقة، بل **توحيد بنية المعلومات (IA)، وتثبيت مصدر الحقيقة الواحد (SSOT)، وإغلاق الثغرات بين الواجهات والخدمات والتخزين والتقارير والنسخ الاحتياطي**.

---

## 2. مصالحة نتائج التدقيق الثمانية مع الكود الفعلي (Audit Reconciliation)

تمت إعادة فحص كل نتيجة وردت في الوثائق الثمانية الإلزامية مقابل الكود الفعلي الحالي، وتصنيفها بدقة:

| # | النتيجة / المشكلة في الوثائق الثمانية | المصدر المرجعي القديم | التصنيف الحالي المعتمد | الدليل من الكود الفعلي |
|---|---|---|---|---|
| 1 | أخطاء البناء في `WidgetSync.swift:51`, `HabitReminder.swift:382`, `BadHabitSOSView.swift:61`, `ActivityProgressEngine.swift:348`, `HabitsView.swift:2182`, `UnifiedSystemIntegrationTests.swift` | `COMPLETE_PRODUCT_AUDIT` | **Already Fixed** | `WidgetSync.swift` يستخدم `HabitProgressService.kind`؛ `BadHabitSOSView` يستخدم `.appControlSurface`؛ `ActivityProgressEngine` يستخدم `LibraryPersistence.loadBooks`؛ `swiftc -parse` ينجح عبر جميع الملفات. |
| 2 | الودجات (`Widgets`) غير مدمجة في هدف التطبيق | `FEATURE_INVENTORY` / `DATA_FLOW_AUDIT` | **Partially Fixed** *(Needs Runtime Verification)* | يوجد الآن هدف كامل في `PersonalOSWidgets/` (`TodayWidget`, `TasksWidget`, `ReadingWidget`, `AdhkarWidget`, `GoalWidget`) مع `WidgetSnapshotBuilder` و`DeepLinkRouter`. يحتاج التحقق الفعلي داخل Xcode target. |
| 3 | النسخ الاحتياطي عند الإصدار v6 | `PRIVACY_AND_DATA_AUDIT` | **No Longer Applicable (Evolved to v7)** | `BackupFile.currentVersion = 7` في `BackupModels.swift` و`BackupService.swift` (يدعم الحقول الذكية للالتزامات المالية). |
| 4 | الازدواجية في احتساب XP بين `RewardEngine` و`RewardTransaction` | `DATA_FLOW_AUDIT` / `REPORTING_READINESS` | **Partially Fixed** | `RewardEngine.evaluate` في `Habit+Logic.swift` يفلتر `ledgerExtraXP` باستبعاد `.habit`, `.task`, `.goal` لمنع العدّ المزدوج، لكنه لا يزال نموذجاً هجيناً (`peakXP` + `rawXP`) ولا يخصم XP عند حذف مهمة/عادة. |
| 5 | `AddTaskIntent` يتجاوز `ActivityProgressEngine` و`WidgetSync` | `DATA_FLOW_AUDIT` | **Confirmed Current Issue** | `PersonalOSIntents.swift` يُدرج `DailyTask` في `ModelContext` ويحفظ مباشرة دون استدعاء `WidgetSync.refresh(in: context)`. |
| 6 | العادات بعدد (`HabitCheckControl`) تتجاوز `ActivityProgressEngine` عند الزيادة/النقصان/إعادة التعيين | `DATA_FLOW_AUDIT` | **Confirmed Current Issue** | `HabitCheckControl.swift` يستدعي `HabitProgressService.increment` و`setCount` مباشرة دون مزامنة `ActivityLedgerPersistence` و`RoutineEngine.syncFromHabitCompletion` عند إكمال أو إلغاء إكمال الهدف اليومي. |
| 7 | تضخم `HabitsView.swift` (12 `.sheet(`) وتشتت النوافذ | `INFORMATION_ARCHITECTURE_AUDIT` | **Confirmed Current Issue** | تم التحقق من وجود 12 `.sheet(` في `HabitsView.swift`، بالإضافة إلى وجود `HabitFocusTimerSheet` الخاص بجانب `FocusTimerView.swift` العام. |
| 8 | تكرار شاشات الروتين (`RoutinesWorkspaceView` و`RoutineEditorView`) | `FEATURE_INVENTORY` / `IA_AUDIT` | **Confirmed Current Issue** | توجد نسختان منفصلتان في `GoalsView.swift` و`HabitsView.swift` (`HabitsRoutinesWorkspaceView`). |
| 9 | غياب واجهة "مكتبتي" (`MyLibraryView`) رغم وجود `LibraryPersistence` | `FEATURE_INVENTORY` | **Confirmed Current Issue** | `LibraryPersistence` مستخدم في `BackupService`, `WidgetSync`, `ActivityProgressEngine`, `DeepLinkRouter`، ولا توجد شاشة `MyLibraryView`. |
| 10 | غياب تنظيف المراجع اليتيمة (Orphan Cleanup) عند الحذف | `DATA_RELATIONSHIP_MAP` / `DATA_DICTIONARY` | **Confirmed Current Issue** | `HabitsView.delete` لا ينظف `GoalRoutinePersistence`, `SleepHabitLink`, `LibraryBook.linkedHabitID`, `DailyPriorityStore`. `GoalsView.delete` لا ينظف `goalExtras` أو `LibraryBook.linkedGoalID`. `DailyTasksView.delete` لا ينظف `TaskPlanMetaStore`, `TaskIconStore`, `DailyPriorityStore`. |
| 11 | اعتماد الأذكار على مطابقة الاسم (`matchingHabitName`) ومفتاح جلسة `period\|dayKey` | `DATA_FLOW_AUDIT` | **Confirmed Current Issue** | `ActivityProgressEngine.completeAdhkarSession` لا يزال يعتمد على مطابقة اسم العادة عند غياب الربط الصريح بـ `UUID`. |
| 12 | فجوات النسخ الاحتياطي: غياب `AppSettingsKeys`, `QuickCaptureKeys`, `AdhkarProgressStore`، وملفات PDF الفعلية، وغياب واجهة `RecoveryPrivacySettings` | `PRIVACY_AND_DATA_AUDIT` | **Confirmed Current Issue** | `BackupService.swift` v7 لا يصدر ملفات PDF الثنائية ولا إعدادات `AppSettingsKeys`، و`SettingsView.swift` لا تعرض خيارات `RecoveryPrivacySettings` ولا تحذير JSON غير المشفّر. |
| 13 | حد 1500 حدث في `ActivityLedgerPersistence` (`maxStoredEvents = 1500`) | `REPORTING_READINESS_AUDIT` | **Confirmed Current Issue** | يؤدي لاقتطاع السجل التاريخي السنوي إذا اعتُمد عليه كمصدر تقارير طويل المدى. |
| 14 | غياب شاشات التقويم الموحد، المخطط اليومي بالساعات، التعلم، المعرفة الشخصية، المجموعات، وواجهة iPad المخصصة | `IA_AUDIT` / `PRODUCT_AUDIT` | **Confirmed Current Issue** | `AppSection` يضم 7 أقسام فقط؛ `iPad` يرث `TabView` الخاص بـ iPhone؛ `CloudKit` معطل (`AppConfig.cloudKitContainerID = nil`). |

---

## 3. المبادئ المعمارية الحاكمة للتطوير القادم

1. **مصدر حقيقة واحد لكل مجال (Single Source of Truth — SSOT):** نقل بيانات التمديد عالية القيمة والربط العلائقي من `UserDefaults` إلى `SwiftData` وفق خطة ترحيل معتمدة (`AppSchemaV8+`)، مع إبقاء `UserDefaults` للتفضيلات الخفيفة وحالة الواجهة فقط.
2. **بوابة تنفيذ موحدة (`ActivityProgressEngine`):** كل تفاعل يغير حالة إنجاز (عادة، عادة بعدد، مهمة، جلسة قراءة، أذكار، روتين، تعافٍ) يجب أن يمر عبر المحرك الموحد الذي يحدّث النموذج، السجل، الروتينات المرتبطة، والودجات.
3. **الخصوصية أولاً (Privacy-by-Design):** بيانات التعافي (`BadHabitRecovery`) والمالية الحساسة معزولة عن التغذية العامة للنشاط وعن المكافآت غير المناسبة، مع توفير تحكم كامل للمستخدم في `SettingsView`.
4. **توافق متعدد المنصات أصلي (True Apple Ecosystem UX):** iPhone يركز على السرعة بيد واحدة (`TabView` + Quick Capture)، وiPad يستخدم `NavigationSplitView` بثلاثة أعمدة، وmacOS يوظف `Sidebar` + `Bento Studio` + `⌘K` + نوافذ متعددة.
5. **أمان الترحيل والتنفيذ التدريجي:** عدم تنفيذ أي ترحيل `SwiftData` أو إعادة هيكلة ملاحة كبرى أو تفعيل `CloudKit` قبل موافقة المالك الصريحة على البوابات المحددة في خارطة الطريق.

---

## 4. فهرس الوثائق المرجعية الموحدة (Deliverables Index)

1. `PERSONAL_OS_MASTER_DEVELOPMENT_BLUEPRINT.md` — هذا المستند (المركز الموحّد ومصالحة التدقيق).
2. `PERSONAL_OS_MASTER_FEATURE_ARCHITECTURE.md` — جرد 32 وحدة ومصفوفة تموضع الميزات.
3. `PERSONAL_OS_NAVIGATION_AND_INFORMATION_ARCHITECTURE.md` — البنية المعلوماتية الجديدة على iPhone وiPad وmacOS.
4. `PERSONAL_OS_MASTER_DATA_FLOW.md` — تدفق البيانات الموحد، مسارات التجاوز، ونظام المكافآت وتقدم الأهداف.
5. `PERSONAL_OS_DATA_OWNERSHIP_AND_RELATIONSHIPS.md` — مصفوفة SSOT، حدود `SwiftData` مقابل `UserDefaults`، تنظيف الأيتام، وخطة الترحيل.
6. `PERSONAL_OS_MASTER_METRICS_CATALOG.md` — كتالوج المؤشرات الموحد ومعادلاته عبر 8 مجالات + المراجعة الأسبوعية.
7. `PERSONAL_OS_BACKUP_AND_PRIVACY_ROADMAP.md` — مصفوفة تغطية النسخ الاحتياطي v7، فجوات PDF والإعدادات، وخارطة الخصوصية والتشفير.
8. `PERSONAL_OS_UI_UX_PRODUCT_ROADMAP.md` — تدقيق الهوية البصرية وتصميم التجربة عبر المنصات الثلاث.
9. `PERSONAL_OS_PERFORMANCE_AND_STORAGE_ROADMAP.md` — تدقيق الأداء والذاكرة والتخزين (مع فصل المقاس عن المقدر وغير المقاس).
10. `PERSONAL_OS_MASTER_DEVELOPMENT_ROADMAP.md` — خارطة التطوير التنفيذية (P0–P3) وبوابات الموافقة.
11. `PROJECT_PROGRESS.md` و `PHASE_HANDOFF.md` — سجل التقدم المحدّث وحالة التسليم.
