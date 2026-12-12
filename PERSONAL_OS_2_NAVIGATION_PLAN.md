# PERSONAL OS 2.0 — NAVIGATION & INFORMATION ARCHITECTURE PLAN

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Prior IA Doc**: [PERSONAL_OS_NAVIGATION_AND_INFORMATION_ARCHITECTURE.md](PERSONAL_OS_NAVIGATION_AND_INFORMATION_ARCHITECTURE.md)

## 1. Platform-Specific Navigation Architecture

### 1.1 iPhone (Compact, One-Handed Ergonomics)
* **Primary Tab Bar (5 Tabs Maximum)**:
  1. **اليوم (Today)** — `DashboardView` (Daily Overview, Timeline, Quick Actions, top Priorities).
  2. **العادات (Habits)** — `HabitsView` (Daily Habits, Sessions, Streaks, contextual Routines).
  3. **المهام والأهداف (Plan / Tasks & Goals)** — Segmented or unified entry to `Tasks`, `Goals`, and `Daily Planner / Calendar`.
  4. **الحياة والمال (Life / Wellbeing & Finance)** — Segmented hub for `Wellbeing` (Sleep, Adhkar, Recovery, Focus) and `Finance`.
  5. **المزيد (More)** — `Library & Learning`, `Personal Knowledge`, `Collections`, `Insights & Analytics`, `Rewards & Challenges`, and `Settings`.
* **Persistent Quick Capture**: Floating/accessible `QuickComposerOverlay` (`⌘N` on external keyboard) without burying daily actions inside nested sheets.

### 1.2 iPad (Multi-Column `NavigationSplitView` + Inspector)
* **2-to-3 Column `NavigationSplitView`**:
  * **Sidebar** grouped by: *Daily* (Today, Planner & Calendar), *Execution* (Habits, Tasks, Goals), *Growth* (Library & Learning, Personal Knowledge), *Life* (Wellbeing, Finance, Collections), *Review* (Analytics, Weekly Review, Rewards), and *System* (Settings).
  * **Content / Detail**: Multi-column lists + timelines (e.g., Goals Gantt/Timeline, Planner split).
  * **Inspector**: Trailing contextual inspector for Task details, Goal milestones, Habit reports, and Knowledge links.
* **Keyboard Support**: Full `⌘1..⌘9` section navigation, `⌘N` Quick Capture, `⌘F` Search, `Esc` dismiss.

### 1.3 macOS (Native Desktop Workspace)
* **Organized Sidebar + Toolbar + Inspector**:
  * Grouped Sidebar matching iPad IA, collapsible sections, and persistent window restoration.
  * Native macOS Toolbar with Search, Quick Capture, View Mode switchers (List / Board / Timeline / Calendar), and contextual actions.
  * Multi-window / resizable window support, keyboard-first workflows, and native tables/lists for Finance, Tasks, and Library.

## 2. Sheet & Modal Reduction Plan
* **Current Issue**: `HabitsView` currently hosts 12 `.sheet(` modifiers, mixing habit editing with Adhkar, Library, PDF Reader, Recovery, Focus, and Routines.
* **2.0 Rule**: Reserve `.sheet` strictly for focused creation/editing flows (Add/Edit Habit, Add/Edit Task, Quick Log, Backup Preview). Promote `MyLibraryView`, `AdhkarView`, `BadHabitSOSView`, `FocusView`, and `RoutinesView` to first-class navigation destinations within their respective modules.

## 3. Approval Gate Requirement
* **No navigation code changes** will be made in Phase 0 or Phase 1. Mockups and interactive prototypes for iPhone, iPad, and macOS must be reviewed and approved by the owner at the **Phase 2 Navigation Gate** before refactoring `AppSection`, `AppRootView`, or `GlassTabBar`.
