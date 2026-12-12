# Personal OS 2 — Future iCloud & CloudKit Readiness Guide

**التاريخ:** 2026-12-10  
**الحالة الحالية:** `cloudKitDatabase: .none` (التخزين محلي 100%؛ لم يتم تفعيل CloudKit أو iCloud Sync في هذه المرحلة).

---

## 1. التقييم المعماري للجاهزية المستقبلية

1. **نقاط القوة الحالية:**
   - جميع نماذج SwiftData الـ 24 في `AppSchemaV10` تملك قيماً افتراضية للخصائص وتعتمد معرّفات `UUID` صريحة.
   - العلاقات المرجعية بين الكيانات (`GoalTaskLink`, `HabitConfig`, `HabitProgressEntry`, `TaskMeta`, `SleepHabitLink`) تعتمد معرّفات `UUID` بدلاً من علاقات معقدة متشابكة، مما يسهل التزامن التدريجي.
   - وجود `DataIntegrityService` و`DomainRelationshipService` يضمن إزالة المكررات والروابط اليتيمة الناتجة عن تعارضات المزامنة مستقبلاً.

2. **الفجوات التي يجب معالجتها قبل تفعيل CloudKit مستقبلاً:**
   - **إزالة قيود `@Attribute(.unique)` إن وُجدت** ومراجعة خصائص العلاقات الاختيارية (`@Relationship` يجب أن تكون اختيارية أو ذات قيم افتراضية في CloudKit).
   - **نقل البيانات الأصلية من `UserDefaults` إلى SwiftData أو `NSUbiquitousKeyValueStore`:** المخازن التخصصية مثل `LibraryPersistence`, `LearningKnowledgeStore`, `CollectionsStore`, `WellbeingIntelligenceEngine`, `GoalRoutinePersistence`, `TaskIntelligencePersistence` مخزنة حالياً في `UserDefaults.standard` المحلية ولن تتزامن تلقائياً عبر CloudKit ما لم تُنقل إلى SwiftData أو طبقة مزامنة مخصصة.
   - **سياسة حل التعارض (Conflict Resolution):** تحديث `updatedAt` على النماذج واعتماد `last-writer-wins` للكيانات، مع دمج السجلات اليومية (`HabitLog`, `SleepLog`) بالـ `dayKey` دون حذف.
   - **تغليف عمليات الكتابة:** استخدام `BackupService` v10 (مع Checksum) كشبكة أمان قبل تفعيل أي مزامنة سحابية في مرحلة لاحقة.
