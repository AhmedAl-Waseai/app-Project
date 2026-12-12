# PERSONAL OS 2 — PHASE COMPLETION REPORT

**التاريخ:** 2026-12-11  

## ملخص تنفيذ المراحل (5B → 5F)

### Phase 5B — Dashboard Completion
- ضبط حد الأولويات الافتراضي في لوحة اليوم إلى 5 عناصر (`prefix(5)`).
- دعم تثبيت/إلغاء تثبيت الهدف الرئيسي (`pinnedMainGoalID`) مع توضيح `insufficientDataReason` عند نقص البيانات.
- إنشاء `DashboardTimelineCard` بـ 5 فترات يومية (الفجر/الصباح، الظهر، العصر، المساء، الليل)، تفتح الفترة الحالية تلقائياً، وتُحفظ حالة الطي/التوسيع لكل فترة بشكل مستقل في `DashboardTimelinePeriodStore`.
- إضافة بطاقة ملخص نهاية اليوم (`EveningReviewStore`) مع ملاحظة اختيارية واقتراح للغد.
- إضافة نوع `.intention` في `QuickComposerOverlay` و`AppRootView` مع الحفظ الفوري والتراجع (Undo).

### Phase 5C — Daily Planner + Tasks + Intentions
- إنشاء `IntentionsInboxView` كصندوق للأفكار غير الملزمة داخل `PlanWorkspaceHubView` (`PlanWorkspaceTab.intentions`) دون إضافة تبويب رئيسي جديد على iPhone.
- دعم التحويل الاختياري للنية إلى مهمة أو هدف أو مشروع أو عادة أو كتاب (`LibraryBook`) أو دورة (`LearningCourse`) مع منع التحويل المكرر والاحتساب المزدوج.
- ترقية `DailyPlannerView` ليشمل 4 أوضاع تقويم (`monthly`, `weekly`, `daily`, `agenda`) مع احترام `weekStartWeekdayOverride` في `SettingsView`.
- إضافة `WeeklyPlanDraftStore` وتدفق إنشاء/مراجعة/تثبيت/اعتماد مسودة الخطة الأسبوعية بصورة صريحة.
- دمج `ExecutionReflectionSheet` في `DailyTasksView`.

### Phase 5D — Habits + Goals + PersistentFocusBar
- بناء `FocusSessionCoordinator.shared` لإدارة مؤقت واحد (`Task`) عبر التطبيق.
- ربط `FocusTimerView` بالمنسق بحيث يستمر المؤقت عند إغلاق الشاشة ويظهر عبر `PersistentFocusBar` على iOS (فوق شريط التبويبات) وmacOS (أسفل اليمين).
- إضافة خيار تثبيت الهدف كهدف رئيسي وورقة أسباب التعثر في `GoalDetailView`.
- عرض ثبات 30 يوماً وتسمية `قوة العادة (تقدير Heuristic)` وورقة أسباب التعثر في `PerHabitDetailReportView`.

### Phase 5E — Finance + Library + Analytics + Sleep
- دمج `ExecutionReflectionStore.reasonFrequency` والملاحظات المسجلة في `AnalyticsCenterView` بوسم `حقيقة مسجلة` (دون أي XP).
- معالجة حالات عدم كفاية البيانات في شبكة المجالات (`—` بدلاً من نسب 0٪ المضللة) وتمييز التقديرات التحليلية بوضوح.
- إضافة ملاحظة صريحة في `SleepView` و`SleepReportQuickSheet` بأن المؤشرات وصفية للعافية والتعافي وليست تشخيصاً طبياً.
- التحقق من حذف الكتاب المتسلسل (`LibraryPersistence.deleteBookRecord`) وتصنيف المالية المحلي (`FinanceCategorizationEngine`).

### Phase 5F — RTL, Accessibility & Platform Polish
- إصلاح تراكب `PersistentFocusBar` في `AppRootView.swift` لفصل نسخة iOS عن نسخة macOS.
- تصحيح تحويل النوايا للقراءة والتعلم في `IntentionsInboxView.swift` إلى `LibraryBook` و`LearningCourse`.
- فرض اتجاه LTR للنطاقات الزمنية في `DashboardTimelineCard` وتوسيع أهداف اللمس وإضافة تلميحات وتسميات VoiceOver.
