# PERSONAL OS 2 — ARCHITECTURE CHANGELOG

**التاريخ:** 2026-12-11  

## 1. المخازن والخدمات المضافة (خارج تعديل AppSchema للحفاظ على التوافق)
- `Core/Capture/IntentionsInboxStore.swift`: مخزن صندوق النوايا (`personalos.intentions.inbox.v1`) مع منع التحويل المكرر (`convertedEntityID`) ودعم `mergeFromBackup`.
- `Core/Intelligence/ExecutionReflectionStore.swift`: مخزن حالات التنفيذ الستة (`completed`, `notExecuted`, `deferred`, `cancelled`, `blocked`, `skipped`) وأسباب التعثر المخصصة حسب نوع النشاط (`ExecutionPresetReason.reasons(for:)`). لا يمنح ولا يخصم XP ولا ينشئ `ActivityEvent`.
- `Core/Intelligence/EveningReviewStore.swift`: مخزن ملخص نهاية اليوم (`personalos.evening_review.snapshots.v1`).
- `Features/Planner/WeeklyPlanDraftStore.swift`: مخزن مسودات الخطة الأسبوعية (`personalos.weekly_plan.drafts.v1`) قبل الموافقة الصريحة.
- `Core/Progress/FocusSessionCoordinator.swift`: منسق موحد لجلسة التركيز النشطة (`@MainActor @Observable`) يتكامل مع `HabitSmartPersistence` و`ActivityProgressEngine`.

## 2. تحديثات النسخ الاحتياطي (`BackupModels.swift` & `BackupService.swift`)
- إضافة حقول اختيارية متوافقة عكسياً مع الإصدار 10: `intentionsInbox`, `executionReflections`, `eveningReviews`, `weeklyPlanDrafts`.
- إضافة إعدادات الواجهة والتقويم إلى `BackupAppSettings`: `pinnedMainGoalID`, `dashboardCollapsedTimelinePeriods`, `weekStartWeekdayOverride`.
- تضمين جميع المفاتيح الجديدة في `trackedDefaultsKeys` لضمان التراجع الآمن (`rollback`) عند فشل الاستيراد.

## 3. الالتزام بالقواعد المعمارية (1–10)
- بقي `ActivityProgressEngine` المنسق المشترك لآثار الإنجاز.
- تسجيل أسباب التعثر، ملخصات المساء، مسودات التخطيط، وحفظ النوايا لا تمنح أي XP ولا تنشئ `ActivityEvent`.
- الذكاء التحليلي حتمي وقابل للتفسير بالكامل دون أي اتصال خارجي.
- لم يتم تعديل `AppSchema` لعدم وجود ضرورة تبرر الترحيل، وتم الحفاظ على التوافق الكامل مع النسخ الاحتياطي والاستعادة.

## 4. تنقيح التنقل ومنع التكرار (UX Duplication Audit — 2026-12-12)
- `Features/Planner/DailyPlannerView.swift`: إضافة معاملات `showsModePicker: Bool = true` و`showsCloseButton: Bool = true` و`onOpenTimeline: (() -> Void)? = nil` لفصل حالة العرض المضمن داخل `PlanWorkspaceHubView` عن حالة العرض المستقل أو المنبثق (`sheet`)، مع تحديث عنوان الشاشة ديناميكياً وتوجيه زر «فتح في المخطط» عبر `onOpenTimeline`.
- `App/PlanWorkspaceHubView.swift`: تمرير `showsModePicker: false` و`showsCloseButton: false` و`onOpenTimeline` لكل من تبويب `.timeline` وتبويب `.calendar` لإلغاء المبدّل الداخلي المكرر (`المخطط اليومي` / `التقويم الموحد`) وزر `إغلاق` الزائد داخل مساحة التخطيط.
- `Features/Dashboard/DashboardView.swift`: تحديث `openPlanner(mode:)` على iOS ليوجه إلى `shell.selectedPlanTab = (mode == .calendar) ? .calendar : .timeline`.
- `Features/DailyTasks/DailyTasksView.swift`: استبدال فتح `DailyPlannerView` كنافذة منبثقة مكررة في `iPhoneFilterMenu` بالانتقال المباشر إلى تبويب `.timeline` في `shell.selectedPlanTab`.
