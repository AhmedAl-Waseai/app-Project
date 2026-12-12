# PERSONAL OS — الجرد الشامل للميزات (Feature Inventory)

التصنيفات المعتمدة في هذا الجرد بناءً على الكود الفعلي:
- **Implemented:** منفذة ومربوطة بالواجهة والتخزين.
- **Partially Implemented:** موجودة وتعمل جزئياً أو ينقصها ربط/تكامل مهم.
- **Exists but Not Integrated:** الكود والمنطق موجودان لكنهما غير مربوطين بالواجهة أو الهدف التنفيذي.
- **Planned:** مذكورة في الوثائق أو خارطة الطريق بدون كود تنفيذي.
- **Missing:** غير موجودة في الكود ولا في الوثائق التنفيذية.
- **Broken / Needs Verification:** تحتوي أخطاء بناء حالية أو تحتاج تحقق تشغيل في Xcode.

---

## جدول الجرد التفصيلي (30 مجالاً)

### 1. لوحة التحكم (Dashboard)
- **الوظيفة:** نقطة الدخول اليومية لعرض ملخص التقدم، الأولويات المثبتة، خطة اليوم، لمحة المالية، مسار أقرب هدف، إيقاع الأسبوع، النوم، والمراجعة الأسبوعية.
- **القسم / الشاشات:** `AppSection.dashboard` ← `Features/Dashboard/DashboardView.swift`, `TodayHeroCard.swift`, `TodayFocusCard.swift`, `DashboardFinanceSummaryCard.swift`, `DashboardSleepSummaryCard.swift`, `GoalsSummaryCard.swift`.
- **أين ينشئ/يعدل/يشاهد:** ينشئ عبر أزرار الإضافة و`QuickComposerOverlay`؛ يعدّل الإنجاز والأولويات والترتيب؛ يشاهد 7 بطاقات قابلة للترتيب والإخفاء (`DashboardCardID`).
- **الخدمات والنماذج:** `ActivityProgressEngine`, `HabitSmartEngine`, `FinanceAnalyticsEngine`, `SleepAnalyticsService`, `GoalSmartEngine`, `RewardEngine`, `DailyPriorityStore`.
- **الحالة:** `Implemented`
- **المشكلات والفرص:** تكدس البطاقات عند تفعيل الكل (7 بطاقات + Weekly Review + Hero)؛ عدم استبعاد العادات المؤرشفة في بعض الحسابات الفرعية يحتاج توحيداً مستمراً.

### 2. العادات (Habits)
- **الوظيفة:** تتبع العادات بأنواعها الأربعة (`done`, `counted`, `duration`, `negative`)، السلاسل، فترات الجدولة التاريخية، والأنماط الذكية (`SmartHabitProfile`).
- **القسم / الشاشات:** `AppSection.habits` ← `Features/Habits/HabitsView.swift`, `AddEditHabitView.swift`, `HabitRow.swift`, `HabitCheckControl.swift`, `HabitHistoryView.swift`, `HabitCalendarOverviewView.swift`.
- **أين ينشئ/يعدل/يشاهد:** الإنشاء والتعديل عبر `AddEditHabitView` و`QuickComposerOverlay`؛ المشاهدة في الخط الزمني أو القائمة وفي `DashboardView`.
- **الخدمات والنماذج:** `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry`, `HabitLogService`, `HabitProgressService`, `HabitSmartPersistence`, `HabitManagementPersistence`.
- **الحالة:** `Broken / Needs Verification` (بسبب خطأ الـ placeholder في `HabitsView.swift:2182` داخل `HabitFocusTimerSheet`).
- **المشكلات والفرص:** `HabitsView` مزدحم جداً بـ 12 `.sheet`؛ تخزين `SmartHabitProfile` و`HabitExtendedMeta` في `UserDefaults` منفصل عن SwiftData.

### 3. المهام (Tasks)
- **الوظيفة:** إدارة المهام اليومية، المتأخرة، والقادمة، مع الأولويات، الأيقونات التلقائية، التذكيرات، والمدة التقديرية.
- **القسم / الشاشات:** `AppSection.tasks` ← `Features/DailyTasks/DailyTasksView.swift`, `AddEditTaskView.swift`, `TaskRow.swift`, `DailyTasksSummaryCard.swift`.
- **الخدمات والنماذج:** `DailyTask`, `TaskMeta`, `TaskPriorityService`, `TaskPlanMetaStore`, `TaskIconStore`, `TaskReminderService`, `DeletedTaskSnapshot`, `SmartTaskParser`.
- **الحالة:** `Implemented`
- **المشكلات والفرص:** بيانات التخطيط (`TaskPlanMetaStore`) والأيقونات (`TaskIconStore`) في `UserDefaults`؛ ترحيل/ربط المهام بالأهداف يعمل جيداً عبر `GoalTaskLink`.

