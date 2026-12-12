# PERSONAL OS 2 — PHASE 5A: NAVIGATION IMPLEMENTATION

**المشروع:** Personal OS 2  
**الموجة:** Phase 5A — Navigation Architecture, Design Tokens & Shared Components  
**الهدف:** تأسيس بنية التنقل الجديدة لنظامي macOS (`27.0`) وiPhone (`27.0 / 27.2`) وفق قرارات Phase 4 المعتمدة، مع الحفاظ الكامل على جميع الوجهات والوظائف والروابط العميقة القائمة.

---

## 1. ترقية `AppSection` وتنظيم المسارات (11 وجهة رئيسية)

في `Core/Navigation/AppSection.swift` تم الحفاظ على الحالات الست الأصلية وقيم `rawValue` الخاصة بها دون كسر أي روابط عميقة أو اختصارات:
- `dashboard` ("اليوم" / "Today")
- `tasks` ("المهام" / "Tasks")
- `habits` ("العادات" / "Habits")
- `finance` ("المالية" / "Finance")
- `sleep` ("النوم والتعافي" / "Sleep & Recovery")
- `goals` ("الأهداف" / "Goals")

وتمت ترقية المراكز الخمسة التي كانت محصورة سابقاً في النوافذ المنبثقة (Sheets) لتصبح حالات `AppSection` من الدرجة الأولى:
1. `planner` ("المخطط والتقويم" / "Planner & Calendar") ← `DailyPlannerView`
2. `analytics` ("التحليلات والمراجعة" / "Analytics & Review") ← `AnalyticsCenterView`
3. `library` ("مكتبتي والمعرفة" / "My Library") ← `MyLibraryView`
4. `wellbeing` ("التركيز والرفاهية" / "Wellbeing & Focus") ← `WellbeingCenterView`
5. `collections` ("المجموعات والأصول" / "Collections") ← `CollectionsView`

تم ربط جميع الحالات الـ 11 في `App/AppSectionView.swift` عبر `switch section` مباشر وواضح دون حذف أي مسار قديم.

---

## 2. بنية التنقل على iPhone (`AppRootView` + `PlanWorkspaceHubView` + `WorkspacesHubView`)

- **4 تبويبات ثابتة فقط (بدون تبويب More):**
  - `IOSTabHost.today`: يعرض `DashboardView` ("اليوم").
  - `IOSTabHost.plan`: يعرض `App/PlanWorkspaceHubView.swift` ("التخطيط") مع شريط مجزأ (`Picker` بنمط `.segmented`) للتبديل بين:
    - `PlanWorkspaceTab.timeline` ("المخطط")
    - `PlanWorkspaceTab.tasks` ("المهام")
    - `PlanWorkspaceTab.calendar` ("التقويم")
  - `IOSTabHost.habits`: يعرض `HabitsView` ("العادات").
  - `IOSTabHost.workspaces`: يعرض `App/WorkspacesHubView.swift` ("المساحات") مع `NavigationStack(path: $workspacesPath)` ودفع التفاصيل (`NavigationLink(value:)`).
- **زر الإضافة السريعة (`+` Quick Capture):**
  - مدمج كزر بارز (`Tab(role: .search)` أو زر عائم بارز `role: .prominent` حسب `AppRootView`) يفتح `QuickComposerOverlay` مباشرة من أي تبويب.
- **تثبيت المساحات (Pinned Workspaces):**
  - تمت إضافة `AppSettingsKeys.pinnedWorkspaces = "appPinnedWorkspaces"` في `Core/Utilities/AppSettings.swift`.
  - تمت إضافة `pinnedWorkspacesRaw` و`pinnedWorkspaces` و`isWorkspacePinned(_:)` و`togglePinnedWorkspace(_:)` في `Core/DesignSystem/AppTheme.swift` مع حفظ تلقائي في `UserDefaults` (القيم الافتراضية: `[.goals, .analytics]`).
  - يعرض `WorkspacesHubView` ثلاثة أقسام: المساحات المثبتة، التوجيه والتقدم (`goals`, `analytics`)، والمساحات المتخصصة (`sleep`, `finance`, `library`, `wellbeing`, `collections`) مع زر الإعدادات في شريط الأدوات.
- **توافق الروابط العميقة (Deep Links):**
  - مزامنة `workspacesPath` مع `router.section` في `AppRootView` بحيث يفتح أي رابط عميق لوجهة داخل "المساحات" شاشة التفاصيل فوراً فوق `WorkspacesHubView`.

---

## 3. بنية التنقل على macOS (`NavigationSplitView` + Toolbar)

- استخدام `NavigationSplitView` أصيل مع عمود جانبي منظم في 4 مجموعات عبر `AppSectionGroup`:
  1. **أساسي (`core`)**: `dashboard`, `planner`, `tasks`, `habits`
  2. **التوجيه والتقدم (`direction`)**: `goals`, `analytics`
  3. **مساحات متخصصة (`workspaces`)**: `sleep`, `finance`, `library`, `wellbeing`, `collections`
  4. **النظام (`system`)**: إعدادات التطبيق وإدارة النسخ الاحتياطي والسمات.
- **Content Area + Inspector Hook:** عرض المحتوى الأساسي في `detail` مع دعم `MacInspectorShell` عند الحاجة دون فرضه على كل الشاشات.
- **Toolbar & Command Palette Hook:** توفير أزرار الإضافة السريعة والإعدادات في `.toolbar`، وإضافة `showsCommandPalette = false` في `Core/Navigation/AppShell.swift` استعداداً لتفعيل `⌘K` في الموجات القادمة (`5B/5C`).

---

## 4. توجيه الالتقاط السريع (`QuickCapture` Routing)

تم توسيع `QuickAddTarget` في `AppShell.swift` و`QuickComposerChoice` في `Core/Capture/QuickCaptureModels.swift` و`Core/Capture/QuickComposerOverlay.swift` ليشمل:
- `.habit` ← العادات
- `.task` ← المهام
- `.goal` ← الأهداف
- `.knowledge` ← مكتبتي والمعرفة (`LearningKnowledgeStore.upsertKnowledge` مع دعم التراجع Undo، أو فتح المحرر الكامل عبر `MyLibraryView(showsCloseButton: true)`)
- `.finance` ← المالية
- `.sleep` ← النوم والتعافي
