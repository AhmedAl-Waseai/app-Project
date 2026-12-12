# PERSONAL OS 2.0 — UI/UX REDESIGN ROADMAP

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Prior UI/UX Doc**: [PERSONAL_OS_UI_UX_PRODUCT_ROADMAP.md](PERSONAL_OS_UI_UX_PRODUCT_ROADMAP.md)

## 1. Visual & Interaction Audit Scope
Every core screen will undergo a holistic geometry, density, and ergonomics audit—not a superficial color refresh:
* **Layout & Density**: Eliminate wasted whitespace, oversized hero cards on compact screens, and repetitive identical card wrappers across every module.
* **Module Character**: Preserve one unified Design System (`Classic`, `Frost`, `Aurora` + `Precision Ink & Quiet Surface` discipline) while giving each module (Today, Habits, Tasks, Goals, Finance, Library, Wellbeing, Analytics) distinct, purposeful visual hierarchy.
* **States & Ergonomics**: Dedicated Empty, Loading, Error, and Stale states; keyboard & Safe Area behavior; `44×44pt` minimum touch targets on iOS; native Arabic RTL mirroring; Light & Dark contrast; Dynamic Type (including Accessibility sizes); VoiceOver order; and Reduce Motion / Reduce Transparency fallbacks.

## 2. Screen-by-Screen Redesign Blueprint
1. **Dashboard 2.0**: Adaptive Daily Overview (date, completion %, top priorities, next activity), Daily Timeline (timed events, scheduled tasks, timed habits, routines, focus sessions), compact Today's Habits (with partial session logging), Today's Tasks (overdue/today/upcoming), Goals Overview (nearest deadline + delayed alert), privacy-aware Personal Summary (Reading, Adhkar, Sleep, Focus, Finance), and Quick Actions.
2. **Habits 2.0**: Clean list without 12 `.sheet` modifiers; clear separation between *creating a habit* vs. *logging a session/partial progress* vs. *completing*; support for simple, duration, repetition, pages, videos/lessons, units, and custom measurements; rest days and pattern insights.
3. **Habit Details & Reports**: Dedicated per-habit view with streak history, schedule periods, session logs, and compensation actions.
4. **Tasks & Daily Planner / Calendar**: Priority badges, subtasks, dependencies, duration estimates, time-blocking timeline, and conflict indicators (without assigning fake default times to untimed tasks).
5. **Goals & Goal Details**: Weighted composite progress, milestones, task/habit/savings links, completion forecast, and timeline/Gantt view on iPad/macOS.
6. **Quick Capture (`QuickComposerOverlay`)**: Instant routing to *log session on existing habit* vs. *create new habit/task/goal/expense*.
7. **Library & PDF Reader**: Dedicated `MyLibraryView` (physical + PDF shelves, reading status, authors/tags, quotes/highlights, reading sessions) paired with `PDFBookReaderView`.
8. **Wellbeing (Adhkar, Recovery, Sleep, Focus)**: Non-punitive Recovery view (triggers, intensity, resistance, coping plan, strict privacy), resumable Adhkar sessions with authentic sources, Focus Center, and Sleep–habit correlation (no unverified medical claims).
9. **Finance 2.0**: Account & currency clarity, fixed/variable/work income, confirmed vs. expected vs. estimated end-of-month forecast, budgets, obligations, and linked savings goals.
10. **Settings**: Clear Backup/Restore preview, unencrypted JSON warning, `RecoveryPrivacySettings` toggles, and Apple Ecosystem status.

## 3. Design Approval Gate
* Interactive/static mockups for iPhone, iPad, and macOS must be reviewed and approved by the owner before Phase 3 UI/UX implementation begins.