### 4. الأهداف (Goals)
- **الوظيفة:** أهداف طويلة المدى مع أهداف رقمية قابلة للقياس (`GoalMeasurableTarget`)، معالم (`GoalMilestone`)، ربط بالمهام والعادات، وسجل تاريخي.
- **القسم / الشاشات:** `AppSection.goals` ← `Features/Goals/GoalsView.swift`, `GoalDetailView.swift`, `GoalEditorView.swift`, `GoalRow.swift`, `GoalPickerView.swift`, `GoalTaskPickerView.swift`.
- **الخدمات والنماذج:** `Goal`, `GoalTaskLink`, `GoalLinkService`, `GoalSmartEngine`, `GoalRoutinePersistence`, `SmartGoalParser`.
- **الحالة:** `Implemented`
- **المشكلات والفرص:** البيانات الموسعة (`GoalExtendedData`) في `UserDefaults`؛ دالة `GoalSmartEngine.combinedFraction` تعتمد متوسطاً بسيطاً بين الإشارات مما قد يقلل دقة الوزن الحقيقي للمعالم مقابل العادات.

### 5. التقويم (Calendar)
- **الوظيفة المطلوبة:** تقويم موحد يعرض المهام، العادات، النوم، والالتزامات المالية زمنياً.
- **الوضع في الكود:** يوجد فقط شريط أسبوعي داخل `HabitsView` (`HabitWeekStripView`) ونظرة تقويم شهرية خاصة بعادة واحدة (`HabitCalendarOverviewView.swift`). لا يوجد تقويم موحد على مستوى التطبيق.
- **الحالة:** `Missing`

### 6. المخطط اليومي (Daily Planner)
- **الوظيفة المطلوبة:** تخطيط اليوم بالكتل الزمنية (Time-blocking) وجدولة المهام والعادات بالساعة.
- **الوضع في الكود:** يوجد حقل `reminderMinutes` و`estimatedMinutes` في `TaskPlanMetaStore`، وقائمة «خطة اليوم» في `DashboardView` بدون جدول زمني ساعي تفاعلي.
- **الحالة:** `Partially Implemented`

### 7. المجموعات (Groups)
- **الوظيفة:** تصنيف العادات والمهام تحت مجموعات ملونة بأيقونات.
- **الشاشات:** `Features/Groups/GroupsManagerView.swift`, `GroupEditorView.swift`, `GroupPicker.swift` (تُفتح كـ `.sheet` من `HabitsView` و`DailyTasksView`).
- **الخدمات والنماذج:** `ItemGroup`, `GroupSeeder`, `GroupBucket`.
- **الحالة:** `Implemented`
- **المشكلات:** يتم إنشاء المجموعات الافتراضية محلياً على كل جهاز مما يسبب تكراراً محتملاً عند تفعيل CloudKit.

### 8. الروتين (Routines)
- **الوظيفة:** تجميع خطوات متسلسلة (صباحي/مسائي/مخصص) مع مدة زمنية وربط اختياري بعادات (`Habit Stacking`) وقوالب جاهزة.
- **الشاشات:** مكرر في مكانين: `HabitsRoutinesWorkspaceView` داخل `HabitsView.swift`، وداخل `GoalsView.swift`.
- **الخدمات والنماذج:** `Routine`, `RoutineStep`, `RoutineDayLog`, `RoutineEngine`, `GoalRoutinePersistence`.
- **الحالة:** `Implemented` (لكن مع ازدواجية واجهة).

