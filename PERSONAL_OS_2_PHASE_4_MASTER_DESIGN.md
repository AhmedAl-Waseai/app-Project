# PERSONAL OS 2 — PHASE 4: MASTER DESIGN
## الوثيقة المرجعية الرئيسية لتجربة المستخدم وهندسة الواجهات (macOS + iPhone)

**المشروع:** Personal OS 2  
**الشعار:** *Build your best self, one day at a time.*  
**الحالة:** مكتمل على مستوى التصميم والمعمارية (بانتظار الموافقة للانتقال إلى Phase 5)  
**التاريخ:** 2026-12-10

---

## 1. الرؤية المعمارية الموحدة

ينتقل **Personal OS 2** من كونه مجموعة وحدات متفرقة مربوطة بشاشة رئيسية مزدحمة إلى **نظام تشغيل شخصي متماسك** يجمع:
- **وضوح اللحظة الحالية:** عبر شاشة **اليوم (`Today Cockpit` / `Bento Studio`)** التي تعرض حالة اليوم وتوصية أساسية واحدة فقط من `RecommendationAggregator`.
- **وحدة التخطيط والزمن:** عبر ترقية `DailyPlannerView` و`UnifiedCalendar` إلى واجهة أساسية من الدرجة الأولى في التنقل.
- **احترام طبيعة كل منصة:** تجربة لمسية سريعة بيد واحدة على **iPhone (iOS 27)**، واستوديو إنتاجية واسع يعتمد على `NavigationSplitView` و`Inspector` واختصارات لوحة المفاتيح على **macOS (27.0)**.
- **الحفاظ الكامل على سلامة المراحل 1–3:** صفر تعديل على `AppSchemaV10`، `BackupService`، محركات الذكاء (`HabitRecoveryCoordinator`, `GoalIntelligenceEngine`, `WeeklyReviewEngine`, `DailyPlannerEngine`, `IntelligencePresentationStore`)، أو منطق النقاط والسلاسل.

---

## 2. فهرس وثائق المرحلة الرابعة (12 وثيقة متكاملة)

| # | الوثيقة | الدور المرجعي |
| :--- | :--- | :--- |
| **1** | `PERSONAL_OS_2_PHASE_4A_PRODUCT_UI_AUDIT.md` | التدقيق الفعلي للشاشات والوحدات وإعدادات المنصات وتصنيف الطبقات الخمس |
| **2** | `PERSONAL_OS_2_PHASE_4B_INFORMATION_ARCHITECTURE.md` | هندسة المعلومات، تبويبات iPhone (4+1)، مجموعات macOS Sidebar، والروابط العميقة |
| **3** | `PERSONAL_OS_2_PHASE_4C_PLATFORM_EXPERIENCE.md` | الفروق الجوهرية بين iOS 27 وmacOS 27 دون استنساخ |
| **4** | `PERSONAL_OS_2_PHASE_4D_VISUAL_DESIGN_SYSTEM.md` | الهوية البصرية "الواحة الهادئة"، الألوان الدلالية، الطباعة، التباعد، والزجاجية |
| **5** | `PERSONAL_OS_2_PHASE_4E_DASHBOARD_DESIGN.md` | إعادة تصميم لوحة اليوم (iPhone Cockpit + macOS Bento + الحالات التكيفية) |
| **6** | `PERSONAL_OS_2_PHASE_4F_MODULE_DESIGNS.md` | التصميم التفصيلي لجميع الوحدات الـ 12 |
| **7** | `PERSONAL_OS_2_PHASE_4G_COMPETITIVE_ANALYSIS.md` | المقارنة التنافسية (Things 3, Structured, Fantastical, Streaks, Notion, Apple Health) |
| **8** | `PERSONAL_OS_2_PHASE_4H_COMPONENT_ARCHITECTURE.md` | جرد المكونات الحالية + 6 مكونات جديدة + معايير الحركة والأداء |
| **9** | `PERSONAL_OS_2_PHASE_4I_ACCESSIBILITY_LOCALIZATION.md` | العربية أولاً، RTL/LTR، Dynamic Type، VoiceOver، Reduce Motion/Transparency |
| **10** | `PERSONAL_OS_2_PHASE_4J_SCREEN_BLUEPRINTS.md` | 17 مخططاً تفصيلياً للشاشات على iPhone وmacOS |
| **11** | `PERSONAL_OS_2_PHASE_4_FINAL_DESIGN_DECISIONS.md` | سجل القرارات (`DR-01`–`DR-08`) وبنود بوابة الموافقة |
| **12** | `PERSONAL_OS_2_PHASE_4_MASTER_DESIGN.md` | هذه الوثيقة المرجعية وخطة التنفيذ المقترحة للمرحلة الخامسة |

---

## 3. خارطة الطريق المقترحة للتنفيذ (Phase 5 Implementation Sequence)

يُنصح بتنفيذ إعادة البناء على **5 موجات آمنة متدرجة** بحيث يبقى التطبيق قابلاً للبناء والتشغيل والاختبار بعد كل موجة:

1. **الموجة 5A — الأساس والتنقل (`AppSection` + `AppRootView` + `DesignSystem` Tokens):**
   - تحديث `AppRootView` لتطبيق التبويبات الأربعة + `+` على iPhone، و`NavigationSplitView` + `⌘K` على macOS.
   - تثبيت توكنات "الواحة الهادئة" وبناء المكونات المشتركة الـ 6 (`PrimaryRecommendationCard`, `MacInspectorShell`, `PersistentFocusBar`, `ParsedCaptureChipRow`, إلخ).
2. **الموجة 5B — قمرة اليوم (`DashboardView` Refactor):**
   - تقسيم `DashboardView` (~179KB) إلى مكونات نظيفة للـ iPhone Cockpit والـ macOS Bento Studio مع ربط `RecommendationAggregator`.
3. **الموجة 5C — التخطيط والمهام (`DailyPlannerView` + `DailyTasksView`):**
   - إضافة السحب والإفلات على macOS في المخطط، وتوحيد تبويب `التخطيط` على iPhone، وإضافة `TaskInspectorPane` القياسي.
4. **الموجة 5D — العادات والأهداف والتركيز (`HabitsView` + `GoalsView` + `WellbeingCenterView`):**
   - تقليل Sheets في العادات عبر `Inspector` / `Detail Push`، وتفعيل `PersistentFocusBar` عبر التطبيق.
5. **الموجة 5E — المساحات المتخصصة والتلميع النهائي (`FinanceView`, `SleepView`, `MyLibraryView`, `AnalyticsCenterView`, `CollectionsView`, `SettingsView`):**
   - توحيد تبويبات المالية الأربعة، تحسين عرض المكتبة والتحليلات على Mac، وتدقيق RTL وVoiceOver وDynamic Type بالكامل.
