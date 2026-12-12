# Personal OS 2 — Phase 2B: Schema & Migration Strategy

**التاريخ:** 2026-12-10  
**المرجع:** `App/AppSchemaVersions.swift`، `App/AppSchema.swift`، و`App/AppModelContainer.swift`.

---

## 1. استراتيجية المخطط الحالية (`AppSchemaV10`)

- **الإصدار النشط:** `AppSchemaV10` (يضم 24 نموذج `@Model`).
- **إعدادات CloudKit:** `cloudKitDatabase: .none` (التخزين محلي بالكامل في المرحلة الحالية وفق القواعد المعتمدة).
- **عدم الحاجة لرفع Schema غير مبرر:** بما أن المخطط V10 مستقر ويحتوي على جميع النماذج الأساسية للمراحل الحالية، لم يتم إنشاء V11 فارغ بلا تغيير بنية، مع بقاء المخطط مغلقاً للتغييرات إلا عند الحاجة الفعلية.

---

## 2. خطة الترحيل (`AppMigrationPlan`)

1. **`AppSchemaV1` ← `AppSchemaV2` (Custom Stage `backfillV2`):**
   - تعبئة `createdDayKey` للعادات الحالية وإنشاء `HabitSchedulePeriod` المبدئية في `didMigrate` مع حفظ السياق.
2. **`AppSchemaV2` ← `AppSchemaV10` (Lightweight Stages):**
   - إضافة النماذج والجداول والحقول الاختيارية أو ذات القيم الافتراضية بسلاسة عبر `MigrationStage.lightweight`.

---

## 3. قواعد الترحيل المستقبلية الآمنة (Future Migration Playbook)

1. **إضافة نسخة مجمدة جديدة (`AppSchemaV11`)** قبل أي تعديل على خصائص `@Model` قائمة.
2. **تفضيل الحقول ذات القيم الافتراضية أو الاختيارية** لدعم الترحيل الخفيف (`lightweight`) كلما أمكن.
3. **استخدام `MigrationStage.custom`** عند إعادة تسمية الحقول أو تحويل العلاقات أو تنظيف التكرارات أثناء الترحيل.
4. **التحقق بعد الترحيل:** استدعاء `DataIntegrityService.auditAndRepair(in:defaults:)` عند الحاجة لضمان خلو القاعدة المرحلة من المكررات أو الروابط اليتيمة.
5. **النسخ الاحتياطي المسبق:** فصل `BackupFile` عن نماذج SwiftData يضمن إمكانية قراءة واستيراد النسخ القديمة (v1–v10) مهما تطوّر `AppSchema`.
