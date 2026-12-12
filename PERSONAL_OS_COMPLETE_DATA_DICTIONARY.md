# PERSONAL OS — قاموس البيانات الشامل (Complete Data Dictionary)

يوثّق هذا القاموس **جميع** نماذج البيانات الفعلية في المشروع: نماذج `SwiftData` الـ 20 في `App/AppSchema.swift`، ومخازن `UserDefaults` بصيغة JSON، وإعدادات `@AppStorage`، والملفات المحلية.

---

## 1. نماذج SwiftData (`App/AppSchema.swift` — 20 نموذجاً)

### أ. النواة والمجموعات والمهام والأهداف

| النموذج | الملف | الحقول الأساسية والأنواع | العلاقات / المفاتيح |
|---|---|---|---|
| **`ItemGroup`** | `Features/Groups/Models/ItemGroup.swift` | `id: UUID`, `name: String`, `icon: String`, `colorName: String`, `sortOrder: Int`, `createdAt: Date` | يُشار إليه عبر `groupID: UUID?` في `Habit` و`DailyTask` |
| **`DailyTask`** | `Features/DailyTasks/Models/DailyTask.swift` | `id: UUID`, `title: String`, `day: Date`, `isDone: Bool`, `completedAt: Date?`, `groupID: UUID?`, `createdAt: Date` | `TaskMeta.taskID`, `GoalTaskLink.taskID`, `TaskPlanMetaStore`, `TaskIconStore` |
| **`TaskMeta`** | `Features/DailyTasks/Models/TaskMeta.swift` | `id: UUID`, `taskID: UUID`, `priorityRaw: Int` (0..3) | مرتبط بالمعرّف `DailyTask.id` |
| **`Goal`** | `Features/Goals/Models/Goal.swift` | `id: UUID`, `title: String`, `details: String`, `targetDate: Date?`, `createdAt: Date`, `statusRaw: String` (`active`/`paused`/`completed`/`archived`), `completedAt: Date?` | `GoalTaskLink.goalID`, `GoalRoutinePersistence.goalExtras` |
| **`GoalTaskLink`** | `Features/Goals/Models/GoalTaskLink.swift` | `id: UUID`, `goalID: UUID`, `taskID: UUID`, `createdAt: Date` | يربط `Goal.id` بـ `DailyTask.id` |

### ب. العادات (`Features/Habits/Models/`)

| النموذج | الملف | الحقول الأساسية والأنواع | العلاقات / المفاتيح |
|---|---|---|---|
| **`Habit`** | `Habit.swift` | `id: UUID`, `name: String`, `icon: String`, `colorName: String`, `createdAt: Date`, `createdDayKey: String`, `targetWeekdays: [Int]`, `reminderMinutes: Int?`, `identity: String`, `cue: String`, `minimumVersion: String`, `groupID: UUID?`, `logs: [HabitLog]`, `schedulePeriods: [HabitSchedulePeriod]` | علاقة Cascade مع `HabitLog` و`HabitSchedulePeriod` |
| **`HabitLog`** | `HabitLog.swift` | `id: UUID`, `date: Date`, `dayKey: String` (`yyyy-MM-dd`), `habit: Habit?` | ينتمي إلى `Habit` |
| **`HabitSchedulePeriod`** | `HabitSchedulePeriod.swift` | `id: UUID`, `startDayKey: String`, `weekdays: [Int]`, `createdAt: Date`, `habit: Habit?` | يحفظ تاريخ تغيّر أيام العادة |
| **`HabitConfig`** | `HabitConfig.swift` | `id: UUID`, `habitID: UUID`, `kindRaw: Int` (0=done, 1=counted, 2=duration, 3=negative), `targetCount: Int`, `unit: String`, `createdAt: Date` | مرتبط بـ `Habit.id` عبر `habitID` |
| **`HabitProgressEntry`** | `HabitProgressEntry.swift` | `id: UUID`, `habitID: UUID`, `dayKey: String`, `count: Int`, `note: String`, `updatedAt: Date` | صف واحد لكل `(habitID, dayKey)` |

### ج. النوم (`Features/Sleep/Models/`)

| النموذج | الملف | الحقول الأساسية والأنواع | العلاقات / المفاتيح |
|---|---|---|---|
| **`SleepLog`** | `SleepLog.swift` | `id: UUID`, `dayKey: String`, `bedtime: Date`, `wakeTime: Date`, `durationMinutes: Int`, `qualityRating: Int?` (1..5), `notes: String`, `sourceRaw: String` (`manual`/`appleHealth`), `externalSourceName: String`, `healthKitUUID: String?`, `interruptionsData: Data?`, `stagesSummaryData: Data?`, `createdAt: Date`, `updatedAt: Date` | فريد عبر `healthKitUUID` عند الاستيراد من Apple Health |
| **`SleepSchedule`** | `SleepSchedule.swift` | `id: UUID`, `weekday: Int?` (`nil` للافتراضي أو 1..7), `targetBedtimeMinutes: Int`, `targetWakeTimeMinutes: Int`, `targetDurationMinutes: Int`, `bedtimeReminderEnabled: Bool`, `bedtimeReminderLeadMinutes: Int`, `isEnabled: Bool`, `updatedAt: Date` | جدول النوم المستهدف |
| **`SleepHabitLink`** | `SleepHabitLink.swift` | `id: UUID`, `habitID: UUID`, `roleRaw: String` (`windDown`/`earlyWake`/`morningRoutine`/`sleepRelated`), `createdAt: Date` | يربط `Habit.id` بالنوم |

