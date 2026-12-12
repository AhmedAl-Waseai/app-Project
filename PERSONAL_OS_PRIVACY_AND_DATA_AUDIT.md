# PERSONAL OS — تدقيق الخصوصية والأمان والنسخ الاحتياطي (Privacy & Data Integrity Audit)

تراجع هذه الوثيقة حماية البيانات الحساسة (التعافي والمالية)، اكتمال منظومة النسخ الاحتياطي والاستعادة، سلامة الحذف والتراجع، وجاهزية iCloud.

---

## 1. تدقيق الخصوصية والبيانات الحساسة

### أ. خصوصية بيانات التعافي (`BadHabitRecoveryPersistence`)
- **الإعدادات الموجودة (`RecoveryPrivacySettings`):**
  - `hideDetailsOnLockScreen = true`
  - `excludeFromPublicActivityFeed = true`
  - `includeInBackup = false`
  - `disableDetailedNotes = false`
- **السلوك الفعلي في الكود:**
  - **الإشعارات (`HabitReminder.swift`):** تخفي اسم العادة وتستبدله بنص عام («تذكير شخصي / لديك متابعة خاصة») عند تفعيل `hideDetailsOnLockScreen` — **ملاحظة:** السطر 330 به خطأ ترجمة حالياً (`.meta(for:).kind`).
  - **الودجت (`WidgetSync.swift`):** يستبعد عادات التعافي من `WidgetSnapshot` عند تفعيل الخصوصية — **ملاحظة:** السطر 51 به نفس خطأ الترجمة.
  - **الخط الزمني العام (`ActivityLedgerPersistence`):** تسجل أحداث التعافي بـ `isPrivate = true` وتُستبعد من `publicTimeline(includePrivate: false)`.
  - **النسخ الاحتياطي (`BackupService.swift`):** يحترم `privacy.includeInBackup`؛ إذا كان `false` (الافتراضي)، لا يصدّر `recoveryProfiles` ولا `recoveryEvents` ولا أحداث `ActivityEvent` الخاصة بنطاق `.recovery`.
- **فجوة مكتشفة:** لا توجد في `SettingsView.swift` أو داخل `BadHabitSOSView` واجهة واضحة تسمح للمستخدم بتبديل خيار `includeInBackup` أو `disableDetailedNotes` بسهولة، أو مراجعة سياسة الخصوصية قبل التصدير.

### ب. خصوصية البيانات المالية
- **الإعدادات الموجودة:** `financePrivacyLockEnabled` (قفل بالبصمة/رمز الدخول) و`financeHideAmounts` (إخفاء الأرقام افتراضياً) في `SettingsView.swift` و`AppSettingsKeys`.
- **تطبيق فعلي:** البيانات المالية لا تُرسل إلى `WidgetSnapshot` ولا إلى `ActivityLedgerPersistence` (جيد جداً)، لكن يجب التأكد عند مشاركة ملف النسخة الاحتياطية JSON أن المستخدم يعلم أن الملف **غير مشفر (Plaintext JSON)** ويحتوي كافة معاملاته المالية.

---

## 2. مصفوفة تغطية النسخ الاحتياطي (`BackupService.swift` — الإصدار v6)

