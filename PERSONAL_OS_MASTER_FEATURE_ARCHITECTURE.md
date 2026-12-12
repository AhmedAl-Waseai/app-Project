# PERSONAL OS — MASTER FEATURE ARCHITECTURE
## الجرد الشامل للوحدات الـ 32 ومصفوفة تموضع الميزات (Feature Placement Matrix)

---

## 1. الجرد الشامل للوحدات (Complete 32-Module Discovery)

تم فحص كل وحدة من واجهتها إلى خدماتها وتخزينها ومخرجاتها:

| # | الوحدة (Module) | الغرض والمشكلة التي تحلها | الواجهات الحالية | النماذج والخدمات الرئيسية | الحالة الحالية |
|---|---|---|---|---|---|
| 1 | **Dashboard** | مركز قيادة اليوم (تقدم موحد، أولويات، خطة اليوم، ملخص مالي ونوم) | `DashboardView.swift`, `TodayHeroCard` | `ActivityProgressEngine`, `HabitSmartEngine`, `RewardEngine`, `DailyPriorityStore` | **نشط** (ثري على iPhone وmacOS، يحتاج تكييف iPad) |
| 2 | **Habits** | بناء العادات وتتبع الاستمرارية والالتزام | `HabitsView.swift`, `HabitCheckControl`, `AddEditHabitView` | `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry`, `HabitSmartPersistence` | **نشط** (يحتاج تفكيك 12 `.sheet`) |
| 3 | **Tasks** | إدارة المهام اليومية والمتأخرة والمجدولة | `DailyTasksView.swift`, `AddEditTaskView` | `DailyTask`, `TaskMeta`, `TaskPlanMetaStore`, `TaskIconStore`, `TaskPriorityService` | **نشط** |
| 4 | **Goals** | الأهداف طويلة المدى وقياس التقدم وربط المهام والعادات | `GoalsView.swift`, `GoalEditorView` | `Goal`, `GoalTaskLink`, `GoalLinkService`, `GoalRoutinePersistence` | **نشط** |
| 5 | **Calendar** | رؤية زمنية موحدة للمهام والعادات والالتزامات والنوم | *(مضمن جزئياً داخل macOS Dashboard وSleep فقط)* | `DayKey`, `HabitSchedulePeriod`, `DailyTask.day` | **ناقص كوحدة مستقلة** |
| 6 | **Daily Planner** | تخطيط اليوم بالساعات (Time-blocking) وتوزيع الجهد | *(غير موجود كشاشة؛ يوجد `estimatedMinutes` و`reminderMinutes` فقط)* | `TaskPlanMetaStore`, `DailyPriorityStore` | **مخطط / غير منفذ** |
| 7 | **Groups** | تصنيف وتنظيم العادات والمهام في مجموعات لونية | `GroupsManagerView` (عبر Sheet في العادات) | `ItemGroup`, `GroupBucketing` | **نشط** (مدفون كـ Sheet) |
| 8 | **Routines** | تسلسلات صباحية/مسائية/مرنة مرتبطة بالخطوات والعادات | `RoutinesWorkspaceView` (في `GoalsView`), `HabitsRoutinesWorkspaceView` (في `HabitsView`) | `Routine`, `RoutineStep`, `RoutineLog`, `RoutineEngine`, `GoalRoutinePersistence` | **مكرر في مكانين** |
| 9 | **Adhkar** | تتبع أذكار الصباح والمساء والنوم بعدادات يومية | `AdhkarSheetView` (عبر Sheet في `HabitsView`) | `AdhkarProgressStore`, `AdhkarHistoryStore`, `AdhkarPeriod` | **نشط** (مخفي كـ Sheet) |
| 10 | **Reading** | تتبع القراءة اليومية (صفحات + دقائق) وربطها بالعادات والأهداف | `BookProgressSheet`, `ActivityProgressEngine.recordReadingSession` | `HabitBookConfig`, `LibraryBook`, `ReadingSessionRecord` | **نشط** |
| 11 | **My Library** | إدارة الكتب، حالة القراءة، الاقتباسات، والملاحظات | *(لا توجد واجهة UI)* | `LibraryPersistence`, `LibraryBook`, `LibraryModels.swift` | **طبقة بيانات بلا واجهة** |
| 12 | **PDF Reader** | قراءة الكتب الرقمية داخل التطبيق وحفظ رقم الصفحة والمدة | `PDFReaderView.swift` (`PDFKit`) | `PDFBookStorage`, `LibraryPersistence` | **نشط** |
| 13 | **Learning** | مسارات التعلم، الدورات، المهارات، وجلسات المذاكرة | *(غير موجود)* | — | **مخطط / غير موجود** |
| 14 | **Personal Knowledge** | الملاحظات الدائمة، الاقتباسات، وربط الأفكار بالكتب والأهداف | *(غير موجود؛ يوجد `BookNote` في `LibraryModels` فقط)* | `LibraryBook` | **مخطط / بذرة بيانات فقط** |
| 15 | **Recovery** | التعافي من العادات السلبية، تسجيل الرغبات، المحفزات، والانتكاسات | `BadHabitSOSView.swift`, `Habit+Logic` | `BadHabitRecoveryPersistence`, `RecoveryPrivacySettings` | **نشط** (يحتاج واجهة إعدادات الخصوصية) |
| 16 | **Sleep** | تتبع ساعات النوم، الجدول المستهدف، الانتظام، ومقارنة بالهدف | `SleepView.swift`, `SleepLogEditorView`, `DashboardSleepSummaryCard` | `SleepLog`, `SleepSchedule`, `SleepHabitLink`, `SleepAnalyticsService` | **نشط** |
| 17 | **Finance** | الحسابات، الدخل المتغير/الثابت، المصروفات، الميزانيات، والالتزامات | `FinanceView.swift` والواجهات الفرعية | `FinanceAccount`, `FinanceTransaction`, `FinanceCategory`, `FinanceBudget`, `FinanceObligation`, `FinanceAnalyticsEngine` | **نشط ومتكامل** |
| 18 | **Collections** | قوائم ومجموعات مرجعية عامة (أفلام، مقالات، أدوات، مشاريع) | *(غير موجود)* | — | **مخطط / غير موجود** |
| 19 | **Analytics** | تقارير الأداء والاتجاهات عبر العادات والنوم والمالية | `HabitReportView`, تقارير النوم والمالية | `HabitReport`, `SleepAnalyticsService`, `FinanceAnalyticsEngine` | **مشتت داخل كل وحدة** |
| 20 | **Weekly Review** | جلسة إغلاق الأسبوع ومراجعة الإنجاز والنوم والمهام | بطاقة في `DashboardView` (`weeklyReviewCard`) | `weeklyReviewDismissedWeek`, `weeklyReviewRestWeekday` | **بسيط جداً** (بطاقة سريعة فقط) |
| 21 | **Rewards** | نقاط XP، المستويات، الشارات، والحديقة الافتراضية | `RewardsCenterView.swift` | `RewardEngine`, `ActivityLedgerPersistence` | **نشط** |
| 22 | **Challenges** | تحديات زمنية (7/21/30 يوم) ذاتية التحفيز | *(غير موجود)* | — | **مخطط / غير موجود** |
| 23 | **Focus** | مؤقت تركيز (Pomodoro / حر) مرتبط بعادة أو مهمة | `FocusTimerView.swift` + `HabitFocusTimerSheet` (داخل `HabitsView`) | `UserDefaults` / حالة محلية | **مكرر جزئياً** |
| 24 | **Notifications** | تذكيرات العادات والمهام والأذكار | `HabitReminder.swift` | `UNUserNotificationCenter` | **نشط** |
| 25 | **Quick Capture** | التقاط سريع لمهمة/عادة/مصروف/فكرة من أي شاشة | `QuickCaptureSheet.swift` | `QuickCaptureKeys`, `ActivityProgressEngine` | **نشط** |
| 26 | **Settings** | المظهر، اللغة، تخطيط اللوحة، المالية، الإشعارات، النسخ الاحتياطي | `SettingsView.swift` | `AppSettingsKeys`, `AppTheme` | **نشط** (ينقصه خصوصية التعافي وتحذير التشفير) |
| 27 | **Backup & Restore** | تصدير واستيراد JSON مع الدمج الآمن ومنع التكرار | `BackupService.swift`, `BackupModels.swift` | `BackupFile` v7 | **نشط** (ينقصه PDF وبعض مفاتيح `UserDefaults`) |
| 28 | **Widgets** | عرض تقدم اليوم والمهام والقراءة والأذكار والأهداف على الشاشة الرئيسية | `PersonalOSWidgets/` (5 ودجات) | `WidgetSnapshotV2`, `WidgetSnapshotBuilder`, `WidgetSync` | **مبني (يحتاج تحقق Xcode)** |
| 29 | **Siri & App Intents** | إضافة مهمة أو إكمال عادة عبر Siri وShortcuts | `PersonalOSIntents.swift` | `AppIntents`, `ModelContainer` | **نشط** (به ثغرة `AddTaskIntent` بدون `WidgetSync`) |
| 30 | **iCloud & Sync** | مزامنة البيانات بين iPhone وiPad وmacOS | `AppConfig.cloudKitContainerID = nil` | — | **معطّل حالياً** |
| 31 | **Apple Watch** | تسجيل سريع للعادات والأذكار والتركيز من المعصم | *(غير موجود)* | — | **مخطط مستقبلاً (P3)** |
| 32 | **Deep Links & Shortcuts** | التنقل المباشر من الودجات والإشعارات إلى الشاشات | `DeepLinkRouter.swift`, `AppRootView.swift` | `personalos://` URL scheme | **نشط** |