### د. المالية (`Features/Finance/Models/FinanceModels.swift`)

| النموذج | الحقول الأساسية والأنواع | العلاقات / المفاتيح |
|---|---|---|
| **`FinanceAccount`** | `id: UUID`, `name: String`, `kindRaw: String` (`cash`/`bank`/`wallet`/`savings`), `initialBalance: Double`, `isArchived: Bool`, `sortOrder: Int`, `createdAt: Date` | يُشار إليه في `FinanceTransaction.accountID` و`targetAccountID` |
| **`FinanceCategory`** | `id: UUID`, `key: String`, `nameAr: String`, `nameEn: String`, `kindRaw: String`, `icon: String`, `colorName: String`, `parentCategoryID: UUID?`, `keywordsRaw: String`, `isSystem: Bool`, `isUncategorized: Bool`, `sortOrder: Int`, `createdAt: Date` | تصنيف هرمي عبر `parentCategoryID` |
| **`FinanceTransaction`** | `id: UUID`, `typeRaw: String` (`income`/`expense`/`transfer`), `statusRaw: String` (`confirmed`/`expected`/`estimated`), `amount: Double`, `date: Date`, `dayKey: String`, `title: String`, `notes: String`, `categoryID: UUID?`, `subcategoryName: String`, `accountID: UUID?`, `targetAccountID: UUID?`, `workType: String`, `jobsCount: Int?`, `hoursWorked: Double?`, `wasAutoCategorized: Bool`, `createdAt: Date`, `updatedAt: Date` | يرتبط بالتصنيف والحساب والحساب الهدف |
| **`FinanceDayStatus`** | `id: UUID`, `dayKey: String`, `statusRaw: String` (`earned`/`noWork`/`noIncome`/`notRecorded`), `notes: String`, `updatedAt: Date` | حالة الدخل المتغير لليوم |
| **`FinanceCategorizationRule`** | `id: UUID`, `normalizedKeyword: String`, `categoryID: UUID`, `transactionTypeRaw: String`, `hitCount: Int`, `updatedAt: Date` | قاعدة تعلم محلي مرتبطة بـ `FinanceCategory.id` |
| **`FinanceBudget`** | `id: UUID`, `categoryID: UUID`, `monthlyLimit: Double`, `isEnabled: Bool`, `updatedAt: Date` | ميزانية شهرية لكل `categoryID` |
| **`FinanceObligation`** | `id: UUID`, `title: String`, `amount: Double`, `dueDate: Date`, `categoryID: UUID?`, `isPaid: Bool`, `createdAt: Date` | التزام قادم مرتبط اختيارياً بالتصنيف |

---

## 2. مخازن JSON في UserDefaults (بيانات النطاقات خارج SwiftData)

