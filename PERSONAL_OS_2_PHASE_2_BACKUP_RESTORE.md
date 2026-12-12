# Personal OS 2 — Phase 2C: Backup & Restore Architecture

**التاريخ:** 2026-12-10  
**الملفات المعدلة:** `Features/Settings/Backup/BackupModels.swift` و`Features/Settings/Backup/BackupService.swift`.

---

## 1. ما تم تطويره في النسخ الاحتياطي (الإصدار v10)

### أ. توسيع التغطية الكاملة
- **`BackupFile.currentVersion = 10`** (مع الحفاظ على التوافق الكامل لاستيراد ملفات **v1 إلى v10**).
- إضافة الحقول الناقصة سابقاً (اختيارية للتوافق الرجعي):
  - `taskIntelligence`: المهام الفرعية، قواعد التكرار، والاعتماديات (`TaskIntelligencePersistence`).
  - `goalSignalWeights`: أوزان إشارات الأهداف (`GoalIntelligenceStore`).
  - `planningPreferences`: تفضيلات التخطيط اليومي (`PlanningPreferencesStore`).
- استكمال `BackupAppSettings`:
  - `userDisplayName`, `busyDayKey`, `dashboardCardOrder`, `hiddenDashboardCards`, `sectionOrder`
  - `financeIncomePattern`, `financeCurrencyCode`, `financeEmergencyTarget`, وتذكيرات الالتزامات المالية (`financeObligationReminder*`).
- **إصلاح تمرير `defaults`:** تمرير معامل `defaults` الصريح إلى `GoalRoutinePersistence.load/save` و`RewardPersistence.load/save` في التصدير والاستيراد (بدلاً من الاعتماد الضمني على `.standard`).

### ب. الميتاداتا والتحقق من السلامة (`BackupIntegrityMetadata`)
- يضيف التصدير حقول الميتاداتا التالية داخل `BackupFile`:
  - `version`: رقم إصدار النسخة الاحتياطية (`10`).
  - `schemaVersion`: رقم مخطط SwiftData (`10`).
  - `appVersion`: رقم إصدار التطبيق.
  - `exportedAt`: تاريخ ووقت الإنشاء بصيغة ISO-8601.
  - `sections`: قائمة الأقسام غير الفارغة المضمنة في الملف.
  - `integrity`: بصمة `SHA256` معيارية (`checksumSHA256`) + خريطة `recordCounts` لعدد السجلات.

### ج. الاستيراد الآمن، التراجع، وفحص ما بعد الاستيراد
1. **التحقق المسبق (`BackupService.validate(_:)` / `decodeAndValidate(_:)`):**
   - فحص صيغة JSON، تطابق `format == "personal-os-backup"`، صلاحية `version` (`1...currentVersion`)، ومطابقة `recordCounts` وبصمة `SHA256` إذا وُجدت `integrity`.
   - رفض الملفات التالفة أو المعدّلة أو ذات الإصدار الأحدث قبل أي تعديل على `ModelContext` أو `UserDefaults`.
2. **استيراد دمج متكرر الآثار (Idempotent Merge):**
   - تكرار الاستيراد للملف نفسه لا يكرر العادات أو المهام أو الأهداف أو الروابط أو المعاملات المالية أو سجلات النوم.
3. **حماية التراجع (Rollback Protection):**
   - أخذ لقطة مسبقة لمفاتيح `UserDefaults` المتأثرة مع `context.rollback()` عند حدوث أي خطأ أثناء الحفظ.
4. **فحص السلامة بعد الاستيراد:**
   - تشغيل `DataIntegrityService.auditAndRepair(in: context, defaults: defaults)` بعد إتمام الاستيراد لتنظيف أي روابط يتيمة أو مكررات موروثة من نسخ قديمة.