---

## 2. مصفوفة قرارات تموضع الميزات (Feature Placement Matrix)

| الميزة / المكون | القرار (Action) | المكان الحالي | المكان الجديد / التوجيه الهندسي | السبب |
|---|---|---|---|---|
| `RoutinesWorkspaceView` & `RoutineEditorView` | **Merge & Deduplicate** | مكرر في `GoalsView` و`HabitsView` | وحدة مستقلة `Features/Routines/RoutinesWorkspaceView.swift` تُستدعى من قسم العادات والروتين ومن لوحة التخطيط | إزالة التكرار ومنع تضارب التعديلات بين ملفين. |
| `HabitFocusTimerSheet` | **Remove Duplicate** | داخل `HabitsView.swift` | الاعتماد على `FocusTimerView.swift` الموحّد مع تمرير `Habit` أو `DailyTask` اختيارياً | توحيد تجربة التركيز وتسجيل جلسات التركيز في `ActivityLedger`. |
| `HabitsView` 12 `.sheet` | **Split** | كلها داخل `HabitsView.swift` | استخراج `HabitSheetsCoordinator` + نقل الأذكار والمكتبة والتقارير إلى مساراتها الخاصة | خفض تعقيد `HabitsView` وتحسين الأداء والقابلية للصيانة. |
| `MyLibraryView` | **Create** | غير موجود (طبقة `LibraryPersistence` فقط) | شاشة مخصصة في `Features/Library/MyLibraryView.swift` ضمن قسم **المعرفة والنمو** | تفعيل إدارة الكتب، التقدم، الاقتباسات، وفتح `PDFReaderView` مباشرة. |
| `Adhkar` | **Move** | Sheet مخفي داخل `HabitsView` | مدخل مباشر من قسم **اليوم / الروحانيات** + الويدجت + الحفاظ على الربط بالعادة | الأذكار استخدام يومي متكرر ولا يصح دفنها داخل قائمة العادات. |
| `Calendar` & `Daily Planner` | **Create & Integrate** | تقويم مصغر في macOS فقط | قسم **التخطيط (Plan)** يجمع المهام + التقويم الموحد + المخطط اليومي بالساعات | ربط المواعيد والمهام والروتينات في خط زمني واحد. |
| `Analytics` & `Weekly Review` | **Integrate** | تقارير متفرقة + بطاقة صغيرة في Dashboard | مركز **التحليلات والمراجعة (Insights)** يضم لوحة شاملة + معالج مراجعة أسبوعية موجّه | إعطاء رؤية شاملة عبر المجالات بدلاً من جزر معزولة. |
| `GroupsManagerView` | **Keep & Surface** | Sheet في `HabitsView` | الإبقاء عليه مع إتاحة الوصول له من `Tasks` و`Habits` و`Settings` | المجموعات مشتركة بين المهام والعادات. |
| `Learning`, `Personal Knowledge`, `Collections` | **Create (Phased P2/P3)** | غير موجود | وحدات تحت قسم **المعرفة والحياة (Life & Knowledge)** مع روابط اختيارية بـ `Goal` و`LibraryBook` | استكمال منظومة Life OS دون إثقال المرحلة الحالية P0/P1. |
| `RecoveryPrivacySettings` UI | **Create (P0/P1)** | منطق موجود بلا واجهة | قسم **الخصوصية والتعافي** داخل `SettingsView.swift` | تمكين المستخدم فعلياً من حماية بيانات التعافي. |
| `Apple Watch` | **Create (P3)** | غير موجود | WatchOS companion target يقرأ `WidgetSnapshotV2` / App Group ويرسل إكمالات سريعة | يتطلب استقرار `ActivityProgressEngine` و`CloudKit` أولاً. |
