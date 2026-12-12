# Personal OS 2 — Phase 2D: Storage & Query Performance Optimization

**التاريخ:** 2026-12-10  
**الملفات المعدلة:** `App/WidgetSync.swift`، `App/AppRootView.swift`، و`Features/Finance/FinanceQuickEntryView.swift`.

---

## 1. تصفية إشعارات `ModelContext.didSave` وتقليل تحديثات الودجت

- **المشكلة السابقة:** كان `AppRootView` يستقبل إشعار `ModelContext.didSave` دون فحص محتواه، ويستدعي `WidgetSync.scheduleRefresh(in: context)` على كل حفظ، بما في ذلك حفظ معاملات المالية (`FinanceTransaction`, `FinanceAccount`, `FinanceObligation`) أو سجلات النوم (`SleepLog`)، مما يؤدي إلى جلب 5 كيانات SwiftData وإعادة بناء لقطات الودجت بلا داعٍ.
- **الحل المنفذ (`WidgetSync.shouldRefresh(for:)`):**
  - فحص مفاتيح `insertedIdentifiers` و`updatedIdentifiers` و`deletedIdentifiers` في `notification.userInfo`.
  - السماح بتحديث الودجت فقط إذا كان هناك `PersistentIdentifier` ينتمي إلى الكيانات المؤثرة فعلياً في الودجت: `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitConfig`, `HabitProgressEntry`, `DailyTask`, `TaskMeta`, `Goal`, `GoalTaskLink` (مع الرجوع الآمن لتحديث الودجت إذا لم تتوفر المعرّفات في `userInfo`).
  - النتيجة: حفظ المالية أو النوم أو القواعد المالية لم يعد يسبب إعادة بناء `WidgetSnapshot` أو `WidgetCenter.shared.reloadTimelines`.

---

## 2. تحسين `FinanceQuickEntryView` وتقليل الحسابات أثناء الكتابة

- **المشكلة السابقة:** كان `recentFinanceSuggestions` يُحسب كـ computed property داخل `body` عند كل تغيير نصي، مكرراً المسح على كامل مصفوفة `transactions`، بينما التحليل الذكي (`FinanceQuickEntryParser`) يستخدم بالفعل `cachedCategories`, `cachedRules`, `cachedPastTxs` مع مهلة 180ms على `Task.detached`.
- **الحل المنفذ:**
  - تحويل `recentFinanceSuggestions` إلى حالة مخبأة `cachedRecentSuggestions` تُبنى مرة واحدة عبر `buildRecentFinanceSuggestions()` وتُقيّد بأحدث 50 معاملة فقط.
  - الإبقاء على `cachedPastTxs` (بحد 100 معاملة) و`Task.sleep(for: .milliseconds(180))` مع `Task.detached` لتفادي حجب الخيط الرئيسي (`MainActor`) أثناء الكتابة السريعة.

---

## 3. تشغيل فحص السلامة الموحد عند الإقلاع

- استبدال `HabitLogService.dedupeAll(in: context)` في `AppRootView.repairDuplicateLogs()` باستدعاء `DataIntegrityService.auditAndRepair(in: context)` الذي يجمع إزالة التكرارات وتنظيف المراجع اليتيمة في تمريرة واحدة عند بدء التشغيل، ولا يُجري `context.save()` أو `WidgetSync.refresh()` إلا عند وجود إصلاحات فعلية (`report.totalRepaired > 0`).