| المفتاح (`UserDefaults.standard`) | المدير / الملف | البنية المخزنة |
|---|---|---|
| `personalos.activity.events.v1` | `ActivityLedgerPersistence` (`ActivityProgressEngine.swift`) | `[ActivityEvent]` (بحد أقصى 1500 حدث؛ يحتوي `eventKey`, `domain`, `entityID`, `isPrivate`) |
| `personalos.rewards.transactions.v1` | `ActivityLedgerPersistence` | `[RewardTransaction]` (`sourceEventKey`, `domain`, `xpAmount`, `status: awarded/reverted`) |
| `personalos.rewards.state.v1` | `RewardPersistence` (`Habit+Logic.swift`) | `RewardStoreState` (`unlockedDates`, `history`, `records`, `peakXP`) |
| `personalos.goals_routines.state.v1` | `GoalRoutinePersistence` (`Goal+Logic.swift`) | `GoalRoutineStoreState` (`goalExtras`, `routines`, `routineLogs`) |
| `phase04.habit.meta.v1` | `HabitManagementPersistence` (`HabitConfig.swift`) | `[habitUUID: HabitExtendedMeta]` (`isArchived`, `weeklyTarget`, `plannedRestWeekdays`) |
| `phase07.habit.extraReminders.v1` | `HabitReminderPersistence` (`HabitReminder.swift`) | `[habitUUID: [Int]]` (تذكيرات إضافية بالدقائق) |
| `personalos.habit.smartProfiles.v1` | `HabitSmartPersistence` (`HabitSmartFeatures.swift`) | `[habitUUID: SmartHabitProfile]` (نمط التنفيذ، مؤقت التركيز، إعدادات الكتاب/الوسائط/الأذكار) |
| `personalos.habit.sessionLogs.v1` | `HabitSmartPersistence` | `[habitUUID: [dayKey: DailyHabitSessionLog]]` (ملخص يومي للوقت والصفحات والوسائط) |
| `personalos.habit.individualSessions.v1` | `HabitSmartPersistence` | `[HabitSessionRecord]` (جلسات منفصلة بوقت البدء والانتهاء) |
| `personalos.library.books.v1` | `LibraryPersistence` (`LibraryModels.swift`) | `[LibraryBook]` (الكتب، الاقتباسات، الملاحظات، `linkedHabitID`, `linkedGoalID`) |
| `personalos.library.sessions.v1` | `LibraryPersistence` | `[ReadingSessionRecord]` (جلسات القراءة الرقمية والورقية) |
| `personalos.adhkar.progress.v2` | `AdhkarProgressStore` (`AdhkarModels.swift`) | `StoredState` (`dayKey`, `countsByPeriod`) — عداد اليوم الحالي فقط |
| `personalos.adhkar.history.v1` | `AdhkarHistoryStore` (`AdhkarModels.swift`) | `[AdhkarSessionRecord]` (معرّفه `period|dayKey`) |
| `personalos.recovery.profiles.v1` | `BadHabitRecoveryPersistence` | `[habitUUID: BadHabitRecoveryProfile]` (الأهداف، المحفزات، البدائل، المراجعات) |
| `personalos.recovery.events.v1` | `BadHabitRecoveryPersistence` | `[habitUUID: [BadHabitRecoveryEvent]]` (رغبة/مقاومة/انتكاسة) |
| `personalos.recovery.privacy.v1` | `BadHabitRecoveryPersistence` | `RecoveryPrivacySettings` (`hideDetailsOnLockScreen`, `excludeFromPublicActivityFeed`, `includeInBackup`, `disableDetailedNotes`) |
| `dashboard.dailyPriorities.v1` | `DailyPriorityStore` | `Pins` (`habitIDs: Set<UUID>`, `taskIDs: Set<UUID>`) |
| `task.planMeta.<taskUUID>` | `TaskPlanMetaStore` | `Meta` (`reminderMinutes: Int?`, `estimatedMinutes: Int?`) |
| `tasks.icons.v1` | `TaskIconStore` (`TaskIconLibrary.swift`) | `[taskUUID: String]` (اسم الأيقونة المثبتة) |

---

## 3. إعدادات التطبيق وتفضيلات المستخدم (`AppSettingsKeys` & `@AppStorage`)

- **الهوية والمظهر (`AppSettingsKeys`):** `appAccent`, `appVisualTheme`, `appColorIdentity`, `appAppearance`, `appTextSize`, `appLanguage`, `userDisplayName`, `hasCompletedOnboarding`, `appSectionOrder`, `appDashboardCardOrder`, `appHiddenDashboardCards`, `appSelectedIconName`.
- **التنبيهات والأذكار:** `quietHoursEnabled`, `quietStartMinutes`, `quietEndMinutes`, `appNotificationSoundID`, `appAdhkarNotificationSoundID`, `adhkarMorningEnabled`, `adhkarMorningMinutes`, `adhkarEveningEnabled`, `adhkarEveningMinutes`.
- **التحفيز والمراجعة:** `gamificationEnabled`, `virtualGardenEnabled`, `busyDayStamp`, `busyDayKey`, `weeklyReviewDismissedWeek`, `weeklyReviewRestWeekday`.
- **المالية:** `financeIncomePattern`, `financeCurrencyCode`, `financeEmergencyTarget`, `financeHasCompletedSetup`, `financePrivacyLockEnabled`, `financeHideAmounts`.
- **النوم:** `sleep.challengeAlarmEnabled`, `sleep.challengeDifficulty`, `sleep.challengeWakeMinutes`, ومفتاح `alarmIDDefaultsKey` في `SleepReminderService`.
- **الالتقاط السريع (`QuickCaptureKeys`):** `quickAddShowLabels`, `quickAddShowDescription`, `quickAddActionOrder`, `quickAddVisibleTypes`, `quickAddTypeOrder`, `quickAddDefaultType`, `quickAddAutoFocus`, `quickAddCloseAfterSave`.
- **عرض العادات:** `habits.viewMode` (`timeline` / `list`).

---

## 4. المخازن المشتركة والملفات المحلية

| المخزن | المسار / المعرّف | المحتوى |
|---|---|---|
| **App Group Snapshot** | `UserDefaults(suiteName: "group.com.ahmedalwaseai.personalos")` (`WidgetSnapshot.swift`) | `WidgetSnapshot` (`dayKey`, `done`, `total`, `habits: [WidgetHabitItem]`, `updatedAt`) |
| **ملفات الكتب PDF** | `Application Support/PersonalOSBooks/<UUID>.pdf` (`PDFBookStorage.swift`) | ملفات PDF المستوردة محلياً لقراءتها دون إنترنت |
| **النسخة الاحتياطية** | `PersonalOS-YYYY-MM-DD.json` (`BackupService.swift`) | ملف JSON بإصدار `v6` يجمع نماذج SwiftData ومخازن UserDefaults |
