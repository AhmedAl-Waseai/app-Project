# PERSONAL OS — BACKUP AND PRIVACY ROADMAP
## مصفوفة تغطية النسخ الاحتياطي (v7)، وحماية الخصوصية والتشفير

---

## 1. مصفوفة تغطية النسخ الاحتياطي الحالي (`BackupService.swift` — الإصدار v7)

| فئة البيانات | الحالة في Backup v7 | التفاصيل / الفجوة المؤكدة | الأولوية |
|---|---|---|---|
| **SwiftData Core (20 نموذجاً)** | **مغطاة بالكامل** | تشمل `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry`, `ItemGroup`, `DailyTask`, `TaskMeta`, `Goal`, `GoalTaskLink`, `Sleep*`, وجميع نماذج `Finance*` السبعة (مع حقول `FinanceObligation` الذكية في v7). | مكتمل |
| **UserDefaults Metadata** | **مغطاة جزئياً** | يشمل: `HabitManagementPersistence`, `HabitSmartPersistence`, `BadHabitRecoveryPersistence` (اختيارياً حسب `includeInBackup`), `TaskPlanMetaStore`, `TaskIconStore`, `DailyPriorityStore`, `GoalRoutinePersistence`, `LibraryPersistence`, `AdhkarHistoryStore`, `ActivityLedgerPersistence`. | مكتمل للكيانات |
| **`AppSettingsKeys` & `QuickCaptureKeys`** | **غير مغطاة** | تفضيلات المظهر، اللغة، اسم العرض، إعدادات المالية، وإعدادات المراجعة الأسبوعية لا تُصدَّر في النسخة الاحتياطية. | **P1** |
| **`AdhkarProgressStore` (تقدم اليوم الحي)** | **غير مغطاة** | أذكار اليوم غير المكتملة بعد (العدادات الحية قبل الحفظ في `AdhkarHistoryStore`) تضيع عند الاستعادة على جهاز جديد. | **P1** |
| **ملفات PDF الفعلية (`PersonalOSBooks/`)** | **غير مغطاة** | `BackupService` يحفظ اسم ملف PDF (`pdfFileName`) فقط في `HabitBookConfig` / `LibraryBook` ولا يضمّن ملفات PDF الثنائية من `Application Support/PersonalOSBooks/`. | **P1/P2** (حزمة `.posbackup` / ZIP) |

---

## 2. فجوات الخصوصية والأمان المؤكدة (Privacy & Security Gaps)

1. **غياب واجهة `RecoveryPrivacySettings` في `SettingsView.swift`:**
   - النموذج `RecoveryPrivacySettings` يدعم 4 ضوابط مهمة: `includeInBackup`, `disableDetailedNotes`, `hideDetailsOnLockScreen`, `excludeFromPublicActivityFeed`.
   - لكن لا يوجد أي `Toggle` لهذه الضوابط في `SettingsView.swift`، ما يعني أن المستخدم لا يستطيع تعديلها من الواجهة.
2. **تصدير JSON كنص صريح غير مشفر (Plaintext JSON):**
   - `BackupService.export` ينتج ملف JSON مقروءاً يحتوي على البيانات المالية وسجلات النوم (والتعافي إذا فُعّل) دون تشفير ودون تنبيه واضح للمستخدم عند التصدير.
3. **إخفاء الأرصدة المالية (`financeHideBalances`):**
   - مدعوم داخل التطبيق عبر `FinanceAnalyticsEngine.formattedAmountOrMasked`، لكن يجب التحقق من تطبيقه أيضاً في أي ملخص مستقبلي للودجات أو شاشة القفل.

---

## 3. خارطة التنفيذ (Backup & Privacy Phases)

### المرحلة P0/P1 (آمنة ولا تكسر التوافق):
- **عرض تحذير صريح في `SettingsView`** عند تصدير النسخة الاحتياطية: *"النسخة الاحتياطية بصيغة JSON غير مشفّرة؛ احفظها في مكان آمن ولا تشاركها."*
- **إضافة قسم "خصوصية التعافي" في `SettingsView`** يربط مباشرة مع `RecoveryPrivacySettings` (التخزين في النسخة، إخفاء التفاصيل عن شاشة القفل، منع الملاحظات التفصيلية، العزل عن التغذية العامة).
- **إضافة `AppSettingsKeys` الاختيارية و`AdhkarProgressStore`** إلى `BackupFile` (مع الحفاظ على التوافق الخلفي مع v4–v7).

### المرحلة P2 (حزمة النسخ المشفّرة `.posbackup` + ملفات PDF):
- دعم التصدير كحزمة مضغوطة (Archive/Directory Bundle) تحتوي `backup.json` + مجلد `Books/` لملفات PDF الفعلية.
- دعم تشفير النسخة الاحتياطية بكلمة مرور اختيارية باستخدام `CryptoKit` (`AES.GCM` + مشتق مفتاح `HKDF`/`PBKDF2` أو `SymmetricKey`) مع تحذير واضح عند فقدان كلمة المرور.
- حماية التطبيق الاختيارية بـ **Face ID / Touch ID (`LocalAuthentication`)** لقسم المالية والتعافي.