### 9. الأذكار (Adhkar)
- **الوظيفة:** أذكار موثقة لـ 6 فترات (الصباح، المساء، النوم، الاستيقاظ، بعد الصلاة، تسابيح) مع عداد، حفظ تقدم اليوم، سجل تاريخي، وتنبيهات مستقلة.
- **الشاشات:** `Features/Habits/AdhkarView.swift` (تُفتح من شريط `HabitsView` أو من بطاقة عادة مرتبطة أو من إشعار).
- **الخدمات والنماذج:** `AdhkarCatalog`, `AdhkarPeriod`, `AdhkarProgressStore`, `AdhkarHistoryStore`, `AdhkarReminderService`.
- **الحالة:** `Implemented`
- **المشكلات:** لا يوجد زر وصول مباشر للأذكار من `DashboardView` على iPhone رغم استخدامها اليومي؛ الارتباط بالعادة يعتمد أحياناً على مطابقة الاسم.

### 10. القراءة (Reading)
- **الوظيفة:** تتبع الصفحات المقروءة والوقت المنقضي لعادات القراءة أو الكتب.
- **الشاشات:** `BookProgressUpdateSheet.swift` و`PDFBookReaderView.swift` (داخل `Features/Habits/`).
- **الخدمات والنماذج:** `ActivityProgressEngine.recordReadingSession`, `HabitSmartPersistence`, `LibraryPersistence`.
- **الحالة:** `Partially Implemented` (الارتباط بالعادة يعمل، لكن لا توجد شاشة مستقلة لتتبع القراءة خارج عادة القراءة).

### 11. مكتبتي (My Library)
- **الوظيفة:** إدارة كتب مستقلة (ورقية ورقمية) بحالة القراءة، الاقتباسات، الملاحظات، الإشارات المرجعية، وجلسات القراءة.
- **الوضع في الكود:** النماذج كاملة في `Features/Habits/Models/LibraryModels.swift` (`LibraryBook`, `ReadingSessionRecord`, `LibraryPersistence`) ومربوطة في `ActivityProgressEngine.swift` و`BackupService.swift`. **لا توجد أي شاشة UI (`MyLibraryView`) تستدعي `LibraryPersistence`.**
- **الحالة:** `Exists but Not Integrated`
- **المشكلات:** إضافة خطأ ترجمة في `ActivityProgressEngine.swift:348` (`LibraryPersistence.books` بدل `loadBooks`).

### 12. قارئ PDF (PDF Reader)
- **الوظيفة:** استيراد ملفات PDF محلياً وعرضها مع حفظ آخر صفحة ومؤقت جلسة قراءة.
- **الشاشات:** `Features/Habits/PDFBookReaderView.swift`.
- **الخدمات والنماذج:** `PDFBookStorage`, `SmartHabitProfile.bookConfig`.
- **الحالة:** `Implemented` (مرتبط بعادة قراءة حالياً فقط).

### 13. التعلم (Learning)
- **الوظيفة:** إدارة الدورات، المهارات، الدروس، وملاحظات التعلم.
- **الوضع في الكود:** لا يوجد سوى نمط `.media` («فيديوهات / دروس») في `HabitExecutionMode` و`MediaHabitConfig`.
- **الحالة:** `Missing`

### 14. المعرفة الشخصية (Personal Knowledge)
- **الوظيفة:** قاعدة ملاحظات حرة، اقتباسات عامة، وربط معرفي (Second Brain).
- **الوضع في الكود:** توجد ملاحظات متفرقة داخل `HabitProgressEntry.note`, `SleepLog.notes`, `FinanceTransaction.notes`, و`BookNote`/`BookQuote` غير المعروضة. لا توجد وحدة معرفة شخصية.
- **الحالة:** `Missing`

### 15. التعافي (Recovery)
- **الوظيفة:** درع تعافٍ للعادات الضارة (`.negative`/`.recovery`): تسجيل الرغبة، المقاومة، الانتكاسة، المحفزات الشعورية، خطط المواجهة، ومؤقت SOS.
- **الشاشات:** `Features/Habits/BadHabitSOSView.swift`.
- **الخدمات والنماذج:** `BadHabitRecoveryModels.swift`, `BadHabitRecoveryPersistence`, `ActivityProgressEngine.recordRecoveryEvent`.
- **الحالة:** `Broken / Needs Verification` (خطأ بناء في `BadHabitSOSView.swift:61` `AppGlassSurface`, وفي `WidgetSync.swift`/`HabitReminder.swift` مع `.kind`).