| مصدر البيانات | التصدير (`export`) | الاستعادة (`restore` - Merge) | ملاحظات وفجوات |
|---|---|---|---|
| **SwiftData: النواة والروتين** (`ItemGroup`, `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry`, `DailyTask`, `TaskMeta`, `Goal`, `GoalTaskLink`) | ✅ مغطى | ✅ مغطى | يطابق `ItemGroup` بالمعرّف أو الاسم لمنع التكرار، ويحافظ على UUIDs. |
| **SwiftData: النوم** (`SleepLog`, `SleepSchedule`, `SleepHabitLink`) | ✅ مغطى (v4+) | ✅ مغطى | يمنع تكرار `SleepLog` عبر `id` و`healthKitUUID`. |
| **SwiftData: المالية** (7 كيانات: `FinanceAccount`, `Category`, `Transaction`, `DayStatus`, `Rule`, `Budget`, `Obligation`) | ✅ مغطى (v5+) | ✅ مغطى | يطابق الحسابات بالاسم والنوع، والتصنيفات بالـ `key`. |
| **UserDefaults: الروتين والأهداف الموسعة** (`GoalRoutinePersistence`) | ✅ مغطى (v3+) | ✅ مغطى | — |
| **UserDefaults: المكافآت** (`RewardPersistence`, `ActivityLedgerPersistence`) | ✅ مغطى (v3/v6) | ✅ مغطى | يأخذ `max(peakXP)` ويدمج `RewardTransaction` بـ `sourceEventKey`. |
| **UserDefaults: العادات الذكية والمكتبة والأذكار** (`HabitSmartPersistence`, `LibraryPersistence`, `AdhkarHistoryStore`) | ✅ مغطى (v6) | ✅ مغطى | — |
| **UserDefaults: التعافي** (`BadHabitRecoveryPersistence`) | ⚙️ مشروط | ✅ مغطى | يُصدَّر فقط إذا كان `includeInBackup == true`. |
| **UserDefaults: أولويات اليوم وأيقونات وتخطيط المهام** (`DailyPriorityStore`, `TaskIconStore`, `TaskPlanMetaStore`, `HabitManagementPersistence`, `HabitReminderPersistence`) | ✅ مغطى | ✅ مغطى | مدمج داخل `BackupHabit` و`BackupTask`. |
| **UserDefaults: إعدادات التطبيق والمظهر والأذكار اليومية** (`AppSettingsKeys`, `QuickCaptureKeys`, `AdhkarProgressStore`) | ❌ **غير مغطى** | ❌ **غير مغطى** | تفضيلات اللغة، الثيم، ترتيب الشريط، ساعات الهدوء، والعملة المالية لا تُنسخ في الملف. |
| **الملفات المحلية: كتب PDF** (`PDFBookStorage`) | ❌ **غير مغطى** | ❌ **غير مغطى** | يتم نسخ اسم الملف فقط (`pdfFileName`)؛ إذا استُعيدت النسخة على جهاز آخر، لن توجد ملفات PDF الفعلية في مجلد `Application Support/PersonalOSBooks/`. |

---

## 3. سلامة الحذف والتراجع (`Delete` & `Undo`) وجاهزية iCloud

1. **تنظيف المعرفات اليتيمة عند الحذف:**
   - عند حذف مهمة (`DailyTasksView`): يحفظ `DeletedTaskSnapshot` روابط `GoalTaskLink` للاستعادة عند Undo؛ لكن عند حذف المهمة نهائياً من مسار الإضافة السريعة أو من غير `DailyTasksView`، قد تبقى سجلات `TaskPlanMetaStore` أو `DailyPriorityStore` في `UserDefaults`.
   - عند حذف عادة (`HabitsView.delete`): ينظف `HabitProgressService`, `HabitSmartPersistence`, `BadHabitRecoveryPersistence`, `PDFBookStorage`، لكنه **لا يزيل** معرف العادة من `GoalExtendedData.linkedHabitIDs` أو `RoutineStep.linkedHabitID` أو `SleepHabitLink` أو `LibraryBook.linkedHabitID`.
2. **عوائق تفعيل CloudKit (`AppConfig.cloudKitContainerID`):**
   - **البيانات في `UserDefaults`:** أكثر من 15 مخزناً (بما فيها الروتين، القراءة، المكتبة، التعافي، الأذكار، السجل الموحد، والإعدادات الذكية) لن تتزامن عبر أجهزة المستخدم إذا فُعّل CloudKit للـ SwiftData فقط.
   - **قيود مخطط SwiftData:** علاقة `Habit.logs` و`Habit.schedulePeriods` غير اختيارية (`[HabitLog] = []`) وتفتقر بعض النماذج لقيم افتراضية صارمة متوافقة مع متطلبات CloudKit، كما أن `GroupSeeder` يولّد مجموعات افتراضية على كل جهاز مما يسبب تكراراً عند المزامنة الأولى.