### 16. النوم (Sleep)
- **الوظيفة:** تسجيل ساعات النوم والاستيقاظ، الانقطاعات، مراحل Apple Health، جدول النوم لكل يوم، المنبه التحدي، وربط العادات بالنوم.
- **الشاشات:** `AppSection.sleep` ← `SleepView.swift`, `SleepLogEditorView.swift`, `SleepScheduleEditorView.swift`, `SleepChartsView.swift`, `SleepHabitLinkSheet.swift`, `DashboardSleepSummaryCard.swift`.
- **الخدمات والنماذج:** `SleepLog`, `SleepSchedule`, `SleepHabitLink`, `SleepStoreService`, `SleepCalculationService`, `SleepAnalyticsService`, `SleepInsightsEngine`, `SleepHealthKitService`, `SleepReminderService`.
- **الحالة:** `Implemented`

### 17. المالية (Finance)
- **الوظيفة:** تتبع الدخل المتغير والثابت، المصروفات، التحويلات، الحسابات، التصنيفات والتعلم التلقائي للقواعد، الميزانيات، والالتزامات القادمة.
- **الشاشات:** `AppSection.finance` ← `FinanceView.swift`, `FinanceSetupSheet.swift`, `FinanceQuickEntryView.swift`, `FinanceTransactionEditorView.swift`, `FinanceMonthlyReportView.swift`, `DashboardFinanceSummaryCard.swift`.
- **الخدمات والنماذج:** `FinanceAccount`, `FinanceCategory`, `FinanceTransaction`, `FinanceDayStatus`, `FinanceCategorizationRule`, `FinanceBudget`, `FinanceObligation`, `FinanceStoreService`, `FinanceAnalyticsEngine`, `FinanceCategorizationEngine`, `FinanceQuickEntryParser`.
- **الحالة:** `Implemented`

### 18. المجموعات المخصصة / القوائم (Collections)
- **الوظيفة:** قوائم أو مجموعات مرنة لعناصر مختلطة (روابط، كتب، أفكار، إلخ).
- **الوضع في الكود:** لا يوجد سوى `ItemGroup` لتجميع المهام والعادات فقط.
- **الحالة:** `Missing`

### 19. التحليلات والتقارير (Analytics)
- **الوظيفة:** مركز تقارير العادات (يومي/أسبوعي/شهري/سنوي وتصدير CSV/نص)، تقرير العادة التفصيلي، تقارير النوم، والتقرير المالي الشهري.
- **الشاشات:** `HabitReportView.swift`, `PerHabitDetailReportView.swift`, `SleepChartsView.swift`, `FinanceMonthlyReportView.swift`.
- **الخدمات:** `HabitReport.swift`, `ReportExporter.swift`, `SleepAnalyticsService.swift`, `FinanceAnalyticsEngine.swift`, `ActivityLedgerPersistence`.
- **الحالة:** `Implemented` (موزعة داخل كل قسم بدلاً من مركز تحليلات موحد).

### 20. المراجعة الأسبوعية (Weekly Review)
- **الوظيفة:** مراجعة أسبوعية موحدة (عادات + مهام + مالية + نوم) مع إمكانية إخفائها للأسبوع الحالي وتحديد يوم الراحة.
- **الشاشات:** مدمجة داخل `Features/Dashboard/DashboardView.swift` (ليست شاشة مستقلة).
- **الحالة:** `Implemented`

### 21. المكافآت (Rewards)
- **الوظيفة:** نظام XP، مستويات (`RewardLevel`)، شارات إنجاز، أرقام قياسية، سجل مكافآت، والحديقة الافتراضية (`GardenStage`).
- **الشاشات:** تُعرض عبر شيت/مركز المكافآت داخل `DashboardView.swift` (`showsRewardsCenter`) وفي شريط Mac العلوي.
- **الخدمات:** `RewardEngine`, `RewardPersistence`, `ActivityLedgerPersistence` (`RewardTransaction`).
- **الحالة:** `Partially Implemented` (توجد ازدواجية بين حساب `RewardEngine` للـ XP الخام ودفتر `RewardTransaction`).

### 22. التحديات (Challenges)
- **الوظيفة:** تحديات أسبوعية وشهرية (5 أيام نشطة/أسبوع، 20 إنجازاً/أسبوع، 18 يوماً/شهر، 60 إنجازاً/شهر).
- **الوضع في الكود:** ثابتة داخل `RewardEngine.evaluate` (`ChallengeProgress`)؛ لا توجد شاشة مخصصة لإنشاء تحديات خاصة بالمستخدم ولا صرف مكافأة مستقلة عند إتمامها في `RewardTransaction`.
- **الحالة:** `Partially Implemented`

### 23. الإشعارات (Notifications)
- **الوظيفة:** تذكيرات العادات (مع زر تم الإنجاز وتأجيل 15/60 دقيقة وساعات الهدوء)، تذكيرات الأذكار، تذكير المهام، ومنبه/تذكير النوم، مع نغمات مخصصة (`NotificationSoundService`).
- **الملفات:** `App/AppDelegate.swift`, `HabitReminder.swift`, `AdhkarReminderService.swift`, `TaskReminderService.swift`, `SleepReminderService.swift`, `NotificationSoundService.swift`.
- **الحالة:** `Broken / Needs Verification` (`HabitReminder.swift:330` يحتوي على خطأ بناء `meta.kind`).

### 24. الإضافة السريعة (Quick Capture)
- **الوظيفة:** التقاط ذكي بنص حر يتعرف على النوع (مهمة، عادة، جلسة عادة، مالية، نوم، هدف) والوقت والتاريخ والأولوية والمبلغ، مع تخصيص الحقول.
- **الملفات:** `Core/Capture/QuickComposerOverlay.swift`, `CaptureParser.swift`, `QuickCaptureModels.swift`, `CustomizeQuickAddSheet.swift`, `AppRootView.handleInstantQuickSave`.
- **الحالة:** `Implemented`

### 25. الإعدادات والتخصيص (Settings & Customization)
- **الوظيفة:** الثيمات (`classic`, `frost`, `aurora`), الألوان (`AppColorIdentity`), اللغة (`ar`/`en`), ساعات الهدوء، أصوات الإشعارات، خصوصية المالية، التحفيز، ترتيب الشريط السفلي وبطاقات الرئيسية، وأيقونة التطبيق.
- **الشاشات:** `SettingsView.swift`, `AppearanceCustomizationView.swift`, `VisualThemePicker.swift`, `OnboardingView.swift`.
- **الحالة:** `Implemented`

### 26. النسخ الاحتياطي والاستعادة (Backup & Restore)
- **الوظيفة:** تصدير واستيراد بصيغة JSON (`v1` إلى `v6`) مع استراتيجية الدمج دون حذف.
- **الملفات:** `Features/Settings/Backup/BackupService.swift`, `BackupModels.swift`, `BackupDocument.swift`.
- **الحالة:** `Implemented` (مع فجوات في تغطية الإعدادات وملفات PDF الفعلية وتكوين خصوصية التعافي).

### 27. الودجت (Widgets)
- **الوظيفة:** عرض حلقة إنجاز اليوم وعادات اليوم على الشاشة الرئيسية وشاشة القفل.
- **الملفات:** `Widgets/PersonalOSWidgets.swift`, `Core/Shared/WidgetSnapshot.swift`, `App/WidgetSync.swift`.
- **الحالة:** `Exists but Not Integrated` + `Broken / Needs Verification` (`WidgetSync.swift:51` لا يترجم، وهدف الـ Widget يحتاج إعداداً يدوياً في Xcode).

### 28. سيري والاختصارات (Siri & App Intents)
- **الوظيفة:** إضافة مهمة (`AddTaskIntent`) وإنجاز عادة (`CompleteHabitIntent`) عبر Siri وShortcuts.
- **الملفات:** `Features/AppIntents/PersonalOSIntents.swift`.
- **الحالة:** `Partially Implemented` (`AddTaskIntent` لا يمر بـ `ActivityProgressEngine` ولا يحدّث `WidgetSync`).

### 29. iCloud والمزامنة (iCloud & Sync)
- **الوظيفة:** مزامنة قاعدة بيانات SwiftData عبر الأجهزة.
- **الملفات:** `App/AppConfig.swift` (`cloudKitContainerID = nil`), `AppModelContainer.swift`, `Widgets/SETUP.md`.
- **الحالة:** `Planned` (معطلة حالياً وبحاجة لمعالجة تكرار المجموعات وعلاقة `Habit.logs` والبيانات المخزنة في `UserDefaults`).

### 30. Apple Watch والتكاملات المستقبلية
- **الوضع في الكود:** لا يوجد Target لـ watchOS. التكامل الصحي الوحيد هو `SleepHealthKitService.swift` لقراءة النوم من Apple Health (ومن ضمنها بيانات Apple Watch المسجلة في HealthKit).
- **الحالة:** `Missing` (كتطبيق Watch مستقل).
